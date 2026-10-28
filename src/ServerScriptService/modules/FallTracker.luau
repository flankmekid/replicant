-- SPDX-License-Identifier: MIT
--
-- The server's fall tracking state for each character, shared between FallDmgServer,
-- which measures falls, and every server script that moves a character, which resets
-- the measurement so a teleport never counts as a fall.

local Players = game:GetService("Players")

local FallTracker = {}

-- After a reset, the client can still send a position from before the move for a
-- moment, so falls do not count for this long. Teleports to boss arenas or spires
-- pass a larger duration.
local defaultResetGrace = 3

-- Layout: FallTracker.tracked[character] = { airborne, startY, lastPos, resetUntil }.
FallTracker.tracked = setmetatable({}, { __mode = "k" })

-- Callback registered by FallDmgServer to wipe pending client reports on reset.
FallTracker.onReset = nil :: ((player: Player) -> ())?

-- FallTracker.Reset() - forget a character's fall in progress and grant fall immunity
-- @character: the character the caller moved
-- @duration: optional grace period in seconds (defaults to defaultResetGrace)
--
-- Call it right before or after writing the character's CFrame. The measurement starts
-- again from wherever the character is duration seconds later.
--
-- Return: nothing.
function FallTracker.Reset(character: Model?, duration: number?)
	if not character then
		return
	end
	local grace = duration or defaultResetGrace
	local untilTime = os.clock() + grace
	local root = character:FindFirstChild("HumanoidRootPart")
	local y = if root and root:IsA("BasePart") then root.Position.Y else 0
	local pos = if root and root:IsA("BasePart") then root.Position else Vector3.zero

	FallTracker.tracked[character] = {
		resetUntil = untilTime,
		airborne = false,
		startY = y,
		lastPos = pos,
	}

	character:SetAttribute("FallImmuneUntil", untilTime)

	local player = Players:GetPlayerFromCharacter(character)
	if player then
		player:SetAttribute("FallImmuneUntil", untilTime)
		if FallTracker.onReset then
			FallTracker.onReset(player)
		end
	end
end

-- FallTracker.IsImmune() - check whether a character is currently immune to fall damage
-- @character: the character to check
--
-- Return: true when the character or its player is in a fall immunity window.
function FallTracker.IsImmune(character: Model?): boolean
	if not character then
		return false
	end
	if character:GetAttribute("NoFallDamage") == true then
		return true
	end
	local immuneUntil = character:GetAttribute("FallImmuneUntil")
	if immuneUntil and os.clock() < immuneUntil then
		return true
	end
	local t = FallTracker.tracked[character]
	if t and t.resetUntil and os.clock() < t.resetUntil then
		return true
	end
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		local pImmune = player:GetAttribute("FallImmuneUntil")
		if pImmune and os.clock() < pImmune then
			return true
		end
	end
	return false
end

return FallTracker
