--!strict
-- SPDX-License-Identifier: MIT
--
-- BossHealthController: Drives StarterGui.BossHealthGUI.
-- Connects directly to the place-authored BossHealthGUI in StarterGui / PlayerGui,
-- leaving its styling, position, font, and layout untouched.
-- Displays ONLY for the player (or party members) challenging that specific boss fight.
-- Supports multi-phase bosses (e.g. Arcueid Phase 1 / Phase 2 titles).
-- Automatically hides cleanly when the player dies, respawns, moves out of range, or defeats the boss.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Engagement distances in studs
local ENGAGE_DISTANCE = 250
local DISENGAGE_DISTANCE = 320
local SCAN_INTERVAL = 0.5

-- Boss full names and multi-phase title lookup
type BossTitleInfo = {
	Phase1: string,
	Phase2: string?,
}

local BOSS_TITLES: { [string]: BossTitleInfo | string } = {
	arcBossFight = {
		Phase1 = "Arcueid, the first True Ancestor",
		Phase2 = "Arcueid, the Crimson Moon",
	},
	Arcueid = {
		Phase1 = "Arcueid, the first True Ancestor",
		Phase2 = "Arcueid, the Crimson Moon",
	},
	OniTrial = {
		Phase1 = "The Oni",
		Phase2 = "The Oni, Awakening of Mara",
	},
	["The Oni"] = {
		Phase1 = "The Oni",
		Phase2 = "The Oni, Awakening of Mara",
	},
	Caelis = "Hierophant Caelis",
	["Hierophant Caelis"] = "Hierophant Caelis",
	Castellan = "Castellan Hadrien",
	["Castellan Hadrien"] = "Castellan Hadrien",
	aegirBoss = "Aelana, Pale Blade",
	Aelana = "Aelana, Pale Blade",
	seerBoss = "Master Lindamea",
	["Master Lindamea"] = "Master Lindamea",
	primalMawBoss = "THE PRIMAL MAW",
	["THE PRIMAL MAW"] = "THE PRIMAL MAW",
}

-- References to active GUI elements
local activeGui: ScreenGui? = nil
local hpBackground: Frame? = nil
local bossNameLabel: TextLabel? = nil
local healthFillBar: GuiObject? = nil
local damageCatchupBar: GuiObject? = nil

-- Tracking state
local currentBoss: Model? = nil
local currentHumanoid: Humanoid? = nil
local currentPhase = 1
local activeBossConnections: { RBXScriptConnection } = {}
local isGuiVisible = false
local isDying = false
local lastDamageToken = 0

-- Show or hide the GUI reliably
local function setGuiVisible(visible: boolean)
	isGuiVisible = visible
	if activeGui then
		activeGui.Enabled = visible
	end
	if hpBackground then
		hpBackground.Visible = visible
	end
end

-- Clear current boss connections and state
local function clearBossTarget()
	for _, conn in ipairs(activeBossConnections) do
		conn:Disconnect()
	end
	table.clear(activeBossConnections)
	currentBoss = nil
	currentHumanoid = nil
	currentPhase = 1
	isDying = false
	setGuiVisible(false)
end

-- Checks if the local player is challenging this specific boss fight
-- (either solo or as part of a party).
local function isChallengingBoss(model: Model): boolean
	-- If player has DiedToBoss set, they are NOT actively challenging right now
	if player:GetAttribute("DiedToBoss") ~= nil then
		return false
	end

	local myUserIdStr = tostring(player.UserId)
	local challengersAttr = model:GetAttribute("Challengers")

	-- 1. If the boss explicitly lists challengers, verify local player is in the list
	if typeof(challengersAttr) == "string" and challengersAttr ~= "" then
		for id in string.gmatch(challengersAttr, "([^,]+)") do
			if id == myUserIdStr then
				return true
			end
		end
		return false
	end

	-- 2. Check if player has an active InBossFight attribute that matches this boss
	local inBoss = player:GetAttribute("InBossFight")
	if inBoss and typeof(inBoss) == "string" then
		local bTitle = model:GetAttribute("BossTitle")
		local bType = model:GetAttribute("BossType")
		local hum = model:FindFirstChildOfClass("Humanoid")
		local dispName = hum and hum.DisplayName
		if bTitle == inBoss or bType == inBoss or model.Name == inBoss or dispName == inBoss then
			return true
		end
	end

	return false
end

-- Resolve boss full name according to type, identity, and active phase
local function resolveBossFullName(model: Model, humanoid: Humanoid, phase: number): string
	local bossType = model:GetAttribute("BossType") :: string?
	local bossTitleAttr = model:GetAttribute("BossTitle") :: string?
	local modelName = model.Name
	local displayName = humanoid.DisplayName

	-- Check explicit Arcueid identifiers
	local isArcueid = (bossType == "arcBossFight")
		or (bossType == "Arcueid")
		or (bossTitleAttr == "Arcueid")
		or (modelName == "arcBossFight")
		or (modelName == "Arcueid")
		or (displayName == "Arcueid")
		or string.find(string.lower(modelName), "arc") ~= nil

	if isArcueid then
		if phase >= 2 then
			return "Arcueid, the Crimson Moon"
		else
			return "Arcueid, the first True Ancestor"
		end
	end

	-- Look up mapped titles
	local keysToCheck = { bossType, bossTitleAttr, modelName, displayName }
	for _, key in ipairs(keysToCheck) do
		if key and BOSS_TITLES[key] then
			local entry = BOSS_TITLES[key]
			if typeof(entry) == "table" then
				if phase >= 2 and entry.Phase2 then
					return entry.Phase2
				end
				return entry.Phase1
			else
				return entry
			end
		end
	end

	-- Fallback to attributes and display name
	if bossTitleAttr and bossTitleAttr ~= "" then
		return bossTitleAttr
	end
	if displayName and displayName ~= "" and displayName ~= "Humanoid" then
		return displayName
	end
	return modelName
end

-- Inspect GUI structure and bind to appropriate child elements
local function bindGuiElements(gui: ScreenGui)
	activeGui = gui
	hpBackground = gui:FindFirstChild("HPBackground", true) :: Frame?

	if hpBackground then
		bossNameLabel = hpBackground:FindFirstChild("BossName") :: TextLabel?
		healthFillBar = hpBackground:FindFirstChild("Bar") :: GuiObject?
		damageCatchupBar = hpBackground:FindFirstChild("DamageBar") :: GuiObject?
	else
		bossNameLabel = gui:FindFirstChild("BossName", true) :: TextLabel?
		healthFillBar = gui:FindFirstChild("Bar", true) :: GuiObject?
		damageCatchupBar = gui:FindFirstChild("DamageBar", true) :: GuiObject?
	end
end

-- Update health visuals and title on changes
local function updateBossDisplay(model: Model, humanoid: Humanoid)
	if not activeGui then
		return
	end

	local maxHealth = math.max(humanoid.MaxHealth, 1)
	local currentHealth = math.clamp(humanoid.Health, 0, maxHealth)
	local ratio = math.clamp(currentHealth / maxHealth, 0, 1)

	-- Check for phase transition
	local attrPhase = model:GetAttribute("Phase")
	local prevPhase = currentPhase

	if typeof(attrPhase) == "number" and attrPhase > currentPhase then
		currentPhase = attrPhase
	end

	-- Latch phase 2 for Arcueid if health crosses 50% threshold
	local isArcueid = string.find(string.lower(model.Name), "arc") ~= nil
		or model:GetAttribute("BossType") == "arcBossFight"
		or humanoid.DisplayName == "Arcueid"

	if isArcueid and ratio <= 0.5 and currentPhase < 2 then
		currentPhase = 2
	end

	-- Update title
	local fullName = resolveBossFullName(model, humanoid, currentPhase)
	if bossNameLabel then
		if bossNameLabel.Text ~= fullName then
			bossNameLabel.Text = fullName
			if currentPhase > prevPhase then
				local origTrans = bossNameLabel.TextTransparency
				bossNameLabel.TextTransparency = 0.6
				TweenService:Create(
					bossNameLabel,
					TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{
						TextTransparency = origTrans,
					}
				):Play()
			end
		end
	end

	-- Update health bar fill
	if healthFillBar then
		local currentSizeY = healthFillBar.Size.Y
		TweenService:Create(
			healthFillBar,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Size = UDim2.new(ratio, 0, currentSizeY.Scale, currentSizeY.Offset),
			}
		):Play()
	end

	-- Update damage catch-up bar
	if damageCatchupBar then
		lastDamageToken += 1
		local myToken = lastDamageToken
		local currentSizeY = damageCatchupBar.Size.Y
		task.delay(0.25, function()
			if myToken == lastDamageToken and activeGui and currentBoss == model then
				TweenService:Create(
					damageCatchupBar,
					TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = UDim2.new(ratio, 0, currentSizeY.Scale, currentSizeY.Offset) }
				):Play()
			end
		end)
	end
end

-- Attach to a target boss model
local function targetBoss(model: Model)
	if currentBoss == model then
		return
	end
	clearBossTarget()

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	currentBoss = model
	currentHumanoid = humanoid

	local phaseAttr = model:GetAttribute("Phase")
	currentPhase = if typeof(phaseAttr) == "number" then phaseAttr else 1

	local isArcueid = string.find(string.lower(model.Name), "arc") ~= nil
		or model:GetAttribute("BossType") == "arcBossFight"
		or humanoid.DisplayName == "Arcueid"

	if isArcueid and (humanoid.Health / math.max(humanoid.MaxHealth, 1)) <= 0.5 then
		currentPhase = 2
	end

	updateBossDisplay(model, humanoid)
	setGuiVisible(true)

	-- Health and attribute listeners
	local healthConn = humanoid.HealthChanged:Connect(function()
		if currentBoss == model then
			updateBossDisplay(model, humanoid)
		end
	end)
	table.insert(activeBossConnections, healthConn)

	local maxHealthConn = humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		if currentBoss == model then
			updateBossDisplay(model, humanoid)
		end
	end)
	table.insert(activeBossConnections, maxHealthConn)

	local phaseConn = model:GetAttributeChangedSignal("Phase"):Connect(function()
		if currentBoss == model then
			updateBossDisplay(model, humanoid)
		end
	end)
	table.insert(activeBossConnections, phaseConn)

	local titleConn = model:GetAttributeChangedSignal("BossTitle"):Connect(function()
		if currentBoss == model then
			updateBossDisplay(model, humanoid)
		end
	end)
	table.insert(activeBossConnections, titleConn)

	-- Handle boss death
	local deathConn = humanoid.Died:Connect(function()
		if currentBoss == model and not isDying then
			isDying = true
			updateBossDisplay(model, humanoid)
			task.delay(2.2, function()
				if currentBoss == model then
					clearBossTarget()
				end
			end)
		end
	end)
	table.insert(activeBossConnections, deathConn)

	-- Handle removal from workspace
	local ancestryConn = model.AncestryChanged:Connect(function(_, parent)
		if not parent and currentBoss == model then
			clearBossTarget()
		end
	end)
	table.insert(activeBossConnections, ancestryConn)
end

-- Find the active boss that this player (or their party) is challenging
local function scanForBoss()
	if isDying then
		return
	end

	-- 1. If local player is dead, missing, or dying to boss: hide health bar immediately
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not hum or hum.Health <= 0 then
		if currentBoss or isGuiVisible then
			clearBossTarget()
		end
		return
	end

	if player:GetAttribute("DiedToBoss") ~= nil then
		if currentBoss or isGuiVisible then
			clearBossTarget()
		end
		return
	end

	local aliveFolder = Workspace:FindFirstChild("plrManager")
		and Workspace.plrManager:FindFirstChild("alive")
	if not aliveFolder then
		if currentBoss or isGuiVisible then
			clearBossTarget()
		end
		return
	end

	-- 2. Look for living bosses that the local player/party is challenging within engage distance
	local matchedBoss: Model? = nil
	local closestDist = ENGAGE_DISTANCE

	for _, model in ipairs(aliveFolder:GetChildren()) do
		if model:IsA("Model") and model:GetAttribute("Boss") == true then
			local bossHum = model:FindFirstChildOfClass("Humanoid")
			local bossRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if bossHum and bossHum.Health > 0 and bossRoot then
				if isChallengingBoss(model) then
					local dist = (bossRoot.Position - root.Position).Magnitude
					if dist <= closestDist then
						closestDist = dist
						matchedBoss = model
					end
				end
			end
		end
	end

	if matchedBoss then
		targetBoss(matchedBoss)
	elseif currentBoss then
		-- Check if currently tracked boss is still valid and within disengage distance
		if not isChallengingBoss(currentBoss) then
			clearBossTarget()
		else
			local currentBossRoot = currentBoss:FindFirstChild("HumanoidRootPart") :: BasePart?
			local currentBossHum = currentBoss:FindFirstChildOfClass("Humanoid")
			if currentBossRoot and currentBossHum and currentBossHum.Health > 0 then
				local dist = (currentBossRoot.Position - root.Position).Magnitude
				if dist > DISENGAGE_DISTANCE then
					clearBossTarget()
				end
			else
				clearBossTarget()
			end
		end
	else
		-- No boss in range and no boss being tracked
		if isGuiVisible then
			setGuiVisible(false)
		end
	end
end

-- Initialize GUI binding from PlayerGui
local function initializeGui()
	local existing = playerGui:WaitForChild("BossHealthGUI") :: ScreenGui
	bindGuiElements(existing)
	existing.Enabled = false
	if hpBackground then
		hpBackground.Visible = false
	end
end

task.spawn(initializeGui)

-- Rebind if BossHealthGUI is recreated
playerGui.ChildAdded:Connect(function(child)
	if child.Name == "BossHealthGUI" and child:IsA("ScreenGui") then
		bindGuiElements(child)
		child.Enabled = false
		if hpBackground then
			hpBackground.Visible = false
		end
		if currentBoss and currentHumanoid and isGuiVisible and isChallengingBoss(currentBoss) then
			local myHum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if myHum and myHum.Health > 0 then
				updateBossDisplay(currentBoss, currentHumanoid)
				setGuiVisible(true)
			end
		end
	end
end)

-- Character death and respawn cleanup:
-- Instantly hides the boss health bar whenever the local player dies or despawns.
local function hookPlayerCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	if hum then
		hum.Died:Connect(function()
			clearBossTarget()
		end)
	end
end

if player.Character then
	hookPlayerCharacter(player.Character)
end

player.CharacterRemoving:Connect(function()
	clearBossTarget()
end)

player.CharacterAdded:Connect(function(char)
	clearBossTarget()
	hookPlayerCharacter(char)
end)

-- Reactive trigger when DiedToBoss attribute is set
player:GetAttributeChangedSignal("DiedToBoss"):Connect(function()
	if player:GetAttribute("DiedToBoss") ~= nil then
		clearBossTarget()
	end
end)

-- Reactive trigger when InBossFight attribute changes
player:GetAttributeChangedSignal("InBossFight"):Connect(function()
	if not player:GetAttribute("InBossFight") then
		clearBossTarget()
	else
		scanForBoss()
	end
end)

-- Reactive trigger when alive folder adds a new mob
local aliveFolder = Workspace:WaitForChild("plrManager", 10)
	and Workspace.plrManager:WaitForChild("alive", 10)
if aliveFolder then
	aliveFolder.ChildAdded:Connect(function(child)
		if child:IsA("Model") then
			task.wait(0.1)
			scanForBoss()
		end
	end)
end

-- Periodic scanner fallback
task.spawn(function()
	while true do
		task.wait(SCAN_INTERVAL)
		scanForBoss()
	end
end)
