-- SPDX-License-Identifier: MIT
--
-- Gives quest reward items. QuestServer calls _G.ItemRewardManager.GiveReward when a
-- quest with a RewardItem completes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DataManager = require(ServerScriptService.modules.dataManager)
local QuestManager = require(ServerScriptService.modules.QuestServer)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local QuestItemReward = ReplicatedStorage.QuestSystem:WaitForChild("QuestItemReward")
local InventoryManager = require(ServerScriptService.modules:WaitForChild("inventoryManager"))
local PrimalOfferingAsset = require(ServerScriptService.modules.PrimalOfferingAsset)

-- Ensure the physical tool prefab is ready in ServerStorage.Equipment
PrimalOfferingAsset.GetOrCreate()

local ItemRewardManager = {}

local itemHandlers = {
	VoidSpire = function(player)
		-- Only one per player.
		if DataManager.HasItem(player, "Void Spire") then
			return
		end

		local inv = InventoryManager.GetInventory(player)
		if inv then
			inv:AddItem("Void Spire", 1)
		end
	end,

	-- The Void storyline's end: the Voidwalker's mantle and mask. Both used to be sold,
	-- so a player who bought them already keeps them.
	AshenWatcher = function(player)
		if not DataManager.OwnsArmor(player, "Ashen Watcher") then
			DataManager.AddArmor(player, "Ashen Watcher")
		end
	end,

	AbyssalHelmet = function(player)
		if DataManager.HasItem(player, "Abyssal Helmet") then
			return
		end
		local inv = InventoryManager.GetInventory(player)
		if inv then
			inv:AddItem("Abyssal Helmet", 1)
		end
	end,

	AsuraArmor = function(player)
		if not DataManager.OwnsArmor(player, "Asura") then
			DataManager.AddArmor(player, "Asura")
		end
	end,

	Lantern = function(player)
		-- Only one per player.
		if DataManager.HasItem(player, "Lantern") then
			return
		end

		local inv = InventoryManager.GetInventory(player)
		if inv then
			inv:AddItem("Lantern", 1)
		end
	end,

	-- Dropped by world mobs: used for the Lineage_Maw ritual or sold to the Curio Merchant.
	PrimalOffering = function(player)
		local inv = InventoryManager.GetInventory(player)
		if inv then
			inv:AddItem("Primal Offering", 1)
		end

		local step = QuestManager.GetStep(player, "Lineage_Maw")
		if step ~= nil and step <= 2 then
			QuestManager.Signal(player, "EnemyDrop:PrimalOffering")
		end
	end,
}

-- ItemRewardManager.GiveReward() - give a player a quest reward item
-- @player: the player
-- @itemName: a key of itemHandlers, such as "VoidSpire" or "AshenWatcher"
--
-- Does nothing for an unknown item or one the player already has.
--
-- Return: nothing.
ItemRewardManager.GiveReward = function(player, itemName)
	local handler = itemHandlers[itemName]
	if handler then
		handler(player)
	else
		local TrinketConfig = require(ReplicatedStorage.modules.TrinketConfig)
		local trinket = TrinketConfig.GetTrinket(itemName)
		if trinket then
			local inv = InventoryManager.GetInventory(player)
			if inv then
				inv:AddItem(trinket.Name, 1)
			end
		end
	end
end

_G.ItemRewardManager = ItemRewardManager
