-- SPDX-License-Identifier: MIT
--
-- The quest UI on the client: the objective marker, the tracker, the journal, the class
-- quest banner, the completion popup, and the availability icons over quest NPCs. It
-- reacts to the QuestUpdate remote from the server.
--
-- It runs once per session (StarterPlayerScripts), not once per character: QuestGUI
-- does not reset on spawn, so a copy per character left the old copy's quest buttons,
-- marker, and NPC icons behind on every respawn.

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local QuestUpdateRemote = ReplicatedStorage.QuestSystem:WaitForChild("QuestUpdate")
local QuestActionRemote = ReplicatedStorage.QuestSystem:WaitForChild("QuestAction")
local QuestStateRequest = ReplicatedStorage.QuestSystem:WaitForChild("QuestStateRequest")
local QuestConfig = require(ReplicatedStorage.QuestSystem.QuestConfig)
local SkillConfig = require(ReplicatedStorage.modules.SkillConfig)
local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

local GUI = PlayerGui:WaitForChild("QuestGUI")
local TrackerFrame = GUI:WaitForChild("TrackerFrame")
local TrackerTitle = TrackerFrame:WaitForChild("QuestTitle")
local TrackerProgress = TrackerFrame:WaitForChild("QuestProgress")
local TrackerType = TrackerFrame:WaitForChild("QuestType")
local MinimiseBtn = TrackerFrame:WaitForChild("MinimiseButton")

-- The tracker sits at the left of the screen, middle height, away from the minimap and
-- the leaderboard. The step line has its own row and wraps, so a long step stays on
-- screen. The place's layout was right-aligned at the right edge; this replaces it.
do
	TrackerFrame.AnchorPoint = Vector2.new(0, 0.5)
	TrackerFrame.Position = UDim2.fromScale(0.012, 0.44)
	TrackerFrame.Size = UDim2.fromScale(0.2, 0.1)

	local function maxSize(label, size)
		local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
			or Instance.new("UITextSizeConstraint")
		constraint.MaxTextSize = size
		constraint.Parent = label
	end

	TrackerTitle.Position = UDim2.fromScale(0.04, 0)
	TrackerTitle.Size = UDim2.fromScale(0.86, 0.34)
	TrackerTitle.TextXAlignment = Enum.TextXAlignment.Left
	TrackerTitle.TextScaled = true
	TrackerTitle.TextWrapped = true
	maxSize(TrackerTitle, 26)

	TrackerProgress.Position = UDim2.fromScale(0.04, 0.36)
	TrackerProgress.Size = UDim2.fromScale(0.94, 0.38)
	TrackerProgress.TextXAlignment = Enum.TextXAlignment.Left
	TrackerProgress.TextYAlignment = Enum.TextYAlignment.Top
	TrackerProgress.TextScaled = true
	TrackerProgress.TextWrapped = true
	TrackerProgress.Font = Enum.Font.Merriweather
	maxSize(TrackerProgress, 16)

	TrackerType.Position = UDim2.fromScale(0.04, 0.76)
	TrackerType.Size = UDim2.fromScale(0.6, 0.2)
	TrackerType.TextXAlignment = Enum.TextXAlignment.Left
	TrackerType.TextSize = 14

	MinimiseBtn.Position = UDim2.fromScale(0.92, 0.02)

	local ink = TrackerFrame:FindFirstChild("ImageLabel")
	if ink and ink:IsA("ImageLabel") then
		ink.Position = UDim2.fromScale(-0.08, -0.4)
		ink.Size = UDim2.fromScale(1.2, 1.8)
	end
end

local JournalFrame = GUI:WaitForChild("JournalFrame")
local QuestListFrame = JournalFrame:WaitForChild("QuestList")
local QuestDetailFrame = JournalFrame:WaitForChild("QuestDetail")
local DetailTitle = QuestDetailFrame:WaitForChild("DetailTitle")
local DetailType = QuestDetailFrame:WaitForChild("DetailType")
local DetailDesc = QuestDetailFrame:WaitForChild("DetailDescription")
local DetailProgress = QuestDetailFrame:WaitForChild("DetailProgress")
local TrackToggleBtn = QuestDetailFrame:WaitForChild("TrackButton")
local AbandonBtn = QuestDetailFrame:WaitForChild("AbandonButton")
local EmptyLabel = QuestListFrame:WaitForChild("EmptyLabel")

local JournalCloseBtn = JournalFrame:WaitForChild("CloseButton")

local CompleteFrame = GUI:WaitForChild("QuestCompleteFrame")
local CompleteName = CompleteFrame:WaitForChild("CompleteName")
local CompleteReward = CompleteFrame:WaitForChild("CompleteReward")
local CompleteSound = CompleteFrame:WaitForChild("CompleteSound")

local ClassQuestBanner = GUI:WaitForChild("ClassQuestBanner")
local BannerTitle = ClassQuestBanner:WaitForChild("BannerTitle")
local BannerSub = ClassQuestBanner:WaitForChild("BannerSub")

local colorMain = Color3.fromRGB(212, 175, 55)
local colorSide = Color3.fromRGB(180, 180, 180)
local colorTrackedBg = Color3.fromRGB(50, 45, 35)
local colorDefaultBg = Color3.fromRGB(109, 90, 84)

local tweenFade = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local tweenSlide = TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local completeSlide = TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local completeFade = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local offscreenPos = UDim2.new(0.5, 0, 1.3, 0)
local onscreenPos = UDim2.new(0.5, 0, 0.82, 0)

local activeQuests = {}
local reEvalAll
local trackedId = nil
local selectedId = nil
local trackerMinimised = false
local activeMarker = nil
local questButtons = {}
local journalOpen = false
local bannerQueue = {}
local bannerPlaying = false
local completeQueue = {}
local completePlaying = false

-- Remove anything an older copy of this script left in the GUI.
for _, child in ipairs(QuestListFrame:GetChildren()) do
	if child:IsA("GuiButton") and QuestConfig.Quests[child.Name] then
		child:Destroy()
	end
end
for _, child in ipairs(PlayerGui:GetChildren()) do
	if child.Name == "QuestMarker" and child:IsA("BillboardGui") then
		child:Destroy()
	end
end

-- The detail panel shows only on the Quests tab of the Journal, and only for a quest
-- that is selected and still active. JournalTabs keeps the tab in the Tab attribute.
local function refreshDetailVisible()
	local onQuestsTab = (JournalFrame:GetAttribute("Tab") or "Quests") == "Quests"
	QuestDetailFrame.Visible = onQuestsTab and selectedId ~= nil and activeQuests[selectedId] ~= nil
end

-- The quest's definition from this client's own QuestConfig. The copy in a remote payload
-- loses the [0] entries of Steps, StepEvents, and StepTargets: a table keyed from 0 is not
-- an array, so its numeric keys do not survive the trip.
local function questDef(questId, sent)
	return QuestConfig.Quests[questId] or sent
end

-- The tracked quest's target on the minimap and the world map. The map draws every
-- marker in WorldEvents.Markers; this one is made on this client, so only this player
-- sees it.
local mapMarkers = ReplicatedStorage:WaitForChild("WorldEvents"):WaitForChild("Markers")
local mapMarker: Configuration? = nil

local function setMapMarker(position: Vector3?, title: string?, questType: string?)
	if not position then
		if mapMarker then
			mapMarker:Destroy()
			mapMarker = nil
		end
		return
	end
	if not mapMarker then
		mapMarker = Instance.new("Configuration")
		mapMarker.Name = "TrackedQuest"
		mapMarker:SetAttribute("Kind", "Quest")
		mapMarker:SetAttribute("Radius", 0)
		mapMarker.Parent = mapMarkers
	end
	local marker = mapMarker :: Configuration
	marker:SetAttribute("Title", title or "Quest")
	marker:SetAttribute("X", position.X)
	marker:SetAttribute("Z", position.Z)
	marker:SetAttribute("Color", if questType == "Main" then colorMain else colorSide)
end

local function destroyMarker()
	if activeMarker then
		activeMarker:Destroy()
		activeMarker = nil
	end
	setMapMarker(nil)
end

local function createMarker(partName, questType)
	destroyMarker()
	local target = Workspace:FindFirstChild(partName, true)
	local entry = trackedId and activeQuests[trackedId]
	local position = nil

	if target then
		local bbGui = Instance.new("BillboardGui")
		bbGui.Name = "QuestMarker"
		bbGui.Adornee = target
		bbGui.Size = UDim2.new(0, 60, 0, 60)
		bbGui.AlwaysOnTop = true
		-- A GUI in PlayerGui resets on spawn by default, which would delete the marker on
		-- every death while the quest is still tracked.
		bbGui.ResetOnSpawn = false
		bbGui.Parent = PlayerGui

		local icon = Instance.new("ImageLabel")
		icon.Size = UDim2.new(1, 0, 1, 0)
		icon.BackgroundTransparency = 1
		icon.Image = "rbxassetid://17426600101"
		icon.ImageColor3 = questType == "Main" and colorMain or colorSide
		icon.Parent = bbGui

		activeMarker = bbGui

		position = if target:IsA("BasePart")
			then target.Position
			elseif target:IsA("Model") then target:GetPivot().Position
			else nil
	elseif QuestConfig.Sites and QuestConfig.Sites[partName] then
		pcall(function()
			position = QuestConfig.SitePosition(partName)
		end)
	end

	if position then
		setMapMarker(position, entry and entry.Data.Title, questType)
	end
end

-- The marker part for the quest's current step. StepTargets[progress] overrides
-- TargetPartName, and false there means no marker for that step.
local function targetFor(def, progress)
	if def.StepTargets then
		local target = def.StepTargets[progress]
		if target ~= nil then
			return target or nil
		end
	end
	return def.TargetPartName
end

-- The progress line: the current step's text for a quest with Steps, else "x / y".
local function progressText(def, progress)
	if def.Steps and def.Steps[progress] then
		return def.Steps[progress]
	end
	if def.MaxProgress > 1 then
		return progress .. " / " .. def.MaxProgress
	end
	return nil
end

local function updateTracker()
	if not trackedId or not activeQuests[trackedId] then
		TrackerFrame.Visible = false
		destroyMarker()
		return
	end

	-- The Options menu can hide the tracker; the marker in the world stays.
	if not Settings.HudVisible("Tracker") then
		TrackerFrame.Visible = false
		local def = activeQuests[trackedId].Data
		local target = targetFor(def, activeQuests[trackedId].Progress)
		if target then
			createMarker(target, def.Type)
		else
			destroyMarker()
		end
		return
	end

	if trackerMinimised then
		TrackerFrame.Visible = false
		return
	end

	local entry = activeQuests[trackedId]
	local def = entry.Data

	TrackerFrame.Visible = true
	TrackerTitle.Text = def.Title
	TrackerType.Text = def.Type == "Main" and "MAIN QUEST" or "SIDE QUEST"
	TrackerType.TextColor3 = def.Type == "Main" and Color3.fromRGB(255, 0, 0)
		or Color3.fromRGB(150, 150, 150)

	local line = progressText(def, entry.Progress)
	TrackerProgress.Visible = line ~= nil
	TrackerProgress.Text = line or ""

	local target = targetFor(def, entry.Progress)
	if target then
		createMarker(target, def.Type)
	else
		destroyMarker()
	end
end

local function clearQuestList()
	for _, btn in pairs(questButtons) do
		btn:Destroy()
	end
	questButtons = {}
end

local function selectQuestInJournal(questId)
	selectedId = questId
	local entry = activeQuests[questId]
	if not entry then
		return
	end

	local def = entry.Data

	DetailTitle.Text = def.Title
	DetailType.Text = def.Type == "Main" and "MAIN QUEST" or "SIDE QUEST"
	DetailType.TextColor3 = def.Type == "Main" and colorMain or colorSide
	DetailDesc.Text = def.Description

	local line = progressText(def, entry.Progress)
	DetailProgress.Visible = line ~= nil
	DetailProgress.Text = line or ""

	TrackToggleBtn.Text = (trackedId == questId) and "Untrack" or "Track"
	AbandonBtn.Visible = not (def.ClassQuest == true)

	for id, btn in pairs(questButtons) do
		btn.BackgroundColor3 = (id == questId) and colorTrackedBg or colorDefaultBg
	end

	refreshDetailVisible()
end

local function rebuildQuestList()
	clearQuestList()

	local hasQuests = next(activeQuests) ~= nil
	EmptyLabel.Visible = not hasQuests
	EmptyLabel.TextTransparency = hasQuests and 1 or 0

	if not hasQuests then
		selectedId = nil
		refreshDetailVisible()
		return
	end

	local sortedIds = {}
	for id in pairs(activeQuests) do
		table.insert(sortedIds, id)
	end
	table.sort(sortedIds, function(a, b)
		local typeA = activeQuests[a].Data.Type or "Side"
		local typeB = activeQuests[b].Data.Type or "Side"
		if typeA == typeB then
			return a < b
		end
		return typeA == "Main"
	end)

	for _, questId in ipairs(sortedIds) do
		local entry = activeQuests[questId]
		local def = entry.Data

		local btn = ReplicatedStorage.assets.UI.QuestButton:Clone()
		btn.Name = questId
		btn.BackgroundColor3 = (questId == selectedId) and colorTrackedBg or colorDefaultBg
		btn.Text = def.Title
		btn.TextColor3 = def.Type == "Main" and colorMain or colorSide
		btn.Parent = QuestListFrame

		if questId == trackedId then
			local dot = btn:FindFirstChild("ActiveDot")
			if dot then
				dot.Transparency = 0.5
				dot.BackgroundColor3 = colorMain
			end
		end

		btn.MouseButton1Click:Connect(function()
			selectQuestInJournal(questId)
		end)

		questButtons[questId] = btn
	end

	-- Keep the selection. Without one, show the tracked quest, or the first one, so the
	-- detail panel never sits empty next to a list of quests.
	if not (selectedId and activeQuests[selectedId]) then
		selectedId = if trackedId and activeQuests[trackedId] then trackedId else sortedIds[1]
	end
	selectQuestInJournal(selectedId)
end

local function setJournalOpen(open)
	journalOpen = open
	JournalFrame.Visible = open

	if open then
		rebuildQuestList()
		local hasQuests = next(activeQuests) ~= nil
		if not hasQuests then
			EmptyLabel.Font = Enum.Font.Fondamento
			EmptyLabel.TextSize = 22
			EmptyLabel.TextColor3 = colorMain
			EmptyLabel.TextTransparency = 1
			EmptyLabel.Visible = true
			TweenService:Create(EmptyLabel, tweenFade, { TextTransparency = 0 }):Play()
		else
			EmptyLabel.Visible = false
			EmptyLabel.TextTransparency = 1
		end
	else
		EmptyLabel.Visible = false
		EmptyLabel.TextTransparency = 1
	end
end

local function playBanner(questId, def)
	BannerTitle.Text = def.Title
	BannerSub.Text = "New quest available. Check your journal."

	ClassQuestBanner.Position = UDim2.new(0.144, 0, -0.1, 0)
	ClassQuestBanner.Visible = true

	TweenService:Create(ClassQuestBanner, tweenSlide, {
		Position = UDim2.new(0.144, 0, 0.196, 0),
	}):Play()

	task.wait(3.5)

	local out = TweenService:Create(ClassQuestBanner, tweenSlide, {
		Position = UDim2.new(0.144, 0, -0.1, 0),
	})
	out:Play()
	out.Completed:Wait()
	ClassQuestBanner.Visible = false
end

local function queueBanner(questId, def)
	table.insert(bannerQueue, { questId = questId, def = def })
	if bannerPlaying then
		return
	end
	bannerPlaying = true
	task.spawn(function()
		while #bannerQueue > 0 do
			local next = table.remove(bannerQueue, 1)
			playBanner(next.questId, next.def)
			task.wait(0.3)
		end
		bannerPlaying = false
	end)
end

local function playCompleteUI(questName, liturgyReward, shardReward)
	CompleteName.Text = questName
	local rewards = {}
	if liturgyReward > 0 then
		table.insert(rewards, "+" .. liturgyReward .. " Liturgy")
	end
	if shardReward > 0 then
		table.insert(rewards, "+" .. shardReward .. " Void Shards")
	end
	CompleteReward.Text = table.concat(rewards, "   ")

	CompleteFrame.Position = offscreenPos
	CompleteFrame.Visible = true
	CompleteFrame.GroupTransparency = 0

	CompleteSound:Play()

	TweenService:Create(CompleteFrame, completeSlide, { Position = onscreenPos }):Play()

	task.wait(0.4 + 5.5)

	if not CompleteFrame.Parent then
		return
	end

	local fade = TweenService:Create(CompleteFrame, completeFade, { GroupTransparency = 1 })
	fade:Play()
	fade.Completed:Wait()
	CompleteFrame.Visible = false
end

local function queueCompleteUI(questName, liturgyReward, shardReward)
	table.insert(
		completeQueue,
		{ name = questName, reward = liturgyReward, shards = shardReward or 0 }
	)
	if completePlaying then
		return
	end
	completePlaying = true
	task.spawn(function()
		while #completeQueue > 0 do
			local next = table.remove(completeQueue, 1)
			playCompleteUI(next.name, next.reward, next.shards)
			task.wait(0.3)
		end
		completePlaying = false
	end)
end

local showDist = 100
local hideDist = 110

local QuestBillboardTemplate = ReplicatedStorage:WaitForChild("assets")
	:WaitForChild("QuestBillboard")

-- Layout: npcIcons[key] = { part, billboard, shown, available }.
local npcIcons = {}

local function getPlayerHRP()
	local char = Player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function hasLOS(fromPos, toPart)
	local toPos = toPart.Position
	local dir = toPos - fromPos
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { Player.Character, toPart.Parent }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local result = Workspace:Raycast(fromPos, dir, params)
	if not result then
		return true
	end
	return (result.Position - fromPos).Magnitude >= dir.Magnitude - 2
end

local function registerIcon(key, part)
	if npcIcons[key] or not part then
		return
	end
	local bb = QuestBillboardTemplate:Clone()
	bb.Adornee = part
	bb.AlwaysOnTop = false
	bb.Enabled = false
	bb.Parent = part
	npcIcons[key] = { part = part, billboard = bb, shown = false, available = true }
end

local function setShown(key, show)
	local entry = npcIcons[key]
	if not entry or entry.shown == show then
		return
	end
	entry.shown = show
	entry.billboard.Enabled = show
end

RunService.Heartbeat:Connect(function()
	local hrp = getPlayerHRP()
	if not hrp then
		return
	end
	local playerPos = hrp.Position

	for key, entry in pairs(npcIcons) do
		if not entry.part or not entry.part.Parent then
			entry.billboard:Destroy()
			npcIcons[key] = nil
			continue
		end

		if
			not entry.available
			or (entry.part.Parent and entry.part.Parent:GetAttribute("HiddenForBoss"))
		then
			setShown(key, false)
			continue
		end

		local dist = (entry.part.Position - playerPos).Magnitude
		if dist <= showDist then
			setShown(key, hasLOS(playerPos, entry.part))
		elseif dist >= hideDist then
			setShown(key, false)
		end
		-- Between 100 and 110 studs, keep the current state (hysteresis).
	end
end)

-- The quest states the NPC icons use, refreshed in one request by reEvalAll.
local questStates = {}
-- Sidurgu's chapters of the Void storyline, in order.
local voidChapters = { "SidurguErrand", "VoidStory2", "VoidStory3", "VoidStory4" }
local iconQuestIds = {
	"ArcQuest1",
	"Delivery1",
	"Delivery2",
	"Delivery3",
	"Samurai3",
	"Knight1",
	"SidurguErrand",
	"VoidStory2",
	"VoidStory3",
	"VoidStory4",
	"Lineage_Aegir",
	"Lineage_Ancestor",
	"Lineage_Maw",
	"Lineage_Seer",
}

local function getQuestState(questId)
	return questStates[questId] or { active = false, completed = false }
end

local function refreshQuestStates()
	local ok, result = pcall(function()
		return QuestStateRequest:InvokeServer(iconQuestIds)
	end)
	if ok and type(result) == "table" then
		questStates = result
	end
end

local function trainerHasSomething(weaponKey, skillWeaponKey)
	local stats = Player:FindFirstChild("PlayerStats")
	if not stats then
		return false
	end

	local weaponData = stats:FindFirstChild("WeaponData")
	local levelObj = weaponData and weaponData:FindFirstChild(weaponKey)
	levelObj = levelObj and levelObj:FindFirstChild("Level")
	if not levelObj or levelObj.Value < 15 then
		return false
	end

	local unlockedSkills = stats:FindFirstChild("UnlockedSkills")
	if not unlockedSkills then
		return false
	end

	for slot, skillName in ipairs(SkillConfig.WeaponSkills[skillWeaponKey] or {}) do
		local required = SkillConfig.HybridSkillThresholds[slot] or 15
		if levelObj.Value >= required and not unlockedSkills:FindFirstChild(skillName) then
			return true
		end
	end

	return false
end

local npcDefs = {
	{
		key = "arc",
		hrpPath = function()
			local m = Workspace:FindFirstChild("arc")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			local s = getQuestState("ArcQuest1")
			return not s.active and not s.completed
		end,
	},
	{
		key = "aldric",
		hrpPath = function()
			local m = Workspace:FindFirstChild("Aldric")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return not getQuestState("Delivery1").active
				and not getQuestState("Delivery2").active
				and not getQuestState("Delivery3").active
		end,
	},
	{
		key = "samurai3",
		hrpPath = function()
			local m = Workspace:FindFirstChild("Samurai3")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return not getQuestState("Samurai3").active
		end,
	},
	{
		key = "knight1",
		hrpPath = function()
			local m = Workspace:FindFirstChild("KnightQuest")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return not getQuestState("Knight1").active
		end,
	},
	{
		key = "sidurgu",
		hrpPath = function()
			local m = Workspace:FindFirstChild("sidurgu")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			for i, questId in ipairs(voidChapters) do
				local s = getQuestState(questId)
				local def = QuestConfig.Quests[questId]
				local unlocked = i == 1 or getQuestState(voidChapters[i - 1]).completed
				-- A chapter he can hand out, or one waiting to be turned in to him.
				if unlocked and not s.active and not s.completed then
					return true
				end
				if s.active and def and def.TurnIn and (s.progress or 0) >= def.MaxProgress - 1 then
					return true
				end
			end
			return false
		end,
	},
	{
		key = "oniTrainer",
		hrpPath = function()
			local m = Workspace:FindFirstChild("oniTrainer")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return trainerHasSomething("Fists", "Shackles")
		end,
	},
	{
		key = "monkTrainer",
		hrpPath = function()
			local m = Workspace:FindFirstChild("monkTrainer")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return trainerHasSomething("Fists", "Caestus")
		end,
	},
	{
		key = "vermTrainer",
		hrpPath = function()
			local m = Workspace:FindFirstChild("Swordsmaster")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return trainerHasSomething("Katana", "Vermillion")
		end,
	},
	{
		key = "excaliburTrainer",
		hrpPath = function()
			local m = Workspace:FindFirstChild("Jeanne")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return trainerHasSomething("Sword", "Excalibur")
		end,
	},
	{
		key = "dslayerTrainer",
		hrpPath = function()
			local m = Workspace:FindFirstChild("guts")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return trainerHasSomething("Greatsword", "Dragon Slayer")
		end,
	},
	{
		key = "tantoTrainer",
		hrpPath = function()
			local m = Workspace:FindFirstChild("yue")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return trainerHasSomething("Dagger", "Tanto")
		end,
	},
	{
		key = "guandaoTrainer",
		hrpPath = function()
			local m = Workspace:FindFirstChild("Xin")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			return trainerHasSomething("Guandao", "Guandao")
		end,
	},
	{
		key = "aelana",
		hrpPath = function()
			local folder = Workspace:FindFirstChild("bossNPCs")
			local m = folder
				and folder:FindFirstChild("aegir")
				and folder.aegir:FindFirstChild("aegirBoss")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			local s = getQuestState("Lineage_Aegir")
			return s.race == "Aegir"
				and s.hasLevel25 == true
				and not s.completed
				and (not s.active or s.progress == 1)
		end,
	},
	{
		key = "arcLineage",
		hrpPath = function()
			local folder = Workspace:FindFirstChild("bossNPCs")
			local m = folder
				and folder:FindFirstChild("ancestor")
				and folder.ancestor:FindFirstChild("arcBossFight")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			local folder = Workspace:FindFirstChild("bossNPCs")
			local m = folder
				and folder:FindFirstChild("ancestor")
				and folder.ancestor:FindFirstChild("arcBossFight")
			if m and m:GetAttribute("HiddenForBoss") then
				return false
			end
			local s = getQuestState("Lineage_Ancestor")
			return s.race == "Ancestor" and s.hasLevel25 == true and not s.completed
		end,
	},
	{
		key = "mawLineage",
		hrpPath = function()
			local folder = Workspace:FindFirstChild("bossNPCs")
			local m = folder
				and folder:FindFirstChild("maw")
				and folder.maw:FindFirstChild("mawQuestGiver")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			local s = getQuestState("Lineage_Maw")
			return s.race == "Maw" and s.hasLevel25 == true and not s.active and not s.completed
		end,
	},
	{
		key = "seerLineage",
		hrpPath = function()
			local folder = Workspace:FindFirstChild("bossNPCs")
			local m = folder
				and folder:FindFirstChild("seer")
				and folder.seer:FindFirstChild("seerBoss")
			return m and m:FindFirstChild("HumanoidRootPart")
		end,
		isAvailable = function()
			local s = getQuestState("Lineage_Seer")
			return s.race == "Seer"
				and s.hasLevel25 == true
				and not s.completed
				and (not s.active or s.progress == 1)
		end,
	},
}

-- Re-evaluates availability for all registered icons and hides any that are
-- no longer available. Heartbeat handles showing when back in range.
function reEvalAll()
	refreshQuestStates()
	for _, def in ipairs(npcDefs) do
		local entry = npcIcons[def.key]
		if not entry or not entry.adornee or not entry.adornee.Parent then
			local part = def.hrpPath()
			if part then
				registerIcon(def.key, part)
				entry = npcIcons[def.key]
			end
		end
		if not entry then
			continue
		end
		local ok, result = pcall(def.isAvailable)
		local available = ok and result or false
		entry.available = available
		if not available then
			setShown(def.key, false)
		end
	end
	if trackedId and not activeMarker then
		updateTracker()
	end
end

task.spawn(function()
	while true do
		task.wait(2)
		reEvalAll()
	end
end)

TrackToggleBtn.MouseButton1Click:Connect(function()
	if not selectedId then
		return
	end

	if trackedId == selectedId then
		-- Untracking clears the tracker. It does not pick another quest: the player chose
		-- to follow nothing.
		trackedId = nil
		QuestActionRemote:FireServer("Track", nil)
	else
		trackedId = selectedId
		trackerMinimised = false
		MinimiseBtn.Text = "-"
		QuestActionRemote:FireServer("Track", selectedId)
	end

	updateTracker()
	rebuildQuestList()

	if selectedId then
		TrackToggleBtn.Text = (trackedId == selectedId) and "Untrack" or "Track"
	end
end)

AbandonBtn.MouseButton1Click:Connect(function()
	if not selectedId then
		return
	end
	local def = activeQuests[selectedId] and activeQuests[selectedId].Data
	if def and def.ClassQuest then
		return
	end
	QuestActionRemote:FireServer("Abandon", selectedId)
end)

MinimiseBtn.MouseButton1Click:Connect(function()
	trackerMinimised = not trackerMinimised
	updateTracker()
	MinimiseBtn.Text = trackerMinimised and "+" or "-"
end)

local CloseTitlePanelBindable =
	game:GetService("ReplicatedStorage"):WaitForChild("remotes"):WaitForChild("CloseTitlePanel")
JournalCloseBtn.MouseButton1Click:Connect(function()
	setJournalOpen(false)
	-- Also close the Titles panel, which has no close button of its own.
	CloseTitlePanelBindable:Fire()
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.J then
		setJournalOpen(not journalOpen)
	end
end)

-- The Liturgy display button also opens the journal.
task.spawn(function()
	local masteryGui = PlayerGui:WaitForChild("LiturgyDisplay", 20)
	if masteryGui then
		local displayBtn = masteryGui:WaitForChild("ImageButton", 20)
		if displayBtn then
			displayBtn.MouseButton1Click:Connect(function()
				setJournalOpen(not journalOpen)
			end)
		end
	end
end)

QuestUpdateRemote.OnClientEvent:Connect(function(action, payload)
	if action == "New" then
		if not payload then
			return
		end
		activeQuests[payload.Id] =
			{ Data = questDef(payload.Id, payload.Data), Progress = payload.Progress or 0 }
		if journalOpen then
			rebuildQuestList()
		end
		-- Hide the quest giver's icon at once.
		reEvalAll()
	elseif action == "Tracked" then
		if payload then
			trackedId = payload.Id
			if activeQuests[payload.Id] then
				activeQuests[payload.Id].Progress = payload.Progress or 0
			end
		else
			trackedId = nil
		end
		updateTracker()
		if journalOpen then
			rebuildQuestList()
		end
	elseif action == "Update" then
		if not payload or not payload.Id then
			return
		end
		if activeQuests[payload.Id] then
			activeQuests[payload.Id].Progress = payload.Progress
			if payload.Data and payload.Data.TargetPartName then
				activeQuests[payload.Id].Data.TargetPartName = payload.Data.TargetPartName
			end
		end
		if trackedId == payload.Id then
			updateTracker()
		end
		if journalOpen and selectedId == payload.Id then
			selectQuestInJournal(payload.Id)
		end
	elseif action == "Complete" then
		if not payload or not payload.Id then
			return
		end

		local completedEntry = activeQuests[payload.Id]
		local questName = completedEntry and completedEntry.Data.Title or "Quest Complete"
		local liturgyReward = completedEntry and completedEntry.Data.LiturgyReward or 0
		local shardReward = completedEntry and completedEntry.Data.ShardReward or 0

		activeQuests[payload.Id] = nil

		if trackedId == payload.Id then
			trackedId = nil
			destroyMarker()
		end
		if selectedId == payload.Id then
			selectedId = nil
			refreshDetailVisible()
		end

		updateTracker()
		if journalOpen then
			rebuildQuestList()
		end

		queueCompleteUI(questName, liturgyReward, shardReward)

		-- Check again after a short wait, so a repeatable quest can become available again.
		task.delay(0.5, reEvalAll)
	elseif action == "Abandoned" then
		if not payload or not payload.Id then
			return
		end
		activeQuests[payload.Id] = nil
		if trackedId == payload.Id then
			trackedId = nil
			destroyMarker()
		end
		if selectedId == payload.Id then
			selectedId = nil
		end
		updateTracker()
		if journalOpen then
			rebuildQuestList()
		end
		refreshDetailVisible()
		task.delay(0.5, reEvalAll)
	elseif action == "ListUpdate" then
		if not payload then
			return
		end
		activeQuests = {}
		for _, entry in ipairs(payload) do
			activeQuests[entry.Id] =
				{ Data = questDef(entry.Id, entry.Data), Progress = entry.Progress or 0 }
		end
		if selectedId and not activeQuests[selectedId] then
			selectedId = nil
		end
		if journalOpen then
			rebuildQuestList()
		end
		refreshDetailVisible()
		updateTracker()
		reEvalAll()
	elseif action == "ClassQuestUnlocked" then
		if not payload then
			return
		end
		queueBanner(payload.Id, payload.Data)
	elseif action == "InsufficientFunds" then
		if payload then
			warn(`[QuestClient] Not enough Liturgy: {payload.Required} needed.`)
		end
	end
end)

JournalFrame:GetAttributeChangedSignal("Tab"):Connect(refreshDetailVisible)
Settings.OnHudChanged("Tracker", function()
	updateTracker()
end)

TrackerFrame.Visible = false
JournalFrame.Visible = false
QuestDetailFrame.Visible = false
ClassQuestBanner.Visible = false
EmptyLabel.Visible = false
CompleteFrame.Visible = false

-- Quest sites: a place where a step is done by hand, such as laying the crests at the
-- Kensei stone. Each site's prompt lives on a part only this client has, and shows only
-- while one of the player's quests waits on it. The server checks the rest.
local QuestSiteRemote = ReplicatedStorage.QuestSystem:WaitForChild("QuestSite")
local siteParts = {}

local function siteFlare(position)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 1
	part.Position = position + Vector3.new(0, 3, 0)
	part.Parent = Workspace
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 196, 120)
	light.Range = 22
	light.Brightness = 4
	light.Parent = part
	TweenService:Create(light, TweenInfo.new(4), { Brightness = 0 }):Play()
	game:GetService("Debris"):AddItem(part, 4.5)
end

local function refreshSites()
	local waiting = {}
	for _, entry in pairs(activeQuests) do
		local events = entry.Data.StepEvents
		local event = events and events[entry.Progress]
		if type(event) == "string" and string.sub(event, 1, 5) == "Site:" then
			waiting[string.sub(event, 6)] = true
		end
	end
	for siteId, site in pairs(QuestConfig.Sites) do
		local sitePosition = QuestConfig.SitePosition(siteId)
		local part = siteParts[siteId]
		if waiting[siteId] and not part then
			part = Instance.new("Part")
			part.Name = "QuestSite_" .. siteId
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.Transparency = 1
			part.Size = Vector3.new(1, 1, 1)
			part.Position = sitePosition + Vector3.new(0, 2, 0)
			part.Parent = Workspace
			-- A faint gold glow on the ground shows where to stand.
			local glow = Instance.new("Part")
			glow.Name = "Glow"
			glow.Anchored = true
			glow.CanCollide = false
			glow.CanQuery = false
			glow.CastShadow = false
			glow.Shape = Enum.PartType.Cylinder
			glow.Size = Vector3.new(0.1, 4, 4)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { part, Player.Character }
			local hit = Workspace:Raycast(
				sitePosition + Vector3.new(0, 5, 0),
				Vector3.new(0, -20, 0),
				params
			)
			local ground = if hit then hit.Position else sitePosition
			glow.CFrame = CFrame.new(ground + Vector3.new(0, 0.05, 0))
				* CFrame.Angles(0, 0, math.rad(90))
			glow.Color = Color3.fromRGB(200, 180, 120)
			glow.Material = Enum.Material.Neon
			glow.Transparency = 0.88
			glow.Parent = part
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 220, 160)
			light.Range = 8
			light.Brightness = 0.8
			light.Parent = part
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = site.Action
			prompt.ObjectText = site.Object
			prompt.HoldDuration = 0.6
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			prompt.Triggered:Connect(function()
				QuestSiteRemote:FireServer(siteId)
				if site.Night and Lighting:GetAttribute("IsNight") then
					siteFlare(sitePosition)
				end
			end)
			siteParts[siteId] = part
		elseif not waiting[siteId] and part then
			part:Destroy()
			siteParts[siteId] = nil
		end
	end
end

-- After the main handler has applied the update.
QuestUpdateRemote.OnClientEvent:Connect(function()
	task.defer(refreshSites)
end)

local QuestReadyRemote = ReplicatedStorage:WaitForChild("QuestSystem"):WaitForChild("QuestReady")
QuestReadyRemote:FireServer()

-- Register the NPC icons after a short wait, so the world and the data can load.
task.spawn(function()
	task.wait(1.5)
	for _, def in ipairs(npcDefs) do
		local part = def.hrpPath()
		if part then
			registerIcon(def.key, part)
		end
	end
	reEvalAll()
end)
