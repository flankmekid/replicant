-- SPDX-License-Identifier: MIT
--
-- Quest bosses that rise for the players who need them. A story boss is a MobConfig boss
-- with its own name, more health, and Void or Order trappings. It rises at its arena
-- when a player at the boss step of its quest comes near, for that player and their
-- party, gives up when none of them stays near, and on death signals its event to each
-- of them close by.
--
-- A boss with a Replay also has a challenge altar near its arena. A player it unlocks
-- for (most often one who has finished its quest) can call it there at any time, with
-- their party. Its Liturgy and Void Shards pay out once an hour per player; a fight
-- inside that hour pays nothing.
--
-- Only one group fights a boss at a time. While it is up, nobody else can call it, and
-- it belongs to that group (BossClaims). When the whole group falls, it leaves at once.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local BossAI = require(ServerScriptService.ai.BossAI)
local DataManager = require(ServerScriptService.modules.dataManager)
local FallTracker = require(ServerScriptService.modules.FallTracker)
local IchorDrops = require(ServerScriptService.modules.IchorDrops)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local QuestManager = require(ServerScriptService.modules.QuestServer)
local BossClaims = require(ServerScriptService.modules.BossClaims)
local PartyService = require(ServerScriptService.modules.PartyService)
local WorldAnchors = require(ReplicatedStorage.modules.WorldAnchors)
local stateManager = require(ReplicatedStorage.modules.stateHandler)

local defeatSoundId = "rbxassetid://78086696314067"

local StoryBoss = {}

export type Replay = {
	-- Where the altar stands. The altar moves and turns with
	-- workspace.WorldAnchors.Story.<Altar>: its rune and prompt face the anchor's front.
	Altar: string,
	AltarPosition: Vector3,
	-- Optional prompt labels on the altar; defaults to "Challenge" and config.Name.
	ActionText: string?,
	ObjectText: string?,
	-- True when a dialogue or script calls Challenge directly instead of building a stone
	-- plinth in the world.
	NoAltar: boolean?,
	-- Whether a player may call the boss at the altar and share its spoils.
	Unlocked: (Player) -> boolean,
	-- Shown to a player the altar does not answer yet.
	LockedHint: string,
	Liturgy: number,
	Shards: number,
	-- True when the arena cannot be walked to: the altar sends the challengers there,
	-- and a few seconds after the fight they come back to the altar.
	Teleport: boolean?,
}

export type Config = {
	-- The quest and the progress at its boss step. A boss without one rises only at
	-- its altar.
	QuestId: string?,
	Step: number?,
	-- The QuestManager.Signal event for everyone who fought it.
	Event: string,
	Mob: string,
	Name: string,
	HealthMult: number,
	Arena: Vector3,
	Color: Color3,
	RiseTitle: string,
	RiseBody: string?,
	FallTitle: string,
	FallBody: string?,
	-- "Void" puts the banner on the ink backing.
	BannerStyle: string?,
	-- A sound ID that loops for the players in the fight, over their other music.
	Music: string?,
	-- Called with the model after it spawns, for the boss's trappings.
	Dress: ((Model) -> ())?,
	-- Optional hooks when a fight begins and ends (for example, hiding a static quest NPC
	-- who stands in the same arena).
	OnFightStart: ((Model) -> ())?,
	OnFightEnd: (() -> ())?,
	-- True when only the challenger/leader receives quest clear credit (QuestManager.Signal),
	-- preventing party members from cheesing a quest they do not qualify for or haven't started.
	LeaderOnlyCredit: boolean?,
	-- True when the boss rises only at its altar, even for players at its quest step.
	AltarOnly: boolean?,
	-- A share of its health: at or below it the boss yields and leaves instead of dying.
	YieldAt: number?,
	Replay: Replay?,
	-- Optional hook called before an altar challenge check (e.g. syncing quest state).
	BeforeChallenge: ((Player) -> ())?,
}

-- Studs from the arena: a player at the boss step this close wakes it, it gives up when
-- no such player is within leashRadius for leashTime seconds, and creditRadius is how
-- close a player must be when it falls.
local triggerRadius = 110
local leashRadius = 280
local leashTime = 45
local creditRadius = 240
-- Seconds before it can rise again after it falls or gives up.
local riseDelay = 8
-- How close to the altar a player must stand to call the boss, for the server check.
local altarRange = 18
-- For a teleporting altar: how close to it a party member must stand to be sent along, how far
-- around the arena center they land, and how long after the fight they stay.
local partyRange = 40
local landingRadius = 14
local returnDelay = 6
-- Seconds between two paid replays of one boss for one player.
local spoilsCooldown = 3600
-- Seconds of fall damage immunity granted during boss arena teleports.
local bossTeleportImmunity = 10

-- Lower the destroy height so deep arenas below the void never cause Roblox to kill players.
pcall(function()
	Workspace.FallenPartsDestroyHeight = math.min(Workspace.FallenPartsDestroyHeight, -50000)
end)

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root :: BasePart
	end
	return nil
end

-- Moves a player's character to a point, facing another, without fall damage.
local function sendTo(player: Player, position: Vector3, facing: Vector3)
	local character = player.Character
	if not character then
		return
	end
	pcall(function()
		player:RequestStreamAroundAsync(position, 5)
	end)
	FallTracker.Reset(character, bossTeleportImmunity)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	local flatFacing = Vector3.new(facing.X, position.Y, facing.Z)
	character:PivotTo(
		CFrame.lookAt(position + Vector3.new(0, 3, 0), flatFacing + Vector3.new(0, 3, 0))
	)
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
end

-- Spreads a group on a ring around a center and sends each one there.
local function sendGroup(players: { Player }, center: Vector3, radius: number)
	for i, player in ipairs(players) do
		local angle = (i - 1) / math.max(#players, 1) * math.pi * 2
		local spot = center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		sendTo(player, StoryBoss.Ground(spot), center)
	end
end

local function markerFolder(): Folder
	local folder = Workspace:FindFirstChild("StoryMarkers")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "StoryMarkers"
		folder.Parent = Workspace
	end
	return folder :: Folder
end

-- StoryBoss.Ground() - find the ground under a point, skipping invisible volumes and kill zones
-- @position: the point
--
-- Return: the ground point, or the point itself when there is none.
function StoryBoss.Ground(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore = {}
	for _, name in ipairs({ "Spawners", "Locations", "plrManager", "StoryMarkers", "VOID", "Void" }) do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	params.FilterDescendantsInstances = ignore
	-- Search downwards starting close above the target so we don't raycast from above ceilings or void boundaries.
	local result =
		Workspace:Raycast(position + Vector3.new(0, 10, 0), Vector3.new(0, -200, 0), params)
	if not result then
		result =
			Workspace:Raycast(position + Vector3.new(0, 40, 0), Vector3.new(0, -500, 0), params)
	end
	return if result then result.Position else position
end

-- StoryBoss.QuestDone() - check whether a player has finished a quest
-- @player: the player
-- @questId: the quest ID
--
-- Return: true if the quest is in the player's completed list.
function StoryBoss.QuestDone(player: Player, questId: string): boolean
	local questData = DataManager.GetQuestData(player)
	return questData ~= nil and table.find(questData.Completed, questId) ~= nil
end

-- A plinth of dark stone with a glowing rune in the boss's color on its front, and its
-- prompt.
local function buildAltar(config: Config, replay: Replay, onUse: (Player) -> ())
	local anchor = WorldAnchors.CFrame("Story", replay.Altar, CFrame.new(replay.AltarPosition))
	local ground = StoryBoss.Ground(anchor.Position)
	local facing = anchor.LookVector * Vector3.new(1, 0, 1)
	if facing.Magnitude < 0.01 then
		facing = Vector3.new(0, 0, -1)
	end
	local base = CFrame.lookAt(ground, ground + facing.Unit)
	local altar = Instance.new("Model")
	altar.Name = replay.Altar

	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, material)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Size = size
		part.CFrame = base * offset
		part.Color = color
		part.Material = material
		part.Parent = altar
		return part
	end

	local stone = Color3.fromRGB(52, 50, 48)
	piece("Base", Vector3.new(5, 0.8, 5), CFrame.new(0, 0.4, 0), stone, Enum.Material.Slate)
	local pillar =
		piece("Pillar", Vector3.new(2.4, 3, 2.4), CFrame.new(0, 2.3, 0), stone, Enum.Material.Slate)
	piece("Top", Vector3.new(3.4, 0.5, 3.4), CFrame.new(0, 4.05, 0), stone, Enum.Material.Slate)
	local rune = piece(
		"Rune",
		Vector3.new(1.2, 1.2, 0.2),
		CFrame.new(0, 2.4, -1.25) * CFrame.Angles(0, 0, math.rad(45)),
		config.Color,
		Enum.Material.Neon
	)
	rune.CanCollide = false
	local light = Instance.new("PointLight")
	light.Color = config.Color
	light.Brightness = 1.2
	light.Range = 10
	light.Parent = rune

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = replay.ActionText or "Challenge"
	prompt.ObjectText = replay.ObjectText or config.Name
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = pillar
	prompt.Triggered:Connect(onUse)

	altar.PrimaryPart = pillar
	altar.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	altar.Parent = Workspace

	local marker = Instance.new("Part")
	marker.Name = replay.Altar .. "Marker"
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Transparency = 1
	marker.Size = Vector3.new(1, 1, 1)
	marker.Position = ground + Vector3.new(0, 3, 0)
	marker.Parent = markerFolder()
end

-- StoryBoss.Register() - start watching for the players a story boss rises for
-- @config: the boss
--
-- Return: nothing.
function StoryBoss.Register(config: Config)
	local arena = StoryBoss.Ground(config.Arena)
	local replay = config.Replay
	local spoilsKey = "Replay:" .. config.Event
	local boss = nil
	-- The group in the current fight: the challenger and their party. Only they get
	-- credit, keep the boss from leashing, and can fight it (BossClaims).
	local fighters: { Player } = {}
	-- Whether a fighter has died (or lost their character) in this fight, and the
	-- connections that watch for it.
	local someoneFell = false
	local fallWatchers: { RBXScriptConnection } = {}
	-- The players a teleporting altar sent to the arena, to bring back afterwards.
	local sent = {}
	local riseAllowedAt = 0
	local lastSeenAt = 0

	local function atStep(player: Player): boolean
		return config.QuestId ~= nil and QuestManager.GetStep(player, config.QuestId) == config.Step
	end

	local function replayer(player: Player): boolean
		return replay ~= nil and replay.Unlocked(player)
	end

	local function within(radius: number, wants: (Player) -> boolean): { Player }
		local found = {}
		for _, player in ipairs(Players:GetPlayers()) do
			local root = rootOf(player)
			if root and (root.Position - arena).Magnitude <= radius and wants(player) then
				table.insert(found, player)
			end
		end
		return found
	end

	local function eligible(player: Player): boolean
		return atStep(player) or replayer(player)
	end

	-- The fighters still close to the arena.
	local function fightersWithin(radius: number): { Player }
		local found = {}
		for _, player in ipairs(fighters) do
			local root = rootOf(player)
			if player.Parent and root and (root.Position - arena).Magnitude <= radius then
				table.insert(found, player)
			end
		end
		return found
	end

	-- Only a fighter who is alive and near the arena hears the boss's music. Death, a
	-- respawn elsewhere, a return to the menu, or walking away turns it off, and coming
	-- back alive turns it on again. When the fight ends it goes off for everyone.
	local function refreshMusic()
		if not config.Music then
			return
		end
		local hearing = if boss then fightersWithin(leashRadius) else {}
		for _, player in ipairs(fighters) do
			local current = player:GetAttribute("BossMusic")
			if not player.Parent then
				continue
			elseif table.find(hearing, player) then
				if current ~= config.Music then
					player:SetAttribute("BossMusic", config.Music)
				end
			elseif current == config.Music then
				-- Only this boss's own track: the player may be in another boss's fight now.
				player:SetAttribute("BossMusic", nil)
			end
		end
	end

	local watchFalls

	local function setAltarPromptsEnabled(enabled: boolean)
		if not replay or not replay.Altar then
			return
		end
		local altar = Workspace:FindFirstChild(replay.Altar)
		if altar then
			for _, desc in ipairs(altar:GetDescendants()) do
				if desc:IsA("ProximityPrompt") then
					desc.Enabled = enabled
				end
			end
		end
	end

	local function endFight(killedModel: Model?)
		boss = nil
		setAltarPromptsEnabled(true)
		refreshMusic()
		for _, connection in ipairs(fallWatchers) do
			connection:Disconnect()
		end
		fallWatchers = {}
		someoneFell = false
		for _, p in ipairs(fighters) do
			p:SetAttribute("InBossFight", nil)
		end
		fighters = {}
		riseAllowedAt = os.clock() + riseDelay
		if config.OnFightEnd then
			if killedModel and killedModel.Parent then
				task.spawn(function()
					while killedModel.Parent do
						task.wait(0.25)
					end
					if not boss then
						config.OnFightEnd()
					end
				end)
			else
				task.spawn(config.OnFightEnd)
			end
		end
	end

	-- The group lost: everyone who fought has fallen or left. The boss goes at once, so
	-- the next player can challenge it.
	local function checkDefeat()
		if not boss or boss.Dead or not someoneFell or #fightersWithin(leashRadius) > 0 then
			return
		end
		local losers = table.clone(fighters)
		for _, loser in ipairs(losers) do
			loser:SetAttribute("DiedToBoss", config.Name)
			loser:SetAttribute("InBossFight", nil)
			task.delay(12, function()
				if loser and loser.Parent then
					loser:SetAttribute("DiedToBoss", nil)
				end
			end)
		end
		BossAI.Despawn(boss)
		endFight()
		sent = {}
		WorldEvents.Announce(
			`{config.Name} Prevails`,
			nil,
			config.Color,
			losers,
			config.BannerStyle,
			true
		)
	end

	-- A death, or a character that goes away (a respawn or a return to the menu), counts
	-- as a fall.
	watchFalls = function(players: { Player })
		local function fell(player: Player?)
			someoneFell = true
			if player then
				player:SetAttribute("DiedToBoss", config.Name)
				task.delay(12, function()
					if player and player.Parent then
						player:SetAttribute("DiedToBoss", nil)
					end
				end)
			end
			task.defer(checkDefeat)
		end
		for _, player in ipairs(players) do
			player:SetAttribute("InBossFight", config.Name)
			table.insert(
				fallWatchers,
				player.CharacterRemoving:Connect(function()
					fell(player)
				end)
			)
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				table.insert(
					fallWatchers,
					humanoid.Died:Connect(function()
						fell(player)
					end)
				)
			end
		end
	end

	-- Pays a replayer the boss's spoils, once an hour.
	local function paySpoils(player: Player)
		local questData = DataManager.GetQuestData(player)
		if not questData then
			return
		end
		local readyAt = questData.Cooldowns[spoilsKey] or 0
		if os.time() < readyAt then
			local minutes = math.ceil((readyAt - os.time()) / 60)
			WorldEvents.Announce(
				"No Spoils",
				`{config.Name} has nothing more for you for {minutes} min.`,
				config.Color,
				{ player }
			)
			return
		end
		questData.Cooldowns[spoilsKey] = os.time() + spoilsCooldown
		if replay.Liturgy > 0 then
			DataManager.AddLiturgy(player, replay.Liturgy)
		end
		if replay.Shards > 0 then
			IchorDrops.Give(player, replay.Shards, nil)
		end
	end

	local function finish(yielded: boolean)
		local current = boss
		if not current then
			return
		end
		local winners = fightersWithin(creditRadius)
		-- The challenger / party leader who initiated this fight.
		local leader = fighters[1] or winners[1]
		local rewardGroup = if #winners > 0 then winners else table.clone(fighters)

		print(
			string.format(
				"[StoryBoss] %s ended (yielded=%s). Leader: %s, Event: %s, Winners: %d",
				config.Name,
				tostring(yielded),
				tostring(leader and leader.Name),
				config.Event,
				#winners
			)
		)

		-- Everyone who unlocked the replay shares the spoils, except a player whose quest
		-- step this fight finishes: the quest pays them. Decide before the signal.
		local replayers = {}
		for _, player in ipairs(rewardGroup) do
			local isReplayer = replayer(player)
			local allowedSpoils = not config.LeaderOnlyCredit
				or player == leader
				or (config.QuestId ~= nil and StoryBoss.QuestDone(player, config.QuestId))
			if isReplayer and not atStep(player) and allowedSpoils then
				table.insert(replayers, player)
			end
		end

		if config.LeaderOnlyCredit then
			-- Only the leader/challenger earns quest completion credit; party members
			-- cannot cheese a quest they do not qualify for or haven't started.
			if leader and leader.Parent then
				print(
					string.format(
						"[StoryBoss] Calling QuestManager.Signal for leader %s with event '%s'",
						leader.Name,
						config.Event
					)
				)
				QuestManager.Signal(leader, config.Event)
			else
				warn(
					string.format(
						"[StoryBoss] LeaderOnlyCredit enabled for %s but leader is missing or invalid: %s",
						config.Name,
						tostring(leader)
					)
				)
			end
		else
			for _, player in ipairs(rewardGroup) do
				QuestManager.Signal(player, config.Event)
			end
		end

		local notifyGroup = if #winners > 0 then winners else table.clone(fighters)
		WorldEvents.Announce(
			config.FallTitle,
			nil,
			config.Color,
			notifyGroup,
			config.BannerStyle,
			true,
			defeatSoundId,
			true
		)
		for _, player in ipairs(replayers) do
			paySpoils(player)
		end

		endFight(current.Model)

		if #sent > 0 and replay then
			local group = sent
			sent = {}
			task.delay(returnDelay, function()
				local home = {}
				for _, player in ipairs(group) do
					local root = rootOf(player)
					if root and (root.Position - arena).Magnitude <= creditRadius then
						table.insert(home, player)
					end
				end
				local altar = Workspace:FindFirstChild(replay.Altar)
				if altar and altar:IsA("Model") and altar.PrimaryPart then
					-- They land in front of the altar, facing it.
					local front = altar.PrimaryPart.CFrame * CFrame.new(0, 0, -6)
					for i, player in ipairs(home) do
						local spot = front * CFrame.new((i - (#home + 1) / 2) * 3, 0, 0)
						sendTo(player, StoryBoss.Ground(spot.Position), altar.PrimaryPart.Position)
					end
				else
					local anchor =
						WorldAnchors.CFrame("Story", replay.Altar, CFrame.new(replay.AltarPosition))
					local front = anchor * CFrame.new(0, 0, -6)
					for i, player in ipairs(home) do
						local spot = front * CFrame.new((i - (#home + 1) / 2) * 3, 0, 0)
						sendTo(player, StoryBoss.Ground(spot.Position), anchor.Position)
					end
				end
			end)
		end

		if yielded then
			local model = current.Model
			stateManager.SetStun(model, true, 10)
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				for _, track in ipairs(humanoid:GetPlayingAnimationTracks()) do
					track:Stop(0.3)
				end
				local shield = Instance.new("ForceField")
				shield.Visible = false
				shield.Parent = model
			end
			task.delay(3, BossAI.Despawn, current)
		end
	end

	local function rise(challengers: { Player })
		fighters = challengers

		-- Record that these players have attempted this boss fight
		local spireSys = ReplicatedStorage:FindFirstChild("SpireSystem")
		local spireUpdate = spireSys and spireSys:FindFirstChild("SpireUpdate")
		for _, fighter in ipairs(challengers) do
			if replay and replay.Altar then
				DataManager.RecordBossAttempt(fighter, replay.Altar)
			end
			if config.Event then
				DataManager.RecordBossAttempt(fighter, config.Event)
			end
			if spireUpdate then
				local key = (replay and replay.Altar) or config.Event
				if key then
					spireUpdate:FireClient(fighter, "BossAttempted", key)
				end
			end
		end

		local spawned = BossAI.Spawn(config.Mob, CFrame.new(arena + Vector3.new(0, 3, 0)))
		if not spawned then
			warn(`[StoryBoss] Could not spawn {config.Mob} as {config.Name}.`)
			endFight()
			return
		end
		spawned.Respawn = nil
		BossClaims.Claim(spawned.Model, challengers)
		watchFalls(challengers)
		local model = spawned.Model
		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("ProximityPrompt") then
				desc.Enabled = false
				desc:Destroy()
			end
		end
		setAltarPromptsEnabled(false)
		model:SetAttribute("LiturgyWorth", 0)
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		humanoid.DisplayName = config.Name
		model:SetAttribute("BossTitle", config.Name)
		-- Sized for the whole group that called it, not only for those who hit it.
		spawned.BaseHealth *= config.HealthMult
		BossAI.FitHealth(spawned, #challengers)
		if config.Dress then
			config.Dress(model)
		end
		if config.OnFightStart then
			task.spawn(config.OnFightStart, model)
		end

		boss = spawned
		lastSeenAt = os.clock()
		refreshMusic()
		spawned.OnPhase = function(phase)
			WorldEvents.Announce(
				phase.Title,
				nil,
				config.Color,
				fightersWithin(creditRadius),
				config.BannerStyle,
				true
			)
		end
		WorldEvents.Announce(
			config.RiseTitle,
			nil,
			config.Color,
			challengers,
			config.BannerStyle,
			true
		)

		if config.YieldAt then
			humanoid.HealthChanged:Connect(function(health)
				if
					boss == spawned
					and health > 0
					and health <= humanoid.MaxHealth * config.YieldAt
				then
					finish(true)
				end
			end)
		end
		humanoid.Died:Once(function()
			if boss == spawned then
				finish(false)
			end
		end)
	end

	local function challenge(player: Player): boolean
		local root = rootOf(player)
		if not root or not replay then
			return false
		end
		local altar = not replay.NoAltar and Workspace:FindFirstChild(replay.Altar) or nil
		local originPos = if altar
				and altar:IsA("Model")
				and altar.PrimaryPart
			then altar.PrimaryPart.Position
			else WorldAnchors.Position("Story", replay.Altar, replay.AltarPosition)
		if (root.Position - originPos).Magnitude > altarRange then
			return false
		end
		if boss then
			local leader = fighters[1]
			local who = if leader then leader.DisplayName else "Someone"
			WorldEvents.Announce(
				config.Name,
				`{who} is fighting it. Wait for them to finish.`,
				config.Color,
				{ player }
			)
			return false
		end
		if not PartyService.IsLeader(player) then
			WorldEvents.Announce(
				config.Name,
				"Only your party leader can challenge it.",
				config.Color,
				{ player }
			)
			return false
		end
		if config.BeforeChallenge then
			config.BeforeChallenge(player)
		end
		if not eligible(player) then
			WorldEvents.Announce(config.Name, replay.LockedHint, config.Color, { player })
			return false
		end
		if os.clock() < riseAllowedAt then
			WorldEvents.Announce(config.Name, "The altar is still cold.", config.Color, { player })
			return false
		end
		-- The challenger brings their entire party, regardless of distance.
		local challengers = {}
		for _, member in ipairs(PartyService.GetMembers(player)) do
			if member == player or rootOf(member) ~= nil then
				table.insert(challengers, member)
			end
		end

		-- Party members should get teleported to the boss arena when challenged, at any range.
		if replay.Teleport then
			sent = challengers
			sendGroup(challengers, arena, landingRadius)
		else
			-- Even without an altar return, send any distant party members directly to the arena
			local distant = {}
			for _, member in ipairs(challengers) do
				local mRoot = rootOf(member)
				if mRoot and (mRoot.Position - arena).Magnitude > triggerRadius then
					table.insert(distant, member)
				end
			end
			if #distant > 0 then
				sendGroup(distant, arena, landingRadius)
			end
		end

		rise(challengers)
		return true
	end

	if replay then
		if replay.NoAltar then
			local anchorPos = WorldAnchors.Position("Story", replay.Altar, replay.AltarPosition)
			local ground = StoryBoss.Ground(anchorPos)
			local marker = Instance.new("Part")
			marker.Name = replay.Altar .. "Marker"
			marker.Anchored = true
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
			marker.Transparency = 1
			marker.Size = Vector3.new(1, 1, 1)
			marker.Position = ground + Vector3.new(0, 3, 0)
			marker.Parent = markerFolder()
		else
			buildAltar(config, replay, function(player: Player)
				challenge(player)
			end)
		end
	end

	-- A story boss is in no MobServer slot, so its AI runs here, every frame it lives.
	RunService.Heartbeat:Connect(function()
		if boss and not boss.Dead then
			BossAI.Update(boss)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.25)
			if boss then
				refreshMusic()
				checkDefeat()
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(2)
			if boss then
				if boss.Dead then
					continue
				end
				if #fightersWithin(leashRadius) > 0 then
					lastSeenAt = os.clock()
				elseif os.clock() - lastSeenAt > leashTime then
					BossAI.Despawn(boss)
					endFight()
					sent = {}
				end
			elseif config.QuestId and not config.AltarOnly and os.clock() >= riseAllowedAt then
				-- The first player at the step to come near wakes it for their party.
				local first = within(triggerRadius, atStep)[1]
				if first then
					local members = {}
					for _, m in ipairs(PartyService.GetMembers(first)) do
						if m == first or rootOf(m) ~= nil then
							table.insert(members, m)
						end
					end
					if replay and replay.Teleport then
						sent = members
						sendGroup(members, arena, landingRadius)
					end
					rise(members)
				end
			end
		end
	end)

	return {
		Challenge = challenge,
	}
end

return StoryBoss
