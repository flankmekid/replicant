-- SPDX-License-Identifier: MIT
--
-- Gives Void Shards (saved as Ichor). Grant rolls the shards a mob gives its killer:
-- night raises the chance, and a full moon doubles the amount, so the dark is worth
-- going out in. Give is the one way any script hands out shards, so the client can show
-- them flying from where they came from.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DataManager = require(ServerScriptService.modules.dataManager)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)

local shardGainRemote = ReplicatedStorage:WaitForChild("VoidShop"):WaitForChild("ShardGain")

local IchorDrops = {}

local nightChanceMult = 1.5
local fullMoonAmountMult = 2

-- IchorDrops.Give() - give a player Void Shards
-- @player: the player
-- @amount: a whole amount above 0
-- @from: the world position the shards come from, or nil for none
--
-- Return: nothing.
function IchorDrops.Give(player: Player, amount: number, from: Vector3?)
	if amount <= 0 then
		return
	end
	DataManager.AddIchor(player, amount)
	shardGainRemote:FireClient(player, amount, from)
end

-- IchorDrops.Grant() - roll a mob's Void Shards and give them to a player
-- @player: the player who gets the kill credit
-- @cfg: the mob's MobConfig entry, which may set IchorChance (0 to 1) and IchorAmount
--	({ min, max })
-- @from: where the mob died, or nil
--
-- Does nothing for a mob without IchorChance.
--
-- Return: the amount given, 0 if none.
function IchorDrops.Grant(player: Player, cfg, from: Vector3?): number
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

	IchorDrops.Give(player, amount, from)
	return amount
end

return IchorDrops
