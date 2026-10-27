-- SPDX-License-Identifier: MIT
--
-- The client side of parties: the invite popup and party notices, the party HUD under
-- the health bars (each other member's name and health), the menu on a name in the
-- INDEX list (invite, remove, leave), and the Party tab of the Journal. PartyService
-- owns the parties; this script reads them from the PartyId, PartyLeader, and
-- PartyOrder player attributes, and sends requests on the Party remote.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("remotes"):WaitForChild("Party") :: RemoteEvent

local maxSize = 4

local C = {
	panel = Color3.fromRGB(22, 18, 14),
	edge = Color3.fromRGB(109, 90, 84),
	gold = Color3.fromRGB(200, 180, 120),
	white = Color3.fromRGB(230, 218, 195),
	muted = Color3.fromRGB(140, 128, 108),
	health = Color3.fromRGB(150, 40, 40),
	track = Color3.fromRGB(40, 30, 28),
	good = Color3.fromRGB(110, 150, 90),
	bad = Color3.fromRGB(160, 70, 60),
}

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "PartyGui"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 5
screenGui.Parent = playerGui

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function edge(parent: Instance)
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.edge
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

local function label(parent: Instance, text: string, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Merriweather
	l.TextSize = size
	l.TextColor3 = color
	l.Text = text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Parent = parent
	return l
end

local function button(parent: Instance, text: string, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = C.panel
	b.BackgroundTransparency = 0.1
	b.Font = Enum.Font.Merriweather
	b.TextSize = 14
	b.TextColor3 = color
	b.Text = text
	b.Parent = parent
	corner(b, 4)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Transparency = 0.4
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	return b
end

-- The members of a player's party in join order, or nil when they have none.
local function membersOf(who: Player): { Player }?
	local id = who:GetAttribute("PartyId")
	if not id then
		return nil
	end
	local members = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other:GetAttribute("PartyId") == id then
			table.insert(members, other)
		end
	end
	table.sort(members, function(a, b)
		return (a:GetAttribute("PartyOrder") or 99) < (b:GetAttribute("PartyOrder") or 99)
	end)
	return members
end

local function inMyParty(other: Player): boolean
	local id = player:GetAttribute("PartyId")
	return id ~= nil and other:GetAttribute("PartyId") == id
end

local function canInvite(other: Player): boolean
	if other == player or other:GetAttribute("PartyId") then
		return false
	end
	local mine = membersOf(player)
	if not mine then
		return true
	end
	return player:GetAttribute("PartyLeader") == true and #mine < maxSize
end

local function isLeader(): boolean
	return player:GetAttribute("PartyLeader") == true
end

-- Notices and the invite popup.

local toast = label(screenGui, "", 18, C.white)
toast.AnchorPoint = Vector2.new(0.5, 1)
toast.Position = UDim2.new(0.5, 0, 1, -180)
toast.Size = UDim2.fromOffset(500, 26)
toast.TextXAlignment = Enum.TextXAlignment.Center
toast.TextTransparency = 1
toast.TextStrokeTransparency = 1
local toastToken = 0

local function showNotice(text: string)
	toastToken += 1
	local token = toastToken
	toast.Text = text
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0.4
	task.delay(3, function()
		if token == toastToken then
			TweenService:Create(toast, TweenInfo.new(0.5), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
		end
	end)
end

local popup = Instance.new("Frame")
popup.Name = "Invite"
popup.AnchorPoint = Vector2.new(0.5, 0)
popup.Position = UDim2.new(0.5, 0, 0, 120)
popup.Size = UDim2.fromOffset(340, 96)
popup.BackgroundColor3 = C.panel
popup.BackgroundTransparency = 0.1
popup.Visible = false
popup.Parent = screenGui
corner(popup, 8)
edge(popup)

local popupText = label(popup, "", 17, C.white)
popupText.Position = UDim2.fromOffset(16, 10)
popupText.Size = UDim2.new(1, -32, 0, 40)
popupText.TextWrapped = true
popupText.TextXAlignment = Enum.TextXAlignment.Center

local acceptButton = button(popup, "Accept", C.good)
acceptButton.Position = UDim2.new(0.5, -110, 1, -40)
acceptButton.Size = UDim2.fromOffset(100, 28)
local declineButton = button(popup, "Decline", C.bad)
declineButton.Position = UDim2.new(0.5, 10, 1, -40)
declineButton.Size = UDim2.fromOffset(100, 28)

local inviteToken = 0
local function closeInvite()
	inviteToken += 1
	popup.Visible = false
end

acceptButton.MouseButton1Click:Connect(function()
	remote:FireServer("Respond", true)
	closeInvite()
end)
declineButton.MouseButton1Click:Connect(function()
	remote:FireServer("Respond", false)
	closeInvite()
end)

remote.OnClientEvent:Connect(function(kind, arg, seconds)
	if kind == "Notice" and type(arg) == "string" then
		showNotice(arg)
	elseif kind == "Invited" and typeof(arg) == "Instance" then
		inviteToken += 1
		local token = inviteToken
		popupText.Text = `{arg.DisplayName} invites you to their party.`
		popup.Visible = true
		task.delay(seconds or 30, function()
			if token == inviteToken then
				popup.Visible = false
			end
		end)
	end
end)

-- The party HUD: one row per other member, under the health and mana bars.

local hud = Instance.new("Frame")
hud.Name = "PartyHud"
hud.Position = UDim2.fromOffset(20, 225)
hud.Size = UDim2.fromOffset(240, 200)
hud.BackgroundTransparency = 1
hud.Parent = screenGui
local hudLayout = Instance.new("UIListLayout")
hudLayout.SortOrder = Enum.SortOrder.LayoutOrder
hudLayout.Padding = UDim.new(0, 6)
hudLayout.Parent = hud

-- The Options menu can hide the HUD with the rest of it.
local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))
pcall(function()
	hud.Visible = Settings.HudVisible("Index")
	Settings.OnHudChanged("Index", function(shown)
		hud.Visible = shown
	end)
end)

local hudRows: { [Player]: { Row: Frame, Fill: Frame, Name: TextLabel } } = {}

local function rebuildHud()
	for _, row in pairs(hudRows) do
		row.Row:Destroy()
	end
	table.clear(hudRows)
	local members = membersOf(player)
	if not members then
		return
	end
	for i, member in ipairs(members) do
		if member ~= player then
			local row = Instance.new("Frame")
			row.LayoutOrder = i
			row.Size = UDim2.fromOffset(220, 30)
			row.BackgroundTransparency = 1
			row.Parent = hud
			local leaderMark = if member:GetAttribute("PartyLeader") then "◆ " else ""
			local name = label(row, leaderMark .. member.DisplayName, 15, C.white)
			name.Size = UDim2.new(1, 0, 0, 18)
			name.TextStrokeTransparency = 0.5
			local track = Instance.new("Frame")
			track.Position = UDim2.fromOffset(0, 20)
			track.Size = UDim2.new(1, 0, 0, 7)
			track.BackgroundColor3 = C.track
			track.BorderSizePixel = 0
			track.Parent = row
			local fill = Instance.new("Frame")
			fill.Size = UDim2.fromScale(1, 1)
			fill.BackgroundColor3 = C.health
			fill.BorderSizePixel = 0
			fill.Parent = track
			hudRows[member] = { Row = row, Fill = fill, Name = name }
		end
	end
end

local sinceHudUpdate = 0
RunService.Heartbeat:Connect(function(dt)
	sinceHudUpdate += dt
	if sinceHudUpdate < 0.2 then
		return
	end
	sinceHudUpdate = 0
	for member, row in pairs(hudRows) do
		local character = member.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.MaxHealth > 0 then
			row.Fill.Size =
				UDim2.fromScale(math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1), 1)
			row.Name.TextColor3 = if humanoid.Health > 0 then C.white else C.muted
		else
			-- Too far away to stream in: the bar keeps its last value, dimmed.
			row.Name.TextColor3 = C.muted
		end
	end
end)

-- The menu on an INDEX name.

local menu = Instance.new("Frame")
menu.Name = "IndexMenu"
menu.Size = UDim2.fromOffset(170, 0)
menu.AutomaticSize = Enum.AutomaticSize.Y
menu.BackgroundColor3 = C.panel
menu.BackgroundTransparency = 0.05
menu.Visible = false
menu.ZIndex = 20
menu.Parent = screenGui
corner(menu, 6)
edge(menu)
local menuPadding = Instance.new("UIPadding")
menuPadding.PaddingTop = UDim.new(0, 6)
menuPadding.PaddingBottom = UDim.new(0, 6)
menuPadding.PaddingLeft = UDim.new(0, 6)
menuPadding.PaddingRight = UDim.new(0, 6)
menuPadding.Parent = menu
local menuLayout = Instance.new("UIListLayout")
menuLayout.Padding = UDim.new(0, 4)
menuLayout.SortOrder = Enum.SortOrder.LayoutOrder
menuLayout.Parent = menu

local function closeMenu()
	menu.Visible = false
	for _, child in ipairs(menu:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
end

local function menuOption(text: string, color: Color3, order: number, action: () -> ())
	local b = button(menu, text, color)
	b.LayoutOrder = order
	b.Size = UDim2.new(1, 0, 0, 26)
	b.ZIndex = 21
	b.MouseButton1Click:Connect(function()
		closeMenu()
		action()
	end)
end

local function openMenu(target: Player, at: Vector2)
	closeMenu()
	local title = label(menu, target.DisplayName, 15, C.gold)
	title.Size = UDim2.new(1, 0, 0, 20)
	title.ZIndex = 21
	title.LayoutOrder = 0
	local any = false
	if canInvite(target) then
		any = true
		menuOption("Invite to party", C.good, 1, function()
			remote:FireServer("Invite", target)
		end)
	end
	if target ~= player and inMyParty(target) and isLeader() then
		any = true
		menuOption("Remove from party", C.bad, 2, function()
			remote:FireServer("Kick", target)
		end)
	end
	if target == player and membersOf(player) then
		any = true
		menuOption("Leave party", C.bad, 3, function()
			remote:FireServer("Leave")
		end)
	end
	if not any then
		local none = label(menu, "Nothing to do here.", 13, C.muted)
		none.Size = UDim2.new(1, 0, 0, 18)
		none.ZIndex = 21
		none.LayoutOrder = 4
	end
	-- Open to the left of the list, which sits at the right edge of the screen.
	menu.AnchorPoint = Vector2.new(1, 0)
	menu.Position = UDim2.fromOffset(at.X - 8, at.Y)
	menu.Visible = true
end

UserInputService.InputBegan:Connect(function(input)
	if not menu.Visible or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end
	local p = input.Position
	local pos, size = menu.AbsolutePosition, menu.AbsoluteSize
	if p.X < pos.X or p.X > pos.X + size.X or p.Y < pos.Y or p.Y > pos.Y + size.Y then
		task.defer(closeMenu)
	end
end)

-- Marks a party member's INDEX entry with a diamond, and makes every entry open the menu.
local function hookEntry(entry: Instance)
	if not entry:IsA("Frame") then
		return
	end
	local target = Players:FindFirstChild(entry.Name)
	if not target or not target:IsA("Player") then
		return
	end
	local mark = label(entry, "◆", 14, C.gold)
	mark.Name = "PartyMark"
	mark.AnchorPoint = Vector2.new(1, 0.5)
	mark.Position = UDim2.new(1, -6, 0.5, 0)
	mark.Size = UDim2.fromOffset(14, 14)
	mark.TextXAlignment = Enum.TextXAlignment.Center
	local function refreshMark()
		mark.Visible = target ~= player and inMyParty(target)
	end
	refreshMark()
	target:GetAttributeChangedSignal("PartyId"):Connect(refreshMark)
	player:GetAttributeChangedSignal("PartyId"):Connect(refreshMark)

	local hit = Instance.new("TextButton")
	hit.Name = "PartyClick"
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.Size = UDim2.fromScale(1, 1)
	hit.ZIndex = 5
	hit.Parent = entry
	hit.MouseButton1Click:Connect(function()
		local pos = entry.AbsolutePosition
		openMenu(target, Vector2.new(pos.X, pos.Y))
	end)
end

task.spawn(function()
	local board = playerGui:WaitForChild("ReplicantLeaderboard")
	local list = board:WaitForChild("Container"):WaitForChild("ScrollingFrame")
	for _, entry in ipairs(list:GetChildren()) do
		hookEntry(entry)
	end
	list.ChildAdded:Connect(hookEntry)
end)

-- The Party tab of the Journal.

local page: Frame? = nil
local membersList: ScrollingFrame? = nil
local othersList: ScrollingFrame? = nil

local function panel(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	heading: string
): ScrollingFrame
	local frame = Instance.new("Frame")
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = C.panel
	frame.BackgroundTransparency = 0.35
	frame.BorderSizePixel = 0
	frame.Parent = parent
	corner(frame, 8)
	edge(frame)
	local head = label(frame, heading, 20, C.gold)
	head.Position = UDim2.fromOffset(16, 8)
	head.Size = UDim2.new(1, -32, 0, 26)
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(16, 42)
	list.Size = UDim2.new(1, -28, 1, -52)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 3
	list.ScrollBarImageColor3 = C.edge
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = list
	return list
end

local function row(list: Instance, order: number, text: string, color: Color3): Frame
	local r = Instance.new("Frame")
	r.LayoutOrder = order
	r.Size = UDim2.new(1, -6, 0, 30)
	r.BackgroundTransparency = 1
	r.Parent = list
	local name = label(r, text, 17, color)
	name.Size = UDim2.new(1, -120, 1, 0)
	return r
end

local function rowButton(r: Frame, text: string, color: Color3, action: () -> ())
	local b = button(r, text, color)
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, 0, 0.5, 0)
	b.Size = UDim2.fromOffset(110, 26)
	b.MouseButton1Click:Connect(action)
end

local function refreshPage()
	if not membersList or not othersList then
		return
	end
	for _, list in ipairs({ membersList, othersList }) do
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
	end

	local members = membersOf(player)
	if members then
		for i, member in ipairs(members) do
			local isThisLeader = member:GetAttribute("PartyLeader") == true
			local text = (if isThisLeader then "◆ " else "") .. member.DisplayName
			if member == player then
				text ..= "  (you)"
			end
			local r = row(membersList, i, text, if isThisLeader then C.gold else C.white)
			if member == player then
				rowButton(r, "Leave", C.bad, function()
					remote:FireServer("Leave")
				end)
			elseif isLeader() then
				rowButton(r, "Remove", C.bad, function()
					remote:FireServer("Kick", member)
				end)
			end
		end
		local note = row(
			membersList,
			10,
			`{#members} of {maxSize}. The leader (◆) invites and challenges bosses.`,
			C.muted
		)
		note.Size = UDim2.new(1, -6, 0, 40)
		local noteText = note:FindFirstChildOfClass("TextLabel") :: TextLabel
		noteText.TextWrapped = true
		noteText.Size = UDim2.fromScale(1, 1)
	else
		local r = row(membersList, 1, "You are not in a party.", C.muted)
		r.Size = UDim2.new(1, -6, 0, 60)
		local text = r:FindFirstChildOfClass("TextLabel") :: TextLabel
		text.Size = UDim2.fromScale(1, 1)
		text.TextWrapped = true
		text.Text =
			"You are not in a party. Invite a player from the list, or click a name in INDEX."
	end

	local order = 0
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player and not inMyParty(other) then
			order += 1
			local busy = other:GetAttribute("PartyId") ~= nil
			local r = row(othersList, order, other.DisplayName, if busy then C.muted else C.white)
			if busy then
				local tag = label(r, "In a party", 14, C.muted)
				tag.AnchorPoint = Vector2.new(1, 0.5)
				tag.Position = UDim2.new(1, 0, 0.5, 0)
				tag.Size = UDim2.fromOffset(110, 26)
				tag.TextXAlignment = Enum.TextXAlignment.Center
			elseif canInvite(other) then
				rowButton(r, "Invite", C.good, function()
					remote:FireServer("Invite", other)
				end)
			end
		end
	end
	if order == 0 then
		row(othersList, 1, "Nobody else is here.", C.muted)
	end
end

task.spawn(function()
	local journal = playerGui:WaitForChild("QuestGUI"):WaitForChild("JournalFrame")
	page = journal:WaitForChild("PartyPage") :: Frame
	membersList = panel(page, UDim2.fromScale(0, 0), UDim2.fromScale(0.48, 1), "Your Party")
	othersList = panel(page, UDim2.fromScale(0.52, 0), UDim2.fromScale(0.48, 1), "Players Here")
	refreshPage()
	page.Changed:Connect(function(property)
		if property == "Visible" then
			refreshPage()
		end
	end)
end)

-- Party changes reach every client as attribute changes.
local function watchPlayer(other: Player)
	for _, attribute in ipairs({ "PartyId", "PartyLeader", "PartyOrder" }) do
		other:GetAttributeChangedSignal(attribute):Connect(function()
			rebuildHud()
			refreshPage()
		end)
	end
end

for _, other in ipairs(Players:GetPlayers()) do
	watchPlayer(other)
end
Players.PlayerAdded:Connect(function(other)
	watchPlayer(other)
	refreshPage()
end)
Players.PlayerRemoving:Connect(function()
	task.defer(function()
		rebuildHud()
		refreshPage()
	end)
end)
rebuildHud()
