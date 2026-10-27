-- SPDX-License-Identifier: MIT
--
-- The Mastery tab of the Journal: the level and XP of each weapon family, and the next
-- level at which the family's trainer has something to teach. JournalTabs makes the
-- page, and this script fills it.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local playerStats = player:WaitForChild("PlayerStats", 10)
local weaponData = playerStats and playerStats:WaitForChild("WeaponData", 10)

local journalFrame = playerGui:WaitForChild("QuestGUI"):WaitForChild("JournalFrame")
local page = journalFrame:WaitForChild("MasteryPage") :: GuiObject

-- The class quest checkpoints (see QuestConfig). At the last one the family is mastered.
local milestones = { 10, 15, 20, 25 }

local C = {
	panel = Color3.fromRGB(22, 18, 14),
	item = Color3.fromRGB(30, 24, 18),
	stroke = Color3.fromRGB(109, 90, 84),
	muted = Color3.fromRGB(140, 128, 108),
	white = Color3.fromRGB(230, 218, 195),
	gold = Color3.fromRGB(200, 180, 120),
	barBack = Color3.fromRGB(52, 44, 36),
}

-- A restart of this script (the main menu used to toggle it) must not leave a second
-- panel behind.
local oldPanel = page:FindFirstChild("Panel")
if oldPanel then
	oldPanel:Destroy()
end

-- The box matches the Journal's quest list.
local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromScale(1, 1)
panel.BackgroundColor3 = C.panel
panel.BackgroundTransparency = 0.35
panel.BorderSizePixel = 0
panel.Parent = page

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color = C.stroke
panelStroke.Thickness = 1
panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
panelStroke.Parent = panel

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "Families"
scroll.Position = UDim2.fromOffset(12, 12)
scroll.Size = UDim2.new(1, -24, 1, -24)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 3
scroll.ScrollBarImageColor3 = C.stroke
scroll.CanvasSize = UDim2.new()
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = panel

local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.new(0.5, -6, 0, 84)
grid.CellPadding = UDim2.fromOffset(12, 12)
grid.SortOrder = Enum.SortOrder.Name
grid.Parent = scroll

local function nextMilestone(level: number): number?
	for _, milestone in ipairs(milestones) do
		if level < milestone then
			return milestone
		end
	end
	return nil
end

local function makeLabel(parent: Instance, font: Enum.Font, size: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local function createFamilyEntry(familyFolder: Instance)
	local currentXP = familyFolder:WaitForChild("CurrentXP") :: IntValue
	local maxXP = familyFolder:WaitForChild("MaxXP") :: IntValue
	local level = familyFolder:WaitForChild("Level") :: IntValue

	local entry = Instance.new("Frame")
	entry.Name = familyFolder.Name
	entry.BackgroundColor3 = C.item
	entry.BackgroundTransparency = 0.3
	entry.BorderSizePixel = 0
	entry.Parent = scroll

	local entryCorner = Instance.new("UICorner")
	entryCorner.CornerRadius = UDim.new(0, 5)
	entryCorner.Parent = entry

	local accent = Instance.new("Frame")
	accent.Size = UDim2.new(0, 3, 1, -16)
	accent.Position = UDim2.fromOffset(0, 8)
	accent.BackgroundColor3 = C.gold
	accent.BorderSizePixel = 0
	accent.Parent = entry

	local nameLabel = makeLabel(entry, Enum.Font.Fondamento, 24, C.white)
	nameLabel.Position = UDim2.fromOffset(16, 8)
	nameLabel.Size = UDim2.new(1, -110, 0, 26)
	nameLabel.Text = familyFolder.Name

	local levelLabel = makeLabel(entry, Enum.Font.Fondamento, 22, C.gold)
	levelLabel.AnchorPoint = Vector2.new(1, 0)
	levelLabel.Position = UDim2.new(1, -14, 0, 8)
	levelLabel.Size = UDim2.fromOffset(90, 26)
	levelLabel.TextXAlignment = Enum.TextXAlignment.Right

	local barBack = Instance.new("Frame")
	barBack.Position = UDim2.fromOffset(16, 42)
	barBack.Size = UDim2.new(1, -30, 0, 6)
	barBack.BackgroundColor3 = C.barBack
	barBack.BorderSizePixel = 0
	barBack.Parent = entry

	local barFill = Instance.new("Frame")
	barFill.Name = "Fill"
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = C.gold
	barFill.BorderSizePixel = 0
	barFill.Parent = barBack

	local nextLabel = makeLabel(entry, Enum.Font.Fondamento, 16, C.muted)
	nextLabel.Position = UDim2.fromOffset(16, 54)
	nextLabel.Size = UDim2.new(0.6, -16, 0, 20)

	local xpLabel = makeLabel(entry, Enum.Font.Fondamento, 16, C.muted)
	xpLabel.AnchorPoint = Vector2.new(1, 0)
	xpLabel.Position = UDim2.new(1, -14, 0, 54)
	xpLabel.Size = UDim2.new(0.4, 0, 0, 20)
	xpLabel.TextXAlignment = Enum.TextXAlignment.Right

	local function updateDisplay()
		local lvl = level.Value
		local nextAt = nextMilestone(lvl)
		levelLabel.Text = `Lv. {lvl}`
		if nextAt then
			nextLabel.Text = `Next lesson at {nextAt}`
			xpLabel.Text = `{currentXP.Value} / {maxXP.Value} XP`
		else
			nextLabel.Text = "Mastered"
			nextLabel.TextColor3 = C.gold
			xpLabel.Text = ""
		end

		local percent = if nextAt and maxXP.Value > 0
			then math.clamp(currentXP.Value / maxXP.Value, 0, 1)
			else 1
		TweenService:Create(barFill, TweenInfo.new(0.5, Enum.EasingStyle.Quint), {
			Size = UDim2.fromScale(percent, 1),
		}):Play()
	end

	currentXP.Changed:Connect(updateDisplay)
	maxXP.Changed:Connect(updateDisplay)
	level.Changed:Connect(updateDisplay)
	updateDisplay()
end

if weaponData then
	for _, folder in ipairs(weaponData:GetChildren()) do
		task.spawn(createFamilyEntry, folder)
	end
	weaponData.ChildAdded:Connect(createFamilyEntry)
end

-- A page turn when the tab opens.
page:GetPropertyChangedSignal("Visible"):Connect(function()
	if page.Visible and journalFrame.Visible then
		script.pageFlip:Play()
	end
end)
