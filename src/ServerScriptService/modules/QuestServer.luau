-- SPDX-License-Identifier: MIT
--
-- Owns quests on the server: assignment, progress, completion, rewards, the tracked
-- quest, the NPC start and turn-in checks, and the class quest and hybrid skill
-- reconcilers. The reconciler design is in docs/systems-design.md.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local QuestConfig = require(ReplicatedStorage.QuestSystem.QuestConfig)
local QuestUpdateRemote = ReplicatedStorage.QuestSystem:WaitForChild("QuestUpdate")
local DataManager = require(ServerScriptService.modules.dataManager)
local SkillConfig = require(ReplicatedStorage.modules.SkillConfig)
local IchorDrops = require(ServerScriptService.modules.IchorDrops)
local LoreService = require(ServerScriptService.modules.LoreService)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local InventoryManager = require(ServerScriptService.modules.inventoryManager)

local QuestManager = {}

-- How far from a quest NPC a player may be when the client asks to start or turn in a
-- quest there. The dialogue prompts reach about 10 studs; the rest is latency slack.
local npcRange = 35
-- The same for a quest site, which the player reaches on foot.
local siteRange = 20

local function buildPayload(questId, progress)
	local def = QuestConfig.Quests[questId]
	if not def then
		return nil
	end
	return { Id = questId, Data = def, Progress = progress or 0 }
end

local function buildActiveList(player)
	local entries = DataManager.GetAllActiveQuests(player)
	local list = {}
	for _, entry in ipairs(entries) do
		local def = QuestConfig.Quests[entry.Id]
		if def then
			table.insert(list, { Id = entry.Id, Data = def, Progress = entry.Progress })
		end
	end
	return list
end

-- Sends the tracked quest, or nil when nothing is tracked.
local function sendTracked(player)
	local tracked = DataManager.GetTrackedQuest(player)
	if tracked then
		local entry = DataManager.GetActiveQuestEntry(player, tracked)
		QuestUpdateRemote:FireClient(
			player,
			"Tracked",
			buildPayload(tracked, entry and entry.Progress or 0)
		)
	else
		QuestUpdateRemote:FireClient(player, "Tracked", nil)
	end
end

-- QuestManager.AssignQuest() - give a player a quest
-- @player: the player
-- @questId: the quest ID in QuestConfig
--
-- Does nothing if the quest is active, its prerequisite is not met, or it is a
-- completed quest that cannot repeat.
--
-- Return: nothing.
function QuestManager.AssignQuest(player, questId)
	local questDef = QuestConfig.Quests[questId]
	if not questDef then
		warn(`[QuestServer] Unknown quest ID {questId}.`)
		return
	end

	local questData = DataManager.GetQuestData(player)
	if not questData then
		return
	end

	if DataManager.IsQuestActive(player, questId) then
		return
	end

	if questDef.RequiredRace then
		local stats = player:FindFirstChild("PlayerStats")
		local raceVal = stats and stats:FindFirstChild("Race")
		if not raceVal or raceVal.Value ~= questDef.RequiredRace then
			return
		end
	end

	if questDef.RequiredWeaponLevel then
		local stats = player:FindFirstChild("PlayerStats")
		local weaponData = stats and stats:FindFirstChild("WeaponData")
		local hasLevel = false
		if weaponData then
			for _, wFolder in ipairs(weaponData:GetChildren()) do
				local lvl = wFolder:FindFirstChild("Level")
				if lvl and lvl:IsA("IntValue") and lvl.Value >= questDef.RequiredWeaponLevel then
					hasLevel = true
					break
				end
			end
		end
		if not hasLevel then
			return
		end
	end

	if questDef.Prerequisite and not table.find(questData.Completed, questDef.Prerequisite) then
		return
	end

	if table.find(questData.Completed, questId) then
		if not questDef.Repeatable then
			return
		end
	end

	-- A daily quest waits out its cooldown after each clear.
	local readyAt = questData.Cooldowns[questId]
	if questDef.Cooldown and type(readyAt) == "number" and os.time() < readyAt then
		return
	end

	local initialProgress = 0
	if questId == "Lineage_Maw" then
		local count = QuestManager.GetPrimalOfferingCount(player)
		initialProgress = math.clamp(count, 0, 3)
	end

	DataManager.SetActiveQuest(player, questId, initialProgress)

	QuestUpdateRemote:FireClient(player, "New", buildPayload(questId, initialProgress))

	if DataManager.GetTrackedQuest(player) == questId then
		QuestUpdateRemote:FireClient(player, "Tracked", buildPayload(questId, initialProgress))
	end

	if questDef.ClassQuest then
		QuestUpdateRemote:FireClient(player, "ClassQuestUnlocked", {
			Id = questId,
			Data = questDef,
		})
	end

	QuestUpdateRemote:FireClient(player, "ListUpdate", buildActiveList(player))
end

-- QuestManager.IncrementProgress() - add progress to an active quest
-- @player: the player
-- @questId: the quest ID
-- @amount: the progress to add
--
-- Completes the quest when progress reaches MaxProgress.
--
-- Return: nothing.
function QuestManager.IncrementProgress(player, questId, amount)
	local questDef = QuestConfig.Quests[questId]
	if not questDef then
		return
	end
	if not DataManager.IsQuestActive(player, questId) then
		return
	end

	local newProgress = DataManager.UpdateQuestProgress(player, questId, amount)

	if newProgress > questDef.MaxProgress then
		local entry = DataManager.GetActiveQuestEntry(player, questId)
		if entry then
			entry.Progress = questDef.MaxProgress
		end
		newProgress = questDef.MaxProgress
	end

	if newProgress >= questDef.MaxProgress then
		QuestManager.CompleteQuest(player, questId)
	else
		QuestUpdateRemote:FireClient(player, "Update", {
			Id = questId,
			Progress = newProgress,
			Max = questDef.MaxProgress,
		})
	end
end

-- QuestManager.SetProgress() - set the absolute progress of an active quest
-- @player: the player
-- @questId: the quest ID
-- @progress: target progress number
--
-- Clamps to [0, MaxProgress]. Completes the quest when progress reaches MaxProgress.
--
-- Return: the new progress.
function QuestManager.SetProgress(player, questId, progress)
	local questDef = QuestConfig.Quests[questId]
	if not questDef then
		return 0
	end
	if not DataManager.IsQuestActive(player, questId) then
		return 0
	end

	local clampedProgress = math.clamp(progress, 0, questDef.MaxProgress)
	DataManager.SetQuestProgress(player, questId, clampedProgress)

	if clampedProgress >= questDef.MaxProgress then
		QuestManager.CompleteQuest(player, questId)
	else
		QuestUpdateRemote:FireClient(player, "Update", {
			Id = questId,
			Progress = clampedProgress,
			Max = questDef.MaxProgress,
		})
		sendTracked(player)
	end
	return clampedProgress
end

-- QuestManager.GetPrimalOfferingCount() - count total copies of Primal Offering owned by player
function QuestManager.GetPrimalOfferingCount(player)
	local inv = InventoryManager.GetInventory(player)
	if inv then
		return inv:CountItem("Primal Offering")
	end
	return DataManager.GetItemCount(player, "Primal Offering")
end

-- QuestManager.SyncMawQuest() - sync Lineage_Maw quest step with Primal Offering inventory count
-- If player has 3+ offerings, sets step to 3 (altar step).
--
-- Return: the synced progress (or total offerings if quest is not active).
function QuestManager.SyncMawQuest(player)
	local count = QuestManager.GetPrimalOfferingCount(player)
	if not DataManager.IsQuestActive(player, "Lineage_Maw") then
		return count
	end

	local targetProgress = math.clamp(count, 0, 3)
	local currentProgress = QuestManager.GetStep(player, "Lineage_Maw")

	if currentProgress ~= nil and currentProgress ~= targetProgress and currentProgress < 4 then
		QuestManager.SetProgress(player, "Lineage_Maw", targetProgress)
	end

	return targetProgress
end

-- The weapon that a quest's XPReward goes to: the one in hand, or else the one in the
-- backpack.
local function heldWeapon(player)
	for _, container in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		if container then
			for _, tool in ipairs(container:GetChildren()) do
				if tool:IsA("Tool") and SkillConfig.WeaponFamily[tool.Name] then
					return tool.Name
				end
			end
		end
	end
	return nil
end

-- QuestManager.CompleteQuest() - complete an active quest and give its rewards
-- @player: the player
-- @questId: the quest ID
--
-- Yields 0.5 seconds before it opens the next quest. A class quest costs nothing here:
-- the player has already paid the trainer for the skill that completes it.
--
-- Return: nothing.
function QuestManager.CompleteQuest(player, questId)
	if not DataManager.IsQuestActive(player, questId) then
		return
	end

	local questDef = QuestConfig.Quests[questId]
	if not questDef then
		return
	end

	-- Clear the quest before any reward, so a second call in the same frame finds it
	-- inactive and pays nothing.
	print(
		string.format(
			"[QuestServer.CompleteQuest] Player %s completing quest '%s'",
			player.Name,
			questId
		)
	)
	DataManager.ClearActiveQuest(player, questId, true)

	if questDef.LiturgyReward and questDef.LiturgyReward > 0 then
		DataManager.AddLiturgy(player, questDef.LiturgyReward)
	end
	if questDef.ShardReward and questDef.ShardReward > 0 then
		IchorDrops.Give(player, questDef.ShardReward, nil)
	end
	if questDef.XPReward and questDef.XPReward > 0 then
		local weapon = heldWeapon(player)
		if weapon then
			DataManager.AddWeaponXP(player, weapon, questDef.XPReward)
		end
	end
	if questDef.Cooldown then
		local questData = DataManager.GetQuestData(player)
		if questData then
			questData.Cooldowns[questId] = os.time() + questDef.Cooldown
		end
	end

	QuestUpdateRemote:FireClient(player, "Complete", { Id = questId })
	sendTracked(player)
	QuestUpdateRemote:FireClient(player, "ListUpdate", buildActiveList(player))

	local rewardItems = questDef.RewardItems
		or (if questDef.RewardItem then { questDef.RewardItem } else {})
	if #rewardItems > 0 then
		local irm = _G.ItemRewardManager
		if irm then
			for _, item in ipairs(rewardItems) do
				irm.GiveReward(player, item)
			end
		else
			warn(`[QuestServer] ItemRewardManager is missing, so {player.Name} got no reward.`)
		end
	end
	for _, loreId in ipairs(questDef.LoreReward or {}) do
		LoreService.Record(player, loreId, nil)
	end
	if questDef.TitleReward then
		local titleManager = _G.TitleManager
		if titleManager then
			titleManager.Grant(player, questDef.TitleReward)
		end
	end
	if questDef.LineageReward then
		DataManager.UnlockLineage(player, questDef.LineageReward)
	end

	-- Class quests do not chain through NextQuest. The reconciler opens the next earned
	-- checkpoint.
	if questDef.ClassQuest and questDef.Weapon then
		task.wait(0.5)
		QuestManager.ReconcileClassQuests(player, questDef.Weapon)
	elseif questDef.NextQuest then
		local nextDef = QuestConfig.Quests[questDef.NextQuest]
		if not (nextDef and nextDef.ClassQuest) then
			task.wait(0.5)
			QuestManager.AssignQuest(player, questDef.NextQuest)
		end
	end
end

-- QuestManager.Signal() - report a world event that may advance a quest step
-- @player: the player it happened to
-- @event: the event name, such as "RiftCleared", "MerchantTalk", or "Lore:<id>"
--
-- A quest lists in StepEvents which event finishes each step, keyed by the progress at
-- that step, and StepChance can give that step a chance to count. Every active quest of
-- the player that waits on this event at its current step advances by one.
--
-- Return: true if any quest advanced.
function QuestManager.Signal(player, event)
	local advanced = {}
	for _, entry in ipairs(DataManager.GetAllActiveQuests(player)) do
		local def = QuestConfig.Quests[entry.Id]
		if def and def.StepEvents and def.StepEvents[entry.Progress] == event then
			-- StepChance makes a step a drop: only some of the events count.
			local chance = def.StepChance and def.StepChance[entry.Progress]
			if not chance or math.random() <= chance then
				table.insert(advanced, entry.Id)
			end
		end
	end
	if #advanced > 0 then
		print(
			string.format(
				"[QuestServer.Signal] Player %s received event '%s' -> advancing quests: %s",
				player.Name,
				event,
				table.concat(advanced, ", ")
			)
		)
	end
	-- Advance after the scan: a completed quest leaves the list being read.
	for _, questId in ipairs(advanced) do
		QuestManager.IncrementProgress(player, questId, 1)
	end
	return #advanced > 0
end

-- QuestManager.GetStep() - get the progress of an active quest
-- @player: the player
-- @questId: the quest ID
--
-- Return: the progress, or nil if the quest is not active.
function QuestManager.GetStep(player, questId)
	local entry = DataManager.GetActiveQuestEntry(player, questId)
	return entry and entry.Progress
end

-- Finds the Workspace instance at a Giver or TurnIn path and returns its position.
local function npcPosition(path)
	local node = workspace
	for _, name in ipairs(path) do
		node = node:FindFirstChild(name)
		if not node then
			return nil
		end
	end
	local promptPart = node:FindFirstChild("PromptPart")
	if promptPart and promptPart:IsA("BasePart") then
		return promptPart.Position
	elseif node:IsA("BasePart") then
		return node.Position
	elseif node:IsA("Model") then
		return node:GetPivot().Position
	end
	return nil
end

local function isNear(player, path)
	local position = npcPosition(path)
	if not position then
		warn(`[QuestServer] No quest NPC at {table.concat(path, ".")}.`)
		return false
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - position).Magnitude <= npcRange
end

-- QuestManager.ClientStart() - start a quest that a client's NPC dialogue offered
-- @player: the player
-- @questId: the quest ID
--
-- Only quests with a Giver start this way, and only near the Giver. Class quests are
-- never started by a client.
--
-- Return: nothing.
function QuestManager.ClientStart(player, questId)
	local def = QuestConfig.Quests[questId]
	if not def or def.ClassQuest or not def.Giver then
		return
	end
	if not isNear(player, def.Giver) then
		warn(`[QuestServer] {player.Name} tried to start {questId} away from its giver.`)
		return
	end
	QuestManager.AssignQuest(player, questId)
end

-- QuestManager.ClientComplete() - turn in a quest at the NPC that ends it
-- @player: the player
-- @questId: the quest ID
--
-- The last step of a TurnIn quest is to talk to the NPC, so every step before it must
-- be done (progress at MaxProgress - 1), and the player must be near the TurnIn NPC.
-- Class quests complete on the server when the player buys the skill, so a client
-- request for one is ignored.
--
-- Return: nothing.
function QuestManager.ClientComplete(player, questId)
	local def = QuestConfig.Quests[questId]
	if not def or def.ClassQuest or not def.TurnIn then
		return
	end
	local entry = DataManager.GetActiveQuestEntry(player, questId)
	if not entry or entry.Progress < def.MaxProgress - 1 then
		return
	end
	if not isNear(player, def.TurnIn) then
		warn(`[QuestServer] {player.Name} tried to turn in {questId} away from its NPC.`)
		return
	end
	QuestManager.CompleteQuest(player, questId)
end

-- QuestManager.UseSite() - do a quest's action at a place in the world
-- @player: the player
-- @siteId: a key in QuestConfig.Sites
--
-- The client shows a site's prompt only while a quest waits on it, but the server checks
-- again: the player must stand at the site, meet its Night and RequiresItem rules, and
-- have a quest step waiting on "Site:<id>". A site can grant a lore entry as it is used.
--
-- Return: nothing.
function QuestManager.UseSite(player, siteId)
	local site = QuestConfig.Sites[siteId]
	if not site then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local sitePosition = QuestConfig.SitePosition(siteId)
	if not root or (root.Position - sitePosition).Magnitude > siteRange then
		return
	end

	local waiting = false
	for _, entry in ipairs(DataManager.GetAllActiveQuests(player)) do
		local def = QuestConfig.Quests[entry.Id]
		if def and def.StepEvents and def.StepEvents[entry.Progress] == "Site:" .. siteId then
			waiting = true
			break
		end
	end
	if not waiting then
		return
	end

	if site.Night and not Lighting:GetAttribute("IsNight") then
		WorldEvents.Announce(
			site.Object,
			site.NightHint or "Come back after dark.",
			nil,
			{ player }
		)
		return
	end
	if site.RequiresItem and not DataManager.HasItem(player, site.RequiresItem) then
		WorldEvents.Announce(site.Object, `You need the {site.RequiresItem}.`, nil, { player })
		return
	end

	if site.GrantsLore then
		LoreService.Record(player, site.GrantsLore, sitePosition)
	end
	QuestManager.Signal(player, "Site:" .. siteId)
end

-- QuestManager.AbandonQuest() - drop an active quest without completing it
-- @player: the player
-- @questId: the quest ID
--
-- Class quests cannot be abandoned.
--
-- Return: nothing.
function QuestManager.AbandonQuest(player, questId)
	local def = QuestConfig.Quests[questId]
	if not def or def.ClassQuest or not DataManager.IsQuestActive(player, questId) then
		return
	end
	DataManager.ClearActiveQuest(player, questId, false)
	QuestUpdateRemote:FireClient(player, "Abandoned", { Id = questId })
	sendTracked(player)
	QuestUpdateRemote:FireClient(player, "ListUpdate", buildActiveList(player))
end

-- QuestManager.SetTracked() - set the quest a player tracks
-- @player: the player
-- @questId: an active quest ID, or nil to track nothing
--
-- Return: nothing.
function QuestManager.SetTracked(player, questId)
	if questId ~= nil and not DataManager.IsQuestActive(player, questId) then
		return
	end
	DataManager.SetTrackedQuest(player, questId)
	sendTracked(player)
end

local classMilestones = { 10, 15, 20, 25 }
-- The skill slot that the trainer teaches at each milestone after 10.
local milestoneSlots = { [15] = 1, [20] = 2, [25] = 3 }

-- Whether the player owns the skill in a slot from any weapon of the family. Branches
-- share a family, so the Oni's Gohadoken and the Monk's Mantra Palm both count as the
-- Fists slot 1 lesson.
local function hasFamilySkill(player, family, slot)
	for weapon, weaponFamily in pairs(SkillConfig.WeaponFamily) do
		local skills = SkillConfig.WeaponSkills[weapon]
		if weaponFamily == family and skills and skills[slot] then
			if DataManager.HasSpell(player, skills[slot]) then
				return true
			end
		end
	end
	return false
end

-- Whether the player has already done what a class quest asks. Milestone 10 asks for a
-- branch weapon, and the later ones ask for the trainer's skill of that milestone.
-- Everything here is in the profile, so the answer cannot drift from the save.
local function milestoneDone(player, family, milestone)
	if milestone == 10 then
		if hasFamilySkill(player, family, 1) then
			return true
		end
		for weapon, weaponFamily in pairs(SkillConfig.WeaponFamily) do
			if
				weaponFamily == family
				and weapon ~= family
				and not SkillConfig.IsHybrid(weapon)
				and DataManager.HasItem(player, weapon)
			then
				return true
			end
		end
		return false
	end
	return hasFamilySkill(player, family, milestoneSlots[milestone])
end

-- Every open class quest of a family, lowest milestone first.
local function getActiveClassQuests(player, family)
	local found = {}
	for _, entry in ipairs(DataManager.GetAllActiveQuests(player)) do
		local def = QuestConfig.Quests[entry.Id]
		if def and def.ClassQuest and def.Weapon == family then
			table.insert(found, { Id = entry.Id, Milestone = def.Milestone or 0 })
		end
	end
	table.sort(found, function(a, b)
		return a.Milestone < b.Milestone
	end)
	return found
end

-- QuestManager.ReconcileClassQuests() - bring a family's class quest up to date
-- @player: the player
-- @family: the weapon family
--
-- Only one class quest per family is open at a time, so extra copies from older saves
-- are dropped. An open quest whose lesson is already done completes. A checkpoint
-- that the level has earned and that the player has already done is marked complete
-- without a popup, so a returning player is not sent to a trainer for a skill they
-- own. Then the lowest earned checkpoint that is not done opens. Safe to call any
-- number of times.
--
-- Return: nothing.
function QuestManager.ReconcileClassQuests(player, family)
	if not family then
		return
	end

	local questData = DataManager.GetQuestData(player)
	if not questData then
		return
	end

	local open = getActiveClassQuests(player, family)
	for i = 2, #open do
		DataManager.ClearActiveQuest(player, open[i].Id, false)
	end
	if #open > 1 then
		sendTracked(player)
		QuestUpdateRemote:FireClient(player, "ListUpdate", buildActiveList(player))
	end

	local current = open[1]
	if current then
		if milestoneDone(player, family, current.Milestone) then
			-- CompleteQuest runs this reconciler again for the next checkpoint.
			QuestManager.CompleteQuest(player, current.Id)
		end
		return
	end

	local level = DataManager.GetWeaponLevel(player, family)
	if level <= 0 then
		return
	end

	for _, milestone in ipairs(classMilestones) do
		local questId = "ClassQuest_" .. family .. "_" .. milestone
		if
			level >= milestone
			and QuestConfig.Quests[questId]
			and not table.find(questData.Completed, questId)
		then
			if milestoneDone(player, family, milestone) then
				table.insert(questData.Completed, questId)
			else
				QuestManager.AssignQuest(player, questId)
				QuestManager.ReconcileSidurgu(player)
				return
			end
		end
	end

	QuestManager.ReconcileSidurgu(player)
end

-- QuestManager.ReconcileSidurgu() - assign SeekSidurgu if any weapon reaches Level 10
-- @player: the player
--
-- Directs travellers to Sidurgu in the Chasm once they reach level 10 so they don't miss
-- the Spire fast travel and Void story.
function QuestManager.ReconcileSidurgu(player)
	local questData = DataManager.GetQuestData(player)
	if not questData then
		return
	end

	if
		table.find(questData.Completed, "SeekSidurgu")
		or table.find(questData.Completed, "SidurguErrand")
		or DataManager.IsQuestActive(player, "SeekSidurgu")
		or DataManager.IsQuestActive(player, "SidurguErrand")
	then
		return
	end

	local hasLevel10 = false
	for _, family in pairs(SkillConfig.WeaponFamily) do
		if DataManager.GetWeaponLevel(player, family) >= 10 then
			hasLevel10 = true
			break
		end
	end

	if hasLevel10 then
		QuestManager.AssignQuest(player, "SeekSidurgu")
	end
end

-- QuestManager.ReconcileAllClassQuests() - reconcile every weapon family and hybrid
-- @player: the player
--
-- The login path. It recovers checkpoints stranded in an earlier session.
--
-- Return: nothing.
function QuestManager.ReconcileAllClassQuests(player)
	local seen = {}
	for _, family in pairs(SkillConfig.WeaponFamily) do
		if not seen[family] and not SkillConfig.HybridParents[family] then
			seen[family] = true
			QuestManager.ReconcileClassQuests(player, family)
		end
	end

	QuestManager.ReconcileHybrids(player)
	QuestManager.ReconcileSidurgu(player)
end

-- QuestManager.ReconcileHybrids() - unlock the hybrid skills a player has earned
-- @player: the player
--
-- A hybrid skill unlocks when both parent families reach its threshold. Safe to call
-- any number of times.
--
-- Return: nothing.
function QuestManager.ReconcileHybrids(player)
	for hybridName, parents in pairs(SkillConfig.HybridParents) do
		-- A trainer sells the skills of this hybrid, so they are not given away here.
		if SkillConfig.TrainerTaughtHybrids[hybridName] then
			continue
		end

		-- The lower parent level decides.
		local lowest = math.huge
		for _, parentFamily in ipairs(parents) do
			local lvl = DataManager.GetWeaponLevel(player, parentFamily)
			if lvl < lowest then
				lowest = lvl
			end
		end
		if lowest == math.huge then
			lowest = 0
		end

		local skills = SkillConfig.WeaponSkills[hybridName]
		if skills then
			for slotIndex, threshold in pairs(SkillConfig.HybridSkillThresholds) do
				local skillName = skills[slotIndex]
				if
					skillName
					and lowest >= threshold
					and not DataManager.HasSpell(player, skillName)
				then
					DataManager.UnlockSpell(player, skillName)
					QuestUpdateRemote:FireClient(player, "HybridSkillUnlocked", {
						Weapon = hybridName,
						Skill = skillName,
						Slot = SkillConfig.SlotKeys[slotIndex],
					})
				end
			end
		end
	end
end

-- QuestManager.RestoreSession() - send a joining player their quests
-- @player: the player
--
-- Yields until the profile is loaded. Drops quests that no longer exist and
-- reconciles class quests first, so the list the client gets is clean.
--
-- Return: nothing.
function QuestManager.RestoreSession(player)
	DataManager.YieldUntilLoaded(player)

	local questData = DataManager.GetQuestData(player)
	if not questData then
		return
	end

	-- A quest removed from QuestConfig cannot be shown or finished, so it would sit in
	-- the save forever.
	for i = #questData.Active, 1, -1 do
		local id = questData.Active[i].Id
		if not QuestConfig.Quests[id] then
			warn(`[QuestServer] Dropped unknown quest {id} from {player.Name}.`)
			DataManager.ClearActiveQuest(player, id, false)
		end
	end

	-- Sync Lineage_Maw if active
	QuestManager.SyncMawQuest(player)

	-- Reconcile before building the list, so a recovered checkpoint is in it.
	QuestManager.ReconcileAllClassQuests(player)

	-- One full list replaces whatever the client had, so nothing is shown twice.
	QuestUpdateRemote:FireClient(player, "ListUpdate", buildActiveList(player))
	sendTracked(player)
end

_G.QuestManager = QuestManager
return QuestManager
