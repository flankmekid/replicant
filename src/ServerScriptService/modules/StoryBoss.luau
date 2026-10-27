-- SPDX-License-Identifier: MIT
--
-- Quest bosses that rise for the players who need them. A story boss is a MobConfig boss
-- with its own name, more health, and Void or Order trappings. It rises at its arena
-- when a player at the boss step of its quest comes near, gives up when no such player
-- stays near, and on death signals its event to every such player close by, so a whole
-- group gets the credit.
--
-- A boss with a Replay also has a challenge altar near its arena. A player it unlocks
-- for (most often one who has finished its quest) can call it there at any time, and
-- anyone near who has it unlocked fights along. Its Liturgy and Void Shards pay out once
-- an hour per player; a fight inside that hour pays nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local BossAI = require(ServerScriptService.ai.BossAI)
local DataManager = require(ServerScriptService.modules.dataManager)
local IchorDrops = require(ServerScriptService.modules.IchorDrops)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local QuestManager = require(ServerScriptService.modules.QuestServer)
local WorldAnchors = require(ReplicatedStorage.modules.WorldAnchors)
local stateManager = require(ReplicatedStorage.modules.stateHandler)

local StoryBoss = {}

export type Replay = {
	-- Where the altar stands. The altar moves with workspace.WorldAnchors.Story.<Altar>.
	Altar: string,
	AltarPosition: Vector3,
	-- Whether a player may call the boss at the altar and share its spoils.
	Unlocked: (Player) -> boolean,
	-- Shown to a player the altar does not answer yet.
	LockedHint: string,
	Liturgy: number,
	Shards: number,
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
	RiseBody: string,
	FallTitle: string,
	FallBody: string,
	-- "Void" puts the banner on the ink backing.
	BannerStyle: string?,
	-- Called with the model after it spawns, for the boss's trappings.
	Dress: ((Model) -> ())?,
	-- True when the boss rises only at its altar, even for players at its quest step.
	AltarOnly: boolean?,
	-- A share of its health: at or below it the boss yields and leaves instead of dying.
	YieldAt: number?,
	Replay: Replay?,
}

-- Studs from the arena: a player at the boss step this close wakes it, it gives up when
-- no such player is within leashRadius for leashTime seconds, and creditRadius is how
-- close a player must be when it falls.
local triggerRadius = 110
local leashRadius = 280
local leashTime = 45
local creditRadius = 240
-- Seconds before it can rise again after it falls or gives up.
local riseDelay = 20
-- How close to the altar a player must stand to call the boss, for the server check.
local altarRange = 18
-- Seconds between two paid replays of one boss for one player.
local spoilsCooldown = 3600

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root :: BasePart
	end
	return nil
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

-- StoryBoss.Ground() - find the ground under a point, skipping invisible volumes
-- @position: the point
--
-- Return: the ground point, or the point itself when there is none.
function StoryBoss.Ground(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore = {}
	for _, name in ipairs({ "Spawners", "Locations", "plrManager", "StoryMarkers" }) do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	params.FilterDescendantsInstances = ignore
	local result =
		Workspace:Raycast(position + Vector3.new(0, 25, 0), Vector3.new(0, -90, 0), params)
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

-- A plinth of dark stone with a glowing rune in the boss's color, and its prompt.
local function buildAltar(config: Config, replay: Replay, onUse: (Player) -> ())
	local ground =
		StoryBoss.Ground(WorldAnchors.Position("Story", replay.Altar, replay.AltarPosition))
	local altar = Instance.new("Model")
	altar.Name = replay.Altar

	local function piece(name: string, size: Vector3, offset: CFrame, color: Color3, material)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Size = size
		part.CFrame = CFrame.new(ground) * offset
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
	prompt.ActionText = "Challenge"
	prompt.ObjectText = config.Name
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = pillar
	prompt.Triggered:Connect(onUse)

	altar.PrimaryPart = pillar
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
		boss = nil
		riseAllowedAt = os.clock() + riseDelay

		local winners = within(creditRadius, eligible)
		-- Decide who replays before the signal, which may finish a first clear.
		local replayers = {}
		for _, player in ipairs(winners) do
			if replayer(player) then
				table.insert(replayers, player)
			end
		end
		for _, player in ipairs(winners) do
			QuestManager.Signal(player, config.Event)
		end
		WorldEvents.Announce(
			config.FallTitle,
			config.FallBody,
			config.Color,
			winners,
			config.BannerStyle
		)
		for _, player in ipairs(replayers) do
			paySpoils(player)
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
		local spawned = BossAI.Spawn(config.Mob, CFrame.new(arena + Vector3.new(0, 3, 0)))
		if not spawned then
			warn(`[StoryBoss] Could not spawn {config.Mob} as {config.Name}.`)
			riseAllowedAt = os.clock() + riseDelay
			return
		end
		spawned.Respawn = nil
		local model = spawned.Model
		model:SetAttribute("LiturgyWorth", 0)
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		humanoid.DisplayName = config.Name
		humanoid.MaxHealth *= config.HealthMult
		humanoid.Health = humanoid.MaxHealth
		if config.Dress then
			config.Dress(model)
		end

		boss = spawned
		lastSeenAt = os.clock()
		WorldEvents.Announce(
			config.RiseTitle,
			config.RiseBody,
			config.Color,
			challengers,
			config.BannerStyle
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

	if replay then
		buildAltar(config, replay, function(player: Player)
			local root = rootOf(player)
			local altar = Workspace:FindFirstChild(replay.Altar)
			if not root or not altar or not altar.PrimaryPart then
				return
			end
			if (root.Position - altar.PrimaryPart.Position).Magnitude > altarRange then
				return
			end
			if not eligible(player) then
				WorldEvents.Announce(config.Name, replay.LockedHint, config.Color, { player })
				return
			end
			if boss then
				WorldEvents.Announce(config.Name, "It has already risen.", config.Color, { player })
				return
			end
			if os.clock() < riseAllowedAt then
				WorldEvents.Announce(
					config.Name,
					"The altar is still cold.",
					config.Color,
					{ player }
				)
				return
			end
			local challengers = within(creditRadius, eligible)
			if not table.find(challengers, player) then
				table.insert(challengers, player)
			end
			rise(challengers)
		end)
	end

	-- A story boss is in no MobServer slot, so its AI runs here, every frame it lives.
	RunService.Heartbeat:Connect(function()
		if boss and not boss.Dead then
			BossAI.Update(boss)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(2)
			if boss then
				if boss.Dead then
					continue
				end
				if #within(leashRadius, eligible) > 0 then
					lastSeenAt = os.clock()
				elseif os.clock() - lastSeenAt > leashTime then
					BossAI.Despawn(boss)
					boss = nil
					riseAllowedAt = os.clock() + riseDelay
				end
			elseif config.QuestId and not config.AltarOnly and os.clock() >= riseAllowedAt then
				local challengers = within(triggerRadius, atStep)
				if #challengers > 0 then
					rise(challengers)
				end
			end
		end
	end)
end

return StoryBoss
