-- SPDX-License-Identifier: MIT
--
-- The shared base of the world systems: the time-of-day period, server-wide
-- announcements, and world map markers. DayNightServer owns the clock. This module only
-- reads its Lighting attributes. Markers live as instances in
-- ReplicatedStorage.WorldEvents.Markers, so a player who joins late still sees them.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local worldEventsFolder = ReplicatedStorage:WaitForChild("WorldEvents")
local announceRemote = worldEventsFolder:WaitForChild("Announce")
local markersFolder = worldEventsFolder:WaitForChild("Markers")

local WorldEvents = {}

export type Period = "Day" | "Night" | "FullMoon"

export type MarkerInfo = {
	Title: string,
	Position: Vector3,
	Color: Color3?,
	Radius: number?,
	-- How the map draws the dot: "Rift", "Bearer", "Merchant", or nil for a plain diamond.
	Kind: string?,
}

local periodChanged = Instance.new("BindableEvent")

local function readPeriod(): Period
	if Lighting:GetAttribute("IsFullMoon") then
		return "FullMoon"
	elseif Lighting:GetAttribute("IsNight") then
		return "Night"
	end
	return "Day"
end

local currentPeriod: Period = readPeriod()
local checkPending = false

-- IsNight and IsFullMoon change in the same frame at nightfall and dawn. Reading them
-- once after both writes fires one change, not a passing Night between them.
local function onAttributeChanged()
	if checkPending then
		return
	end
	checkPending = true
	task.defer(function()
		checkPending = false
		local newPeriod = readPeriod()
		if newPeriod ~= currentPeriod then
			local oldPeriod = currentPeriod
			currentPeriod = newPeriod
			periodChanged:Fire(newPeriod, oldPeriod)
		end
	end)
end

Lighting:GetAttributeChangedSignal("IsNight"):Connect(onAttributeChanged)
Lighting:GetAttributeChangedSignal("IsFullMoon"):Connect(onAttributeChanged)

-- WorldEvents.GetPeriod() - get the current time-of-day period
--
-- A full moon is a night, so code that only cares about the dark checks IsNight.
--
-- Return: "Day", "Night", or "FullMoon".
function WorldEvents.GetPeriod(): Period
	return currentPeriod
end

-- WorldEvents.IsNight() - check if it is night, full moon included
--
-- Return: true at night.
function WorldEvents.IsNight(): boolean
	return currentPeriod ~= "Day"
end

-- WorldEvents.IsFullMoon() - check if it is a full-moon night
--
-- Return: true on a full-moon night.
function WorldEvents.IsFullMoon(): boolean
	return currentPeriod == "FullMoon"
end

-- WorldEvents.OnPeriodChanged() - listen for a change of period
-- @callback: called with the new period and the old one
--
-- Return: the connection.
function WorldEvents.OnPeriodChanged(callback: (Period, Period) -> ()): RBXScriptConnection
	return periodChanged.Event:Connect(callback)
end

-- WorldEvents.Announce() - show a banner to players
-- @title: the large line
-- @body: the small line under it, or nil
-- @accent: the color of the title and the rule, or nil for the default gold
-- @recipients: the players to show it to, or nil for everyone
-- @style: "Void" for a banner on a black ink smear, "Period" for a night or dawn
-- banner (plain, and hideable in the Options menu), or nil for the plain banner
-- @isBoss: true for boss banners (rendered center-middle of screen without subtext)
-- @sound: an optional sound asset ID to play when showing the banner
-- @isDefeat: true if this is a boss defeat announcement (plays victory fanfare)
--
-- Return: nothing.
function WorldEvents.Announce(
	title: string,
	body: string?,
	accent: Color3?,
	recipients: { Player }?,
	style: string?,
	isBoss: boolean?,
	sound: string?,
	isDefeat: boolean?
)
	local payload = {
		Title = title,
		Body = body,
		Accent = accent,
		Style = style,
		IsBoss = isBoss,
		Sound = sound,
		IsDefeat = isDefeat,
	}
	if recipients then
		for _, player in ipairs(recipients) do
			announceRemote:FireClient(player, payload)
		end
	else
		announceRemote:FireAllClients(payload)
	end
end

-- WorldEvents.SetMarker() - add a world map marker, or update one
-- @id: a unique key for the marker
-- @info: the title, the world position, and an optional color and radius in studs
--
-- A radius draws a circle instead of a dot, for an area or an inexact position.
--
-- Return: nothing.
function WorldEvents.SetMarker(id: string, info: MarkerInfo)
	local marker = markersFolder:FindFirstChild(id)
	if not marker then
		marker = Instance.new("Configuration")
		marker.Name = id
	end
	marker:SetAttribute("Title", info.Title)
	marker:SetAttribute("X", info.Position.X)
	marker:SetAttribute("Z", info.Position.Z)
	marker:SetAttribute("Color", info.Color or Color3.fromRGB(200, 180, 120))
	marker:SetAttribute("Radius", info.Radius or 0)
	marker:SetAttribute("Kind", info.Kind)
	marker.Parent = markersFolder
end

-- WorldEvents.RemoveMarker() - remove a world map marker
-- @id: the key passed to SetMarker
--
-- Does nothing if the marker does not exist.
--
-- Return: nothing.
function WorldEvents.RemoveMarker(id: string)
	local marker = markersFolder:FindFirstChild(id)
	if marker then
		marker:Destroy()
	end
end

return WorldEvents
