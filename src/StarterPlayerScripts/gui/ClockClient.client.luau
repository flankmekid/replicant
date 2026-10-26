--!strict
-- SPDX-License-Identifier: MIT
--
-- The clock bar in the top-right corner, above the minimap: the in-game time and a
-- drawn moon in the current phase. DayNightServer sets Lighting.ClockTime and the
-- MoonPhaseIndex attribute (1 Full, 2 Waning gibbous, 3 Last quarter, 4 Waning
-- crescent, 5 Waxing crescent, 6 First quarter, 7 Waxing gibbous). The moon dims by day
-- (it shows the coming night's phase) and glows red on a full-moon night. The bar hides
-- with the HUD on the main menu, and with Minimal UI or its own Options switch.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local C = {
	bg = Color3.fromRGB(14, 12, 10),
	edge = Color3.fromRGB(70, 60, 50),
	gold = Color3.fromRGB(200, 180, 120),
	moon = Color3.fromRGB(226, 216, 190),
	shadow = Color3.fromRGB(26, 22, 20),
	blood = Color3.fromRGB(200, 60, 50),
}

-- Matches the minimap's corner (WorldMapController: margin 20, width 250).
local margin = 20
local width = 250
local height = 26
local moonSize = 18

local gui = Instance.new("ScreenGui")
gui.Name = "ClockGui"
gui.ResetOnSpawn = false
-- The same layer as the minimap below it.
gui.DisplayOrder = 2
gui.Parent = playerGui

local bar = Instance.new("Frame")
bar.Name = "Clock"
bar.AnchorPoint = Vector2.new(1, 0)
bar.Position = UDim2.new(1, -margin, 0, margin)
bar.Size = UDim2.fromOffset(width, height)
bar.BackgroundColor3 = C.bg
bar.BackgroundTransparency = 0.35
bar.BorderSizePixel = 0
bar.Parent = gui
local barCorner = Instance.new("UICorner")
barCorner.CornerRadius = UDim.new(0, 6)
barCorner.Parent = bar
local barStroke = Instance.new("UIStroke")
barStroke.Color = C.edge
barStroke.Parent = bar

local timeLabel = Instance.new("TextLabel")
timeLabel.BackgroundTransparency = 1
timeLabel.AnchorPoint = Vector2.new(1, 0.5)
timeLabel.Position = UDim2.new(1, -10, 0.5, 0)
timeLabel.Size = UDim2.fromOffset(60, height)
timeLabel.Font = Enum.Font.Fondamento
timeLabel.TextSize = 19
timeLabel.TextColor3 = C.gold
timeLabel.TextXAlignment = Enum.TextXAlignment.Right
timeLabel.Parent = bar

---------------------------------------------------------------------------------------
-- The moon: a lit disc with a dark shape over it, clipped round by its CanvasGroup.
---------------------------------------------------------------------------------------

local moon = Instance.new("CanvasGroup")
moon.Name = "Moon"
moon.AnchorPoint = Vector2.new(1, 0.5)
moon.Position = UDim2.new(1, -78, 0.5, 0)
moon.Size = UDim2.fromOffset(moonSize, moonSize)
moon.BackgroundColor3 = C.moon
moon.BorderSizePixel = 0
moon.Parent = bar
local moonCorner = Instance.new("UICorner")
moonCorner.CornerRadius = UDim.new(1, 0)
moonCorner.Parent = moon

-- The full-moon glow sits behind the disc, so the clipped group does not cut it off.
local glow = Instance.new("UIStroke")
glow.Color = C.blood
glow.Thickness = 2
glow.Transparency = 1
local glowHolder = Instance.new("Frame")
glowHolder.AnchorPoint = moon.AnchorPoint
glowHolder.Position = moon.Position
glowHolder.Size = moon.Size
glowHolder.BackgroundTransparency = 1
glowHolder.Parent = bar
local glowCorner = Instance.new("UICorner")
glowCorner.CornerRadius = UDim.new(1, 0)
glowCorner.Parent = glowHolder
glow.Parent = glowHolder

local shadowDisc = Instance.new("Frame")
shadowDisc.BackgroundColor3 = C.shadow
shadowDisc.BorderSizePixel = 0
shadowDisc.Size = UDim2.fromScale(1, 1)
shadowDisc.Parent = moon
local shadowCorner = Instance.new("UICorner")
shadowCorner.CornerRadius = UDim.new(1, 0)
shadowCorner.Parent = shadowDisc

local shadowHalf = Instance.new("Frame")
shadowHalf.BackgroundColor3 = C.shadow
shadowHalf.BorderSizePixel = 0
shadowHalf.Size = UDim2.fromScale(0.5, 1)
shadowHalf.Parent = moon

-- For each phase: which shadow covers the disc, and where. A waxing moon is lit on
-- the right, a waning one on the left. A crescent leaves a sliver lit, a gibbous moon
-- leaves a sliver dark, and a quarter is half dark.
local phases = {
	[1] = { kind = "none" },
	[2] = { kind = "disc", x = 0.72 },
	[3] = { kind = "half", x = 0.5 },
	[4] = { kind = "disc", x = 0.3 },
	[5] = { kind = "disc", x = -0.3 },
	[6] = { kind = "half", x = 0 },
	[7] = { kind = "disc", x = -0.72 },
}

local function drawMoon()
	local index = Lighting:GetAttribute("MoonPhaseIndex")
	local phase = phases[if type(index) == "number" then index else 1] or phases[1]
	shadowDisc.Visible = phase.kind == "disc"
	shadowHalf.Visible = phase.kind == "half"
	if phase.kind == "disc" then
		shadowDisc.Position = UDim2.fromScale(phase.x, 0)
	elseif phase.kind == "half" then
		shadowHalf.Position = UDim2.fromScale(phase.x, 0)
	end

	local night = Lighting:GetAttribute("IsNight") == true
	moon.GroupTransparency = if night then 0 else 0.55
	glow.Transparency = if night and Lighting:GetAttribute("IsFullMoon") == true then 0.15 else 1
end

---------------------------------------------------------------------------------------
-- Time and visibility.
---------------------------------------------------------------------------------------

local function drawTime()
	local clock = Lighting.ClockTime
	local hours = math.floor(clock) % 24
	local minutes = math.floor((clock % 1) * 60)
	timeLabel.Text = string.format("%02d:%02d", hours, minutes)
end

-- The bar hides with the HUD on the main menu (the Liturgy display follows the HUD).
local function refreshVisible()
	local liturgy = playerGui:FindFirstChild("LiturgyDisplay")
	local hudShown = liturgy == nil or (liturgy :: ScreenGui).Enabled
	bar.Visible = hudShown and Settings.HudVisible("Clock")
end

drawMoon()
drawTime()
refreshVisible()
for _, attribute in ipairs({ "MoonPhaseIndex", "IsNight", "IsFullMoon" }) do
	Lighting:GetAttributeChangedSignal(attribute):Connect(drawMoon)
end
Lighting:GetPropertyChangedSignal("ClockTime"):Connect(drawTime)
Settings.OnHudChanged("Clock", refreshVisible)
task.spawn(function()
	local liturgy = playerGui:WaitForChild("LiturgyDisplay") :: ScreenGui
	refreshVisible()
	liturgy:GetPropertyChangedSignal("Enabled"):Connect(refreshVisible)
end)
