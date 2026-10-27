-- SPDX-License-Identifier: MIT
--
-- The Trial of the Mara (QuestConfig MaraTrial): once a player knows all three Shackles
-- skills, the Oni offers to show them what the lessons are for. They call him at the
-- altar beside his dojo, which sends them to his island arena, and he fights in his trial
-- form (MobConfig OniTrial) until he yields. After the first trial, the altar calls him
-- again for anyone who passed it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DataManager = require(ServerScriptService.modules.dataManager)
local QuestManager = require(ServerScriptService.modules.QuestServer)
local SkillConfig = require(ReplicatedStorage.modules.SkillConfig)
local StoryBoss = require(ServerScriptService.modules.StoryBoss)
local WorldAnchors = require(ReplicatedStorage.modules.WorldAnchors)

local questId = "MaraTrial"
local crimson = Color3.fromRGB(196, 46, 40)

local function knowsTheShackles(player: Player): boolean
	for _, skill in ipairs(SkillConfig.WeaponSkills.Shackles) do
		if not DataManager.HasSpell(player, skill) then
			return false
		end
	end
	return true
end

local function offerTrial(player: Player)
	if knowsTheShackles(player) and not StoryBoss.QuestDone(player, questId) then
		QuestManager.AssignQuest(player, questId)
	end
end

local function watch(player: Player)
	DataManager.YieldUntilLoaded(player)
	if not player.Parent then
		return
	end
	offerTrial(player)
	local stats = player:WaitForChild("PlayerStats", 30)
	local skills = stats and stats:WaitForChild("UnlockedSkills", 30)
	if skills then
		skills.ChildAdded:Connect(function()
			offerTrial(player)
		end)
	end
end

Players.PlayerAdded:Connect(watch)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(watch, player)
end

-- A red outline and a low ember glow: the Mara the Oni keeps chained.
local function dressOni(model: Model)
	local highlight = Instance.new("Highlight")
	highlight.Name = "MaraHighlight"
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = Color3.fromRGB(40, 8, 8)
	highlight.FillTransparency = 0.85
	highlight.OutlineColor = crimson
	highlight.Parent = model

	local torso = model:FindFirstChild("Torso")
	if torso then
		local light = Instance.new("PointLight")
		light.Color = crimson
		light.Brightness = 1.5
		light.Range = 14
		light.Parent = torso
	end
end

StoryBoss.Register({
	QuestId = questId,
	Step = 0,
	Event = "MaraTrial",
	AltarOnly = true,
	Mob = "OniTrial",
	Name = "The Oni",
	HealthMult = 1,
	Arena = WorldAnchors.Position("Story", "MaraArena", Vector3.new(2188, -78, 2150)),
	Color = crimson,
	RiseTitle = "Trial of the Mara",
	RiseBody = "Show me what the lessons were for.",
	FallTitle = "The Oni Yields",
	FallBody = "He kneels. The Mara is quiet, for now.",
	Music = "rbxassetid://87281298315472", -- CROW'SCLAW, "Necro Phantasia".
	Dress = dressOni,
	YieldAt = 0.1,
	Replay = {
		Altar = "MaraAltar",
		AltarPosition = Vector3.new(2210, -78, 2156),
		Unlocked = function(player)
			return StoryBoss.QuestDone(player, questId)
		end,
		LockedHint = "Learn all three lessons of the Shackles first.",
		Liturgy = 1200,
		Shards = 10,
		Teleport = true,
	},
})
