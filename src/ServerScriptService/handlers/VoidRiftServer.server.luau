-- SPDX-License-Identifier: MIT
--
-- Runs the Void Rift event. About once per day-night cycle, and soon after a full moon
-- rises, a rift opens at one of the sites in workspace.Spawners.VoidRifts:
--
--   1. Warning: every player gets a banner and a map marker.
--   2. Waiting: the rift waits for a player to come close, or collapses.
--   3. Waves: voidtouched mobs, which always give Void Shards.
--   4. Warden: a boss guards the rift.
--   5. Cache: the Warden drops the Rift Cache. Whoever takes it is the Bearer: slowed,
--      marked, and unable to rest or travel. The Bearer seals it at any spire they are
--      attuned to, for Void Shards and Liturgy. A Bearer who goes down drops it.
--
-- VoidRiftConfig holds the tuning. Set the ForceRift attribute on this script to open
-- a rift at once, for testing. A Rift Lure opens one through the RequestRift
-- BindableFunction, which this script makes as its child.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local MobAI = require(ServerScriptService.ai.MobAI)
local BossAI = require(ServerScriptService.ai.BossAI)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local DataManager = require(ServerScriptService.modules.dataManager)
local IchorDrops = require(ServerScriptService.modules.IchorDrops)
local SpeedService = require(ServerScriptService.modules.SpeedService)
local Config = require(ServerScriptService.modules.VoidRiftConfig)
local VoidVisuals = require(ServerScriptService.modules.VoidVisuals)
local QuestManager = require(ServerScriptService.modules.QuestServer)
local ZoneConfig = require(ReplicatedStorage.modules.ZoneConfig)
local SpireConfig = require(ReplicatedStorage.SpireSystem.SpireConfig)

local sitesFolder = Workspace:WaitForChild("Spawners"):WaitForChild("VoidRifts")
local aliveFolder = Workspace:WaitForChild("plrManager"):WaitForChild("alive")

local sealPromptTag = "RiftSealPrompt"
local riftMarkerId = "VoidRift"
local cacheMarkerId = "RiftCache"
local bearerSpeedSource = "RiftBearer"
local tickRate = 1

type RiftMob = { mob: any, isBoss: boolean }

type Rift = {
	ground: Vector3,
	zoneTitle: string,
	mobs: { RiftMob },
	fx: Folder,
	lastPlayerSeen: number,
}

local activeRift: Rift? = nil
local lastSite: BasePart? = nil
local nextRiftAt = os.clock() + math.random(Config.FirstRiftDelay[1], Config.FirstRiftDelay[2])
local nightWaitSince: number? = nil

-- The cache is in the world (part), carried (bearer), or gone (both nil).
local cache = {
	part = nil :: BasePart?,
	bearer = nil :: Player?,
	carried = nil :: BasePart?,
	lastPosition = Vector3.zero,
	connections = {} :: { RBXScriptConnection },
	sealed = false,
}

-- Every rift banner sits on the black ink of the Void.
-- Tells the quest system that these players cleared a rift.
local function signalRiftCleared(players: { Player })
	for _, player in ipairs(players) do
		QuestManager.Signal(player, "RiftCleared")
	end
end

local function announce(title: string, body: string?, recipients: { Player }?, isBoss: boolean?)
	WorldEvents.Announce(title, body, Config.Color, recipients, "Void", isBoss)
end

local function rollRange(range: { number }): number
	return math.random(range[1], range[2])
end

local function groundAt(position: Vector3, ignore: { Instance }?): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluded: { Instance } = { sitesFolder, aliveFolder }
	local locations = Workspace:FindFirstChild("Locations")
	if locations then
		table.insert(excluded, locations)
	end
	for _, instance in ipairs(ignore or {}) do
		table.insert(excluded, instance)
	end
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true
	local result =
		Workspace:Raycast(position + Vector3.new(0, 60, 0), Vector3.new(0, -400, 0), params)
	return result and result.Position or position
end

local function zoneTitleAt(position: Vector3): string
	local locations = Workspace:FindFirstChild("Locations")
	if not locations then
		return "the wilds"
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { locations }
	local result = Workspace:Raycast(position, Vector3.new(0, 1000, 0), params)
	local zone = result and ZoneConfig.zones[result.Instance.Name]
	return zone and zone.title or "the wilds"
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and character:IsDescendantOf(aliveFolder) then
		return root
	end
	return nil
end

local function anyPlayerNear(position: Vector3, radius: number): boolean
	for _, player in ipairs(Players:GetPlayers()) do
		local root = rootOf(player)
		if root and (root.Position - position).Magnitude <= radius then
			return true
		end
	end
	return false
end

local function topDamageDealer(mob): Player?
	local best, bestDamage = nil, 0
	for _, entry in pairs(mob.DamageLog or {}) do
		if entry.Damage > bestDamage and entry.Player.Parent then
			best, bestDamage = entry.Player, entry.Damage
		end
	end
	return best
end

local function buildRiftFx(ground: Vector3): Folder
	local template = ServerStorage:FindFirstChild("RiftAssets")
	template = template and template:FindFirstChild("Rift")
	local folder
	if template and template:IsA("Model") then
		folder = Instance.new("Folder")
		folder.Name = "VoidRift"
		local model = template:Clone()
		model:PivotTo(CFrame.new(ground))
		model.Parent = folder
	else
		folder = VoidVisuals.BuildRift(ground)
	end
	folder.Parent = Workspace
	return folder
end

-- Computes clearance radius around the rift shrine so spawns never target the shrine's base or plinth.
local function getShrineClearanceRadius(rift: Rift): number
	local baseRadius = 16
	if rift.fx and rift.fx.Parent then
		local ok, _, size = pcall(function()
			return rift.fx:GetBoundingBox()
		end)
		if ok and size then
			local halfExtent = math.max(size.X, size.Z) / 2
			return math.clamp(halfExtent + 3, 15, 24)
		end
	end
	return baseRadius
end

-- Checks if a ground position is obstructed by parts, inside an object, has insufficient
-- headroom (e.g. under shrine slabs or overhangs), or sits on top of the shrine.
local function isPositionObstructed(groundPos: Vector3, rift: Rift?): (boolean, BasePart?)
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	local excluded: { Instance } = { sitesFolder, aliveFolder }
	local locations = Workspace:FindFirstChild("Locations")
	if locations then
		table.insert(excluded, locations)
	end
	overlapParams.FilterDescendantsInstances = excluded

	-- Overlap check: does a mob-sized bounding box intersect any collidable part?
	local testCFrame = CFrame.new(groundPos + Vector3.new(0, 2.5, 0))
	local testSize = Vector3.new(3.2, 4.4, 3.2)
	local parts = Workspace:GetPartBoundsInBox(testCFrame, testSize, overlapParams)
	for _, part in ipairs(parts) do
		if part:IsA("BasePart") and part.CanCollide then
			return true, part
		end
	end

	-- Headroom check: is there a ceiling or part directly overhead (e.g. shrine bottom / plinth)?
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = excluded
	rayParams.RespectCanCollide = true

	local ceilHit =
		Workspace:Raycast(groundPos + Vector3.new(0, 0.5, 0), Vector3.new(0, 6.5, 0), rayParams)
	if
		ceilHit
		and ceilHit.Instance
		and ceilHit.Instance:IsA("BasePart")
		and ceilHit.Instance.CanCollide
	then
		return true, ceilHit.Instance
	end

	-- Shrine check: make sure we are not standing directly on the shrine itself
	if rift and rift.fx and rift.fx.Parent then
		local floorHit =
			Workspace:Raycast(groundPos + Vector3.new(0, 2, 0), Vector3.new(0, -4, 0), rayParams)
		if floorHit and floorHit.Instance and floorHit.Instance:IsDescendantOf(rift.fx) then
			return true, floorHit.Instance
		end
	end

	-- Solid footing check
	local groundHit =
		Workspace:Raycast(groundPos + Vector3.new(0, 2, 0), Vector3.new(0, -6, 0), rayParams)
	if
		not groundHit
		or not groundHit.Instance
		or not groundHit.Instance.CanCollide
		or groundHit.Material == Enum.Material.Water
	then
		return true, nil
	end

	return false, nil
end

-- Checks if a spawned mob is currently inside a collidable part or trapped under geometry.
local function isMobInsidePart(mob: any): (boolean, BasePart?)
	local model = mob and mob.Model
	if not model or not model.Parent then
		return false, nil
	end
	local root = model.PrimaryPart
		or model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChild("Torso")
	if not root or not root:IsA("BasePart") then
		return false, nil
	end

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	local excluded: { Instance } = { model, sitesFolder, aliveFolder }
	local locations = Workspace:FindFirstChild("Locations")
	if locations then
		table.insert(excluded, locations)
	end
	overlapParams.FilterDescendantsInstances = excluded

	-- Check 1: Root part penetration with any collidable world geometry
	local rootParts = Workspace:GetPartsInPart(root, overlapParams)
	for _, part in ipairs(rootParts) do
		if part:IsA("BasePart") and part.CanCollide and not part:IsDescendantOf(model) then
			return true, part
		end
	end

	-- Check 2: Mob model bounding box penetration (shrunk slightly to ignore floor contact)
	local cf, size = model:GetBoundingBox()
	local checkSize =
		Vector3.new(math.max(1, size.X - 0.4), math.max(1, size.Y - 0.6), math.max(1, size.Z - 0.4))
	local boxParts = Workspace:GetPartBoundsInBox(cf, checkSize, overlapParams)
	for _, part in ipairs(boxParts) do
		if part:IsA("BasePart") and part.CanCollide and not part:IsDescendantOf(model) then
			return true, part
		end
	end

	-- Check 3: Headroom directly above root part
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = excluded
	rayParams.RespectCanCollide = true

	local headHit = Workspace:Raycast(root.Position, Vector3.new(0, 4.5, 0), rayParams)
	if
		headHit
		and headHit.Instance
		and headHit.Instance:IsA("BasePart")
		and headHit.Instance.CanCollide
		and not headHit.Instance:IsDescendantOf(model)
	then
		return true, headHit.Instance
	end

	return false, nil
end

-- Searches for an unobstructed spawn CFrame around the rift arena clear of parts and shrine.
local function findUnobstructedSpawn(rift: Rift, preferredAngle: number?): CFrame
	local minRadius = getShrineClearanceRadius(rift)
	local maxRadius = math.max(minRadius + 12, Config.SpawnRadius)
	local baseAngle = preferredAngle or (math.random() * math.pi * 2)

	-- Try up to 32 candidate directions in an annular ring outside the shrine
	for attempt = 1, 32 do
		local angle = baseAngle + (attempt - 1) * (math.pi * 2 / 16) + (math.random() - 0.5) * 0.2
		local dist = minRadius + math.random() * (maxRadius - minRadius)
		local offset = Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
		local candidateGround = groundAt(rift.ground + offset)

		local obstructed = isPositionObstructed(candidateGround, rift)
		if not obstructed then
			local lookDir = rift.ground - candidateGround
			local flatLook = Vector3.new(lookDir.X, 0, lookDir.Z)
			local spawnPos = candidateGround + Vector3.new(0, 3, 0)
			if flatLook.Magnitude > 0.1 then
				return CFrame.lookAt(spawnPos, spawnPos + flatLook.Unit)
			else
				return CFrame.new(spawnPos)
			end
		end
	end

	-- If dense geometry surrounds the shrine, expand the search radius
	for _ = 1, 16 do
		local angle = math.random() * math.pi * 2
		local dist = maxRadius + math.random() * 15
		local offset = Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
		local candidateGround = groundAt(rift.ground + offset)
		local obstructed = isPositionObstructed(candidateGround, rift)
		if not obstructed then
			local lookDir = rift.ground - candidateGround
			local flatLook = Vector3.new(lookDir.X, 0, lookDir.Z)
			local spawnPos = candidateGround + Vector3.new(0, 3, 0)
			if flatLook.Magnitude > 0.1 then
				return CFrame.lookAt(spawnPos, spawnPos + flatLook.Unit)
			else
				return CFrame.new(spawnPos)
			end
		end
	end

	-- Safe fallback outside the clearance radius
	local fallbackGround = groundAt(rift.ground + Vector3.new(minRadius + 4, 0, 0))
	return CFrame.new(fallbackGround + Vector3.new(0, 3, 0))
end

-- Moves an obstructed mob to a new unobstructed spawn position.
local function relocateMob(mob: any, targetCFrame: CFrame)
	if not mob or not mob.Model or not mob.Model.Parent then
		return
	end
	local model = mob.Model
	model:PivotTo(targetCFrame)
	mob.SpawnCFrame = targetCFrame

	local primary = model.PrimaryPart
	if primary then
		local gyro = primary:FindFirstChild("MobGyro")
		if gyro and gyro:IsA("BodyGyro") then
			gyro.CFrame = targetCFrame
		end
	end

	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

-- Periodic check during rift combat phases to ensure no mobs are trapped inside parts or under the arena.
local function checkAndRelocateObstructedMobs(rift: Rift)
	for _, entry in ipairs(rift.mobs) do
		local mob = entry.mob
		if mob and not mob.Dead and mob.Model and mob.Model.Parent then
			local root = mob.Model.PrimaryPart or mob.Model:FindFirstChild("HumanoidRootPart")
			local isFallen = root and (root.Position.Y < rift.ground.Y - 35)
			local insidePart, partHit = isMobInsidePart(mob)
			if isFallen or insidePart then
				if insidePart then
					warn(
						`[VoidRiftServer] Mob {mob.Name or "Mob"} obstructed inside {partHit and partHit.Name or "part"}, relocating...`
					)
				elseif isFallen then
					warn(
						`[VoidRiftServer] Mob {mob.Name or "Mob"} fell below rift arena, relocating...`
					)
				end
				local safeCFrame = findUnobstructedSpawn(rift)
				relocateMob(mob, safeCFrame)
			end
		end
	end
end

local function spawnVoidtouched(rift: Rift, mobName: string, isBoss: boolean)
	local spawnCFrame = findUnobstructedSpawn(rift)

	local mob = if isBoss
		then BossAI.Spawn(mobName, spawnCFrame)
		else MobAI.Spawn(mobName, spawnCFrame)
	if not mob then
		warn(`[VoidRiftServer] Could not spawn {mobName} for the rift.`)
		return nil
	end

	-- Verify the spawned enemy is not inside a part; if obstructed, relocate it
	local insidePart, partHit = isMobInsidePart(mob)
	if insidePart then
		warn(
			`[VoidRiftServer] {mobName} spawned inside {partHit and partHit.Name or "part"}. Relocating to unobstructed position...`
		)
		local safeCFrame = findUnobstructedSpawn(rift)
		relocateMob(mob, safeCFrame)
	end
	-- A rift mob never comes back, and drops no Liturgy: a cleared wave would leave a
	-- heap of pickups. The shards are the reward.
	mob.Respawn = nil
	mob.Model:SetAttribute("LiturgyWorth", 0)

	local humanoid = mob.Model:FindFirstChildOfClass("Humanoid")
	local mult = if isBoss then Config.WardenHealthMult else Config.MobHealthMult
	humanoid.MaxHealth *= mult
	humanoid.Health = humanoid.MaxHealth
	mob.Model:SetAttribute("Voidtouched", true)
	VoidVisuals.Highlight(mob.Model, "Voidtouched", 0.6)

	if not isBoss then
		humanoid.Died:Once(function()
			local dealer = topDamageDealer(mob)
			local root = mob.Model:FindFirstChild("HumanoidRootPart")
			if dealer then
				IchorDrops.Give(dealer, rollRange(Config.MobIchor), root and root.Position)
			end
		end)
	end

	table.insert(rift.mobs, { mob = mob, isBoss = isBoss })
	return mob
end

local function livingMobs(rift: Rift): number
	local count = 0
	for _, entry in ipairs(rift.mobs) do
		if not entry.mob.Dead then
			count += 1
		end
	end
	return count
end

local function clearMobs(rift: Rift)
	for _, entry in ipairs(rift.mobs) do
		if entry.isBoss then
			BossAI.Despawn(entry.mob)
		else
			MobAI.Despawn(entry.mob)
		end
	end
	table.clear(rift.mobs)
end

-- Returns true once no player has been near the rift for AbandonTime.
local function isAbandoned(rift: Rift): boolean
	if anyPlayerNear(rift.ground, Config.LeashRadius) then
		rift.lastPlayerSeen = os.clock()
		return false
	end
	return os.clock() - rift.lastPlayerSeen > Config.AbandonTime
end

local function setSealPromptsEnabled(enabled: boolean)
	for _, prompt in ipairs(CollectionService:GetTagged(sealPromptTag)) do
		(prompt :: ProximityPrompt).Enabled = enabled
	end
end

local spawnCacheAt

local function clearBearer()
	local player = cache.bearer
	for _, connection in ipairs(cache.connections) do
		connection:Disconnect()
	end
	table.clear(cache.connections)
	if cache.carried then
		cache.carried:Destroy()
		cache.carried = nil
	end
	cache.bearer = nil
	setSealPromptsEnabled(false)

	local character = player and player.Character
	if character then
		character:SetAttribute("RiftBearer", nil)
		local highlight = character:FindFirstChild("RiftBearerHighlight")
		if highlight then
			highlight:Destroy()
		end
		SpeedService.Pop(character, bearerSpeedSource)
	end
end

local function dropCache(reason: string)
	if not cache.bearer then
		return
	end
	local name = cache.bearer.DisplayName
	local position = cache.lastPosition
	clearBearer()
	spawnCacheAt(groundAt(position))
	announce("The Cache Has Fallen", `{name} {reason}. It lies open.`)
end

local function setBearer(player: Player)
	local character = player.Character :: Model
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
	local torso = (character:FindFirstChild("Torso") or root) :: BasePart

	cache.bearer = player
	cache.lastPosition = root.Position
	character:SetAttribute("RiftBearer", true)

	local carried = VoidVisuals.MakeShard(1.8, false)
	carried.CFrame = torso.CFrame * CFrame.new(0, 0.3, 1.1) * CFrame.Angles(0, 0, math.rad(20))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = carried
	weld.Parent = carried
	carried.Parent = character
	cache.carried = carried

	VoidVisuals.Highlight(character, "RiftBearerHighlight", 0.85)

	SpeedService.Push(
		character,
		bearerSpeedSource,
		SpeedService.GetFullSpeed(character) * Config.BearerSpeedMult,
		SpeedService.Priority.DEBUFF
	)

	table.insert(
		cache.connections,
		character:GetAttributeChangedSignal("Downed"):Connect(function()
			if character:GetAttribute("Downed") then
				dropCache("went down")
			end
		end)
	)
	table.insert(
		cache.connections,
		humanoid.Died:Connect(function()
			dropCache("fell")
		end)
	)
	-- Resting, the menu, and a respawn all take the body out of the alive folder.
	table.insert(
		cache.connections,
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(aliveFolder) then
				dropCache("let go of it")
			end
		end)
	)

	setSealPromptsEnabled(true)
	announce(`{player.DisplayName} Bears the Cache`, "Stop them before they reach a spire.")
end

local function takeCache(player: Player)
	if cache.bearer or not cache.part then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not rootOf(player) or not humanoid or humanoid.Health <= 0 then
		return
	end
	if (character :: Model):GetAttribute("Downed") then
		return
	end
	cache.part:Destroy()
	cache.part = nil
	setBearer(player)
end

spawnCacheAt = function(position: Vector3)
	local part = VoidVisuals.MakeShard(3.2, true)
	part.CFrame = CFrame.new(position + Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.rad(12))
	VoidVisuals.MakeFloating(part)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Claim"
	prompt.ObjectText = "Rift Cache"
	prompt.HoldDuration = Config.TakeHold
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(takeCache)
	prompt.Parent = part

	part.Parent = Workspace
	cache.part = part
	cache.lastPosition = position
	WorldEvents.SetMarker(
		cacheMarkerId,
		{ Title = "Rift Cache", Position = position, Color = Config.Color, Kind = "Cache" }
	)
end

local function removeCache()
	if cache.bearer then
		clearBearer()
	end
	if cache.part then
		cache.part:Destroy()
		cache.part = nil
	end
	WorldEvents.RemoveMarker(cacheMarkerId)
end

-- The rise chime with a magic shimmer, from the player who seals the cache.
local function playSealSounds(character: Model)
	local torso = character:FindFirstChild("Torso")
	local sounds = ReplicatedStorage:FindFirstChild("assets")
		and ReplicatedStorage.assets:FindFirstChild("sounds")
	if not torso or not sounds then
		return
	end
	local shimmer = sounds:FindFirstChild("magic")
		and sounds.magic:FindFirstChild("excUlt")
		and sounds.magic.excUlt:FindFirstChild("Shining")
	for _, template in ipairs({ sounds:FindFirstChild("Rise"), shimmer }) do
		if template and template:IsA("Sound") then
			local sound = template:Clone()
			sound.Parent = torso
			sound:Play()
			game:GetService("Debris"):AddItem(sound, math.max(sound.TimeLength, 3) + 1)
		end
	end
end

local function sealCache(player: Player, spire)
	if cache.bearer ~= player or cache.sealed then
		return
	end
	local character = player.Character
	if not character or character:GetAttribute("Downed") then
		return
	end
	if not DataManager.IsAttuned(player, spire.Id) then
		announce("Not Attuned", "Seal the cache at a spire you are attuned to.", { player })
		return
	end

	cache.sealed = true
	local ichor = rollRange(Config.SealIchor)
	if WorldEvents.IsFullMoon() then
		ichor *= 2
	end
	local spirePart = Workspace:FindFirstChild(spire.PartName, true)
	IchorDrops.Give(player, ichor, spirePart and spirePart.Position)
	DataManager.AddLiturgy(player, Config.SealLiturgy)
	removeCache()
	playSealSounds(character)
	announce(`{player.DisplayName} Sealed the Rift`, `At the {spire.Name}.`)
	local seerBefore = QuestManager.GetStep(player, "Lineage_Seer")
	signalRiftCleared({ player })
	QuestManager.Signal(player, "CacheSealedAtSpire")
	if seerBefore == 0 and QuestManager.GetStep(player, "Lineage_Seer") == 1 then
		local lineageRemote = ReplicatedStorage.QuestSystem:FindFirstChild("LineageEvent")
		if lineageRemote and lineageRemote:IsA("RemoteEvent") then
			lineageRemote:FireClient(player, "SeerSpirePopup")
		end
	end
end

-- Consumes the carried Rift Cache when an Aegir brings it directly to Aelana instead of
-- sealing it at a Spire.
_G.ConsumeRiftCache = function(player: Player, targetPosition: Vector3?): boolean
	if cache.bearer ~= player or cache.sealed then
		return false
	end
	local character = player.Character
	if not character or character:GetAttribute("Downed") then
		return false
	end

	cache.sealed = true
	local ichor = rollRange(Config.SealIchor)
	if WorldEvents.IsFullMoon() then
		ichor *= 2
	end
	IchorDrops.Give(player, ichor, targetPosition)
	DataManager.AddLiturgy(player, Config.SealLiturgy)
	removeCache()
	playSealSounds(character)
	announce(`{player.DisplayName} Surrendered the Cache`, "To Aelana.")
	signalRiftCleared({ player })
	QuestManager.Signal(player, "CacheReturnedToAelana")
	return true
end

local function createSealPrompts()
	for _, spire in ipairs(SpireConfig.Spires) do
		local part = Workspace:FindFirstChild(spire.PartName, true)
		if not part or not part:IsA("BasePart") then
			warn(`[VoidRiftServer] No part named {spire.PartName} for a seal prompt.`)
			continue
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "RiftSealPrompt"
		prompt.ActionText = "Seal the Rift"
		prompt.ObjectText = spire.Name
		prompt.HoldDuration = Config.SealHold
		-- The same key as the spire's own prompt, which WorldEventsClient hides from the
		-- Bearer.
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 16
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.Triggered:Connect(function(player)
			sealCache(player, spire)
		end)
		prompt.Parent = part
		CollectionService:AddTag(prompt, sealPromptTag)
	end
end

local function pickSite(): BasePart?
	local sites = {}
	for _, child in ipairs(sitesFolder:GetChildren()) do
		if child:IsA("BasePart") and child ~= lastSite then
			table.insert(sites, child)
		end
	end
	if #sites == 0 then
		return lastSite
	end
	return sites[math.random(1, #sites)]
end

local function endRift(rift: Rift, title: string?, body: string?, isBoss: boolean?)
	clearMobs(rift)
	removeCache()
	if rift.fx.Parent then
		VoidVisuals.Shatter(rift.fx)
	end
	WorldEvents.RemoveMarker(riftMarkerId)
	if title then
		announce(title, body, nil, isBoss)
	end
	activeRift = nil
	nextRiftAt = os.clock() + rollRange(Config.RiftGap)
end

-- Waits up to timeout seconds for done() to be true. Returns false if the rift was
-- abandoned or the time ran out.
local function waitFor(rift: Rift, timeout: number, done: () -> boolean): boolean
	local started = os.clock()
	while not done() do
		if os.clock() - started > timeout or isAbandoned(rift) then
			return false
		end
		checkAndRelocateObstructedMobs(rift)
		task.wait(tickRate)
	end
	return true
end

local function runRift(forcedSite: BasePart?)
	local site = forcedSite or pickSite()
	if not site then
		warn("[VoidRiftServer] workspace.Spawners.VoidRifts has no site parts.")
		nextRiftAt = os.clock() + rollRange(Config.RiftGap)
		return
	end
	lastSite = site

	local ground = groundAt(site.Position)
	local rift: Rift = {
		ground = ground,
		zoneTitle = zoneTitleAt(ground),
		mobs = {},
		fx = buildRiftFx(ground),
		lastPlayerSeen = os.clock(),
	}
	activeRift = rift
	cache.sealed = false

	WorldEvents.SetMarker(riftMarkerId, {
		Title = "Void Rift",
		Position = ground,
		Color = Config.Color,
		Kind = "Rift",
		Radius = Config.MarkerRadius,
	})
	announce("A Rift Tears Open", `Over {rift.zoneTitle}.`)
	task.wait(Config.WarningTime)

	local started = os.clock()
	while not anyPlayerNear(ground, Config.EngageRadius) do
		if os.clock() - started > Config.WaitForPlayersTime then
			endRift(rift, "The Rift Collapses", "No one answered it.")
			return
		end
		task.wait(2)
	end
	rift.lastPlayerSeen = os.clock()

	for _, wave in ipairs(Config.Waves) do
		for _, group in ipairs(wave) do
			for _ = 1, group[2] do
				spawnVoidtouched(rift, group[1], false)
			end
		end
		local cleared = waitFor(rift, Config.WaveTimeout, function()
			return livingMobs(rift) == 0
		end)
		if not cleared and isAbandoned(rift) then
			endRift(rift, "The Rift Collapses", "It was left to close on its own.")
			return
		end
		task.wait(Config.WaveBreak)
	end

	local warden = spawnVoidtouched(rift, Config.WardenMob, true)
	if not warden then
		endRift(rift, "The Rift Collapses", nil)
		return
	end
	local wardenHumanoid = warden.Model:FindFirstChildOfClass("Humanoid")
	wardenHumanoid.DisplayName = Config.WardenName
	local wardenFell = rift.ground
	wardenHumanoid.Died:Once(function()
		local root = warden.Model:FindFirstChild("HumanoidRootPart")
		if root then
			wardenFell = root.Position
		end
		-- Everyone who fought the Warden has cleared the rift, for the Void storyline.
		local fighters = {}
		for _, player in ipairs(Players:GetPlayers()) do
			local playerRoot = rootOf(player)
			if
				playerRoot
				and (playerRoot.Position - wardenFell).Magnitude <= Config.EngageRadius
			then
				table.insert(fighters, player)
			end
		end
		signalRiftCleared(fighters)
	end)
	announce("The Rift Warden Emerges", nil, nil, true)

	local slain = waitFor(rift, Config.WardenTimeout, function()
		return warden.Dead == true
	end)
	if not slain then
		endRift(rift, "The Rift Collapses", nil, true)
		return
	end

	-- The spire breaks when its Warden falls. Shatter clears the folder away.
	VoidVisuals.Shatter(rift.fx)
	WorldEvents.RemoveMarker(riftMarkerId)
	spawnCacheAt(groundAt(wardenFell, { warden.Model }))
	announce("The Rift Warden Falls", nil, nil, true)

	local cacheEndsAt = os.clock() + Config.CacheLifetime
	while not cache.sealed and os.clock() < cacheEndsAt do
		task.wait(tickRate)
	end
	if cache.sealed then
		endRift(rift, nil, nil)
	else
		endRift(rift, "The Rift Cache Dissolves", "No one sealed it in time.")
	end
end

local function tryOpenRift()
	if activeRift then
		return
	end
	task.spawn(runRift)
end

-- VoidShopServer calls this for a Rift Lure. Returns true, or false and the reason to
-- show the player.
local lureReadyAt = 0
local requestRift = Instance.new("BindableFunction")
requestRift.Name = "RequestRift"
requestRift.OnInvoke = function(position: Vector3): (boolean, string?)
	if activeRift then
		return false, "A rift is already open."
	end
	local now = os.clock()
	if now < lureReadyAt then
		local minutes = math.ceil((lureReadyAt - now) / 60)
		return false, `The Void is still settling. Try again in {minutes} min.`
	end
	local nearest, nearestDistance = nil, math.huge
	for _, child in ipairs(sitesFolder:GetChildren()) do
		if child:IsA("BasePart") then
			local distance = (child.Position - position).Magnitude
			if distance < nearestDistance then
				nearest, nearestDistance = child, distance
			end
		end
	end
	if not nearest or nearestDistance > Config.LureRange then
		return false, "There is no rift site here."
	end
	lureReadyAt = now + Config.LureCooldown
	task.spawn(runRift, nearest)
	return true, nil
end
requestRift.Parent = script

createSealPrompts()

-- The rift mobs are not in MobServer's slots, so this script runs their AI.
RunService.Heartbeat:Connect(function()
	local rift = activeRift
	if not rift then
		return
	end
	for _, entry in ipairs(rift.mobs) do
		if not entry.mob.Dead then
			if entry.isBoss then
				BossAI.Update(entry.mob)
			else
				MobAI.Update(entry.mob)
			end
		end
	end
end)

-- The Bearer's marker is a circle around a point near them, not their exact place. A
-- Veil Shard hides it while it lasts (the VeiledUntil attribute, in os.time seconds).
task.spawn(function()
	while true do
		task.wait(3)
		local bearer = cache.bearer
		local root = bearer and rootOf(bearer)
		local veiled = root ~= nil
			and ((root.Parent :: Model):GetAttribute("VeiledUntil") or 0) > os.time()
		if root and veiled then
			cache.lastPosition = root.Position
			WorldEvents.RemoveMarker(cacheMarkerId)
		elseif root then
			cache.lastPosition = root.Position
			local jitter = Vector3.new(math.random(-60, 60), 0, math.random(-60, 60))
			WorldEvents.SetMarker(cacheMarkerId, {
				Title = "Rift Bearer",
				Position = root.Position + jitter,
				Color = Config.Color,
				Kind = "Bearer",
				Radius = Config.BearerMarkerRadius,
			})
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	if cache.bearer == player then
		dropCache("left")
	end
end)

WorldEvents.OnPeriodChanged(function(newPeriod)
	if newPeriod == "FullMoon" and not activeRift then
		nextRiftAt = os.clock() + rollRange(Config.FullMoonDelay)
		nightWaitSince = nil
	end
end)

while true do
	task.wait(tickRate)
	if script:GetAttribute("ForceRift") then
		script:SetAttribute("ForceRift", nil)
		tryOpenRift()
		continue
	end
	if activeRift or os.clock() < nextRiftAt then
		continue
	end
	-- A rift that comes due by day may wait for the night, but not for long.
	if not WorldEvents.IsNight() then
		if nightWaitSince == nil and math.random() < Config.WaitForNightChance then
			nightWaitSince = os.clock()
		end
		if nightWaitSince and os.clock() - nightWaitSince < Config.MaxNightWait then
			continue
		end
	end
	nightWaitSince = nil
	tryOpenRift()
end
