-- SPDX-License-Identifier: MIT
--
-- The world side of the side questlines (QuestConfig FortDusk2, AshenCrests,
-- WoundHeart, Lamplighter, and their dailies): the quest marker parts, the Fallen
-- Castellan at Fort Dusk (a StoryBoss), and the QuestSite remote that the client's site
-- prompts fire. Yuna's grave is the wooden cross already in the place. Kill steps come from MobAI and BossAI
-- ("Kill:<mob>"), and lore steps from LoreService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local QuestConfig = require(ReplicatedStorage.QuestSystem.QuestConfig)
local QuestManager = require(ServerScriptService.modules.QuestServer)
local StoryBoss = require(ServerScriptService.modules.StoryBoss)
local WorldAnchors = require(ReplicatedStorage.modules.WorldAnchors)

-- The anchor parts are for Studio only.
WorldAnchors.HideAll()

local gold = Color3.fromRGB(200, 180, 120)
local castellanArena =
	WorldAnchors.Position("Story", "CastellanArena", Vector3.new(-1686, 101, -89))

---------------------------------------------------------------------------------------
-- Quest markers.
---------------------------------------------------------------------------------------

local markers = Workspace:FindFirstChild("StoryMarkers")
if not markers then
	markers = Instance.new("Folder")
	markers.Name = "StoryMarkers"
	markers.Parent = Workspace
end

local function marker(name: string, position: Vector3)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.Position = position
	part.Parent = markers
end

-- The position of an NPC model, or of a part on a path from Workspace.
local function pathPosition(path: { string }): Vector3?
	local node: Instance = Workspace
	for _, name in ipairs(path) do
		local child = node:FindFirstChild(name)
		if not child then
			warn(`[SideStoryServer] Nothing at {table.concat(path, ".")}.`)
			return nil
		end
		node = child
	end
	if node:IsA("Model") then
		return node:GetPivot().Position
	elseif node:IsA("BasePart") then
		return node.Position
	end
	return nil
end

local npcMarkers = {
	KaruMarker = { "KnightQuest" },
	TremblingSamuraiMarker = { "Samurai3" },
	SaruMarker = { "DialoguePrompts", "QuestPrompts", "LanternQuest", "PromptPart" },
}
for name, path in pairs(npcMarkers) do
	local position = pathPosition(path)
	if position then
		marker(name, position + Vector3.new(0, 3, 0))
	end
end
marker("CastellanMarker", StoryBoss.Ground(castellanArena) + Vector3.new(0, 3, 0))
marker("KenseiStoneMarker", QuestConfig.SitePosition("KenseiStone") + Vector3.new(0, 3, 0))
marker("YunaGraveMarker", QuestConfig.SitePosition("YunaGrave") + Vector3.new(0, 3, 0))
marker(
	"StoneGolemMarker",
	WorldAnchors.Position("Story", "StoneGolems", Vector3.new(2050, 136, -3137))
)
marker(
	"AmalgamMarker",
	WorldAnchors.Position("Story", "AmalgamGolem", Vector3.new(1857, 143, -3690))
)

---------------------------------------------------------------------------------------
-- The Fallen Castellan.
---------------------------------------------------------------------------------------

-- A pale gold outline and a cold light: what is left of the Order's oath.
local function dressCastellan(model: Model)
	local highlight = Instance.new("Highlight")
	highlight.Name = "CastellanHighlight"
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = Color3.fromRGB(30, 26, 20)
	highlight.FillTransparency = 0.9
	highlight.OutlineColor = gold
	highlight.Parent = model

	local head = model:FindFirstChild("Head")
	if head then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(220, 210, 170)
		light.Brightness = 1.5
		light.Range = 12
		light.Parent = head
	end
end

StoryBoss.Register({
	QuestId = "FortDusk2",
	Step = 1,
	Event = "FallenCastellan",
	Mob = "MasterKnight",
	Name = "Castellan Hadrien",
	HealthMult = 2.4,
	Arena = castellanArena,
	Color = gold,
	RiseTitle = "The Castellan Holds the Gate",
	RiseBody = "Castellan Hadrien still keeps his watch.",
	FallTitle = "The Watch Is Ended",
	FallBody = "Bring his sigil to Karu.",
	Music = "rbxassetid://85131327549558", -- CROW'SCLAW, "Premonition".
	Dress = dressCastellan,
	Replay = {
		Altar = "CastellanAltar",
		AltarPosition = castellanArena + Vector3.new(16, 0, 12),
		Unlocked = function(player)
			return StoryBoss.QuestDone(player, "FortDusk2")
		end,
		LockedHint = "Karu has not told you what keeps this gate.",
		Liturgy = 800,
		Shards = 6,
	},
})

---------------------------------------------------------------------------------------
-- Quest sites.
---------------------------------------------------------------------------------------

local questSystem = ReplicatedStorage:WaitForChild("QuestSystem")
local siteRemote = questSystem:FindFirstChild("QuestSite")
if not siteRemote then
	siteRemote = Instance.new("RemoteEvent")
	siteRemote.Name = "QuestSite"
	siteRemote.Parent = questSystem
end

siteRemote.OnServerEvent:Connect(function(player, siteId)
	if type(siteId) ~= "string" then
		return
	end
	QuestManager.UseSite(player, siteId)
end)
