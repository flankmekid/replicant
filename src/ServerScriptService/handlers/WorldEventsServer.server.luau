-- SPDX-License-Identifier: MIT
--
-- Tells every player when the period changes, because night and the full moon change
-- the mobs and the Void Shard drops.

local ServerScriptService = game:GetService("ServerScriptService")

local WorldEvents = require(ServerScriptService.modules.WorldEvents)

local announcements = {
	Night = {
		Title = "Night has fallen.",
		Accent = Color3.fromRGB(140, 160, 210),
	},
	FullMoon = {
		Title = "The Full Moon Rises",
		Accent = Color3.fromRGB(215, 220, 255),
	},
	Day = {
		Title = "Dawn has come.",
		Accent = Color3.fromRGB(200, 180, 120),
	},
}

WorldEvents.OnPeriodChanged(function(newPeriod)
	local text = announcements[newPeriod]
	if text then
		-- The "Period" style lets a player hide these in the Options menu.
		WorldEvents.Announce(text.Title, text.Body, text.Accent, nil, "Period")
	end
end)
