-- SPDX-License-Identifier: MIT
--
-- Adds a cooldown between jumps by disabling the Jumping state for jumpCooldown
-- seconds after each jump, and prevents jumping while in hitstun or downed.

local RunService = game:GetService("RunService")

local character = script.Parent
local humanoid = character:WaitForChild("Humanoid")

-- Seconds between jumps.
local jumpCooldown = 0.65

local lastJumpTime = 0

local function isJumpLocked()
	return character:GetAttribute("Stunned") == true
		or character:GetAttribute("Downed") == true
		or character:GetAttribute("Ragdolled") == true
end

humanoid.StateChanged:Connect(function(_oldState, newState)
	if newState == Enum.HumanoidStateType.Jumping then
		lastJumpTime = tick()
	end
end)

local function updateJumpLock()
	if isJumpLocked() then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		humanoid.Jump = false
		humanoid.JumpHeight = 0
		humanoid.JumpPower = 0
	else
		local timeSinceJump = tick() - lastJumpTime
		if timeSinceJump >= jumpCooldown then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
			local jumpMult = character:GetAttribute("JumpBoost") or 1
			humanoid.JumpHeight = 7.2 * jumpMult
			humanoid.JumpPower = 50 * jumpMult
		else
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		end
	end
end

character:GetAttributeChangedSignal("Stunned"):Connect(updateJumpLock)
character:GetAttributeChangedSignal("Downed"):Connect(updateJumpLock)
character:GetAttributeChangedSignal("Ragdolled"):Connect(updateJumpLock)

RunService.Heartbeat:Connect(function()
	if isJumpLocked() then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		humanoid.Jump = false
	else
		local timeSinceJump = tick() - lastJumpTime
		if timeSinceJump < jumpCooldown then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		else
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
	end
end)
