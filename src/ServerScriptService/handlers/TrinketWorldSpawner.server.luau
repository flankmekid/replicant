--!strict
-- SPDX-License-Identifier: MIT
--
-- Manages random world spawning of trinkets and relics across the world map, ruins,
-- camps, and points of interest. Players discover them while exploring and can collect
-- them to sell to the Curio Merchant or keep for rituals.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrinketConfig = require(ReplicatedStorage.modules.TrinketConfig)
local TrinketAsset = require(ServerScriptService.modules.TrinketAsset)
local InventoryManager = require(ServerScriptService.modules.inventoryManager)
local DataManager = require(ServerScriptService.modules.dataManager)

local MAX_WORLD_TRINKETS = 24
local INITIAL_SPAWN_COUNT = 16
local RESPAWN_INTERVAL = 35
local TRINKET_LIFETIME = 900 -- 15 minutes before an uncollected trinket despawns

local trinketFolder = Workspace:FindFirstChild("WorldTrinkets")
if not trinketFolder then
	trinketFolder = Instance.new("Folder")
	trinketFolder.Name = "WorldTrinkets"
	trinketFolder.Parent = Workspace
end

-- Collect candidate spawn anchors and zones
local function getSpawnAnchorPoints(): { Vector3 }
	local points: { Vector3 } = {}

	-- 1. Spawner zone parts
	local spawners = Workspace:FindFirstChild("Spawners")
	if spawners then
		for _, group in ipairs(spawners:GetChildren()) do
			for _, part in ipairs(group:GetChildren()) do
				if part:IsA("BasePart") then
					table.insert(points, part.Position)
				end
			end
		end
	end

	-- 2. WorldAnchors
	local anchors = Workspace:FindFirstChild("WorldAnchors")
	if anchors then
		for _, group in ipairs(anchors:GetChildren()) do
			for _, part in ipairs(group:GetChildren()) do
				if part:IsA("BasePart") then
					table.insert(points, part.Position)
				end
			end
		end
	end

	-- 3. Named Locations
	local locations = Workspace:FindFirstChild("Locations")
	if locations then
		for _, part in ipairs(locations:GetChildren()) do
			if part:IsA("BasePart") then
				table.insert(points, part.Position)
			end
		end
	end

	-- 4. Fallback anchor positions around known settlements / ruins if workspace folders are sparse
	if #points == 0 then
		local fallbacks = {
			Vector3.new(0, 50, 0),
			Vector3.new(-520, 130, 595), -- Vael's Rest
			Vector3.new(-1680, 105, -90), -- Fort Dusk
			Vector3.new(2050, 140, -3130), -- Stone Golems / Ashenmere
			Vector3.new(2700, 150, -2670), -- Temple
			Vector3.new(650, 235, 1010), -- Primal Altar ruins
		}
		for _, pos in ipairs(fallbacks) do
			table.insert(points, pos)
		end
	end

	return points
end

local function raycastGround(origin: Vector3): Vector3?
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local exclusions: { Instance } = { trinketFolder }
	local pm = Workspace:FindFirstChild("plrManager")
	if pm then
		table.insert(exclusions, pm)
	end
	rayParams.FilterDescendantsInstances = exclusions
	rayParams.RespectCanCollide = true

	local result =
		Workspace:Raycast(origin + Vector3.new(0, 120, 0), Vector3.new(0, -350, 0), rayParams)
	if
		result
		and result.Instance
		and result.Instance.CanCollide
		and result.Material ~= Enum.Material.Water
	then
		return result.Position
	end
	return nil
end

local function playPickupSound(player: Player)
	local char = player.Character
	local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
	if not root then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://10066947742"
	sound.Volume = 0.7
	sound.Parent = root
	sound:Play()
	Debris:AddItem(sound, 2)
end

-- Spawns a single random trinket in the world
local function spawnOneTrinket(anchorPoints: { Vector3 }): boolean
	if #anchorPoints == 0 then
		return false
	end

	-- Pick a random anchor and scatter around it
	local anchor = anchorPoints[math.random(1, #anchorPoints)]
	local radius = math.random(12, 110)
	local angle = math.random() * math.pi * 2
	local candidate = anchor + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)

	local groundPos = raycastGround(candidate)
	if not groundPos then
		return false
	end

	local trinketDef = TrinketConfig.RollWorldTrinket()
	local pickup = TrinketAsset.CreateTrinketWorldPickup(trinketDef, groundPos)
	pickup.Parent = trinketFolder

	local core = pickup.PrimaryPart
	local prompt = core and core:FindFirstChildWhichIsA("ProximityPrompt")
	if prompt then
		local collected = false
		prompt.Triggered:Connect(function(player: Player)
			if collected then
				return
			end
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char
				and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
			if not hum or hum.Health <= 0 or not root then
				return
			end
			if (root.Position - groundPos).Magnitude > 16 then
				return
			end

			collected = true
			local inv = InventoryManager.GetInventory(player)
			if inv then
				inv:AddItem(trinketDef.Name, 1)
			end

			if trinketDef.BonusShards and trinketDef.BonusShards > 0 then
				DataManager.AddIchor(player, trinketDef.BonusShards)
			end

			playPickupSound(player)
			pickup:Destroy()
		end)
	end

	-- Despawn after lifetime if never collected
	Debris:AddItem(pickup, TRINKET_LIFETIME)
	return true
end

-- Initialize and loop
task.spawn(function()
	-- Wait for world to populate
	task.wait(4)
	TrinketAsset.EnsureAllTools()

	local anchorPoints = getSpawnAnchorPoints()

	-- Initial populating
	for _ = 1, INITIAL_SPAWN_COUNT do
		spawnOneTrinket(anchorPoints)
		task.wait(0.1)
	end

	-- Periodic replenishment
	while true do
		task.wait(RESPAWN_INTERVAL)
		local currentCount = #trinketFolder:GetChildren()
		if currentCount < MAX_WORLD_TRINKETS then
			local toSpawn = math.min(3, MAX_WORLD_TRINKETS - currentCount)
			for _ = 1, toSpawn do
				spawnOneTrinket(anchorPoints)
				task.wait(0.2)
			end
		end
	end
end)
