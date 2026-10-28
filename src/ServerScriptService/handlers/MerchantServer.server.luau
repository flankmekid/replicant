--!strict
-- SPDX-License-Identifier: MIT
--
-- Server handler for the Curio Merchant. The merchant purchases relics, ancient trinkets,
-- and ritual offerings from players in exchange for Liturgy and bonus Void Shards.
-- Spawns the Curio Merchant NPC, validates distance and inventory, and processes transactions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local DataManager = require(ServerScriptService.modules.dataManager)
local InventoryManager = require(ServerScriptService.modules.inventoryManager)
local TrinketConfig = require(ReplicatedStorage.modules.TrinketConfig)
local WorldAnchors = require(ReplicatedStorage.modules.WorldAnchors)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)

-- Setup remotes folder
local merchantFolder = ReplicatedStorage:FindFirstChild("MerchantRemotes")
if not merchantFolder then
	merchantFolder = Instance.new("Folder")
	merchantFolder.Name = "MerchantRemotes"
	merchantFolder.Parent = ReplicatedStorage
end

local queryFunction = merchantFolder:FindFirstChild("Query") :: RemoteFunction?
if not queryFunction then
	queryFunction = Instance.new("RemoteFunction")
	queryFunction.Name = "Query"
	queryFunction.Parent = merchantFolder
end

local sellFunction = merchantFolder:FindFirstChild("Sell") :: RemoteFunction?
if not sellFunction then
	sellFunction = Instance.new("RemoteFunction")
	sellFunction.Name = "Sell"
	sellFunction.Parent = merchantFolder
end

local openEvent = merchantFolder:FindFirstChild("OpenMerchant") :: RemoteEvent?
if not openEvent then
	openEvent = Instance.new("RemoteEvent")
	openEvent.Name = "OpenMerchant"
	openEvent.Parent = merchantFolder
end

local localOpenEvent = merchantFolder:FindFirstChild("LocalOpenMerchant") :: BindableEvent?
if not localOpenEvent then
	localOpenEvent = Instance.new("BindableEvent")
	localOpenEvent.Name = "LocalOpenMerchant"
	localOpenEvent.Parent = merchantFolder
end

local MERCHANT_MAX_INTERACT_DISTANCE = 22
local merchantModel: Model? = nil

local function playCoinSound(player: Player)
	local char = player.Character
	local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
	if not root then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://10066947742"
	sound.Volume = 0.8
	sound.Parent = root
	sound:Play()
	Debris:AddItem(sound, 2)
end

-- Checks distance to the merchant NPC
local function isNearMerchant(player: Player): boolean
	if not merchantModel or not merchantModel.PrimaryPart then
		return true -- Fallback if model hasn't spawned yet
	end
	local char = player.Character
	local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
	if not root then
		return false
	end
	return (root.Position - merchantModel.PrimaryPart.Position).Magnitude
		<= MERCHANT_MAX_INTERACT_DISTANCE
end

-- Queries a player's sellable inventory items
local function getSellableInventory(player: Player)
	local inv = InventoryManager.GetInventory(player)
	if not inv then
		return { Items = {}, TotalValue = 0, Liturgy = DataManager.GetLiturgy(player) }
	end

	-- Consolidate counts
	local countsByName: { [string]: number } = {}

	for _, item in ipairs(inv.Inventory) do
		if item and item.Name then
			local trinket = TrinketConfig.GetTrinket(item.Name)
			if trinket then
				local canonName = trinket.Name
				countsByName[canonName] = (countsByName[canonName] or 0) + (item.Amount or 1)
			end
		end
	end

	for _, item in pairs(inv.Hotbar) do
		if item and item.Name then
			local trinket = TrinketConfig.GetTrinket(item.Name)
			if trinket then
				local canonName = trinket.Name
				countsByName[canonName] = (countsByName[canonName] or 0) + (item.Amount or 1)
			end
		end
	end

	local list = {}
	local totalValue = 0

	for name, count in pairs(countsByName) do
		local trinket = TrinketConfig.GetTrinket(name)
		if trinket and count > 0 then
			local stackValue = trinket.SellValue * count
			totalValue += stackValue
			table.insert(list, {
				Id = trinket.Id,
				Name = trinket.Name,
				Amount = count,
				UnitValue = trinket.SellValue,
				BonusShards = trinket.BonusShards or 0,
				TotalValue = stackValue,
				Rarity = trinket.Rarity,
				Description = trinket.Description,
				Color = trinket.Color,
			})
		end
	end

	-- Sort by total value descending
	table.sort(list, function(a, b)
		return a.TotalValue > b.TotalValue
	end)

	return {
		Items = list,
		TotalValue = totalValue,
		Liturgy = DataManager.GetLiturgy(player),
		VoidShards = DataManager.GetIchor(player),
	}
end

-- Query RemoteFunction
queryFunction.OnServerInvoke = function(player: Player)
	if not isNearMerchant(player) then
		return { Error = "Too far from merchant." }
	end
	return getSellableInventory(player)
end

-- Sell RemoteFunction: { Action = "SellItem" | "SellAll", ItemName = string?, Amount = number? }
sellFunction.OnServerInvoke = function(player: Player, payload: any)
	if type(payload) ~= "table" then
		return { Success = false, Message = "Invalid request." }
	end

	if not isNearMerchant(player) then
		return { Success = false, Message = "You have moved too far away." }
	end

	local inv = InventoryManager.GetInventory(player)
	if not inv then
		return { Success = false, Message = "Inventory unavailable." }
	end

	local action = payload.Action

	if action == "SellItem" then
		local itemName = payload.ItemName
		local amount = payload.Amount or 1

		if type(itemName) ~= "string" or type(amount) ~= "number" or amount <= 0 then
			return { Success = false, Message = "Invalid item or quantity." }
		end

		local trinket = TrinketConfig.GetTrinket(itemName)
		if not trinket then
			return { Success = false, Message = "That item cannot be sold." }
		end

		local ownedCount = inv:CountItem(trinket.Name)
		if ownedCount < amount then
			return { Success = false, Message = "You do not have enough to sell." }
		end

		local litGained = trinket.SellValue * amount
		local shardsGained = (trinket.BonusShards or 0) * amount

		if not inv:ConsumeItem(trinket.Name, amount) then
			return { Success = false, Message = "Failed to remove items from inventory." }
		end

		DataManager.AddLiturgy(player, litGained)
		if shardsGained > 0 then
			DataManager.AddIchor(player, shardsGained)
		end

		playCoinSound(player)

		return {
			Success = true,
			Message = `Sold {amount}x {trinket.Name} for {litGained} Liturgy.`
				.. (shardsGained > 0 and ` (+{shardsGained} Void Shards)` or ""),
			LiturgyEarned = litGained,
			ShardsEarned = shardsGained,
			NewLiturgy = DataManager.GetLiturgy(player),
			Inventory = getSellableInventory(player),
		}
	elseif action == "SellAll" then
		local snapshot = getSellableInventory(player)
		if #snapshot.Items == 0 then
			return { Success = false, Message = "No relics or offerings to sell." }
		end

		local totalLit = 0
		local totalShards = 0
		local totalItems = 0

		for _, item in ipairs(snapshot.Items) do
			local trinket = TrinketConfig.GetTrinket(item.Name)
			if trinket and item.Amount > 0 then
				local count = item.Amount
				if inv:ConsumeItem(trinket.Name, count) then
					totalLit += trinket.SellValue * count
					totalShards += (trinket.BonusShards or 0) * count
					totalItems += count
				end
			end
		end

		if totalItems <= 0 then
			return { Success = false, Message = "Could not sell items." }
		end

		DataManager.AddLiturgy(player, totalLit)
		if totalShards > 0 then
			DataManager.AddIchor(player, totalShards)
		end

		playCoinSound(player)

		return {
			Success = true,
			Message = `Sold {totalItems} relics for {totalLit} Liturgy.`
				.. (totalShards > 0 and ` (+{totalShards} Void Shards)` or ""),
			LiturgyEarned = totalLit,
			ShardsEarned = totalShards,
			ItemsSold = totalItems,
			NewLiturgy = DataManager.GetLiturgy(player),
			Inventory = getSellableInventory(player),
		}
	end

	return { Success = false, Message = "Unknown action." }
end

-- Default position for Maren's stall (Redmore settlement)
local MAREN_DEFAULT_POSITION = Vector3.new(589.255, 133.515, -3183.802)

-- Fallback builder if Maren model asset is missing
local function buildFallbackCamp(targetCFrame: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "Maren"

	local description = Instance.new("HumanoidDescription")
	description.HeadColor = Color3.fromRGB(205, 180, 150)
	description.TorsoColor = Color3.fromRGB(45, 40, 50) -- Dark coat
	description.LeftArmColor = Color3.fromRGB(45, 40, 50)
	description.RightArmColor = Color3.fromRGB(45, 40, 50)
	description.LeftLegColor = Color3.fromRGB(30, 26, 32)
	description.RightLegColor = Color3.fromRGB(30, 26, 32)

	local rig = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R6)
	rig.Name = "Maren"

	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = "Maren"
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	end

	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = true
	end

	rig:PivotTo(targetCFrame)
	rig.Parent = model
	model.PrimaryPart = root
	return model
end

-- Sets up Maren as the world Merchant NPC
local function setupMarenMerchant(): Model
	-- 1. Check if Maren is already in Workspace
	local maren = Workspace:FindFirstChild("Maren") :: Model?

	-- 2. If not found in Workspace, check ReplicatedStorage.NPCS or ServerStorage.Mobs
	if not maren then
		local npcs = ReplicatedStorage:FindFirstChild("NPCS")
		local template = npcs and npcs:FindFirstChild("Maren")
		if not template then
			local mobs = ServerStorage:FindFirstChild("Mobs")
			template = mobs and mobs:FindFirstChild("Maren")
		end
		if template and template:IsA("Model") then
			maren = template:Clone()
			maren.Name = "Maren"
			maren.Parent = Workspace
			maren:PivotTo(CFrame.new(MAREN_DEFAULT_POSITION))
		end
	end

	-- 3. Fallback: if Maren model asset is nowhere to be found, build fallback
	if not maren then
		maren = buildFallbackCamp(CFrame.new(MAREN_DEFAULT_POSITION))
		maren.Parent = Workspace
	end

	local root = (
		maren:FindFirstChild("HumanoidRootPart") or maren:FindFirstChild("Torso")
	) :: BasePart?
	if root then
		maren.PrimaryPart = root
		root.Anchored = true
	end

	local humanoid = maren:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = "Maren"
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	end

	-- Proximity prompt on Maren's root part
	if root then
		local prompt = root:FindFirstChild("MerchantPrompt") :: ProximityPrompt?
		if not prompt then
			prompt = Instance.new("ProximityPrompt")
			prompt.Name = "MerchantPrompt"
			prompt.ActionText = "Trade Relics"
			prompt.ObjectText = "Maren"
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
			prompt.HoldDuration = 0.25
			prompt.MaxActivationDistance = 14
			prompt.RequiresLineOfSight = false
			prompt.Parent = root
		end

		prompt.Triggered:Connect(function(player: Player)
			openEvent:FireClient(player)
		end)
	end

	-- Map marker for Maren
	if root then
		WorldEvents.SetMarker("Maren", {
			Title = "Maren (Merchant)",
			Position = root.Position,
			Color = Color3.fromRGB(235, 205, 135),
			Kind = "Merchant",
		})
	end

	return maren
end

-- Initialize Merchant in the world
task.spawn(function()
	task.wait(1.5)
	merchantModel = setupMarenMerchant()
end)
