--!strict
-- SPDX-License-Identifier: MIT
--
-- The Stats tab of the Journal: the character (race, health, mana, and multipliers),
-- the attribute points, the combat record, and the player's progress. JournalTabs
-- makes the page, and StatsServer sends the numbers each time the page opens, so they
-- are always the save's own values.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local journalFrame = playerGui:WaitForChild("QuestGUI"):WaitForChild("JournalFrame")
local page = journalFrame:WaitForChild("StatsPage") :: GuiObject
local statsRemote =
	ReplicatedStorage:WaitForChild("remotes"):WaitForChild("RequestStats") :: RemoteFunction

local C = {
	panel = Color3.fromRGB(22, 18, 14),
	edge = Color3.fromRGB(109, 90, 84),
	gold = Color3.fromRGB(200, 180, 120),
	white = Color3.fromRGB(230, 218, 195),
	muted = Color3.fromRGB(140, 128, 108),
	rule = Color3.fromRGB(70, 60, 50),
}

local function panel(position: UDim2, size: UDim2): ScrollingFrame
	local frame = Instance.new("Frame")
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = C.panel
	frame.BackgroundTransparency = 0.35
	frame.BorderSizePixel = 0
	frame.Parent = page
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.edge
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(16, 10)
	list.Size = UDim2.new(1, -28, 1, -18)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 3
	list.ScrollBarImageColor3 = C.edge
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = list
	return list
end

local left = panel(UDim2.fromScale(0, 0), UDim2.fromScale(0.49, 1))
local right = panel(UDim2.fromScale(0.51, 0), UDim2.fromScale(0.49, 1))

local function clear(list: ScrollingFrame)
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local order = 0

local function header(list: ScrollingFrame, text: string)
	order += 1
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 34)
	label.Font = Enum.Font.Fondamento
	label.TextSize = 20
	label.TextColor3 = C.gold
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Bottom
	label.Text = text
	label.LayoutOrder = order
	label.Parent = list

	order += 1
	local rule = Instance.new("Frame")
	rule.BackgroundColor3 = C.rule
	rule.BorderSizePixel = 0
	rule.Size = UDim2.new(1, 0, 0, 1)
	rule.LayoutOrder = order
	rule.Parent = list
end

local function row(list: ScrollingFrame, name: string, value: string)
	order += 1
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, 24)
	frame.LayoutOrder = order
	frame.Parent = list

	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.fromScale(0.6, 1)
	nameLabel.Font = Enum.Font.Merriweather
	nameLabel.TextSize = 15
	nameLabel.TextColor3 = C.muted
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = frame

	local valueLabel = Instance.new("TextLabel")
	valueLabel.BackgroundTransparency = 1
	valueLabel.Position = UDim2.fromScale(0.6, 0)
	-- Clear of the scrollbar, so long values are not cut off at the edge.
	valueLabel.Size = UDim2.new(0.4, -14, 1, 0)
	valueLabel.Font = Enum.Font.Merriweather
	valueLabel.TextSize = 15
	valueLabel.TextColor3 = C.white
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.Text = value
	valueLabel.Parent = frame
end

local function times(value: number): string
	return string.format("x%.2f", value)
end

-- Big numbers with thousands separators: 314850 reads as 314,850.
local function grouped(value: number): string
	local text = tostring(math.floor(value))
	local result = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (result:gsub("^,", ""))
end

local function fill(stats: any)
	clear(left)
	clear(right)
	order = 0

	local c = stats.Character
	header(left, "CHARACTER")
	row(left, "Race", c.Race)
	row(left, "Armor", c.Armor)
	row(left, "Max health", tostring(c.MaxHealth))
	row(left, "Max mana", tostring(c.MaxMana))
	row(left, "Damage", times(c.Damage))
	row(left, "Defense", times(c.Defense))
	row(left, "Regeneration", times(c.Regen))
	row(left, "Liturgy gain", times(c.LiturgyGain))
	row(left, "Dash i-frames", string.format("%.1fs", c.Dash))
	row(left, "Slide", string.format("%.1fs", c.Slide))

	local a = stats.Attributes
	header(left, "ATTRIBUTES")
	row(left, "Vitality", tostring(a.Vitality))
	row(left, "Stamina", tostring(a.Stamina))
	row(left, "Strength", tostring(a.Strength))
	row(left, "Dexterity", tostring(a.Dexterity))
	row(left, "Magic", tostring(a.Magic))
	row(left, "Unspent points", tostring(a.Unspent))

	local k = stats.Combat
	header(right, "COMBAT RECORD")
	row(right, "Players defeated", grouped(k.Kills))
	row(right, "Deaths", grouped(k.Deaths))
	row(right, "Ratio", string.format("%.2f", k.Ratio))

	local p = stats.Progress
	header(right, "PROGRESS")
	row(right, "Quests completed", tostring(p.Quests))
	row(right, "Lore found", p.Lore .. " / " .. p.LoreTotal)
	row(right, "Titles", p.Titles .. " / " .. p.TitlesTotal)
	row(right, "Races found", p.Races .. " / " .. p.RacesTotal)
	row(right, "Weapons mastered", p.Mastered .. " / " .. p.Weapons)
	row(right, "Liturgy", grouped(p.Liturgy))
	row(right, "Void Shards", grouped(p.Shards))
end

local function refresh()
	local ok, stats = pcall(function()
		return statsRemote:InvokeServer()
	end)
	if ok and type(stats) == "table" then
		fill(stats)
	end
end

page:GetPropertyChangedSignal("Visible"):Connect(function()
	if page.Visible then
		refresh()
	end
end)
