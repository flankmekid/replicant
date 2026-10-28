-- SPDX-License-Identifier: MIT
--
-- Client feedback (abyssal hum loop and marrow glow pulsing) for the Primal Offering tool.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local function setupOfferingTool(tool: Tool)
	if tool.Name ~= "Primal Offering" then
		return
	end
	if tool:GetAttribute("_OfferingClientBound") then
		return
	end
	tool:SetAttribute("_OfferingClientBound", true)

	local handle = tool:WaitForChild("Handle", 5) :: BasePart?
	if not handle then
		return
	end

	local humSound = handle:WaitForChild("AbyssalHum", 2) :: Sound?
	local marrowPart = tool:WaitForChild("PrimordialMarrow", 2) :: BasePart?
	local marrowLight = marrowPart and (marrowPart:WaitForChild("MarrowGlow", 2) :: PointLight?)

	local debounce = false

	tool.Equipped:Connect(function()
		if humSound and not humSound.IsPlaying then
			humSound:Play()
		end
	end)

	tool.Unequipped:Connect(function()
		if humSound and humSound.IsPlaying then
			humSound:Stop()
		end
	end)

	tool.Activated:Connect(function()
		if debounce then
			return
		end
		debounce = true

		if marrowLight then
			local origBrightness = marrowLight.Brightness
			local origRange = marrowLight.Range
			local tweenUp = TweenService:Create(
				marrowLight,
				TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Brightness = origBrightness * 2.2,
					Range = origRange * 1.5,
				}
			)
			local tweenDown = TweenService:Create(
				marrowLight,
				TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{
					Brightness = origBrightness,
					Range = origRange,
				}
			)
			tweenUp:Play()
			tweenUp.Completed:Connect(function()
				tweenDown:Play()
			end)
		end

		task.delay(1.5, function()
			debounce = false
		end)
	end)
end

local function onCharacter(character: Model)
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			setupOfferingTool(child)
		end
	end)

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") then
			setupOfferingTool(child)
		end
	end
end

if player.Character then
	onCharacter(player.Character)
end
player.CharacterAdded:Connect(onCharacter)

local backpack = player:WaitForChild("Backpack", 5)
if backpack then
	backpack.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			setupOfferingTool(child)
		end
	end)
	for _, child in ipairs(backpack:GetChildren()) do
		if child:IsA("Tool") then
			setupOfferingTool(child)
		end
	end
end
