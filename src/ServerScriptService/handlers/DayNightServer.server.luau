--!strict
-- SPDX-License-Identifier: MIT
--
-- Owns the server time of day and the moon phase. It writes Lighting.ClockTime, the
-- Sky's MoonTextureId, and the MoonPhaseIndex, IsNight, and IsFullMoon attributes on
-- Lighting, which replicate on their own. DayNightClient blends the mood on the client.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

-- A full 24-hour cycle in real seconds.
local cycleSeconds = 20 * 60
-- The share of the cycle that is daytime (06:00 to 18:00), so days run a bit longer.
local dayFraction = 0.575

-- Moon phases in display order, with no new moon. The phase advances at each nightfall.
local moonPhases = {
	"rbxassetid://115183707506411", -- Full.
	"rbxassetid://98566249817591", -- Waning gibbous.
	"rbxassetid://72720763605036", -- Last quarter.
	"rbxassetid://116282218634687", -- Waning crescent.
	"rbxassetid://79635214986055", -- Waxing crescent.
	"rbxassetid://87549301799580", -- First quarter.
	"rbxassetid://99628020701653", -- Waxing gibbous.
}

-- Maps cycle progress (0 to 1) to ClockTime. The first dayFraction of the cycle covers
-- 06:00 to 18:00 and the rest covers 18:00 to 06:00, so the day takes more real time
-- than the night without changing the clock.
local function progressToClock(p: number): number
	if p < dayFraction then
		local local_p = p / dayFraction
		return 6 + local_p * 12
	else
		-- 18:00 to 30:00, which wraps to 06:00.
		local local_p = (p - dayFraction) / (1 - dayFraction)
		return (18 + local_p * 12) % 24
	end
end

local startTick = os.clock()
local phaseIndex = 0
local isNight = false

local sky = Lighting:FindFirstChildOfClass("Sky")
local function applyMoon()
	sky = sky or Lighting:FindFirstChildOfClass("Sky")
	if sky then
		sky.MoonTextureId = moonPhases[phaseIndex]
	end
end

-- The phase is a function of the elapsed time, not a counter, so a CycleOffset jump
-- lands on the right phase. It advances at each nightfall, and the first night of a
-- server is the second phase.
local function phaseAt(elapsed: number): number
	local nightfalls = math.floor((elapsed - dayFraction * cycleSeconds) / cycleSeconds) + 1
	return (nightfalls % #moonPhases) + 1
end

-- Clients read the phase, for example to brighten a full moon a little. WorldEvents
-- reads IsNight and IsFullMoon.
Lighting:SetAttribute("MoonPhaseCount", #moonPhases)

-- CycleOffset (seconds, on this script) moves the clock forward for testing. Only the
-- server and Studio can set it.
RunService.Heartbeat:Connect(function()
	local elapsed = os.clock() - startTick + (script:GetAttribute("CycleOffset") or 0)
	local p = (elapsed % cycleSeconds) / cycleSeconds
	Lighting.ClockTime = progressToClock(p)

	local newPhase = phaseAt(elapsed)
	if newPhase ~= phaseIndex then
		phaseIndex = newPhase
		Lighting:SetAttribute("MoonPhaseIndex", phaseIndex)
		applyMoon()
	end

	local newIsNight = p >= dayFraction
	if newIsNight ~= isNight or Lighting:GetAttribute("IsNight") == nil then
		isNight = newIsNight
		Lighting:SetAttribute("IsNight", isNight)
	end
	local fullMoon = isNight and phaseIndex == 1
	if Lighting:GetAttribute("IsFullMoon") ~= fullMoon then
		Lighting:SetAttribute("IsFullMoon", fullMoon)
	end
end)
