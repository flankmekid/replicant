-- SPDX-License-Identifier: MIT
--
-- The Options menu: a topbar button next to Controls that opens a panel of settings.
-- Interface switches hide HUD elements (Minimal UI hides them all), Combat switches turn
-- off damage numbers and camera shake, and Audio sliders set the music and sound
-- effect volumes. The settings save to the profile through the Settings module.
--
-- Each HUD script checks its own setting. This script also applies the parts that have
-- no script of their own in the repo: the Liturgy counter and the zone name popup
-- (both in the place), and the Music and SFX sound groups.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Icon = require(ReplicatedStorage:WaitForChild("TopbarPlus"):WaitForChild("Icon"))
local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local C = {
	panel = Color3.fromRGB(14, 12, 10),
	row = Color3.fromRGB(24, 21, 18),
	edge = Color3.fromRGB(70, 60, 50),
	gold = Color3.fromRGB(200, 180, 120),
	white = Color3.fromRGB(230, 218, 195),
	muted = Color3.fromRGB(140, 128, 108),
	off = Color3.fromRGB(44, 40, 36),
}

---------------------------------------------------------------------------------------
-- Audio: every sound goes into the Music or the SFX group, whose volume is the setting.
---------------------------------------------------------------------------------------

local function soundGroup(name: string): SoundGroup
	local group = SoundService:FindFirstChild(name)
	if not group then
		group = Instance.new("SoundGroup")
		group.Name = name
		group.Parent = SoundService
	end
	return group :: SoundGroup
end

local musicGroup = soundGroup("Music")
local sfxGroup = soundGroup("SFX")
local musicFolder = ReplicatedStorage:WaitForChild("music")

local function sortSound(instance: Instance)
	if not instance:IsA("Sound") or instance.SoundGroup ~= nil then
		return
	end
	instance.SoundGroup = if instance:IsDescendantOf(musicFolder) then musicGroup else sfxGroup
end

-- The music templates first, so their clones carry the Music group with them.
for _, instance in ipairs(musicFolder:GetDescendants()) do
	sortSound(instance)
end
musicFolder.DescendantAdded:Connect(sortSound)
for _, root in ipairs({ Workspace, ReplicatedStorage, playerGui, SoundService }) do
	for _, instance in ipairs(root:GetDescendants()) do
		sortSound(instance)
	end
	root.DescendantAdded:Connect(sortSound)
end

local function applyVolumes()
	musicGroup.Volume = Settings.Get("MusicVolume")
	sfxGroup.Volume = Settings.Get("SFXVolume")
end
applyVolumes()
Settings.Changed("MusicVolume", applyVolumes)
Settings.Changed("SFXVolume", applyVolumes)

---------------------------------------------------------------------------------------
-- The place's own HUD pieces: the Liturgy counter and the zone name popup.
---------------------------------------------------------------------------------------

local function applyCurrency()
	local liturgy = playerGui:FindFirstChild("LiturgyDisplay")
	if not liturgy then
		return
	end
	local shown = Settings.HudVisible("Currency")
	for _, name in ipairs({ "Container", "ImageButton", "DropButton" }) do
		local element = liturgy:FindFirstChild(name)
		if element and element:IsA("GuiObject") then
			element.Visible = shown
		end
	end
end

-- AreaGuiScript shows each zone name as a clone of its Template.
local function watchZoneGui(zoneGui: Instance)
	zoneGui.ChildAdded:Connect(function(child)
		if
			child:IsA("GuiObject")
			and child.Name ~= "Template"
			and not Settings.HudVisible("ZoneBanners")
		then
			child.Visible = false
		end
	end)
end

playerGui.ChildAdded:Connect(function(child)
	if child.Name == "LiturgyDisplay" then
		task.defer(applyCurrency)
	elseif child.Name == "ZoneGui" then
		watchZoneGui(child)
	end
end)
local zoneGui = playerGui:FindFirstChild("ZoneGui")
if zoneGui then
	watchZoneGui(zoneGui)
end
applyCurrency()
Settings.OnHudChanged("Currency", applyCurrency)

---------------------------------------------------------------------------------------
-- The panel.
---------------------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "OptionsMenu"
gui.ResetOnSpawn = false
gui.DisplayOrder = 15
gui.Enabled = false
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.new(0, 340, 0.85, 0)
local panelConstraint = Instance.new("UISizeConstraint")
panelConstraint.MaxSize = Vector2.new(340, 680)
panelConstraint.MinSize = Vector2.new(300, 360)
panelConstraint.Parent = panel
panel.BackgroundColor3 = C.panel
panel.BackgroundTransparency = 0.08
panel.BorderSizePixel = 0
panel.Parent = gui
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent = panel
local panelStroke = Instance.new("UIStroke")
panelStroke.Color = C.edge
panelStroke.Parent = panel

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(0, 10)
title.Size = UDim2.new(1, 0, 0, 30)
title.Font = Enum.Font.Fondamento
title.TextSize = 26
title.TextColor3 = C.gold
title.Text = "OPTIONS"
title.Parent = panel

local list = Instance.new("ScrollingFrame")
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.Position = UDim2.fromOffset(14, 48)
list.Size = UDim2.new(1, -24, 1, -58)
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.ScrollBarThickness = 3
list.ScrollBarImageColor3 = C.edge
list.Parent = panel
local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 4)
layout.Parent = list

local order = 0
local function nextOrder(): number
	order += 1
	return order
end

local function section(text: string)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 30)
	label.Font = Enum.Font.Fondamento
	label.TextSize = 16
	label.TextColor3 = C.muted
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Bottom
	label.Text = text
	label.LayoutOrder = nextOrder()
	label.Parent = list
end

local function rowFrame(): Frame
	local row = Instance.new("Frame")
	row.BackgroundColor3 = C.row
	row.BackgroundTransparency = 0.3
	row.BorderSizePixel = 0
	row.Size = UDim2.new(1, -4, 0, 34)
	row.LayoutOrder = nextOrder()
	row.Parent = list
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = row
	return row
end

local function rowLabel(row: Frame, text: string): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(12, 0)
	label.Size = UDim2.new(1, -90, 1, 0)
	label.Font = Enum.Font.Merriweather
	label.TextSize = 15
	label.TextColor3 = C.white
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	label.Parent = row
	return label
end

-- The HUD switches dim while Minimal UI hides everything anyway.
local hudLabels: { TextLabel } = {}
-- Graphics switches dim while Potato Mode forces them all down.
local graphicsLabels: { TextLabel } = {}

local function toggle(key: string, text: string, category: (boolean | string)?)
	local row = rowFrame()
	local label = rowLabel(row, text)
	if category == true or category == "hud" then
		table.insert(hudLabels, label)
	elseif category == "graphics" then
		table.insert(graphicsLabels, label)
	end

	local track = Instance.new("TextButton")
	track.Text = ""
	track.AutoButtonColor = false
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -12, 0.5, 0)
	track.Size = UDim2.fromOffset(40, 20)
	track.BorderSizePixel = 0
	track.Parent = row
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track
	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Size = UDim2.fromOffset(16, 16)
	knob.BackgroundColor3 = C.white
	knob.BorderSizePixel = 0
	knob.Parent = track
	local knobCorner = Instance.new("UICorner")
	knobCorner.CornerRadius = UDim.new(1, 0)
	knobCorner.Parent = knob

	local function show(value: boolean)
		track.BackgroundColor3 = if value then C.gold else C.off
		knob.Position = if value then UDim2.new(1, -18, 0.5, 0) else UDim2.new(0, 2, 0.5, 0)
	end
	show(Settings.Get(key))
	Settings.Changed(key, show)
	track.MouseButton1Click:Connect(function()
		Settings.Set(key, not Settings.Get(key))
	end)
end

local function slider(key: string, text: string)
	local row = rowFrame()
	rowLabel(row, text)

	local valueLabel = Instance.new("TextLabel")
	valueLabel.BackgroundTransparency = 1
	valueLabel.AnchorPoint = Vector2.new(1, 0.5)
	valueLabel.Position = UDim2.new(1, -12, 0.5, 0)
	valueLabel.Size = UDim2.fromOffset(40, 20)
	valueLabel.Font = Enum.Font.Merriweather
	valueLabel.TextSize = 14
	valueLabel.TextColor3 = C.muted
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.Parent = row

	local track = Instance.new("TextButton")
	track.Text = ""
	track.AutoButtonColor = false
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, -58, 0.5, 0)
	track.Size = UDim2.fromOffset(110, 6)
	track.BackgroundColor3 = C.off
	track.BorderSizePixel = 0
	track.Parent = row
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = C.gold
	fill.BorderSizePixel = 0
	fill.Parent = track
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	local function show(value: number)
		fill.Size = UDim2.fromScale(value, 1)
		valueLabel.Text = math.floor(value * 100 + 0.5) .. "%"
	end
	show(Settings.Get(key))
	Settings.Changed(key, show)

	-- Dragging previews the volume locally, and the value saves once on release.
	local dragging = false
	local pending: number? = nil
	local function valueAt(x: number): number
		return math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
	end
	local function preview(x: number)
		pending = valueAt(x)
		show(pending :: number)
		if key == "MusicVolume" then
			musicGroup.Volume = pending :: number
		elseif key == "SFXVolume" then
			sfxGroup.Volume = pending :: number
		end
	end
	track.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			preview(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			preview(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			dragging = false
			if pending then
				Settings.Set(key, pending)
				pending = nil
			end
		end
	end)
end

section("INTERFACE")
toggle("MinimalUI", "Minimal UI")
toggle("ShowMinimap", "Minimap", true)
toggle("ShowIndex", "Player index", true)
toggle("ShowTracker", "Quest tracker", true)
toggle("ShowCurrency", "Liturgy and shards", true)
toggle("ShowXPBar", "Weapon XP bar", true)
toggle("ShowZoneBanners", "Zone names", true)
toggle("ShowPeriodBanners", "Night and dawn banners", true)
toggle("ShowClock", "Clock and moon", true)
section("COMBAT")
toggle("DamageNumbers", "Damage numbers")
toggle("CameraShake", "Camera shake")
section("GRAPHICS & PERFORMANCE")
toggle("PotatoMode", "Potato mode (maximum FPS)")
toggle("GlobalShadows", "Shadows", "graphics")
toggle("ParticleEffects", "Visual & particle effects", "graphics")
toggle("PostProcessing", "Post-processing (bloom/blur)", "graphics")
toggle("TerrainGrass", "Terrain foliage (3D grass)", "graphics")
toggle("SmartBonePhysics", "Cloth & hair physics", "graphics")
toggle("CharacterIK", "Procedural leg IK & tilt", "graphics")
section("AUDIO")
slider("MusicVolume", "Music")
slider("SFXVolume", "Sound effects")

local function dimHudLabels()
	local minimal = Settings.Get("MinimalUI")
	for _, label in ipairs(hudLabels) do
		label.TextTransparency = if minimal then 0.55 else 0
	end
end
dimHudLabels()
Settings.Changed("MinimalUI", dimHudLabels)

local function dimGraphicsLabels()
	local potato = Settings.Get("PotatoMode")
	for _, label in ipairs(graphicsLabels) do
		label.TextTransparency = if potato then 0.55 else 0
	end
end
dimGraphicsLabels()
Settings.Changed("PotatoMode", dimGraphicsLabels)

---------------------------------------------------------------------------------------
-- The topbar button.
---------------------------------------------------------------------------------------

local optionsIcon = Icon.new()
optionsIcon:setLabel("Options")
optionsIcon:align("Left")
optionsIcon.selected:Connect(function()
	gui.Enabled = true
end)
optionsIcon.deselected:Connect(function()
	gui.Enabled = false
end)
