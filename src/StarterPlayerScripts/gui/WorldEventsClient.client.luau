-- SPDX-License-Identifier: MIT
--
-- Shows the world event banners that WorldEvents.Announce sends, one at a time, and the
-- Void Ichor counter with a popup for each gain. It also swaps the spires' rest prompt
-- for the seal prompt while the local player bears the Rift Cache.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local announceRemote = ReplicatedStorage:WaitForChild("WorldEvents"):WaitForChild("Announce")

local hudFont = Font.new("rbxasset://fonts/families/AccanthisADFStd.json")
local defaultAccent = Color3.fromRGB(200, 180, 120)
local ichorColor = Color3.fromRGB(170, 110, 235)
local textColor = Color3.fromRGB(220, 220, 220)

local bannerFadeIn = 0.6
local bannerHold = 4
local bannerFadeOut = 1.2

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "WorldEventsGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 5
screenGui.Parent = playerGui

local banner = Instance.new("Frame")
banner.Name = "Banner"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.fromScale(0.5, 0.13)
banner.Size = UDim2.fromScale(0.5, 0.11)
banner.BackgroundTransparency = 1
banner.Visible = false
banner.Parent = screenGui

local bannerTitle = Instance.new("TextLabel")
bannerTitle.Name = "Title"
bannerTitle.Size = UDim2.fromScale(1, 0.55)
bannerTitle.BackgroundTransparency = 1
bannerTitle.FontFace = hudFont
bannerTitle.TextScaled = true
bannerTitle.TextColor3 = defaultAccent
bannerTitle.Parent = banner

local bannerRule = Instance.new("Frame")
bannerRule.Name = "Rule"
bannerRule.AnchorPoint = Vector2.new(0.5, 0)
bannerRule.Position = UDim2.fromScale(0.5, 0.6)
bannerRule.Size = UDim2.new(0.4, 0, 0, 1)
bannerRule.BorderSizePixel = 0
bannerRule.BackgroundColor3 = defaultAccent
bannerRule.Parent = banner

-- The rule fades out at both ends.
local ruleGradient = Instance.new("UIGradient")
ruleGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(1, 1),
})
ruleGradient.Parent = bannerRule

local bannerBody = Instance.new("TextLabel")
bannerBody.Name = "Body"
bannerBody.Position = UDim2.fromScale(0, 0.68)
bannerBody.Size = UDim2.fromScale(1, 0.3)
bannerBody.BackgroundTransparency = 1
bannerBody.FontFace = Font.new(hudFont.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)
bannerBody.TextScaled = true
bannerBody.TextColor3 = textColor
bannerBody.Parent = banner

for _, label in ipairs({ bannerTitle, bannerBody }) do
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.4
	stroke.Parent = label
end

local function setBannerTransparency(t: number)
	bannerTitle.TextTransparency = t
	bannerBody.TextTransparency = t
	bannerRule.BackgroundTransparency = t
	for _, label in ipairs({ bannerTitle, bannerBody }) do
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = 0.4 + 0.6 * t
		end
	end
end

local fade = Instance.new("NumberValue")
fade.Changed:Connect(setBannerTransparency)

local queue = {}
local showing = false

local function showNext()
	local entry = table.remove(queue, 1)
	if not entry then
		showing = false
		banner.Visible = false
		return
	end
	showing = true

	local accent = typeof(entry.Accent) == "Color3" and entry.Accent or defaultAccent
	bannerTitle.Text = string.upper(tostring(entry.Title or ""))
	bannerTitle.TextColor3 = accent
	bannerRule.BackgroundColor3 = accent
	bannerBody.Text = tostring(entry.Body or "")
	fade.Value = 1
	setBannerTransparency(1)
	banner.Visible = true

	local fadeIn = TweenService:Create(fade, TweenInfo.new(bannerFadeIn), { Value = 0 })
	fadeIn:Play()
	fadeIn.Completed:Wait()
	task.wait(bannerHold)
	local fadeOut = TweenService:Create(fade, TweenInfo.new(bannerFadeOut), { Value = 1 })
	fadeOut:Play()
	fadeOut.Completed:Wait()
	showNext()
end

announceRemote.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	table.insert(queue, payload)
	if not showing then
		task.spawn(showNext)
	end
end)

local ichorFrame = Instance.new("Frame")
ichorFrame.Name = "Ichor"
ichorFrame.AnchorPoint = Vector2.new(0, 1)
ichorFrame.Position = UDim2.fromScale(0.0065, 0.925)
ichorFrame.Size = UDim2.fromScale(0.09, 0.03)
ichorFrame.BackgroundTransparency = 1
ichorFrame.Parent = screenGui

-- A diamond, so the counter needs no image asset.
local ichorIcon = Instance.new("Frame")
ichorIcon.Name = "Icon"
ichorIcon.AnchorPoint = Vector2.new(0.5, 0.5)
ichorIcon.Position = UDim2.fromScale(0.08, 0.5)
ichorIcon.Size = UDim2.fromScale(0.45, 0.45)
ichorIcon.SizeConstraint = Enum.SizeConstraint.RelativeYY
ichorIcon.Rotation = 45
ichorIcon.BackgroundColor3 = ichorColor
ichorIcon.BorderSizePixel = 0
ichorIcon.Parent = ichorFrame

local iconStroke = Instance.new("UIStroke")
iconStroke.Color = Color3.fromRGB(235, 210, 255)
iconStroke.Thickness = 1
iconStroke.Parent = ichorIcon

local ichorAmount = Instance.new("TextLabel")
ichorAmount.Name = "Amount"
ichorAmount.Position = UDim2.fromScale(0.2, 0.05)
ichorAmount.Size = UDim2.fromScale(0.8, 0.9)
ichorAmount.BackgroundTransparency = 1
ichorAmount.FontFace = hudFont
ichorAmount.TextScaled = true
ichorAmount.TextXAlignment = Enum.TextXAlignment.Left
ichorAmount.TextColor3 = textColor
ichorAmount.Text = "0"
ichorAmount.Parent = ichorFrame

local function showGain(amount: number)
	local popup = Instance.new("TextLabel")
	popup.Name = "Gain"
	popup.Position = UDim2.fromScale(0.2, -0.9)
	popup.Size = UDim2.fromScale(1.4, 0.8)
	popup.BackgroundTransparency = 1
	popup.FontFace = hudFont
	popup.TextScaled = true
	popup.TextXAlignment = Enum.TextXAlignment.Left
	popup.TextColor3 = ichorColor
	popup.Text = `+{amount} Void Ichor`
	popup.Parent = ichorFrame

	local rise = TweenService:Create(
		popup,
		TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.fromScale(0.2, -2), TextTransparency = 1 }
	)
	rise:Play()
	rise.Completed:Once(function()
		popup:Destroy()
	end)
end

-- The counter sits with the Liturgy HUD, which the main menu hides.
task.spawn(function()
	local liturgyDisplay = playerGui:WaitForChild("LiturgyDisplay") :: ScreenGui
	ichorFrame.Visible = liturgyDisplay.Enabled
	liturgyDisplay:GetPropertyChangedSignal("Enabled"):Connect(function()
		ichorFrame.Visible = liturgyDisplay.Enabled
	end)
end)

task.spawn(function()
	local playerStats = player:WaitForChild("PlayerStats")
	local ichorValue = playerStats:WaitForChild("Ichor") :: IntValue
	local last = ichorValue.Value
	ichorAmount.Text = tostring(last)
	ichorValue.Changed:Connect(function(value)
		ichorAmount.Text = tostring(value)
		if value > last then
			showGain(value - last)
		end
		last = value
	end)
end)

-- While the local player bears the Rift Cache, each spire shows the seal prompt in place
-- of its own rest prompt, on the same key. Everyone else sees only the rest prompt. The
-- server enables the seal prompts while anyone bears the cache, so this client sets them
-- again whenever that changes. A change made here stays on this client, and the server
-- ignores a seal from anyone but the Bearer.
local sealPromptTag = "RiftSealPrompt"
local restPromptName = "AttunePrompt"

local function isLocalBearer(): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("RiftBearer") == true
end

local function applySealPrompt(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") then
		return
	end
	local bearer = isLocalBearer()
	if prompt.Enabled ~= bearer then
		prompt.Enabled = bearer
	end
	local restPrompt = prompt.Parent and prompt.Parent:FindFirstChild(restPromptName)
	if restPrompt and restPrompt:IsA("ProximityPrompt") then
		restPrompt.Enabled = not bearer
	end
end

local function applyAllSealPrompts()
	for _, prompt in ipairs(CollectionService:GetTagged(sealPromptTag)) do
		applySealPrompt(prompt)
	end
end

local function watchSealPrompt(prompt: Instance)
	applySealPrompt(prompt)
	prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
		applySealPrompt(prompt)
	end)
end

for _, prompt in ipairs(CollectionService:GetTagged(sealPromptTag)) do
	watchSealPrompt(prompt)
end
CollectionService:GetInstanceAddedSignal(sealPromptTag):Connect(watchSealPrompt)

local function watchCharacter(character: Model)
	character:GetAttributeChangedSignal("RiftBearer"):Connect(applyAllSealPrompts)
	applyAllSealPrompts()
end

if player.Character then
	watchCharacter(player.Character)
end
player.CharacterAdded:Connect(watchCharacter)
