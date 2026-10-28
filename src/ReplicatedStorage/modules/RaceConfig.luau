-- SPDX-License-Identifier: MIT
--
-- Every race: its rarity, racial skill, stats, passives, and appearance, and the
-- rarity weights of the race spin.

local RaceConfig = {}

-- After this many rolls without a Legendary race, the next roll is a Legendary race.
RaceConfig.PityThreshold = 30

-- Rarity weights for the race spin. A higher weight is more common.
RaceConfig.Rarities = {
	{ Name = "Common", Weight = 40, Color = Color3.fromRGB(203, 203, 203) },
	{ Name = "Uncommon", Weight = 30, Color = Color3.fromRGB(125, 205, 165) },
	{ Name = "Rare", Weight = 15, Color = Color3.fromRGB(96, 146, 255) },
	{ Name = "Epic", Weight = 10, Color = Color3.fromRGB(162, 96, 255) },
	{ Name = "Legendary", Weight = 5, Color = Color3.fromRGB(255, 53, 53) },
}

RaceConfig.Races = {
	-- Common races.
	["Human"] = {
		Rarity = "Common",
		Stats = { HPBoost = 10 },
		Visuals = {
			SkinColor = Color3.fromRGB(255, 204, 153),
			HairColor = Color3.fromRGB(100, 50, 16),
		},
		Description = "Resilient and adaptable. Survived countless battles when the world broke.",
	},

	["Elezen"] = {
		Rarity = "Common",
		Stats = { HPBoost = 5, ManaBoost = 1.3 },
		Visuals = {
			SkinColor = Color3.fromRGB(226, 220, 188),
			HairColor = Color3.fromRGB(255, 255, 255),
			Accessory = "ElfEars",
		},
		Description = "Avid scholars, enjoyers of nature. The forest they tried to grow outlived them.",
	},

	["Grob"] = {
		Rarity = "Common",
		Stats = { LiturgyMultiplier = 1.25, ManaBoost = 1.2 },
		Visuals = {
			SkinColor = Color3.fromRGB(138, 171, 133),
			HairColor = Color3.fromRGB(50, 100, 50),
			Accessory = "GoblinEars",
		},
		Description = "Greedy scavengers spat out of the Void. Always looking for coin.",
	},

	-- Uncommon races.

	["Verdis"] = {
		Rarity = "Uncommon",
		Stats = { RegenMultiplier = 2.0, HPBoost = 15 },
		Visuals = {
			SkinColor = Color3.fromRGB(141, 200, 123),
			HairColor = Color3.fromRGB(43, 74, 38),
		},
		Description = "Treefolk made by the Elezen to replace dying plants. Now they wander the woods alone.",
	},

	["Arach"] = {
		Rarity = "Uncommon",
		Stats = { HPBoost = 10, DefenseBoost = 1.2, JumpBoost = 1.5 },
		Visuals = {
			SkinColor = Color3.fromRGB(40, 40, 40),
			HairColor = Color3.fromRGB(45, 0, 0),
			Accessories = { "SpiderFangs", "SpiderEyes" },
		},
		Description = "'Go out there and show them what we can truly do as a group.' -Spider Queen Quelana. Spiderfolk who swarm together with tough shells and venom.",
	},

	-- Rare races.

	["Cruor"] = {
		Rarity = "Rare",
		Stats = { HPBoost = 20 },
		Visuals = {
			InvisibleRArm = true,
			SkinColor = Color3.fromRGB(150, 85, 85),
			HairColor = Color3.fromRGB(98, 51, 51),
			RightArm = "RightArmSpike",
		},
		Description = "Made of raw flesh and bone. Their arms spike out when things get bloody.",
	},

	["Karu"] = {
		Rarity = "Rare",
		Stats = { HPBoost = 30, DefenseBoost = 1.15 },
		Visuals = {
			SkinColor = Color3.fromRGB(108, 88, 75),
			HairColor = Color3.fromRGB(191, 181, 176),
			Accessories = { "RamHorns", "GoatTail" },
		},
		Description = "Sturdy mountain folk with heavy horns. Hard to knock down.",
	},

	["Meskar"] = {
		Rarity = "Rare",
		Stats = { DashDuration = 0.4, SlideDuration = 5.0, HPBoost = -5, ManaBoost = 1.75 },
		Visuals = {
			SkinColor = Color3.fromRGB(160, 160, 160),
			HairColor = Color3.fromRGB(255, 255, 255),
			Accessory = "SkullFace",
		},
		Description = "Nimble, but very fragile. Wear skull masks and sprint across the sand.",
	},

	-- Epic races.

	["Marasi"] = {
		Rarity = "Epic",
		Stats = { HPBoost = 25, DefenseBoost = 1.3 },
		Visuals = {
			SkinColor = Color3.fromRGB(110, 153, 202),
			HairColor = Color3.fromRGB(56, 73, 140),
			Accessory = "SharkFins",
		},
		Description = "Shark-like people whose seas dried up. Tough skin and a mean bite.",
	},

	["Seer"] = {
		Rarity = "Legendary",
		Stats = { ESP = true, HPBoost = 10, DefenseBoost = 1.2, ManaBoost = 2 },
		Visuals = {
			InvisibleHead = true,
			SkinColor = Color3.fromRGB(100, 100, 100),
			HairColor = Color3.fromRGB(0, 0, 0),
			Accessory = "seerParticle",
		},
		Description = "Blind fighters who sense every shift in the air. Hard to catch off guard.",
	},

	-- Legendary races.

	["Maw"] = {
		Rarity = "Legendary",
		Stats = { HPBoost = 35, ManaBoost = 1.75, RegenMultiplier = 1.75, DefenseBoost = 1.1 },
		Visuals = {
			InvisibleHead = true,
			InvisibleHair = true,
			SkinColor = Color3.fromRGB(84, 73, 128),
			HairColor = Color3.fromRGB(57, 57, 99),
			Accessories = { "mawHead2", "mawHeadTop" },
		},
		Description = "Creatures with an empty hole where their head should be. Can open rifts and swallow almost anything.",
	},

	["Ancestor"] = {
		Rarity = "Legendary",
		Stats = { HPBoost = 25, RegenMultiplier = 1.5, Lifesteal = true, ManaBoost = 1.5 },
		Visuals = {
			SkinColor = Color3.fromRGB(255, 236, 205),
			HairColor = Color3.fromRGB(254, 244, 221),
			Accessory = "RedHalo",
		},
		Description = "Ancient vampires from the old world. Arrogant, fast, and drink blood.",
	},

	["Aegir"] = {
		Rarity = "Legendary",
		Stats = { ManaWhenHit = true, HPBoost = 40, ManaBoost = 2, RegenMultiplier = 1.75 },
		Visuals = {
			SkinColor = Color3.fromRGB(205, 205, 205),
			HairColor = Color3.fromRGB(248, 248, 248),
			Accessory = "dragonHorns",
		},
		Description = "Winged folk who got dragged down from the sky. Still carry horns and light-memory.",
	},
}

return RaceConfig
