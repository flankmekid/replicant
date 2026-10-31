-- SPDX-License-Identifier: MIT
--
-- Which players a challenged boss belongs to. While a boss is claimed, only its group
-- can hurt it, and it fights only them, so nobody can steal or crash another group's
-- fight. A boss that nobody claimed (a world boss) is open to everyone.

local BossClaims = {}

local claims: { [Model]: { [Player]: boolean } } = {}

-- BossClaims.Claim() - give a boss to a group of players
-- @model: the boss model
-- @players: the group
--
-- The claim ends by itself when the model leaves the world.
--
-- Return: nothing.
function BossClaims.Claim(model: Model, players: { Player })
	local group = {}
	local uids = {}
	for _, player in ipairs(players) do
		group[player] = true
		table.insert(uids, tostring(player.UserId))
	end
	claims[model] = group
	model:SetAttribute("Challengers", table.concat(uids, ","))
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			claims[model] = nil
		end
	end)
end

-- BossClaims.Allows() - check whether a player may fight a boss
-- @model: the boss model
-- @player: the player, or nil for a non-player
--
-- Return: true for an unclaimed boss, or a player in its group.
function BossClaims.Allows(model: Model, player: Player?): boolean
	local group = claims[model]
	if not group then
		return true
	end
	return player ~= nil and group[player] == true
end

return BossClaims
