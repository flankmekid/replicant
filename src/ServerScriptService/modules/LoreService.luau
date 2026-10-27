-- SPDX-License-Identifier: MIT
--
-- Records lore entries for players. Reading a lore object (LoreServer), finishing a
-- quest with a LoreReward, and a quest site with GrantsLore all come here, so every
-- way to learn an entry saves it, pays the first-read shards, opens the reader, tells
-- the quests, and counts toward the codex title the same way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local LoreConfig = require(ReplicatedStorage.modules.LoreConfig)
local DataManager = require(ServerScriptService.modules.dataManager)
local IchorDrops = require(ServerScriptService.modules.IchorDrops)
local TitleManager = require(ServerScriptService.modules.TitleManager)

local LoreService = {}

local loreFolder = ReplicatedStorage:FindFirstChild("Lore")
if not loreFolder then
	loreFolder = Instance.new("Folder")
	loreFolder.Name = "Lore"
	loreFolder.Parent = ReplicatedStorage
end
local readRemote = loreFolder:FindFirstChild("Read")
if not readRemote then
	readRemote = Instance.new("RemoteEvent")
	readRemote.Name = "Read"
	readRemote.Parent = loreFolder
end

local entryCount = 0
for _ in pairs(LoreConfig.Entries) do
	entryCount += 1
end

-- LoreService.Record() - give a player a lore entry and show it
-- @player: the player
-- @loreId: the entry ID in LoreConfig
-- @from: where the shards fly from, or nil
--
-- Showing an entry the player already has opens the reader again and pays nothing.
--
-- Return: true the first time the player gets the entry.
function LoreService.Record(player: Player, loreId: string, from: Vector3?): boolean
	if not LoreConfig.Entries[loreId] then
		warn(`[LoreService] Unknown lore entry {loreId}.`)
		return false
	end
	local isNew = DataManager.MarkLoreFound(player, loreId)
	if isNew and LoreConfig.ShardsPerEntry > 0 then
		IchorDrops.Give(player, LoreConfig.ShardsPerEntry, from)
	end
	readRemote:FireClient(player, loreId, isNew)

	-- Required here, not at the top: QuestServer requires this module.
	local QuestManager = require(ServerScriptService.modules.QuestServer)
	QuestManager.Signal(player, "Lore:" .. loreId)

	if isNew and #DataManager.GetLoreFound(player) >= entryCount then
		TitleManager.Grant(player, LoreConfig.CompletionTitle)
	end
	return isNew
end

return LoreService
