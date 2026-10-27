--!strict
-- SPDX-License-Identifier: MIT
--
-- Turns the Journal into a window with six tabs in its header: Quests, Titles,
-- Mastery, Lore, Stats, and Party. QuestClient still opens and closes the Journal and
-- fills the Quests tab. This script makes a page frame for each of the other tabs
-- (TitlesPage, MasteryPage, LorePage, StatsPage, and PartyPage, in the JournalFrame),
-- which TitleSelector, ChronicleUI, LoreClient, StatsClient, and PartyClient fill, and
-- shows the page of the chosen tab. The chosen tab is in the Tab attribute of the
-- JournalFrame, and it stays chosen while the Journal is closed.

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local journalFrame = playerGui:WaitForChild("QuestGUI"):WaitForChild("JournalFrame") :: GuiObject
local header = journalFrame:WaitForChild("Header") :: GuiObject
local questList = journalFrame:WaitForChild("QuestList") :: GuiObject
local questDetail = journalFrame:WaitForChild("QuestDetail") :: GuiObject

local tabs = { "Quests", "Titles", "Mastery", "Lore", "Stats", "Party" }

-- The header title colors: the chosen tab takes the old JOURNAL title color.
local selectedColor = Color3.fromRGB(255, 201, 162)
local idleColor = Color3.fromRGB(140, 128, 108)

-- The pages cover the area of the quest list and the quest detail together.
local pageArea = {
	position = UDim2.fromScale(questList.Position.X.Scale, questList.Position.Y.Scale),
	size = UDim2.fromScale(
		questDetail.Position.X.Scale + questDetail.Size.X.Scale - questList.Position.X.Scale,
		questList.Size.Y.Scale
	),
}

local pages: { [string]: GuiObject } = {}

for _, name in ipairs({ "Titles", "Mastery", "Lore", "Stats", "Party" }) do
	local page = Instance.new("Frame")
	page.Name = name .. "Page"
	page.Position = pageArea.position
	page.Size = pageArea.size
	page.BackgroundTransparency = 1
	page.Visible = false
	page.Parent = journalFrame
	pages[name] = page
end

local oldTitle = header:FindFirstChild("Title")
if oldTitle and oldTitle:IsA("GuiObject") then
	oldTitle.Visible = false
end

local tabBar = Instance.new("Frame")
tabBar.Name = "Tabs"
tabBar.Size = UDim2.fromScale(1, 1)
tabBar.BackgroundTransparency = 1
tabBar.Parent = header

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Padding = UDim.new(0, 0)
tabLayout.Parent = tabBar

local tabButtons: { [string]: TextButton } = {}

local function showTab(name: string)
	journalFrame:SetAttribute("Tab", name)
	questList.Visible = name == "Quests"
	-- QuestClient shows the detail panel on the Quests tab, and only for a selected
	-- quest; showing it here showed the empty template.
	if name ~= "Quests" then
		questDetail.Visible = false
	end
	for pageName, page in pairs(pages) do
		page.Visible = pageName == name
	end
	for tabName, button in pairs(tabButtons) do
		button.TextColor3 = if tabName == name then selectedColor else idleColor
	end
end

for i, name in ipairs(tabs) do
	local button = Instance.new("TextButton")
	button.Name = name
	button.LayoutOrder = i
	-- Each tab takes an equal share of the header, and its text shrinks to fit a small
	-- screen.
	button.Size = UDim2.fromScale(0.96 / #tabs, 0.9)
	button.BackgroundTransparency = 1
	button.AutoButtonColor = false
	button.Font = Enum.Font.Bodoni
	button.TextScaled = true
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize = 30
	textLimit.Parent = button
	button.Text = string.upper(name)
	button.Parent = tabBar
	tabButtons[name] = button

	button.MouseButton1Click:Connect(function()
		showTab(name)
	end)
	button.MouseEnter:Connect(function()
		if journalFrame:GetAttribute("Tab") ~= name then
			button.TextColor3 = selectedColor:Lerp(idleColor, 0.4)
		end
	end)
	button.MouseLeave:Connect(function()
		if journalFrame:GetAttribute("Tab") ~= name then
			button.TextColor3 = idleColor
		end
	end)
end

showTab("Quests")
