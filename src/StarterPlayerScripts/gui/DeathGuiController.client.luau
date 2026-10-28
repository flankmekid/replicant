-- SPDX-License-Identifier: MIT
--
-- DeathGuiController: fades out all other GUI elements on the screen to transparent
-- when the player dies, disables them to block interaction during death, and smoothly
-- re-enables and restores them when the player respawns.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local FADE_OUT_TIME = 1.0 -- Matches DeathScreen black background fade
local FADE_IN_TIME = 0.6 -- Smooth restoration on respawn

local fadeOutInfo = TweenInfo.new(FADE_OUT_TIME, Enum.EasingStyle.Linear)
local fadeInInfo = TweenInfo.new(FADE_IN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- ScreenGuis that must never be hidden or disabled during death
local EXCLUDED_GUIS = {
	["DeathScreen"] = true,
	["CustomCursor"] = true,
}

-- Full-screen modal menus that should NOT be automatically restored on respawn if they were open upon death
local MODAL_MENUS = {
	["WorldMapGui"] = true,
	["OptionsGui"] = true,
	["MerchantGui"] = true,
	["VoidShopGui"] = true,
	["TitleSelectorGui"] = true,
	["LeaderboardGui"] = true,
	["JournalGui"] = true,
	["BarberGUI"] = true,
}

local isDead = false
local trackedScreenGuis: { ScreenGui } = {}
local trackedBillboards: { BillboardGui } = {}
local savedElements: { { obj: Instance, origProps: { [string]: any } } } = {}
local activeTweens: { Tween } = {}
local disableTask: thread? = nil

local function cancelActiveTweens()
	for _, tween in ipairs(activeTweens) do
		pcall(function()
			tween:Cancel()
		end)
	end
	table.clear(activeTweens)
end

-- Collects transparency goals to fade an element out, and records its original values
local function collectElementGoals(
	descendant: Instance,
	goals: { [string]: any },
	origProps: { [string]: any }
)
	if descendant:IsA("CanvasGroup") then
		if descendant.GroupTransparency < 1 then
			origProps.GroupTransparency = descendant.GroupTransparency
			goals.GroupTransparency = 1
		end
		return
	end

	if descendant:IsA("GuiObject") then
		if descendant.BackgroundTransparency < 1 then
			origProps.BackgroundTransparency = descendant.BackgroundTransparency
			goals.BackgroundTransparency = 1
		end
	end

	if descendant:IsA("TextLabel") or descendant:IsA("TextButton") or descendant:IsA("TextBox") then
		if descendant.TextTransparency < 1 then
			origProps.TextTransparency = descendant.TextTransparency
			goals.TextTransparency = 1
		end
		if descendant.TextStrokeTransparency < 1 then
			origProps.TextStrokeTransparency = descendant.TextStrokeTransparency
			goals.TextStrokeTransparency = 1
		end
	end

	if descendant:IsA("ImageLabel") or descendant:IsA("ImageButton") then
		if descendant.ImageTransparency < 1 then
			origProps.ImageTransparency = descendant.ImageTransparency
			goals.ImageTransparency = 1
		end
	end

	if descendant:IsA("ScrollingFrame") then
		if descendant.ScrollBarImageTransparency < 1 then
			origProps.ScrollBarImageTransparency = descendant.ScrollBarImageTransparency
			goals.ScrollBarImageTransparency = 1
		end
	end

	if descendant:IsA("UIStroke") then
		if descendant.Transparency < 1 then
			origProps.Transparency = descendant.Transparency
			goals.Transparency = 1
		end
	end
end

-- Fade all elements inside a ScreenGui to transparent
local function fadeScreenGuiOut(sg: ScreenGui)
	for _, descendant in ipairs(sg:GetDescendants()) do
		-- If this element is inside a CanvasGroup, let the CanvasGroup's GroupTransparency handle it
		if descendant:FindFirstAncestorWhichIsA("CanvasGroup") then
			continue
		end

		local goals = {}
		local origProps = {}
		collectElementGoals(descendant, goals, origProps)

		if next(goals) ~= nil then
			table.insert(savedElements, { obj = descendant, origProps = origProps })
			local tween = TweenService:Create(descendant, fadeOutInfo, goals)
			table.insert(activeTweens, tween)
			tween:Play()
		end
	end
end

local function onDied()
	if isDead then
		return
	end
	isDead = true

	if disableTask then
		pcall(task.cancel, disableTask)
		disableTask = nil
	end
	cancelActiveTweens()

	table.clear(trackedScreenGuis)
	table.clear(trackedBillboards)
	table.clear(savedElements)

	for _, child in ipairs(playerGui:GetChildren()) do
		if EXCLUDED_GUIS[child.Name] then
			continue
		end

		-- Special case for WorldEventsGui:
		-- If a normal event banner is currently visible, fade it out so it doesn't overlap the death screen.
		-- Keep WorldEventsGui itself enabled so cinematic boss defeat banners (e.g. "AELANA PREVAILS") can display.
		if child.Name == "WorldEventsGui" and child:IsA("ScreenGui") then
			local banner = child:FindFirstChild("Banner")
			if banner and banner:IsA("GuiObject") and banner.Visible then
				local goals = {}
				local origProps = {}
				collectElementGoals(banner, goals, origProps)
				for _, sub in ipairs(banner:GetDescendants()) do
					collectElementGoals(sub, goals, origProps)
				end
				if next(goals) ~= nil then
					table.insert(savedElements, { obj = banner, origProps = origProps })
					local tween = TweenService:Create(banner, fadeOutInfo, goals)
					table.insert(activeTweens, tween)
					tween:Play()
				end
			end
			continue
		end

		if child:IsA("ScreenGui") then
			if child.Enabled then
				table.insert(trackedScreenGuis, child)
				fadeScreenGuiOut(child)
			end
		elseif child:IsA("BillboardGui") then
			if child.Enabled then
				table.insert(trackedBillboards, child)
				child.Enabled = false
			end
		end
	end

	-- After the fade-out completes, disable tracked ScreenGuis completely to block raycasts/clicks
	disableTask = task.delay(FADE_OUT_TIME, function()
		if not isDead then
			return
		end
		for _, sg in ipairs(trackedScreenGuis) do
			if sg.Parent and sg:IsA("ScreenGui") and sg.Enabled then
				sg.Enabled = false
				sg:SetAttribute("DeathDisabled", true)
			end
		end
	end)
end

local function onRespawn()
	isDead = false

	if disableTask then
		pcall(task.cancel, disableTask)
		disableTask = nil
	end
	cancelActiveTweens()

	-- 1. Re-enable tracked ScreenGuis
	for _, sg in ipairs(trackedScreenGuis) do
		if sg.Parent and sg:IsA("ScreenGui") then
			if MODAL_MENUS[sg.Name] then
				-- Keep modal menus closed upon respawn
				sg.Enabled = false
				sg:SetAttribute("DeathDisabled", nil)
			else
				sg.Enabled = true
				sg:SetAttribute("DeathDisabled", nil)
			end
		end
	end

	-- 2. Smoothly restore recorded transparencies
	for _, item in ipairs(savedElements) do
		local obj = item.obj
		if obj.Parent then
			local tween = TweenService:Create(obj, fadeInInfo, item.origProps)
			table.insert(activeTweens, tween)
			tween:Play()
		end
	end

	-- 3. Re-enable tracked BillboardGuis
	for _, bb in ipairs(trackedBillboards) do
		if bb.Parent and bb:IsA("BillboardGui") then
			bb.Enabled = true
		end
	end

	table.clear(trackedScreenGuis)
	table.clear(trackedBillboards)
	table.clear(savedElements)
end

-- If any new GUI elements are added to PlayerGui while dead, suppress them until respawn
playerGui.ChildAdded:Connect(function(child)
	if not isDead then
		return
	end
	if EXCLUDED_GUIS[child.Name] or child.Name == "WorldEventsGui" then
		return
	end

	if child:IsA("ScreenGui") then
		child.Enabled = false
		child:SetAttribute("DeathDisabled", true)
		table.insert(trackedScreenGuis, child)
	elseif child:IsA("BillboardGui") then
		child.Enabled = false
		table.insert(trackedBillboards, child)
	end
end)

-- Ensure DeathScreen layers properly: DisplayOrder 4 puts it above normal HUDs (0..3)
-- while staying below WorldEventsGui (5, for boss banners) and CustomCursor (999).
local function configureDeathScreen(ds: Instance)
	if ds:IsA("ScreenGui") then
		ds.DisplayOrder = 4
		ds.ResetOnSpawn = false
	end
end

local existingDs = playerGui:FindFirstChild("DeathScreen")
if existingDs then
	configureDeathScreen(existingDs)
end
playerGui.ChildAdded:Connect(function(child)
	if child.Name == "DeathScreen" then
		configureDeathScreen(child)
	end
end)

-- Track local player character lifecycle
local currentCharacterConns: { [string]: RBXScriptConnection } = {}

local function cleanupCharacterConns()
	for key, conn in pairs(currentCharacterConns) do
		pcall(function()
			conn:Disconnect()
		end)
		currentCharacterConns[key] = nil
	end
end

local function onCharacterAdded(character: Model)
	cleanupCharacterConns()
	onRespawn()

	local humanoid = character:WaitForChild("Humanoid") :: Humanoid

	currentCharacterConns["Died"] = humanoid.Died:Connect(function()
		cleanupCharacterConns()
		onDied()
	end)

	currentCharacterConns["HealthChanged"] = humanoid
		:GetPropertyChangedSignal("Health")
		:Connect(function()
			if humanoid.Health <= 0 then
				cleanupCharacterConns()
				onDied()
			end
		end)

	currentCharacterConns["Ancestry"] = character.AncestryChanged:Connect(function(_, parent)
		if not parent and humanoid.Health <= 0 then
			cleanupCharacterConns()
			onDied()
		end
	end)
end

if player.Character then
	task.spawn(onCharacterAdded, player.Character)
end

player.CharacterAdded:Connect(onCharacterAdded)
