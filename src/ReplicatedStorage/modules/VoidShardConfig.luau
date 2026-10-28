--!strict
-- SPDX-License-Identifier: MIT
--
-- Void Shards, the residue of the Void that mobs and rifts give: the name and color
-- the UI shows, and everything they buy. The saved data key is Ichor, an older name
-- for the same currency, and it stays so no profile loses its shards.
--
-- Shop is where an item is sold: "Spire" is the Void tab of the rest menu at any spire,
-- and "Merchant" is the Void Merchant, who trades only at night. VoidShopServer checks
-- the place and the price. The client only draws the list.

local VoidShardConfig = {}

VoidShardConfig.DisplayName = "Void Shards"
VoidShardConfig.Color = Color3.fromRGB(138, 86, 214)
-- The dark core of the shard icon.
VoidShardConfig.CoreColor = Color3.fromRGB(18, 12, 24)

export type Item = {
	Id: string,
	Name: string,
	Description: string,
	Cost: number,
	Kind: "Utility" | "Consumable" | "Armor",
	Shop: "Spire" | "Merchant",
	-- The key in ArmorConfig.Armors, for armor.
	Armor: string?,
}

-- In the order the shops list them.
VoidShardConfig.Items = {
	{
		Id = "FateSpin",
		Name = "Fate Spin",
		Description = "Re-spin your race lineage.",
		Cost = 15,
		Kind = "Utility",
		Shop = "Spire",
	},
	{
		Id = "MasteryTome",
		Name = "Mastery Tome",
		Description = "Gives 1,000 XP to the weapon in your hands.",
		Cost = 20,
		Kind = "Utility",
		Shop = "Spire",
	},
	{
		Id = "VoidDraught",
		Name = "Void Draught",
		Description = "Heals 35% health over 6 seconds. 1 minute cooldown.",
		Cost = 8,
		Kind = "Consumable",
		Shop = "Spire",
	},
	{
		Id = "VeilShard",
		Name = "Veil Shard",
		Description = "Hides you from every map marker for 2 minutes.",
		Cost = 12,
		Kind = "Consumable",
		Shop = "Spire",
	},
	{
		Id = "RiftLure",
		Name = "Rift Lure",
		Description = "Use it at a rift site to force a Void Rift open.",
		Cost = 60,
		Kind = "Consumable",
		Shop = "Merchant",
	},
	{
		Id = "Voidtouched",
		Name = "Voidtouched",
		Description = "Armor. Boosts health and weapon damage without lowering defense.",
		Cost = 60,
		Kind = "Armor",
		Shop = "Merchant",
		Armor = "Voidtouched",
	},
	{
		Id = "Riftwalker",
		Name = "Riftwalker",
		Description = "Armor. High health and damage, with slightly less defense.",
		Cost = 150,
		Kind = "Armor",
		Shop = "Merchant",
		Armor = "Riftwalker",
	},
	{
		Id = "HollowSovereign",
		Name = "Hollow Sovereign",
		Description = "Armor. Massive health and damage boost, but sacrifices defense.",
		Cost = 350,
		Kind = "Armor",
		Shop = "Merchant",
		Armor = "Hollow Sovereign",
	},
} :: { Item }

-- The tool names of the consumables, in ServerStorage.Equipment.
VoidShardConfig.ConsumableTools = {
	VoidDraught = "Void Draught",
	VeilShard = "Veil Shard",
	RiftLure = "Rift Lure",
}

-- VoidShardConfig.GetItem() - find an item by its ID
-- @id: the item ID
--
-- Return: the item, or nil.
function VoidShardConfig.GetItem(id: string): Item?
	for _, item in ipairs(VoidShardConfig.Items) do
		if item.Id == id then
			return item
		end
	end
	return nil
end

return VoidShardConfig
