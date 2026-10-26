--!strict
-- SPDX-License-Identifier: MIT
--
-- The lore codex on the client: the reader that opens over the screen when the player
-- reads a lore object, and the Lore tab of the Journal, which lists every entry by
-- region (unread ones as "? ? ?") and shows the chosen one. JournalTabs makes the page.
-- The read entries come from the LoreFound player attribute, which DataManager keeps.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LoreConfig = require(ReplicatedStorage.modules:WaitForChild("LoreConfig"))
local readRemote = ReplicatedStorage:WaitForChild("Lore"):WaitForChild("Read") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local journalFrame = playerGui:WaitForChild("QuestGUI"):WaitForChild("JournalFrame")
local page = journalFrame:WaitForChild("LorePage") :: GuiObject

local C = {
	bg = Color3.fromRGB(14, 12, 10),
	panel = Color3.fromRGB(22, 18, 14),
	edge = Color3.fromRGB(109, 90, 84),
	gold = Color3.fromRGB(200, 180, 120),
	white = Color3.fromRGB(230, 218, 195),
	muted = Color3.fromRGB(140, 128, 108),
	dim = Color3.fromRGB(78, 70, 60),
	selected = Color3.fromRGB(40, 32, 20),
	violet = Color3.fromRGB(170, 130, 230),
}

local italic = Font.new(
	"rbxasset://fonts/families/Merriweather.json",
	Enum.FontWeight.Regular,
	Enum.FontStyle.Italic
)

-- Entry IDs by region, in a stable order.
local byRegion: { [string]: { string } } = {}
local total = 0
for loreId, entry in pairs(LoreConfig.Entries) do
	byRegion[entry.Region] = byRegion[entry.Region] or {}
	table.insert(byRegion[entry.Region], loreId)
	total += 1
end
for _, ids in pairs(byRegion) do
	table.sort(ids, function(a, b)
		return LoreConfig.Entries[a].Title < LoreConfig.Entries[b].Title
	end)
end

local function foundSet(): { [string]: boolean }
	local set = {}
	for loreId in string.gmatch(player:GetAttribute("LoreFound") or "", "[^,]+") do
		set[loreId] = true
	end
	return set
end

local function panel(parent: Instance, position: UDim2, size: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = C.panel
	frame.BackgroundTransparency = 0.35
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.edge
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
	return frame
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = props.Font or Enum.Font.Merriweather
	if props.FontFace then
		label.FontFace = props.FontFace
	end
	label.Text = props.Text or ""
	label.TextColor3 = props.Color or C.white
	label.TextSize = props.TextSize or 16
	label.TextWrapped = props.Wrapped == true
	label.TextXAlignment = props.AlignX or Enum.TextXAlignment.Left
	label.TextYAlignment = props.AlignY or Enum.TextYAlignment.Center
	label.Position = props.Position or UDim2.new()
	label.Size = props.Size or UDim2.fromScale(1, 1)
	label.AutomaticSize = props.Auto or Enum.AutomaticSize.None
	label.LayoutOrder = props.Order or 0
	label.Parent = parent
	return label
end

-- Fills a frame with an entry's title, region, and paragraphs. Used by the Journal page
-- and the reader.
local function fillEntry(holder: Instance, loreId: string, titleSize: number)
	for _, child in ipairs(holder:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local entry = LoreConfig.Entries[loreId]
	if not entry then
		return
	end
	text(holder, {
		Text = entry.Title,
		Font = Enum.Font.Fondamento,
		Color = C.gold,
		TextSize = titleSize,
		Size = UDim2.new(1, 0, 0, titleSize + 8),
		Wrapped = true,
		Auto = Enum.AutomaticSize.Y,
		Order = 1,
	})
	local kindNames = {
		Echo = "an echo",
		Tablet = "a tablet",
		Journal = "a journal",
		Account = "as told to you",
	}
	local kind = kindNames[entry.Kind] or "a journal"
	text(holder, {
		Text = entry.Region .. ", " .. kind,
		FontFace = italic,
		Color = if entry.Kind == "Echo" then C.violet else C.muted,
		TextSize = 14,
		Size = UDim2.new(1, 0, 0, 20),
		Order = 2,
	})
	for i, paragraph in ipairs(entry.Text) do
		text(holder, {
			Text = paragraph,
			FontFace = if entry.Kind == "Echo"
				then italic
				else Font.fromEnum(Enum.Font.Merriweather),
			Color = if entry.Kind == "Echo" then C.violet else C.white,
			TextSize = 17,
			Size = UDim2.fromScale(1, 0),
			Wrapped = true,
			Auto = Enum.AutomaticSize.Y,
			Order = 2 + i,
		})
	end
end

local function stack(parent: Instance, padding: number)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, padding)
	layout.Parent = parent
end

---------------------------------------------------------------------------------------
-- The Journal's Lore tab.
---------------------------------------------------------------------------------------

local listPanel = panel(page, UDim2.fromScale(0, 0), UDim2.fromScale(0.36, 1))
local countLabel = text(listPanel, {
	Font = Enum.Font.Fondamento,
	Color = C.gold,
	TextSize = 20,
	AlignX = Enum.TextXAlignment.Center,
	Position = UDim2.fromOffset(0, 8),
	Size = UDim2.new(1, 0, 0, 26),
})
local list = Instance.new("ScrollingFrame")
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.Position = UDim2.fromOffset(12, 40)
list.Size = UDim2.new(1, -20, 1, -48)
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.ScrollBarThickness = 3
list.ScrollBarImageColor3 = C.edge
list.Parent = listPanel
stack(list, 2)

local detailPanel = panel(page, UDim2.fromScale(0.39, 0), UDim2.fromScale(0.61, 1))
local detail = Instance.new("ScrollingFrame")
detail.BackgroundTransparency = 1
detail.BorderSizePixel = 0
detail.Position = UDim2.fromOffset(20, 16)
detail.Size = UDim2.new(1, -36, 1, -28)
detail.CanvasSize = UDim2.new()
detail.AutomaticCanvasSize = Enum.AutomaticSize.Y
detail.ScrollBarThickness = 3
detail.ScrollBarImageColor3 = C.edge
detail.Parent = detailPanel
stack(detail, 10)

local selectedId: string? = nil

local function showHint(message: string)
	for _, child in ipairs(detail:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	text(detail, {
		Text = message,
		FontFace = italic,
		Color = C.muted,
		TextSize = 16,
		Size = UDim2.fromScale(1, 0),
		Wrapped = true,
		Auto = Enum.AutomaticSize.Y,
	})
end

local rebuildList

local function selectEntry(loreId: string)
	selectedId = loreId
	fillEntry(detail, loreId, 26)
	rebuildList()
end

function rebuildList()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local found = foundSet()
	local foundCount = 0
	local order = 0
	for _, region in ipairs(LoreConfig.Regions) do
		local ids = byRegion[region]
		if not ids then
			continue
		end
		local regionFound = 0
		for _, loreId in ipairs(ids) do
			if found[loreId] then
				regionFound += 1
			end
		end
		foundCount += regionFound

		order += 1
		text(list, {
			Text = string.upper(region) .. "   " .. regionFound .. "/" .. #ids,
			Font = Enum.Font.Fondamento,
			Color = if regionFound == #ids then C.gold else C.muted,
			TextSize = 15,
			AlignY = Enum.TextYAlignment.Bottom,
			Size = UDim2.new(1, 0, 0, 28),
			Order = order,
		})
		for _, loreId in ipairs(ids) do
			order += 1
			local isFound = found[loreId] == true
			local row = Instance.new("TextButton")
			row.AutoButtonColor = false
			row.BackgroundColor3 = C.selected
			row.BackgroundTransparency = if loreId == selectedId then 0.2 else 1
			row.BorderSizePixel = 0
			row.Size = UDim2.new(1, -4, 0, 26)
			row.LayoutOrder = order
			row.Font = Enum.Font.Merriweather
			row.TextSize = 15
			row.TextXAlignment = Enum.TextXAlignment.Left
			row.Text = "   " .. (if isFound then LoreConfig.Entries[loreId].Title else "? ? ?")
			row.TextColor3 = if isFound then C.white else C.dim
			row.TextTruncate = Enum.TextTruncate.AtEnd
			row.Parent = list
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 4)
			corner.Parent = row
			if isFound then
				row.MouseButton1Click:Connect(function()
					selectEntry(loreId)
				end)
			end
		end
	end
	countLabel.Text = string.format("LORE   %d / %d", foundCount, total)
	if not selectedId then
		showHint(
			if foundCount == 0
				then "Nothing found yet. Look for carved tablets, journals left behind, and violet echoes of the Void."
				else "Choose an entry to read it again."
		)
	end
end

player:GetAttributeChangedSignal("LoreFound"):Connect(rebuildList)
page:GetPropertyChangedSignal("Visible"):Connect(function()
	if page.Visible then
		rebuildList()
	end
end)
rebuildList()

---------------------------------------------------------------------------------------
-- The reader, shown over the screen when the player reads a lore object.
---------------------------------------------------------------------------------------

local readerGui = Instance.new("ScreenGui")
readerGui.Name = "LoreReader"
readerGui.ResetOnSpawn = false
readerGui.IgnoreGuiInset = true
readerGui.DisplayOrder = 20
readerGui.Enabled = false
readerGui.Parent = playerGui

local reader = Instance.new("CanvasGroup")
reader.AnchorPoint = Vector2.new(0.5, 0.5)
reader.Position = UDim2.fromScale(0.5, 0.5)
reader.Size = UDim2.fromScale(0.36, 0.56)
reader.BackgroundColor3 = C.bg
reader.BackgroundTransparency = 0.02
reader.BorderSizePixel = 0
reader.Parent = readerGui
local readerCorner = Instance.new("UICorner")
readerCorner.CornerRadius = UDim.new(0, 10)
readerCorner.Parent = reader
local readerStroke = Instance.new("UIStroke")
readerStroke.Color = C.edge
readerStroke.Thickness = 1.5
readerStroke.Parent = reader
local readerSize = Instance.new("UISizeConstraint")
readerSize.MinSize = Vector2.new(360, 300)
readerSize.MaxSize = Vector2.new(640, 560)
readerSize.Parent = reader

local readerBody = Instance.new("ScrollingFrame")
readerBody.BackgroundTransparency = 1
readerBody.BorderSizePixel = 0
readerBody.Position = UDim2.fromOffset(26, 22)
readerBody.Size = UDim2.new(1, -46, 1, -78)
readerBody.CanvasSize = UDim2.new()
readerBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
readerBody.ScrollBarThickness = 3
readerBody.ScrollBarImageColor3 = C.edge
readerBody.Parent = reader
stack(readerBody, 10)

local readerFooter = text(reader, {
	FontFace = italic,
	Color = C.muted,
	TextSize = 14,
	AlignX = Enum.TextXAlignment.Center,
	Position = UDim2.new(0, 0, 1, -44),
	Size = UDim2.new(1, 0, 0, 20),
})
local closeButton = Instance.new("TextButton")
closeButton.Text = "Close"
closeButton.Font = Enum.Font.Fondamento
closeButton.TextSize = 18
closeButton.TextColor3 = C.gold
closeButton.BackgroundTransparency = 1
closeButton.AnchorPoint = Vector2.new(0.5, 0)
closeButton.Position = UDim2.new(0.5, 0, 1, -24)
closeButton.Size = UDim2.fromOffset(120, 20)
closeButton.Parent = reader

local readerOpenAt: Vector3? = nil

local function closeReader()
	if not readerGui.Enabled then
		return
	end
	readerOpenAt = nil
	local fade = TweenService:Create(reader, TweenInfo.new(0.2), { GroupTransparency = 1 })
	fade:Play()
	fade.Completed:Wait()
	if not readerOpenAt then
		readerGui.Enabled = false
	end
end

readRemote.OnClientEvent:Connect(function(loreId: string, isNew: boolean)
	if not LoreConfig.Entries[loreId] then
		return
	end
	fillEntry(readerBody, loreId, 28)
	readerBody.CanvasPosition = Vector2.zero
	readerFooter.Text = if isNew
		then "Added to the Lore of your Journal (J)."
		else "Already in your Journal."
	readerFooter.TextColor3 = if isNew then C.gold else C.muted

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	readerOpenAt = root and root.Position
	reader.GroupTransparency = 1
	readerGui.Enabled = true
	TweenService:Create(reader, TweenInfo.new(0.25), { GroupTransparency = 0 }):Play()

	selectedId = loreId
	rebuildList()
end)

closeButton.MouseButton1Click:Connect(closeReader)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not readerGui.Enabled then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
		closeReader()
	end
end)

-- Walking away closes the reader.
RunService.Heartbeat:Connect(function()
	if not readerGui.Enabled or not readerOpenAt then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or (root.Position - readerOpenAt).Magnitude > 12 then
		closeReader()
	end
end)
