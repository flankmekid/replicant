--!strict
-- SPDX-License-Identifier: MIT
--
-- The Void Shard shop window. It shows the items of one shop from VoidShardConfig:
-- "Spire" opens beside the rest menu when the player picks Void there (SpireClient
-- fires LocalShop), and "Merchant" opens in the middle of the screen when the server
-- fires OpenShop from the Void Merchant's prompt. VoidShopServer checks every buy, so
-- this window only draws the list and the answer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local VoidShardConfig = require(ReplicatedStorage.modules.VoidShardConfig)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local shopFolder = ReplicatedStorage:WaitForChild("VoidShop")
local shopRemote = shopFolder:WaitForChild("Shop") :: RemoteFunction
local openShopRemote = shopFolder:WaitForChild("OpenShop") :: RemoteEvent
local localShop = shopFolder:WaitForChild("LocalShop") :: BindableEvent

-- The rest menu's layout in the Void's colors: black first, a violet edge.
local C = {
	bg = Color3.fromRGB(12, 10, 16),
	row = Color3.fromRGB(22, 18, 28),
	rowHover = Color3.fromRGB(32, 25, 42),
	edge = Color3.fromRGB(78, 50, 120),
	white = Color3.fromRGB(235, 225, 205),
	muted = Color3.fromRGB(140, 128, 108),
	bad = Color3.fromRGB(200, 90, 80),
	shard = VoidShardConfig.Color,
}

local titles = { Spire = "The Void", Merchant = "Void Merchant" }
-- The merchant window closes when the player walks this far from the merchant.
local merchantLeaveRange = 25

local gui = Instance.new("ScreenGui")
gui.Name = "VoidShopGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.Parent = playerGui

local window = Instance.new("Frame")
window.Name = "Window"
window.Size = UDim2.fromOffset(360, 430)
window.BackgroundColor3 = C.bg
window.BackgroundTransparency = 0.08
window.BorderSizePixel = 0
window.Visible = false
window.Parent = gui

local windowCorner = Instance.new("UICorner")
windowCorner.CornerRadius = UDim.new(0, 10)
windowCorner.Parent = window

local windowStroke = Instance.new("UIStroke")
windowStroke.Color = C.edge
windowStroke.Thickness = 1
windowStroke.Parent = window

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 16)
padding.PaddingBottom = UDim.new(0, 16)
padding.PaddingLeft = UDim.new(0, 16)
padding.PaddingRight = UDim.new(0, 16)
padding.Parent = window

local function makeLabel(parent: Instance, size: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Merriweather
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local titleLabel = makeLabel(window, 20, C.shard)
titleLabel.Size = UDim2.new(1, -30, 0, 26)

local closeButton = Instance.new("TextButton")
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Position = UDim2.fromScale(1, 0)
closeButton.Size = UDim2.fromOffset(24, 24)
closeButton.BackgroundTransparency = 1
closeButton.Font = Enum.Font.Merriweather
closeButton.TextSize = 16
closeButton.TextColor3 = C.muted
closeButton.Text = "X"
closeButton.Parent = window

local balanceLabel = makeLabel(window, 14, C.muted)
balanceLabel.Position = UDim2.fromOffset(0, 30)
balanceLabel.Size = UDim2.new(1, 0, 0, 18)

local list = Instance.new("ScrollingFrame")
list.Name = "Items"
list.Position = UDim2.fromOffset(0, 58)
list.Size = UDim2.new(1, 0, 1, -86)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 3
list.ScrollBarImageColor3 = C.edge
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.Parent = window

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 8)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = list

local statusLabel = makeLabel(window, 13, C.muted)
statusLabel.AnchorPoint = Vector2.new(0, 1)
statusLabel.Position = UDim2.fromScale(0, 1)
statusLabel.Size = UDim2.new(1, 0, 0, 20)
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

local openShop: string? = nil
local lastSnapshot = nil
local busy = false

local function setStatus(text: string, color: Color3)
	statusLabel.Text = text
	statusLabel.TextColor3 = color
end

local function getShards(): number
	local stats = player:FindFirstChild("PlayerStats")
	local value = stats and stats:FindFirstChild("Ichor")
	return if value and value:IsA("IntValue") then value.Value else 0
end

local rebuild

local function buy(item: VoidShardConfig.Item)
	if busy or not openShop then
		return
	end
	busy = true
	setStatus("...", C.muted)
	local ok, result = pcall(function()
		return shopRemote:InvokeServer("Buy", item.Id, openShop)
	end)
	busy = false
	if not ok or type(result) ~= "table" then
		setStatus("The Void did not answer.", C.bad)
		return
	end
	lastSnapshot = result
	if result.ok then
		local note = if item.Kind == "Armor" then " Wear it from the Armory at a spire." else ""
		setStatus(`{item.Name} is yours.{note}`, C.shard)
	else
		setStatus(tostring(result.reason or "You cannot buy that."), C.bad)
	end
	rebuild()
end

rebuild = function()
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local shards = getShards()
	balanceLabel.Text = `{VoidShardConfig.DisplayName}: {shards}`
	local owned = (lastSnapshot and lastSnapshot.owned) or {}

	for order, item in ipairs(VoidShardConfig.Items) do
		if item.Shop ~= openShop then
			continue
		end
		local isOwned = owned[item.Id] == true
		local canAfford = shards >= item.Cost

		local row = Instance.new("Frame")
		row.Name = item.Id
		row.LayoutOrder = order
		row.Size = UDim2.new(1, -6, 0, 62)
		row.BackgroundColor3 = C.row
		row.BorderSizePixel = 0
		row.Parent = list

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 6)
		rowCorner.Parent = row

		local nameLabel = makeLabel(row, 15, C.white)
		nameLabel.Position = UDim2.fromOffset(12, 8)
		nameLabel.Size = UDim2.new(1, -110, 0, 18)
		nameLabel.Text = item.Name

		local descLabel = makeLabel(row, 12, C.muted)
		descLabel.Position = UDim2.fromOffset(12, 28)
		descLabel.Size = UDim2.new(1, -110, 0, 28)
		descLabel.TextWrapped = true
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.Text = item.Description

		local costLabel = makeLabel(row, 14, if canAfford or isOwned then C.shard else C.bad)
		costLabel.AnchorPoint = Vector2.new(1, 0)
		costLabel.Position = UDim2.new(1, -28, 0, 8)
		costLabel.Size = UDim2.fromOffset(72, 18)
		costLabel.TextXAlignment = Enum.TextXAlignment.Right
		costLabel.Text = tostring(item.Cost)

		-- A small black shard stands for the currency.
		local glyph = Instance.new("Frame")
		glyph.AnchorPoint = Vector2.new(0.5, 0.5)
		glyph.Position = UDim2.new(1, -18, 0, 17)
		glyph.Size = UDim2.fromOffset(8, 8)
		glyph.Rotation = 45
		glyph.BackgroundColor3 = VoidShardConfig.CoreColor
		glyph.BorderSizePixel = 0
		glyph.Parent = row
		local glyphEdge = Instance.new("UIStroke")
		glyphEdge.Color = C.shard
		glyphEdge.Thickness = 1.5
		glyphEdge.Parent = glyph

		local buyButton = Instance.new("TextButton")
		buyButton.AnchorPoint = Vector2.new(1, 1)
		buyButton.Position = UDim2.new(1, -10, 1, -8)
		buyButton.Size = UDim2.fromOffset(70, 24)
		buyButton.BackgroundColor3 = C.bg
		buyButton.AutoButtonColor = false
		buyButton.Font = Enum.Font.Merriweather
		buyButton.TextSize = 13
		buyButton.Parent = row
		local buttonCorner = Instance.new("UICorner")
		buttonCorner.CornerRadius = UDim.new(0, 5)
		buttonCorner.Parent = buyButton
		local buttonStroke = Instance.new("UIStroke")
		buttonStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		buttonStroke.Parent = buyButton

		if isOwned then
			buyButton.Text = "Owned"
			buyButton.TextColor3 = C.muted
			buttonStroke.Color = C.muted
			buyButton.Active = false
		else
			buyButton.Text = "Buy"
			buyButton.TextColor3 = if canAfford then C.shard else C.muted
			buttonStroke.Color = if canAfford then C.shard else C.muted
			buyButton.MouseButton1Click:Connect(function()
				buy(item)
			end)
		end

		row.MouseEnter:Connect(function()
			row.BackgroundColor3 = C.rowHover
		end)
		row.MouseLeave:Connect(function()
			row.BackgroundColor3 = C.row
		end)
	end
end

local function close()
	openShop = nil
	window.Visible = false
end

local function open(shop: string)
	openShop = shop
	titleLabel.Text = titles[shop] or "Void"
	setStatus(
		if shop == "Merchant" then "Look, then. Touch nothing unless you can pay for it." else "",
		C.muted
	)
	if shop == "Spire" then
		-- Beside the rest menu, where its other panels open.
		window.AnchorPoint = Vector2.new(0, 0.5)
		window.Position = UDim2.new(0.04, 256, 0.5, 0)
	else
		window.AnchorPoint = Vector2.new(0.5, 0.5)
		window.Position = UDim2.fromScale(0.5, 0.5)
	end
	window.Visible = true
	window.BackgroundTransparency = 1
	TweenService:Create(window, TweenInfo.new(0.2), { BackgroundTransparency = 0.08 }):Play()

	rebuild()
	task.spawn(function()
		local ok, result = pcall(function()
			return shopRemote:InvokeServer("Query")
		end)
		if ok and type(result) == "table" and openShop == shop then
			lastSnapshot = result
			rebuild()
		end
	end)
end

closeButton.MouseButton1Click:Connect(close)

UserInputService.InputBegan:Connect(function(input, processed)
	if
		(input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace)
		and openShop ~= nil
	then
		close()
		return
	end
	if processed then
		return
	end
end)

localShop.Event:Connect(function(action: string, shop: string)
	if action == "Open" then
		open(shop)
	elseif action == "Close" and openShop == shop then
		close()
	end
end)

openShopRemote.OnClientEvent:Connect(function(action: unknown, shop: unknown)
	if action == "Merchant" then
		open("Merchant")
	elseif action == "Close" and openShop == shop then
		close()
	end
end)

-- The balance follows every gain and every buy.
task.spawn(function()
	local stats = player:WaitForChild("PlayerStats", 30)
	if not stats then
		return
	end
	local value = stats:WaitForChild("Ichor", 10) :: IntValue?
	if not value then
		return
	end
	value.Changed:Connect(function()
		if openShop then
			rebuild()
		end
	end)
end)

local function getRootPart(inst: Instance?): BasePart?
	if not inst then
		return nil
	end
	if inst:IsA("Model") and inst.PrimaryPart then
		return inst.PrimaryPart
	end
	local hrp = inst:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	local torso = inst:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso
	end
	return nil
end

local function findMerchantModel(): Model?
	local m = Workspace:FindFirstChild("Void Merchant")
	if m and m:IsA("Model") then
		return m
	end
	return Workspace:FindFirstChild("Void Merchant", true) :: Model?
end

-- Walking away from the merchant closes the window.
task.spawn(function()
	while true do
		task.wait(0.5)
		if openShop == "Merchant" then
			local merchantModel = findMerchantModel()
			local merchantRoot = getRootPart(merchantModel)
			local character = player.Character
			local playerRoot = getRootPart(character)
			if playerRoot and merchantRoot then
				if (playerRoot.Position - merchantRoot.Position).Magnitude > merchantLeaveRange then
					close()
				end
			end
		end
	end
end)
