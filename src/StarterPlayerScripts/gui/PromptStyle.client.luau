--!strict
-- SPDX-License-Identifier: MIT
--
-- Draws every ProximityPrompt in the game in the style of the Journal and Titles
-- panels: a dark panel with the object and action text in Fondamento, a key badge, and
-- a gold bar that fills while the key is held. It switches each prompt to the Custom
-- style on this client and draws the prompts that ProximityPromptService shows. Input
-- still goes through the prompt, so the keys, hold times, and Triggered events stay the
-- same. A click or tap on the panel holds the prompt too.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local C = {
	bg = Color3.fromRGB(14, 12, 10),
	panel = Color3.fromRGB(22, 18, 14),
	border = Color3.fromRGB(70, 60, 50),
	muted = Color3.fromRGB(140, 128, 108),
	white = Color3.fromRGB(230, 218, 195),
	gold = Color3.fromRGB(200, 180, 120),
}

local fadeTime = 0.15
local panelHeight = 54
local badgeSize = 34

local function useCustomStyle(instance: Instance)
	if instance:IsA("ProximityPrompt") then
		instance.Style = Enum.ProximityPromptStyle.Custom
	end
end

for _, descendant in ipairs(workspace:GetDescendants()) do
	useCustomStyle(descendant)
end
workspace.DescendantAdded:Connect(useCustomStyle)

local function keyText(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "Tap"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return UserInputService:GetStringForKeyCode(prompt.GamepadKeyCode)
	end
	local text = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	if text == "" then
		text = prompt.KeyboardKeyCode.Name
	end
	return text
end

local function textWidth(text: string, size: number): number
	return #text * size * 0.5
end

-- Builds the panel for one prompt. Returns a cleanup function for when it hides.
local function showPrompt(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "WorldPrompt"
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Active = true
	billboard.ClipsDescendants = false
	billboard.Adornee = prompt.Parent
	-- Straight into PlayerGui: a BillboardGui inside a ScreenGui does not draw, and the
	-- panel only lives while the prompt shows.
	billboard.Parent = playerGui

	-- A Frame, not a CanvasGroup: a CanvasGroup does not draw inside a BillboardGui.
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = C.bg
	panel.BackgroundTransparency = 0.2
	panel.BorderSizePixel = 0
	panel.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = panel

	local stroke = Instance.new("UIStroke")
	stroke.Color = C.border
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = panel

	local badge = Instance.new("Frame")
	badge.Name = "Key"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, 10, 0.5, -2)
	badge.Size = UDim2.fromOffset(badgeSize, badgeSize)
	badge.BackgroundColor3 = C.panel
	badge.BorderSizePixel = 0
	badge.Parent = panel

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0, 5)
	badgeCorner.Parent = badge

	local badgeStroke = Instance.new("UIStroke")
	badgeStroke.Color = C.gold
	badgeStroke.Transparency = 0.4
	badgeStroke.Thickness = 1
	badgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	badgeStroke.Parent = badge

	local key = keyText(prompt, inputType)
	local keyLabel = Instance.new("TextLabel")
	keyLabel.Size = UDim2.fromScale(1, 1)
	keyLabel.BackgroundTransparency = 1
	keyLabel.Font = Enum.Font.Fondamento
	keyLabel.TextSize = if #key > 2 then 14 else 22
	keyLabel.TextColor3 = C.gold
	keyLabel.Text = key
	keyLabel.Parent = badge

	local textLeft = 10 + badgeSize + 10
	local objectLabel = Instance.new("TextLabel")
	objectLabel.Name = "Object"
	objectLabel.Position = UDim2.fromOffset(textLeft, 6)
	objectLabel.Size = UDim2.new(1, -textLeft - 10, 0, 16)
	objectLabel.BackgroundTransparency = 1
	objectLabel.Font = Enum.Font.Fondamento
	objectLabel.TextSize = 15
	objectLabel.TextColor3 = C.muted
	objectLabel.TextXAlignment = Enum.TextXAlignment.Left
	objectLabel.TextTruncate = Enum.TextTruncate.AtEnd
	objectLabel.Parent = panel

	local actionLabel = Instance.new("TextLabel")
	actionLabel.Name = "Action"
	actionLabel.BackgroundTransparency = 1
	actionLabel.Font = Enum.Font.Fondamento
	actionLabel.TextSize = 21
	actionLabel.TextColor3 = C.white
	actionLabel.TextXAlignment = Enum.TextXAlignment.Left
	actionLabel.TextTruncate = Enum.TextTruncate.AtEnd
	actionLabel.Parent = panel

	-- The hold bar along the bottom edge.
	local holdBar = Instance.new("Frame")
	holdBar.Name = "Hold"
	holdBar.AnchorPoint = Vector2.new(0, 1)
	holdBar.Position = UDim2.fromScale(0, 1)
	holdBar.Size = UDim2.fromOffset(0, 3)
	holdBar.BackgroundColor3 = C.gold
	holdBar.BorderSizePixel = 0
	holdBar.Parent = panel

	local function layout()
		local object = prompt.ObjectText
		local action = prompt.ActionText
		objectLabel.Text = object
		objectLabel.Visible = object ~= ""
		actionLabel.Text = action
		if object ~= "" then
			actionLabel.Position = UDim2.fromOffset(textLeft, 22)
			actionLabel.Size = UDim2.new(1, -textLeft - 10, 0, 24)
		else
			actionLabel.Position = UDim2.fromOffset(textLeft, 0)
			actionLabel.Size = UDim2.new(1, -textLeft - 10, 1, -2)
		end
		local width = textLeft + math.max(textWidth(action, 21), textWidth(object, 15)) + 18
		billboard.Size = UDim2.fromOffset(math.clamp(width, 120, 340), panelHeight)
	end
	layout()

	local connections: { RBXScriptConnection } = {}
	table.insert(connections, prompt:GetPropertyChangedSignal("ActionText"):Connect(layout))
	table.insert(connections, prompt:GetPropertyChangedSignal("ObjectText"):Connect(layout))

	local holdTween: Tween? = nil
	table.insert(
		connections,
		prompt.PromptButtonHoldBegan:Connect(function()
			if prompt.HoldDuration <= 0 then
				return
			end
			holdBar.Size = UDim2.fromOffset(0, 3)
			holdTween = TweenService:Create(
				holdBar,
				TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear),
				{ Size = UDim2.new(1, 0, 0, 3) }
			);
			(holdTween :: Tween):Play()
		end)
	)
	table.insert(
		connections,
		prompt.PromptButtonHoldEnded:Connect(function()
			if holdTween then
				holdTween:Cancel()
				holdTween = nil
			end
			TweenService:Create(holdBar, TweenInfo.new(0.15), { Size = UDim2.fromOffset(0, 3) })
				:Play()
		end)
	)
	table.insert(
		connections,
		prompt.Triggered:Connect(function()
			badgeStroke.Transparency = 0
			TweenService:Create(badgeStroke, TweenInfo.new(0.4), { Transparency = 0.4 }):Play()
		end)
	)

	-- A click or tap on the panel works like the key.
	if prompt.ClickablePrompt then
		local button = Instance.new("TextButton")
		button.Name = "Click"
		button.Size = UDim2.fromScale(1, 1)
		button.BackgroundTransparency = 1
		button.Text = ""
		button.Parent = panel
		table.insert(
			connections,
			button.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					prompt:InputHoldBegin()
				end
			end)
		)
		table.insert(
			connections,
			button.InputEnded:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					prompt:InputHoldEnd()
				end
			end)
		)
	end

	-- The fade drives every part of the panel from one value, from 0 (shown) to 1.
	local fade = Instance.new("NumberValue")
	local function applyFade(t: number)
		panel.BackgroundTransparency = 0.2 + 0.8 * t
		stroke.Transparency = t
		badge.BackgroundTransparency = t
		badgeStroke.Transparency = 0.4 + 0.6 * t
		keyLabel.TextTransparency = t
		objectLabel.TextTransparency = t
		actionLabel.TextTransparency = t
		holdBar.BackgroundTransparency = t
	end
	fade.Changed:Connect(applyFade)
	fade.Value = 1
	applyFade(1)
	TweenService:Create(fade, TweenInfo.new(fadeTime), { Value = 0 }):Play()

	return function()
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		local fadeOut = TweenService:Create(fade, TweenInfo.new(fadeTime), { Value = 1 })
		fadeOut:Play()
		fadeOut.Completed:Once(function()
			billboard:Destroy()
		end)
	end
end

ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
	if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
		return
	end
	if
		player:GetAttribute("InBossFight")
		and (
			prompt:GetAttribute("LineageNpc") == "Arc"
			or prompt.ObjectText == "Arc"
			or prompt.ObjectText == "Arcueid"
		)
	then
		return
	end
	local cleanup = showPrompt(prompt, inputType)
	prompt.PromptHidden:Once(cleanup)
end)
