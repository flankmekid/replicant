--!strict
-- SPDX-License-Identifier: MIT
--
-- Client UI controller for the Curio Merchant. Displays the merchant trade window,
-- lists all sellable relics, trinkets, and offerings in the player's inventory,
-- and allows selling single items, item stacks, or all curios in one click.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local TrinketConfig =
	require(ReplicatedStorage:WaitForChild("modules"):WaitForChild("TrinketConfig"))

local merchantFolder = ReplicatedStorage:WaitForChild("MerchantRemotes")
local queryFunction = merchantFolder:WaitForChild("Query") :: RemoteFunction
local sellFunction = merchantFolder:WaitForChild("Sell") :: RemoteFunction
local openEvent = merchantFolder:WaitForChild("OpenMerchant") :: RemoteEvent

local localOpenEvent = merchantFolder:FindFirstChild("LocalOpenMerchant") :: BindableEvent?
if not localOpenEvent then
	localOpenEvent = Instance.new("BindableEvent")
	localOpenEvent.Name = "LocalOpenMerchant"
	localOpenEvent.Parent = merchantFolder
end

-- Palette
local C = {
	bg = Color3.fromRGB(15, 13, 17),
	card = Color3.fromRGB(24, 21, 28),
	cardHover = Color3.fromRGB(34, 29, 40),
	border = Color3.fromRGB(95, 78, 55),
	gold = Color3.fromRGB(235, 205, 135),
	goldBright = Color3.fromRGB(255, 225, 160),
	textWhite = Color3.fromRGB(240, 235, 225),
	textMuted = Color3.fromRGB(160, 150, 140),
	green = Color3.fromRGB(90, 200, 120),
	btnBg = Color3.fromRGB(40, 32, 25),
	btnHover = Color3.fromRGB(60, 48, 36),
	btnStroke = Color3.fromRGB(140, 110, 70),
}

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "CurioMerchantGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 7
screenGui.Parent = playerGui

local window = Instance.new("Frame")
window.Name = "Window"
window.Size = UDim2.fromOffset(480, 520)
window.Position = UDim2.new(0.5, 0, 0.5, 0)
window.AnchorPoint = Vector2.new(0.5, 0.5)
window.BackgroundColor3 = C.bg
window.BackgroundTransparency = 0.05
window.BorderSizePixel = 0
window.Visible = false
window.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = window

local stroke = Instance.new("UIStroke")
stroke.Color = C.border
stroke.Thickness = 1.5
stroke.Parent = window

local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 18)
pad.PaddingBottom = UDim.new(0, 18)
pad.PaddingLeft = UDim.new(0, 20)
pad.PaddingRight = UDim.new(0, 20)
pad.Parent = window

-- Header
local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "Title"
titleLabel.Size = UDim2.new(1, -30, 0, 24)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.Merriweather
titleLabel.TextSize = 20
titleLabel.TextColor3 = C.goldBright
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Text = "MAREN — THE MERCHANT"
titleLabel.Parent = window

local subtitleLabel = Instance.new("TextLabel")
subtitleLabel.Name = "Subtitle"
subtitleLabel.Position = UDim2.fromOffset(0, 26)
subtitleLabel.Size = UDim2.new(1, -30, 0, 16)
subtitleLabel.BackgroundTransparency = 1
subtitleLabel.Font = Enum.Font.Merriweather
subtitleLabel.TextSize = 12
subtitleLabel.TextColor3 = C.textMuted
subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
subtitleLabel.Text = "Sell relics, offerings, and ancient antiquities for Liturgy."
subtitleLabel.Parent = window

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseButton"
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.fromScale(1, 0)
closeBtn.Size = UDim2.fromOffset(26, 26)
closeBtn.BackgroundTransparency = 1
closeBtn.Font = Enum.Font.Merriweather
closeBtn.TextSize = 18
closeBtn.TextColor3 = C.textMuted
closeBtn.Text = "X"
closeBtn.Parent = window

-- Balance bar
local balanceFrame = Instance.new("Frame")
balanceFrame.Name = "BalanceFrame"
balanceFrame.Position = UDim2.fromOffset(0, 48)
balanceFrame.Size = UDim2.new(1, 0, 0, 26)
balanceFrame.BackgroundTransparency = 1
balanceFrame.Parent = window

local liturgyLabel = Instance.new("TextLabel")
liturgyLabel.Name = "LiturgyLabel"
liturgyLabel.Size = UDim2.new(1, 0, 1, 0)
liturgyLabel.BackgroundTransparency = 1
liturgyLabel.Font = Enum.Font.RobotoMono
liturgyLabel.TextSize = 13
liturgyLabel.TextColor3 = C.gold
liturgyLabel.TextXAlignment = Enum.TextXAlignment.Left
liturgyLabel.Text = "Liturgy: --"
liturgyLabel.Parent = balanceFrame

-- Scroll area
local scroll = Instance.new("ScrollingFrame")
scroll.Name = "ItemsScroll"
scroll.Position = UDim2.fromOffset(0, 80)
scroll.Size = UDim2.new(1, 0, 1, -145)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.ScrollBarImageColor3 = C.border
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = window

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 8)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = scroll

-- Empty placeholder label
local emptyLabel = Instance.new("TextLabel")
emptyLabel.Name = "EmptyLabel"
emptyLabel.Size = UDim2.new(1, 0, 0, 120)
emptyLabel.BackgroundTransparency = 1
emptyLabel.Font = Enum.Font.Merriweather
emptyLabel.TextSize = 13
emptyLabel.TextColor3 = C.textMuted
emptyLabel.TextWrapped = true
emptyLabel.Text =
	"You have no relics or offerings in your inventory.\n\nExplore ruins, find curios in the wild, or defeat enemies to collect trinkets."
emptyLabel.Visible = false
emptyLabel.Parent = scroll

-- Footer bar
local footer = Instance.new("Frame")
footer.Name = "Footer"
footer.Position = UDim2.new(0, 0, 1, -55)
footer.Size = UDim2.new(1, 0, 0, 50)
footer.BackgroundTransparency = 1
footer.Parent = window

local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "StatusLabel"
statusLabel.Size = UDim2.new(1, 0, 0, 14)
statusLabel.Position = UDim2.fromOffset(0, -6)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Merriweather
statusLabel.TextSize = 12
statusLabel.TextColor3 = C.green
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Text = ""
statusLabel.Parent = footer

local sellAllBtn = Instance.new("TextButton")
sellAllBtn.Name = "SellAllButton"
sellAllBtn.Position = UDim2.fromOffset(0, 14)
sellAllBtn.Size = UDim2.new(1, 0, 0, 36)
sellAllBtn.BackgroundColor3 = C.btnBg
sellAllBtn.BorderSizePixel = 0
sellAllBtn.Font = Enum.Font.Merriweather
sellAllBtn.TextSize = 14
sellAllBtn.TextColor3 = C.goldBright
sellAllBtn.Text = "SELL ALL RELICS"
sellAllBtn.Parent = footer

local sellAllCorner = Instance.new("UICorner")
sellAllCorner.CornerRadius = UDim.new(0, 6)
sellAllCorner.Parent = sellAllBtn

local sellAllStroke = Instance.new("UIStroke")
sellAllStroke.Color = C.btnStroke
sellAllStroke.Thickness = 1.2
sellAllStroke.Parent = sellAllBtn

-- Functions
local isOpen = false
local currentData: any = nil

local function close()
	if not isOpen then
		return
	end
	isOpen = false
	window.Visible = false
end

closeBtn.MouseButton1Click:Connect(close)

local function commaValue(amount: number): string
	local formatted = tostring(math.floor(amount))
	while true do
		local k
		formatted, k = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
		if k == 0 then
			break
		end
	end
	return formatted
end

local function setStatus(msg: string, isError: boolean?)
	statusLabel.TextColor3 = if isError then Color3.fromRGB(230, 90, 80) else C.green
	statusLabel.Text = msg
	task.delay(4, function()
		if statusLabel.Text == msg then
			statusLabel.Text = ""
		end
	end)
end

local function refreshUI(data: any)
	currentData = data
	liturgyLabel.Text = `Liturgy: {commaValue(data.Liturgy or 0)}`
		.. (
			data.VoidShards and data.VoidShards > 0 and `  ·  Void Shards: {data.VoidShards}` or ""
		)

	-- Clear old item cards
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local items = data.Items or {}
	if #items == 0 then
		emptyLabel.Visible = true
		sellAllBtn.Visible = false
		return
	end

	emptyLabel.Visible = false
	sellAllBtn.Visible = true

	local totalCount = 0
	local totalValue = 0
	for _, item in ipairs(items) do
		totalCount += item.Amount
		totalValue += item.TotalValue
	end

	sellAllBtn.Text = `SELL ALL RELICS ({totalCount} items · +{commaValue(totalValue)} Liturgy)`

	for _, item in ipairs(items) do
		local card = Instance.new("Frame")
		card.Name = "ItemCard_" .. item.Id
		card.Size = UDim2.new(1, -8, 0, 60)
		card.BackgroundColor3 = C.card
		card.BorderSizePixel = 0
		card.Parent = scroll

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 6)
		cardCorner.Parent = card

		local cardStroke = Instance.new("UIStroke")
		cardStroke.Color = Color3.fromRGB(55, 45, 60)
		cardStroke.Thickness = 1
		cardStroke.Parent = card

		local cardPad = Instance.new("UIPadding")
		cardPad.PaddingLeft = UDim.new(0, 12)
		cardPad.PaddingRight = UDim.new(0, 12)
		cardPad.PaddingTop = UDim.new(0, 8)
		cardPad.PaddingBottom = UDim.new(0, 8)
		cardPad.Parent = card

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "ItemName"
		nameLabel.Size = UDim2.new(1, -170, 0, 18)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.Merriweather
		nameLabel.TextSize = 14
		nameLabel.TextColor3 = C.textWhite
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Text = item.Name
		nameLabel.Parent = card

		local rarityColor = TrinketConfig.GetRarityColor(item.Rarity)
		local rarityBadge = Instance.new("TextLabel")
		rarityBadge.Name = "RarityBadge"
		rarityBadge.Position = UDim2.fromOffset(0, 22)
		rarityBadge.Size = UDim2.new(0, 80, 0, 14)
		rarityBadge.BackgroundTransparency = 1
		rarityBadge.Font = Enum.Font.RobotoMono
		rarityBadge.TextSize = 11
		rarityBadge.TextColor3 = rarityColor
		rarityBadge.TextXAlignment = Enum.TextXAlignment.Left
		rarityBadge.Text = item.Rarity:upper()
		rarityBadge.Parent = card

		local countLabel = Instance.new("TextLabel")
		countLabel.Name = "CountLabel"
		countLabel.Position = UDim2.fromOffset(90, 22)
		countLabel.Size = UDim2.new(1, -260, 0, 14)
		countLabel.BackgroundTransparency = 1
		countLabel.Font = Enum.Font.RobotoMono
		countLabel.TextSize = 11
		countLabel.TextColor3 = C.textMuted
		countLabel.TextXAlignment = Enum.TextXAlignment.Left
		countLabel.Text = `x{item.Amount}  ·  +{commaValue(item.UnitValue)} ea`
		countLabel.Parent = card

		-- Action buttons on right
		local btnFrame = Instance.new("Frame")
		btnFrame.Name = "Buttons"
		btnFrame.AnchorPoint = Vector2.new(1, 0.5)
		btnFrame.Position = UDim2.new(1, 0, 0.5, 0)
		btnFrame.Size = UDim2.fromOffset(160, 32)
		btnFrame.BackgroundTransparency = 1
		btnFrame.Parent = card

		local btnLayout = Instance.new("UIListLayout")
		btnLayout.FillDirection = Enum.FillDirection.Horizontal
		btnLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		btnLayout.Padding = UDim.new(0, 6)
		btnLayout.Parent = btnFrame

		-- Sell 1 Button
		local sell1Btn = Instance.new("TextButton")
		sell1Btn.Name = "Sell1"
		sell1Btn.Size = UDim2.fromOffset(68, 30)
		sell1Btn.BackgroundColor3 = C.btnBg
		sell1Btn.BorderSizePixel = 0
		sell1Btn.Font = Enum.Font.RobotoMono
		sell1Btn.TextSize = 12
		sell1Btn.TextColor3 = C.textWhite
		sell1Btn.Text = "Sell 1"
		sell1Btn.Parent = btnFrame

		local s1Corner = Instance.new("UICorner")
		s1Corner.CornerRadius = UDim.new(0, 4)
		s1Corner.Parent = sell1Btn

		local s1Stroke = Instance.new("UIStroke")
		s1Stroke.Color = C.btnStroke
		s1Stroke.Thickness = 1
		s1Stroke.Parent = sell1Btn

		sell1Btn.MouseButton1Click:Connect(function()
			sell1Btn.Active = false
			local res = sellFunction:InvokeServer({
				Action = "SellItem",
				ItemName = item.Name,
				Amount = 1,
			})
			if res and res.Success then
				setStatus(res.Message)
				refreshUI(res.Inventory)
			else
				setStatus(res and res.Message or "Transaction failed.", true)
				sell1Btn.Active = true
			end
		end)

		-- Sell Stack Button (if Amount > 1)
		if item.Amount > 1 then
			local sellStackBtn = Instance.new("TextButton")
			sellStackBtn.Name = "SellStack"
			sellStackBtn.Size = UDim2.fromOffset(78, 30)
			sellStackBtn.BackgroundColor3 = Color3.fromRGB(50, 38, 28)
			sellStackBtn.BorderSizePixel = 0
			sellStackBtn.Font = Enum.Font.RobotoMono
			sellStackBtn.TextSize = 12
			sellStackBtn.TextColor3 = C.goldBright
			sellStackBtn.Text = `All ({item.Amount})`
			sellStackBtn.Parent = btnFrame

			local ssCorner = Instance.new("UICorner")
			ssCorner.CornerRadius = UDim.new(0, 4)
			ssCorner.Parent = sellStackBtn

			local ssStroke = Instance.new("UIStroke")
			ssStroke.Color = C.gold
			ssStroke.Thickness = 1
			ssStroke.Parent = sellStackBtn

			sellStackBtn.MouseButton1Click:Connect(function()
				sellStackBtn.Active = false
				local res = sellFunction:InvokeServer({
					Action = "SellItem",
					ItemName = item.Name,
					Amount = item.Amount,
				})
				if res and res.Success then
					setStatus(res.Message)
					refreshUI(res.Inventory)
				else
					setStatus(res and res.Message or "Transaction failed.", true)
					sellStackBtn.Active = true
				end
			end)
		end
	end
end

sellAllBtn.MouseButton1Click:Connect(function()
	sellAllBtn.Active = false
	local res = sellFunction:InvokeServer({ Action = "SellAll" })
	if res and res.Success then
		setStatus(res.Message)
		refreshUI(res.Inventory)
	else
		setStatus(res and res.Message or "Sale failed.", true)
	end
	sellAllBtn.Active = true
end)

-- Open window
local function openMerchantUI()
	local data = queryFunction:InvokeServer()
	if not data or data.Error then
		return
	end

	isOpen = true
	window.Visible = true
	statusLabel.Text = ""
	refreshUI(data)
end

openEvent.OnClientEvent:Connect(openMerchantUI)
localOpenEvent.Event:Connect(openMerchantUI)

-- Auto-close if player walks away
task.spawn(function()
	while true do
		task.wait(0.5)
		if isOpen then
			local char = player.Character
			local root = char
				and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
			local npc = Workspace:FindFirstChild("Maren")
				or Workspace:FindFirstChild("CurioMerchantNPC")
			local npcRoot = npc
				and (
					npc.PrimaryPart
					or npc:FindFirstChild("HumanoidRootPart")
					or npc:FindFirstChild("Torso")
				) :: BasePart?
			if root and npcRoot then
				if (root.Position - npcRoot.Position).Magnitude > 24 then
					close()
				end
			end
		end
	end
end)

-- Close with Escape
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape and isOpen then
		close()
	end
end)
