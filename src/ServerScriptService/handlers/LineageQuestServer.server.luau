-- SPDX-License-Identifier: MIT
--
-- The server side of the four Legendary Race Lineage quests (Lineage_Aegir,
-- Lineage_Ancestor, Lineage_Maw, Lineage_Seer): prepares the quest NPCs in
-- Workspace.bossNPCs, places their StoryMarkers, registers their four StoryBosses, and
-- handles the LineageEvent remote for cache delivery, lore progression, and boss
-- challenges started from dialogue.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local QuestManager = require(ServerScriptService.modules.QuestServer)
local DataManager = require(ServerScriptService.modules.dataManager)
local StoryBoss = require(ServerScriptService.modules.StoryBoss)
local VoidVisuals = require(ServerScriptService.modules.VoidVisuals)
local WorldAnchors = require(ReplicatedStorage.modules.WorldAnchors)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local PrimalOfferingAsset = require(ServerScriptService.modules.PrimalOfferingAsset)

-- Ensure the physical Primal Offering tool model is available in ServerStorage.Equipment
PrimalOfferingAsset.GetOrCreate()

local questSystem = ReplicatedStorage:WaitForChild("QuestSystem")
local lineageRemote = questSystem:FindFirstChild("LineageEvent")
if not lineageRemote then
	lineageRemote = Instance.new("RemoteEvent")
	lineageRemote.Name = "LineageEvent"
	lineageRemote.Parent = questSystem
end

local markers = Workspace:FindFirstChild("StoryMarkers")
if not markers then
	markers = Instance.new("Folder")
	markers.Name = "StoryMarkers"
	markers.Parent = Workspace
end

local function makeMarker(name: string, position: Vector3)
	local existing = markers:FindFirstChild(name)
	if existing and existing:IsA("BasePart") then
		existing.Position = position
		return
	end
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

local function weldUnweldedAccessories(model: Model)
	local head = model:FindFirstChild("Head")
	local torso = model:FindFirstChild("Torso") or model:FindFirstChild("HumanoidRootPart")
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			local isCore = desc.Name == "Head"
				or desc.Name == "Torso"
				or desc.Name == "HumanoidRootPart"
				or desc.Name == "Left Arm"
				or desc.Name == "Right Arm"
				or desc.Name == "Left Leg"
				or desc.Name == "Right Leg"

			if not isCore then
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CanTouch = false
				desc.Massless = true

				local hasWeld = false
				for _, joint in ipairs(model:GetDescendants()) do
					if
						(joint:IsA("Weld") or joint:IsA("WeldConstraint") or joint:IsA("Motor6D"))
						and (joint.Part0 == desc or joint.Part1 == desc)
					then
						hasWeld = true
						break
					end
				end
				if not hasWeld then
					local isHeadItem = desc:FindFirstAncestorOfClass("Accessory")
						or desc.Name:lower():find("hair")
						or desc.Name:lower():find("face")
						or desc.Name:lower():find("head")
					local target = (isHeadItem and head) or torso
					if target and target:IsA("BasePart") then
						local weld = Instance.new("WeldConstraint")
						weld.Name = desc.Name .. "WeldConstraint"
						weld.Part0 = target
						weld.Part1 = desc
						weld.Parent = desc
					end
				end
			end
		end
	end
end

local function setupNpc(
	model: Model?,
	key: string,
	objectText: string,
	actionText: string,
	idleId: string?,
	markerName: string?
): BasePart?
	if not model then
		return nil
	end
	weldUnweldedAccessories(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	root.Anchored = true

	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		local animator = hum:FindFirstChildOfClass("Animator")
		if idleId and idleId ~= "" then
			animator = animator or Instance.new("Animator", hum)
			local anim = Instance.new("Animation")
			anim.AnimationId = idleId
			local ok, track = pcall(function()
				return animator:LoadAnimation(anim)
			end)
			anim:Destroy()
			if ok and track then
				track.Looped = true
				track.Priority = Enum.AnimationPriority.Action
				track:Play()
			end
		else
			local animateScript = model:FindFirstChild("Animate")
			if
				animateScript
				and (animateScript:IsA("Script") or animateScript:IsA("LocalScript"))
			then
				animateScript.Enabled = false
			end
			if animator then
				for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
					track:Stop(0)
				end
				animator.AnimationPlayed:Connect(function(track)
					track:Stop(0)
				end)
			end
			hum.AnimationPlayed:Connect(function(track)
				track:Stop(0)
			end)
		end
	end

	local prompt = root:FindFirstChild("LineagePrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LineagePrompt"
		prompt.ActionText = actionText
		prompt.ObjectText = objectText
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("LineageNpc", key)
		prompt.Parent = root
	end

	if markerName then
		makeMarker(markerName, root.Position + Vector3.new(0, 3, 0))
	end
	return root
end

local bossNPCs = Workspace:WaitForChild("bossNPCs", 15)
local aelanaNpc = bossNPCs
	and bossNPCs:FindFirstChild("aegir")
	and bossNPCs.aegir:FindFirstChild("aegirBoss")
local arcNpc = bossNPCs
	and bossNPCs:FindFirstChild("ancestor")
	and bossNPCs.ancestor:FindFirstChild("arcBossFight")
local mawNpc = bossNPCs
	and bossNPCs:FindFirstChild("maw")
	and bossNPCs.maw:FindFirstChild("mawQuestGiver")
local seerNpc = bossNPCs
	and bossNPCs:FindFirstChild("seer")
	and bossNPCs.seer:FindFirstChild("seerBoss")

local aelanaRoot =
	setupNpc(aelanaNpc, "Aelana", "Aelana", "Speak", "rbxassetid://12074709199", "AelanaMarker")
local arcRoot = setupNpc(arcNpc, "Arc", "Arc", "Speak", "rbxassetid://96039324012000", nil)
local _mawRoot = setupNpc(mawNpc, "MawGiver", "Hollow Ascetic", "Speak", nil, "MawGiverMarker")
local seerRoot = setupNpc(seerNpc, "SeerMaster", "Master Lindamea", "Speak", nil, "SeerNpcMarker")

-- Hides the static Arc NPC in Workspace while her boss counterpart is active in the same
-- arena, and restores her once the boss model is gone, without altering her transparency.
local arcOriginalCFrame = arcNpc and arcNpc:GetPivot() or nil
local arcSavedParts: { [Instance]: { CanCollide: boolean, CanQuery: boolean } } = {}
local arcSavedEnabled: { [Instance]: boolean } = {}

local function recordArcVisuals(npc: Model)
	if not arcOriginalCFrame then
		arcOriginalCFrame = npc:GetPivot()
	end
	for _, desc in ipairs(npc:GetDescendants()) do
		if desc:IsA("BasePart") then
			if not arcSavedParts[desc] then
				arcSavedParts[desc] = {
					CanCollide = desc.CanCollide,
					CanQuery = desc.CanQuery,
				}
			end
		elseif
			desc:IsA("ParticleEmitter")
			or desc:IsA("Beam")
			or desc:IsA("Light")
			or desc:IsA("BillboardGui")
		then
			if arcSavedEnabled[desc] == nil then
				arcSavedEnabled[desc] = desc.Enabled
			end
		end
	end
end

if arcNpc then
	arcNpc:SetAttribute("NoTransparencyChange", true)
	recordArcVisuals(arcNpc)
end

local function resolveArcNpc(): Model?
	if arcNpc and arcNpc.Parent then
		return arcNpc
	end
	local folder = Workspace:FindFirstChild("bossNPCs")
	if not folder then
		folder = Workspace:WaitForChild("bossNPCs", 3)
	end
	local ancestor = folder
		and (folder:FindFirstChild("ancestor") or folder:WaitForChild("ancestor", 3))
	local npc = ancestor
		and (ancestor:FindFirstChild("arcBossFight") or ancestor:WaitForChild("arcBossFight", 3))
	if npc and npc:IsA("Model") then
		arcNpc = npc
		arcNpc:SetAttribute("NoTransparencyChange", true)
		if not arcRoot then
			arcRoot = setupNpc(arcNpc, "Arc", "Arc", "Speak", "rbxassetid://96039324012000", nil)
		end
		recordArcVisuals(npc)
	end
	return arcNpc
end

local function setArcNpcHidden(hidden: boolean)
	local npc = resolveArcNpc()
	if not npc then
		return
	end
	recordArcVisuals(npc)
	if not arcOriginalCFrame then
		return
	end

	npc:SetAttribute("HiddenForBoss", if hidden then true else nil)
	for _, desc in ipairs(npc:GetDescendants()) do
		if desc:IsA("ProximityPrompt") then
			desc.Enabled = not hidden
		end
	end
	for part, saved in pairs(arcSavedParts) do
		if part.Parent then
			part.CanCollide = if hidden then false else saved.CanCollide
			part.CanQuery = if hidden then false else saved.CanQuery
		end
	end
	for fx, enabled in pairs(arcSavedEnabled) do
		if fx.Parent then
			(fx :: any).Enabled = if hidden then false else enabled
		end
	end

	local arcAltar = Workspace:FindFirstChild("ArcAltar")
	if arcAltar then
		for _, desc in ipairs(arcAltar:GetDescendants()) do
			if desc:IsA("ProximityPrompt") then
				desc.Enabled = not hidden
			end
		end
	end

	if hidden then
		npc:PivotTo(arcOriginalCFrame - Vector3.new(0, 300, 0))
	else
		npc:PivotTo(arcOriginalCFrame)
	end
end

---------------------------------------------------------------------------------------
-- StoryBoss registrations for the four Lineage bosses.
---------------------------------------------------------------------------------------

local skyWhite = Color3.fromRGB(225, 240, 255)
local bloodCrimson = Color3.fromRGB(215, 22, 48)
local mawViolet = Color3.fromRGB(150, 65, 235)
local seerCyan = Color3.fromRGB(95, 205, 255)

-- 1. Aelana, the Winged Aegir (Lineage_Aegir).
StoryBoss.Register({
	QuestId = "Lineage_Aegir",
	Step = 2,
	Event = "AelanaBoss",
	AltarOnly = true,
	LeaderOnlyCredit = true,
	Mob = "aegirBoss",
	Name = "Aelana",
	HealthMult = 1,
	Arena = WorldAnchors.Position("Story", "AelanaArena", Vector3.new(-1496.6, 468.7, 1113.4)),
	Color = skyWhite,
	RiseTitle = "Aelana, Wing of the Torn Sky",
	FallTitle = "The Sky Remembers...",
	Music = "rbxassetid://130958982673184",
	Dress = function(model: Model)
		local highlight = Instance.new("Highlight")
		highlight.Name = "AelanaHighlight"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillColor = Color3.fromRGB(210, 230, 255)
		highlight.FillTransparency = 0.85
		highlight.OutlineColor = skyWhite
		highlight.Parent = model
	end,
	Replay = {
		Altar = "AelanaAltar",
		AltarPosition = Vector3.new(-1474.9, 468.7, 1095.3),
		ActionText = "Call Aelana",
		ObjectText = "Skybreaker Ritual Stone",
		Teleport = true,
		Unlocked = function(player)
			return StoryBoss.QuestDone(player, "Lineage_Aegir")
		end,
		LockedHint = "Only one who has spoken with Aelana may call her to the peak.",
		Liturgy = 1400,
		Shards = 12,
	},
})

-- 2. Arcueid, the True Ancestor (Lineage_Ancestor).
local arcBossHandle = StoryBoss.Register({
	QuestId = "Lineage_Ancestor",
	Step = 0,
	Event = "ArcBoss",
	AltarOnly = true,
	LeaderOnlyCredit = true,
	Mob = "arcBossFight",
	Name = "Arcueid",
	HealthMult = 1,
	Arena = WorldAnchors.Position("Story", "ArcArena", Vector3.new(203, 496.5, -4183)),
	Color = bloodCrimson,
	RiseTitle = "Arcueid, the True Ancestor",
	FallTitle = "The Record-Keeper Smiles",
	Music = "rbxassetid://77022084664871",
	Dress = function(model: Model)
		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("ProximityPrompt") then
				desc.Enabled = false
				desc:Destroy()
			end
		end

		model:SetAttribute("NoTransparencyChange", true)

		local highlight = Instance.new("Highlight")
		highlight.Name = "ArcHighlight"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillColor = Color3.fromRGB(50, 6, 12)
		highlight.FillTransparency = 0.85
		highlight.OutlineColor = bloodCrimson
		highlight.Parent = model

		local head = model:FindFirstChild("Head")
		if head then
			local light = Instance.new("PointLight")
			light.Color = bloodCrimson
			light.Brightness = 1.8
			light.Range = 14
			light.Parent = head
		end
	end,
	OnFightStart = function(model: Model?)
		if model then
			for _, desc in ipairs(model:GetDescendants()) do
				if desc:IsA("ProximityPrompt") then
					desc.Enabled = false
					desc:Destroy()
				end
			end
		end
		setArcNpcHidden(true)
	end,
	OnFightEnd = function()
		setArcNpcHidden(false)
	end,
	Replay = {
		Altar = "ArcAltar",
		AltarPosition = if arcOriginalCFrame
			then arcOriginalCFrame.Position
			else Vector3.new(202.8, 499.5, -4183.2),
		NoAltar = true,
		Teleport = true,
		Unlocked = function(player)
			return StoryBoss.QuestDone(player, "Lineage_Ancestor")
		end,
		LockedHint = "Arcueid only tests True Ancestors who have mastered a weapon.",
		Liturgy = 1800,
		Shards = 16,
	},
})

-- 3. THE PRIMAL MAW (Lineage_Maw).
StoryBoss.Register({
	QuestId = "Lineage_Maw",
	Step = 3,
	Event = "PrimalMaw",
	AltarOnly = true,
	LeaderOnlyCredit = true,
	Mob = "primalMawBoss",
	Name = "THE PRIMAL MAW",
	HealthMult = 1,
	Arena = WorldAnchors.Position("Story", "PrimalMawArena", Vector3.new(679.2, 234.7, 1018.1)),
	Color = mawViolet,
	RiseTitle = "THE PRIMAL MAW",
	FallTitle = "The First Hunger Subsides",
	BannerStyle = "Void",
	Music = "rbxassetid://135133053318115",
	Dress = function(model: Model)
		model:SetAttribute("Voidtouched", true)
		VoidVisuals.Highlight(model, "Voidtouched", 0.5)
	end,
	BeforeChallenge = function(player: Player)
		QuestManager.SyncMawQuest(player)
		if
			not DataManager.IsQuestActive(player, "Lineage_Maw")
			and not StoryBoss.QuestDone(player, "Lineage_Maw")
		then
			local stats = player:FindFirstChild("PlayerStats")
			local raceVal = stats and stats:FindFirstChild("Race")
			local isMaw = raceVal and raceVal:IsA("StringValue") and raceVal.Value == "Maw"
			local count = QuestManager.GetPrimalOfferingCount(player)
			if isMaw and count >= 3 then
				local hasLvl25 = false
				local weaponData = stats and stats:FindFirstChild("WeaponData")
				if weaponData then
					for _, wFolder in ipairs(weaponData:GetChildren()) do
						local lvl = wFolder:FindFirstChild("Level")
						if lvl and lvl:IsA("IntValue") and lvl.Value >= 25 then
							hasLvl25 = true
							break
						end
					end
				end
				if hasLvl25 then
					QuestManager.AssignQuest(player, "Lineage_Maw")
				end
			end
		end
	end,
	Replay = {
		Altar = "PrimalMawAltar",
		AltarPosition = Vector3.new(652.4, 234.0, 1012.2),
		ActionText = "Perform Ritual",
		ObjectText = "Altar of the Primal Maw",
		Teleport = true,
		Unlocked = function(player)
			return StoryBoss.QuestDone(player, "Lineage_Maw")
		end,
		LockedHint = "The altar demands three offerings and the blood of the Maw.",
		Liturgy = 1400,
		Shards = 12,
	},
})

-- 4. Master Lindamea, the Blind Kensei (Lineage_Seer).
local seerBossHandle = StoryBoss.Register({
	QuestId = "Lineage_Seer",
	Step = 1,
	Event = "SeerBoss",
	AltarOnly = true,
	LeaderOnlyCredit = true,
	Mob = "seerBoss",
	Name = "Master Lindamea",
	HealthMult = 1,
	Arena = WorldAnchors.Position("Story", "SeerArena", Vector3.new(2688, 145.4, -2669)),
	Color = seerCyan,
	RiseTitle = "Master Lindamea, the Blind Kensei",
	FallTitle = "The Unseen Edge Is Yours",
	Music = "rbxassetid://110829000647012",
	Dress = function(model: Model)
		local highlight = Instance.new("Highlight")
		highlight.Name = "SeerBossHighlight"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillColor = Color3.fromRGB(16, 32, 48)
		highlight.FillTransparency = 0.85
		highlight.OutlineColor = seerCyan
		highlight.Parent = model
	end,
	Replay = {
		Altar = "SeerAltar",
		AltarPosition = if seerRoot
			then seerRoot.Position
			else Vector3.new(-1671.8, 322.6, -1021.3),
		NoAltar = true,
		Teleport = true,
		Unlocked = function(player)
			return StoryBoss.QuestDone(player, "Lineage_Seer")
		end,
		LockedHint = "Seek the Kensei Master after dark once you have sealed the Rift Cache.",
		Liturgy = 1400,
		Shards = 12,
	},
})

---------------------------------------------------------------------------------------
-- Dialogue actions from the client.
---------------------------------------------------------------------------------------

local function playerNear(player: Player, part: BasePart?, maxDist: number): boolean
	if not part then
		return false
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root ~= nil and ((root :: BasePart).Position - part.Position).Magnitude <= maxDist
end

lineageRemote.OnServerEvent:Connect(function(player: Player, action: unknown)
	if type(action) ~= "string" then
		return
	end

	if action == "TurnInAelanaCache" then
		if not playerNear(player, aelanaRoot, 20) then
			return
		end
		if QuestManager.GetStep(player, "Lineage_Aegir") ~= 0 then
			return
		end
		if _G.ConsumeRiftCache then
			_G.ConsumeRiftCache(player, aelanaRoot and aelanaRoot.Position)
		end
	elseif action == "FinishAelanaLore" then
		if not playerNear(player, aelanaRoot, 20) then
			return
		end
		if QuestManager.GetStep(player, "Lineage_Aegir") == 1 then
			QuestManager.Signal(player, "AelanaLoreSpoken")
		end
	elseif action == "ChallengeArc" then
		local originPos = arcOriginalCFrame and arcOriginalCFrame.Position
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or not originPos or (root.Position - originPos).Magnitude > 22 then
			return
		end
		if
			QuestManager.GetStep(player, "Lineage_Ancestor") == nil
			and not StoryBoss.QuestDone(player, "Lineage_Ancestor")
		then
			QuestManager.AssignQuest(player, "Lineage_Ancestor")
		end
		if arcBossHandle and arcBossHandle.Challenge then
			arcBossHandle.Challenge(player)
		end
	elseif action == "ChallengeSeer" then
		if not playerNear(player, seerRoot, 20) then
			return
		end
		if not WorldEvents.IsNight() then
			WorldEvents.Announce(
				"Master Lindamea",
				"The sun is still up. Return to me after nightfall.",
				seerCyan,
				{ player }
			)
			return
		end
		if seerBossHandle and seerBossHandle.Challenge then
			seerBossHandle.Challenge(player)
		end
	end
end)
