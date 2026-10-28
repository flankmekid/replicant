--!strict
-- SPDX-License-Identifier: MIT
--
-- Configuration for trinkets and sellable curios found throughout the world or dropped
-- by roaming enemies. Sold to the Curio Merchant for Liturgy (and bonus Void Shards).

local TrinketConfig = {}

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"

export type Trinket = {
	Id: string,
	Name: string,
	Rarity: Rarity,
	SellValue: number,
	BonusShards: number?,
	MaxStack: number,
	Description: string,
	Color: Color3,
	WorldSpawnWeight: number,
	MobWeights: {
		Common: number,
		Elite: number,
		Boss: number,
	},
}

TrinketConfig.RarityColors = {
	Common = Color3.fromRGB(180, 175, 170),
	Uncommon = Color3.fromRGB(110, 195, 120),
	Rare = Color3.fromRGB(75, 160, 240),
	Epic = Color3.fromRGB(185, 95, 235),
	Legendary = Color3.fromRGB(245, 185, 55),
}

TrinketConfig.Trinkets = {
	{
		Id = "AncientCoin",
		Name = "Ancient Coin",
		Rarity = "Common",
		SellValue = 35,
		MaxStack = 20,
		Description = "A weathered bronze coin stamped with the crest of a fallen empire. Merchants still prize the alloy.",
		Color = Color3.fromRGB(185, 135, 75),
		WorldSpawnWeight = 40,
		MobWeights = { Common = 45, Elite = 20, Boss = 5 },
	},
	{
		Id = "SilverGoblet",
		Name = "Silver Goblet",
		Rarity = "Common",
		SellValue = 65,
		MaxStack = 20,
		Description = "A dented silver chalice salvaged from old ruin halls. Has substantial weight.",
		Color = Color3.fromRGB(195, 205, 215),
		WorldSpawnWeight = 30,
		MobWeights = { Common = 35, Elite = 25, Boss = 10 },
	},
	{
		Id = "IvoryCarving",
		Name = "Carved Ivory Idol",
		Rarity = "Uncommon",
		SellValue = 125,
		MaxStack = 15,
		Description = "A small religious effigy intricately carved from ancient ivory. Smooth to the touch.",
		Color = Color3.fromRGB(235, 228, 210),
		WorldSpawnWeight = 20,
		MobWeights = { Common = 20, Elite = 30, Boss = 15 },
	},
	{
		Id = "GildedCandelabra",
		Name = "Gilded Candelabra",
		Rarity = "Uncommon",
		SellValue = 200,
		MaxStack = 15,
		Description = "An ornate gold-plated candleholder that once adorned a high castle ballroom.",
		Color = Color3.fromRGB(225, 185, 60),
		WorldSpawnWeight = 16,
		MobWeights = { Common = 12, Elite = 28, Boss = 20 },
	},
	{
		Id = "BloodstoneGem",
		Name = "Bloodstone Gem",
		Rarity = "Rare",
		SellValue = 350,
		MaxStack = 10,
		Description = "A faceted crimson gemstone. Jewelers and scholars eagerly pay for unclouded cuts.",
		Color = Color3.fromRGB(215, 45, 55),
		WorldSpawnWeight = 10,
		MobWeights = { Common = 5, Elite = 20, Boss = 25 },
	},
	{
		Id = "AncientLocket",
		Name = "Ancient Locket",
		Rarity = "Rare",
		SellValue = 450,
		MaxStack = 10,
		Description = "A sealed silver pendant inscribed with ancient warding runes that hum with soft energy.",
		Color = Color3.fromRGB(80, 195, 220),
		WorldSpawnWeight = 7,
		MobWeights = { Common = 3, Elite = 15, Boss = 25 },
	},
	{
		Id = "AmethystGeode",
		Name = "Amethyst Geode",
		Rarity = "Rare",
		SellValue = 600,
		MaxStack = 10,
		Description = "A split crystalline geode with luminous violet facets radiating subterranean warmth.",
		Color = Color3.fromRGB(165, 70, 225),
		WorldSpawnWeight = 6,
		MobWeights = { Common = 2, Elite = 12, Boss = 25 },
	},
	{
		Id = "RelicSkull",
		Name = "Relic Skull",
		Rarity = "Epic",
		SellValue = 850,
		MaxStack = 5,
		Description = "A sacred elder cranium inlaid with gold leaf and martial mantras. Highly revered by collectors.",
		Color = Color3.fromRGB(240, 210, 110),
		WorldSpawnWeight = 3,
		MobWeights = { Common = 1, Elite = 6, Boss = 20 },
	},
	{
		Id = "VoidPearl",
		Name = "Void Pearl",
		Rarity = "Legendary",
		SellValue = 1200,
		BonusShards = 4,
		MaxStack = 5,
		Description = "A smooth pitch-black pearl that absorbs nearby light. Yields both Liturgy and Void Shards when sold.",
		Color = Color3.fromRGB(140, 60, 220),
		WorldSpawnWeight = 1,
		MobWeights = { Common = 0, Elite = 2, Boss = 10 },
	},
	{
		Id = "PrimalOffering",
		Name = "Primal Offering",
		Rarity = "Legendary",
		SellValue = 750,
		BonusShards = 2,
		MaxStack = 10,
		Description = "A sacred ritual offering carved from ancient abyssal bone and primordial marrow. Can be sacrificed at the Primal Altar or sold to the Curio Merchant.",
		Color = Color3.fromRGB(165, 65, 255),
		WorldSpawnWeight = 2,
		MobWeights = { Common = 0, Elite = 3, Boss = 8 },
	},
} :: { Trinket }

-- Lookups by exact name and Id.
local byName: { [string]: Trinket } = {}
local byId: { [string]: Trinket } = {}
for _, trinket in ipairs(TrinketConfig.Trinkets) do
	byName[trinket.Name] = trinket
	byId[trinket.Id] = trinket
	-- Support normalized key variants
	if trinket.Id == "PrimalOffering" then
		byName["PrimalOffering"] = trinket
	end
end

function TrinketConfig.GetTrinket(key: string): Trinket?
	return byName[key] or byId[key]
end

function TrinketConfig.IsSellable(itemName: string): boolean
	return byName[itemName] ~= nil or byId[itemName] ~= nil
end

function TrinketConfig.GetSellValue(itemName: string): (number, number)
	local trinket = TrinketConfig.GetTrinket(itemName)
	if not trinket then
		return 0, 0
	end
	return trinket.SellValue, trinket.BonusShards or 0
end

function TrinketConfig.GetRarityColor(rarity: string): Color3
	return TrinketConfig.RarityColors[rarity] or TrinketConfig.RarityColors.Common
end

-- Rolls a random trinket for a world spawn based on spawn weights.
function TrinketConfig.RollWorldTrinket(): Trinket
	local totalWeight = 0
	for _, t in ipairs(TrinketConfig.Trinkets) do
		totalWeight += t.WorldSpawnWeight
	end

	local roll = math.random() * totalWeight
	local accumulated = 0
	for _, t in ipairs(TrinketConfig.Trinkets) do
		accumulated += t.WorldSpawnWeight
		if roll <= accumulated then
			return t
		end
	end
	return TrinketConfig.Trinkets[1]
end

-- Rolls a random trinket from a mob drop based on tier ("Common", "Elite", "Boss").
function TrinketConfig.RollMobTrinket(tier: "Common" | "Elite" | "Boss"): Trinket?
	local totalWeight = 0
	for _, t in ipairs(TrinketConfig.Trinkets) do
		totalWeight += (t.MobWeights[tier] or 0)
	end

	if totalWeight <= 0 then
		return nil
	end

	local roll = math.random() * totalWeight
	local accumulated = 0
	for _, t in ipairs(TrinketConfig.Trinkets) do
		accumulated += (t.MobWeights[tier] or 0)
		if roll <= accumulated then
			return t
		end
	end
	return nil
end

return TrinketConfig
