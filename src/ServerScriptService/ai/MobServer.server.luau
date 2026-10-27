-- SPDX-License-Identifier: MIT
--
-- Spawns the mobs from the zone parts in Workspace.Spawners, one folder per mob type
-- in MobConfig, respawns them, and runs the mob and boss AI each Heartbeat.
--
-- A zone part can change its mob with the period through attributes:
--   NightMob (string): the mob at night, the full moon included.
--   FullMoonMob (string): the mob on a full-moon night, before NightMob.
--   NightOnly (bool): the zone is empty by day.
-- When the period changes, a mob that is not fighting is swapped at once. A fighting
-- mob is swapped when it dies or stops fighting.

local RunService = game:GetService("RunService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local MobConfig = require(script.Parent.MobConfig)
local MobAI = require(script.Parent.MobAI)
local BossAI = require(script.Parent.BossAI)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)

pcall(function()
	PhysicsService:RegisterCollisionGroup("Mobs")
	PhysicsService:RegisterCollisionGroup("Players")
	PhysicsService:CollisionGroupSetCollidable("Mobs", "Mobs", false)
end)

local SpawnersFolder = workspace:FindFirstChild("Spawners")
if not SpawnersFolder then
	warn("[MobServer] No Spawners folder found in Workspace.")
	return
end

-- How often a mob that was fighting at the period change is checked again.
local reconcileInterval = 10

-- One slot per mob a zone holds. Mob is the living or dying mob object, or nil while
-- the zone is empty (a NightOnly zone by day).
type Slot = {
	Zone: BasePart,
	DefaultName: string,
	Mob: any,
	MobName: string?,
}

local slots: { Slot } = {}

local function randomPositionInPart(part)
	local sx = part.Size.X / 2
	local sz = part.Size.Z / 2
	local offset =
		Vector3.new(math.random(-sx * 10, sx * 10) / 10, 0, math.random(-sz * 10, sz * 10) / 10)
	local worldPos = part.CFrame * CFrame.new(offset)

	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { part }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local result =
		workspace:Raycast(worldPos.Position + Vector3.new(0, 5, 0), Vector3.new(0, -50, 0), params)
	if result then
		return CFrame.new(result.Position + Vector3.new(0, 2, 0))
			* CFrame.fromEulerAnglesXYZ(0, math.random(0, 628) / 100, 0)
	end
	return worldPos * CFrame.new(0, 2, 0)
end

-- Bad attribute values are reported once, not on every reconcile.
local reportedBadNames = {}

local function readMobAttribute(zone: BasePart, attribute: string): string?
	local name = zone:GetAttribute(attribute)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	if not MobConfig.Mobs[name] then
		if not reportedBadNames[name] then
			reportedBadNames[name] = true
			warn(
				`[MobServer] {zone:GetFullName()} sets {attribute} to {name}, which has no MobConfig.`
			)
		end
		return nil
	end
	return name
end

local function desiredMobName(slot: Slot): string?
	local zone = slot.Zone
	local period = WorldEvents.GetPeriod()
	if period == "Day" then
		if zone:GetAttribute("NightOnly") then
			return nil
		end
		return slot.DefaultName
	end
	if period == "FullMoon" then
		local fullMoonMob = readMobAttribute(zone, "FullMoonMob")
		if fullMoonMob then
			return fullMoonMob
		end
	end
	return readMobAttribute(zone, "NightMob") or slot.DefaultName
end

local function isBoss(mobName: string): boolean
	local cfg = MobConfig.Mobs[mobName]
	return cfg ~= nil and cfg.IsBoss == true
end

local spawnSlot

-- The AI calls Respawn on the mob some time after its death. A slot that was swapped
-- in the meantime owns a newer mob, so the old call does nothing.
local function makeRespawn(slot: Slot)
	return function(self)
		task.wait(1)
		if slot.Mob == self then
			spawnSlot(slot)
		end
	end
end

spawnSlot = function(slot: Slot)
	local mobName = desiredMobName(slot)
	slot.Mob = nil
	slot.MobName = nil
	if not mobName then
		return
	end

	local spawnCFrame = randomPositionInPart(slot.Zone)
	local mob
	if isBoss(mobName) then
		mob = BossAI.Spawn(mobName, spawnCFrame)
	else
		mob = MobAI.Spawn(mobName, spawnCFrame)
	end

	if not mob then
		warn(`[MobServer] Spawn failed for {mobName}.`)
		return
	end
	mob.Respawn = makeRespawn(slot)
	slot.Mob = mob
	slot.MobName = mobName
end

local function isEngaged(slot: Slot): boolean
	if not slot.MobName then
		return false
	end
	if isBoss(slot.MobName) then
		return BossAI.IsEngaged(slot.Mob)
	end
	return MobAI.IsEngaged(slot.Mob)
end

local function despawn(slot: Slot)
	if not slot.MobName then
		return
	end
	if isBoss(slot.MobName) then
		BossAI.Despawn(slot.Mob)
	else
		MobAI.Despawn(slot.Mob)
	end
end

-- A dead mob is left alone: its Respawn picks the right mob for the period.
local function reconcileSlot(slot: Slot)
	local wanted = desiredMobName(slot)
	if slot.Mob == nil then
		if wanted then
			spawnSlot(slot)
		end
		return
	end
	if slot.Mob.Dead or slot.MobName == wanted or isEngaged(slot) then
		return
	end
	despawn(slot)
	spawnSlot(slot)
end

local function reconcileAll()
	for _, slot in ipairs(slots) do
		reconcileSlot(slot)
	end
end

for _, categoryFolder in ipairs(SpawnersFolder:GetChildren()) do
	if not categoryFolder:IsA("Folder") then
		continue
	end
	local mobName = categoryFolder.Name
	-- VoidRiftServer reads the rift sites.
	if mobName == "VoidRifts" then
		continue
	end
	if not MobConfig.Mobs[mobName] then
		warn(`[MobServer] No MobConfig entry for spawner {mobName}.`)
		continue
	end
	for _, zone in ipairs(categoryFolder:GetChildren()) do
		if zone:IsA("BasePart") then
			local quantity = zone:FindFirstChild("Quantity") and zone.Quantity.Value or 1
			for _ = 1, quantity do
				local slot: Slot = { Zone = zone, DefaultName = mobName, Mob = nil, MobName = nil }
				table.insert(slots, slot)
				spawnSlot(slot)
			end
		end
	end
end

WorldEvents.OnPeriodChanged(reconcileAll)

task.spawn(function()
	while true do
		task.wait(reconcileInterval)
		reconcileAll()
	end
end)

local function applyPlayerCollision(character)
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			pcall(function()
				PhysicsService:SetPartCollisionGroup(part, "Players")
			end)
		end
	end
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		task.wait()
		applyPlayerCollision(character)
	end)
	if player.Character then
		task.wait()
		applyPlayerCollision(player.Character)
	end
end)

RunService.Heartbeat:Connect(function()
	for _, slot in ipairs(slots) do
		local mob = slot.Mob
		if mob and not mob.Dead then
			if isBoss(slot.MobName :: string) then
				BossAI.Update(mob)
			else
				MobAI.Update(mob)
			end
		end
	end
end)
