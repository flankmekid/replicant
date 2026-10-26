-- SPDX-License-Identifier: MIT
--
-- Tells every player when the period changes, because night and the full moon change
-- the mobs and the Void Ichor drops.

local ServerScriptService = game:GetService("ServerScriptService")

local WorldEvents = require(ServerScriptService.modules.WorldEvents)

local announcements = {
	Night = {
		Title = "Night Falls",
		Body = "Other things walk the roads after dark.",
		Accent = Color3.fromRGB(140, 160, 210),
	},
	FullMoon = {
		Title = "The Full Moon Rises",
		Body = "Void Ichor runs thick tonight.",
		Accent = Color3.fromRGB(215, 220, 255),
	},
	Day = {
		Title = "Dawn",
		Body = "The light returns.",
		Accent = Color3.fromRGB(200, 180, 120),
	},
}

WorldEvents.OnPeriodChanged(function(newPeriod)
	local text = announcements[newPeriod]
	if text then
		WorldEvents.Announce(text.Title, text.Body, text.Accent)
	end
end)
