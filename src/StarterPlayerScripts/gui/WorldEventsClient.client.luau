-- SPDX-License-Identifier: MIT
--
-- Shows the world event banners that WorldEvents.Announce sends, one at a time. It also
-- swaps the spires' rest prompt for the seal prompt while the local player bears the
-- Rift Cache. VoidShardHud draws the shard counter.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local announceRemote = ReplicatedStorage:WaitForChild("WorldEvents"):WaitForChild("Announce")

local hudFont = Font.new("rbxasset://fonts/families/AccanthisADFStd.json")
local defaultAccent = Color3.fromRGB(200, 180, 120)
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

-- A Void banner sits on a smear of black ink, the brush stroke behind the zone titles.
local inkImage = "rbxassetid://80520875747208"
local bannerInk = Instance.new("ImageLabel")
bannerInk.Name = "Ink"
bannerInk.AnchorPoint = Vector2.new(0.5, 0.5)
bannerInk.Position = UDim2.fromScale(0.5, 0.48)
bannerInk.Size = UDim2.fromScale(1.3, 1.9)
bannerInk.BackgroundTransparency = 1
bannerInk.Image = inkImage
bannerInk.ImageColor3 = Color3.new(0, 0, 0)
bannerInk.ScaleType = Enum.ScaleType.Stretch
bannerInk.ZIndex = 0
bannerInk.Visible = false
bannerInk.Parent = banner

local bannerTitle = Instance.new("TextLabel")
bannerTitle.Name = "Title"
bannerTitle.AnchorPoint = Vector2.new(0.5, 0.5)
bannerTitle.Position = UDim2.fromScale(0.5, 0.5)
bannerTitle.Size = UDim2.fromScale(1, 0.6)
bannerTitle.BackgroundTransparency = 1
bannerTitle.FontFace = hudFont
bannerTitle.TextScaled = true
bannerTitle.TextXAlignment = Enum.TextXAlignment.Center
bannerTitle.TextYAlignment = Enum.TextYAlignment.Center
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
bannerBody.TextXAlignment = Enum.TextXAlignment.Center
bannerBody.TextYAlignment = Enum.TextYAlignment.Center
bannerBody.TextColor3 = textColor
bannerBody.Parent = banner

for _, label in ipairs({ bannerTitle, bannerBody }) do
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.4
	stroke.Parent = label
end

local inkOpacity = 0.15

local function setBannerTransparency(t: number)
	bannerInk.ImageTransparency = inkOpacity + (1 - inkOpacity) * t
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

	local isBossAnnouncement = entry.IsBoss == true or entry.Style == "Boss"
	local hasBody = not isBossAnnouncement
		and entry.Body ~= nil
		and string.match(tostring(entry.Body), "%S") ~= nil

	if isBossAnnouncement or (not hasBody and entry.Style ~= "Period") then
		-- Boss announcement: positioned in the center-middle of the screen, main title only
		banner.AnchorPoint = Vector2.new(0.5, 0.5)
		banner.Position = UDim2.fromScale(0.5, 0.5)
		banner.Size = UDim2.fromScale(0.7, 0.13)

		bannerTitle.AnchorPoint = Vector2.new(0.5, 0.5)
		bannerTitle.Position = UDim2.fromScale(0.5, 0.5)
		bannerTitle.Size = UDim2.fromScale(1, 0.7)
		bannerRule.Visible = false
		bannerBody.Visible = false
		bannerBody.Text = ""
	elseif hasBody then
		-- Announcement with body: middle-top of the screen
		banner.AnchorPoint = Vector2.new(0.5, 0)
		banner.Position = UDim2.fromScale(0.5, 0.13)
		banner.Size = UDim2.fromScale(0.5, 0.11)

		bannerTitle.AnchorPoint = Vector2.new(0.5, 0)
		bannerTitle.Position = UDim2.fromScale(0.5, 0)
		bannerTitle.Size = UDim2.fromScale(1, 0.55)
		bannerRule.Visible = true
		bannerBody.Visible = true
		bannerBody.Text = tostring(entry.Body)
	else
		-- Period announcement without body: middle-top of the screen
		banner.AnchorPoint = Vector2.new(0.5, 0)
		banner.Position = UDim2.fromScale(0.5, 0.13)
		banner.Size = UDim2.fromScale(0.5, 0.11)

		bannerTitle.AnchorPoint = Vector2.new(0.5, 0.5)
		bannerTitle.Position = UDim2.fromScale(0.5, 0.5)
		bannerTitle.Size = UDim2.fromScale(1, 0.6)
		bannerRule.Visible = false
		bannerBody.Visible = false
		bannerBody.Text = ""
	end

	bannerInk.Visible = entry.Style == "Void"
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
	if payload.Style == "Period" and not Settings.HudVisible("PeriodBanners") then
		return
	end
	table.insert(queue, payload)
	if not showing then
		task.spawn(showNext)
	end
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
