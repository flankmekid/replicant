-- SPDX-License-Identifier: MIT
--
-- Handles the quest remotes from the client: start, turn in, track, abandon, the quest
-- state query, and the ready signal that restores the session.
--
-- The NPC dialogues (StarterGui.DialogueKit, in the place file) run on the client and
-- send "Start" and "Complete". QuestServer checks both: a quest starts only near its
-- Giver, and completes only near its TurnIn with every earlier step done. Class quests
-- ignore both, because they complete when the player buys the trainer's skill.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local QuestManager = require(ServerScriptService.modules.QuestServer)
local DataManager = require(ServerScriptService.modules.dataManager)
local QuestActionRemote = ReplicatedStorage:WaitForChild("QuestSystem"):WaitForChild("QuestAction")
local QuestStateRequest = ReplicatedStorage:WaitForChild("QuestSystem")
	:WaitForChild("QuestStateRequest")

QuestActionRemote.OnServerEvent:Connect(function(player, action, questId)
	if questId ~= nil and type(questId) ~= "string" then
		return
	end
	if action == "Start" then
		QuestManager.ClientStart(player, questId)
	elseif action == "Complete" then
		QuestManager.ClientComplete(player, questId)
	elseif action == "Track" then
		-- A nil questId untracks.
		QuestManager.SetTracked(player, questId)
	elseif action == "Abandon" then
		QuestManager.AbandonQuest(player, questId)
	end
end)

local function hasLevel25Weapon(player)
	local stats = player:FindFirstChild("PlayerStats")
	local weaponData = stats and stats:FindFirstChild("WeaponData")
	if not weaponData then
		return false
	end
	for _, wFolder in ipairs(weaponData:GetChildren()) do
		local lvl = wFolder:FindFirstChild("Level")
		if lvl and lvl:IsA("IntValue") and lvl.Value >= 25 then
			return true
		end
	end
	return false
end

local function playerRace(player)
	local stats = player:FindFirstChild("PlayerStats")
	local raceVal = stats and stats:FindFirstChild("Race")
	return if raceVal and raceVal:IsA("StringValue") then raceVal.Value else ""
end

local function questState(questData, player, questId)
	if questId == "Lineage_Maw" then
		QuestManager.SyncMawQuest(player)
	end
	local entry = DataManager.GetActiveQuestEntry(player, questId)
	-- Seconds until a daily quest can be taken again, or 0.
	local readyAt = questData.Cooldowns[questId]
	return {
		active = entry ~= nil,
		completed = table.find(questData.Completed, questId) ~= nil,
		progress = entry and entry.Progress or 0,
		cooldown = if type(readyAt) == "number" then math.max(0, readyAt - os.time()) else 0,
		hasLevel25 = hasLevel25Weapon(player),
		race = playerRace(player),
		primalOfferings = QuestManager.GetPrimalOfferingCount(player),
	}
end

-- Takes one quest ID and returns its state, or takes an array of IDs and returns a
-- table of states keyed by ID. The NPC icons ask for all their quests in one call.
QuestStateRequest.OnServerInvoke = function(player, query)
	local questData = DataManager.GetQuestData(player)
	if type(query) == "table" then
		local states = {}
		for i, questId in ipairs(query) do
			if i > 50 then
				break
			end
			if type(questId) == "string" then
				states[questId] = if questData
					then questState(questData, player, questId)
					else { active = false, completed = false, progress = 0 }
			end
		end
		return states
	end
	if not questData or type(query) ~= "string" then
		return { active = false, completed = false, progress = 0 }
	end
	return questState(questData, player, query)
end

local QuestReadyRemote = ReplicatedStorage:WaitForChild("QuestSystem"):WaitForChild("QuestReady")

QuestReadyRemote.OnServerEvent:Connect(function(player)
	-- The client UI is ready, so the session can be restored.
	task.wait(0.1)
	QuestManager.RestoreSession(player)
end)
