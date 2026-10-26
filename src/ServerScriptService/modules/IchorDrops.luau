-- SPDX-License-Identifier: MIT
--
-- Rolls the Void Ichor a mob gives its killer. The mob and boss AI call Grant on a kill.
-- Night raises the chance, and a full moon doubles the amount, so the dark is worth
-- going out in.

local ServerScriptService = game:GetService("ServerScriptService")

local DataManager = require(ServerScriptService.modules.dataManager)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)

local IchorDrops = {}

local nightChanceMult = 1.5
local fullMoonAmountMult = 2

-- IchorDrops.Grant() - roll a mob's Void Ichor and give it to a player
-- @player: the player who gets the kill credit
-- @cfg: the mob's MobConfig entry, which may set IchorChance (0 to 1) and IchorAmount
--	({ min, max })
--
-- Does nothing for a mob without IchorChance.
--
-- Return: the amount given, 0 if none.
function IchorDrops.Grant(player: Player, cfg): number
	local chance = cfg.IchorChance
	if not chance or chance <= 0 then
		return 0
	end

	if WorldEvents.IsNight() then
		chance *= nightChanceMult
	end
	if math.random() > chance then
		return 0
	end

	local range = cfg.IchorAmount or { 1, 1 }
	local amount = math.random(range[1], range[2])
	if WorldEvents.IsFullMoon() then
		amount *= fullMoonAmountMult
	end

	DataManager.AddIchor(player, amount)
	return amount
end

return IchorDrops
