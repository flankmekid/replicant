-- SPDX-License-Identifier: MIT
--
-- Stats, animations, and behavior settings for every mob and boss, keyed by the model
-- name in ServerStorage.Mobs. IchorChance (0 to 1) and IchorAmount ({ min, max }) set the
-- Void Shards (saved as Ichor) the killer gets. IchorDrops scales them at night.
--
-- A boss's Aggression, from 1 to 10, sets how it fights (BossAI lists every value it
-- sets). Low bosses wait for your swing, parry it, trade parries back, evade, and lean on
-- their special attacks. High bosses press in with long M1 chains and seldom defend. A
-- value a boss sets here, such as BlockChance, wins over the one its Aggression gives.

local MobConfig = {}

MobConfig.Mobs = {

	["Knight"] = {
		Health = 100,
		WalkSpeed = 30,
		JumpPower = 50,
		Damage = 8,
		AttackRange = 7,
		AttackSpeed = 1.5,
		AttackSpeedVariance = 0.4,
		WindupTime = 0.55,
		WindupVariance = 0.15,
		HeavyAttackChance = 0.20,
		HeavyWindupTime = 1.2,
		HeavyDamage = 16,
		SeekRange = 50,
		ConeAngle = 70,
		ConeLength = 45,
		PatrolMode = "WANDER",
		WanderRadius = 40,
		AttackSequence = "LIST",
		LiturgyWorth = 60,
		ItemDrop = nil,
		ItemDropChance = 0,
		IchorChance = 0.15,
		IchorAmount = { 1, 1 },
		QuestId = "Knight1",
		XPWeapon = "Sword",
		XPAmount = 8,
		RespawnTime = 30,
		CastShadow = true,
		NPCHideRange = 300,
		IsBoss = false,
		PackID = "Knight",
		PackAlertRadius = 100,
		PackSenseRadius = 100,
		Animations = {
			Idle = "rbxassetid://132599261643714",
			SlowWalk = "rbxassetid://15349948682",
			Walk = "rbxassetid://112769584340495",
			Attack = {
				"rbxassetid://86495688568842",
				"rbxassetid://105565562659634",
				"rbxassetid://133779667398264",
				"rbxassetid://71014225144013",
			},
			Heavy = "rbxassetid://105812961140485",
		},
	},

	["StoneGolem"] = {
		Health = 200,
		WalkSpeed = 32,
		JumpPower = 50,
		Damage = 15,
		AttackRange = 10,
		AttackSpeed = 3,
		AttackSpeedVariance = 0.5,
		WindupTime = 0.65,
		WindupVariance = 0.1,
		HeavyAttackChance = 0.25,
		HeavyWindupTime = 1.5,
		HeavyDamage = 30,
		SeekRange = 50,
		ConeAngle = 75,
		ConeLength = 45,
		PatrolMode = "WANDER",
		WanderRadius = 50,
		AttackSequence = "RANDOM",
		LiturgyWorth = 100,
		ItemDrop = nil,
		ItemDropChance = 0,
		IchorChance = 0.25,
		IchorAmount = { 1, 2 },
		QuestId = nil,
		XPWeapon = "Greatsword",
		XPAmount = 12,
		RespawnTime = 60,
		CastShadow = true,
		NPCHideRange = 300,
		IsBoss = false,
		PackID = "Golem",
		PackAlertRadius = 40,
		PackSenseRadius = 80,
		Animations = {
			Idle = "rbxassetid://180435792",
			SlowWalk = "rbxassetid://15349948682",
			Walk = "rbxassetid://105201727892762",
			Attack = {
				"rbxassetid://72861040678349",
			},
			Heavy = "rbxassetid://105812961140485",
		},
	},

	["MasterKnight"] = {
		Health = 250,
		WalkSpeed = 28,
		JumpPower = 50,
		Damage = 12,
		AttackRange = 8,
		AttackSpeed = 2,
		AttackSpeedVariance = 0,
		WindupTime = 0.75,
		WindupVariance = 0,
		HeavyAttackChance = 0.35,
		HeavyWindupTime = 1.5,
		HeavyDamage = 28,
		SeekRange = 55,
		ConeAngle = 90,
		ConeLength = 50,
		PatrolMode = "IDLE",
		WanderRadius = 0,
		AttackSequence = "RANDOM",
		LiturgyWorth = 300,
		ItemDrop = nil,
		ItemDropChance = 0,
		IchorChance = 1,
		IchorAmount = { 4, 6 },
		QuestId = "Knight1",
		XPWeapon = "Sword",
		XPAmount = 40,
		RespawnTime = 60,
		CastShadow = true,
		NPCHideRange = 300,
		IsBoss = true,
		PackID = nil,
		PackAlertRadius = 0,
		PackSenseRadius = 0,
		AggroRotationMin = 2,
		AggroRotationMax = 3,

		PlayerLike = true,
		Aggression = 6,
		M1ChainMin = 2,
		M1ChainMax = 4,
		M1Damage = 15,
		M1Windup = 0.6,
		M1HitGap = 0.35,
		CritDamage = 26,
		CritWindup = 1.0,
		CritCooldownTime = 6,
		CritLungeSpeed = 35,
		EDamage = 20,
		EWindup = 0.65,
		ECooldownTime = 5,
		ELungeSpeed = 50,
		ERange = 28,
		DashIframeTime = 0.35,
		DashSpeed = 55,
		ParryWindow = 0.4,
		BlockPressureMax = 3,

		AOEAttacks = {
			{
				Type = "Circle",
				Damage = 50,
				Radius = 24,
				IndicatorColor = Color3.fromRGB(180, 50, 50),
			},
			{
				Type = "Line",
				Damage = 45,
				Length = 20,
				Width = 6,
				IndicatorColor = Color3.fromRGB(220, 120, 0),
			},
			{
				Type = "Donut",
				Damage = 55,
				OuterRadius = 30,
				InnerRadius = 8,
				IndicatorColor = Color3.fromRGB(180, 0, 220),
			},
			{
				Type = "Cone",
				Damage = 45,
				Length = 22,
				HalfAngle = 45,
				IndicatorColor = Color3.fromRGB(255, 165, 0),
			},
		},
		Animations = {
			Idle = "rbxassetid://180435792",
			SlowWalk = "rbxassetid://15349948682",
			Walk = "rbxassetid://15349948682",
			Attack = {
				"rbxassetid://120475048960861",
				"rbxassetid://82012853007653",
				"rbxassetid://120475048960861",
				"rbxassetid://82012853007653",
			},
			Heavy = "rbxassetid://105812961140485",
			M1Chain = {
				"rbxassetid://114445073328189",
				"rbxassetid://133004135285326",
				"rbxassetid://80789854734263",
				"rbxassetid://104365254449720",
				"rbxassetid://133831562453891",
			},
			Crit = "rbxassetid://90438398769518", -- The Dragon Slayer M2.
			EStrike = "rbxassetid://89138660171326", -- The Dragon Slayer E.
			Dash = "rbxassetid://78977275276675", -- The player RollFrontGround.
			DashBack = "rbxassetid://12033363704", -- The player BackRoll.
			DashLeft = "rbxassetid://91945772906311", -- The player RightRoll.
			DashRight = "rbxassetid://115968339782731", -- The player LeftRoll.
			-- The Sword block, parry, and air M1, so its tells read like a player's.
			Block = "rbxassetid://98445666179570",
			Parry = "rbxassetid://128724578433172",
			Air = "rbxassetid://85616104803022",
			AOE = {
				Circle = "rbxassetid://84682072138993",
				Line = "rbxassetid://116348460718433",
				Donut = "rbxassetid://84682072138993",
				Cone = "rbxassetid://137664336895169",
			},
		},
	},

	["SamuraiEnemy"] = {
		Health = 135,
		WalkSpeed = 32,
		JumpPower = 50,
		Damage = 9,
		AttackRange = 7,
		AttackSpeed = 2,
		AttackSpeedVariance = 0.5,
		WindupTime = 0.6,
		WindupVariance = 0,
		HeavyAttackChance = 0.20,
		HeavyWindupTime = 1.0,
		HeavyDamage = 20,
		SeekRange = 50,
		ConeAngle = 65,
		ConeLength = 42,
		PatrolMode = "WANDER",
		WanderRadius = 40,
		AttackSequence = "RANDOM",
		LiturgyWorth = 70,
		ItemDrop = nil,
		ItemDropChance = 0,
		IchorChance = 0.15,
		IchorAmount = { 1, 1 },
		QuestId = "Samurai3",
		XPWeapon = "Katana",
		XPAmount = 9,
		RespawnTime = 35,
		CastShadow = true,
		NPCHideRange = 300,
		IsBoss = false,
		PackID = "Samurai",
		PackAlertRadius = 100,
		PackSenseRadius = 100,
		Animations = {
			Idle = "rbxassetid://119845449014322",
			SlowWalk = "rbxassetid://15349948682",
			Walk = "rbxassetid://109826809039272",
			Attack = {
				"rbxassetid://90314524039809",
				"rbxassetid://96901622037112",
				"rbxassetid://90314524039809",
				"rbxassetid://96901622037112",
				"rbxassetid://91132654890394",
			},
			Heavy = "rbxassetid://108301561470863",
		},
	},

	["Nurse"] = {
		Health = 85,
		WalkSpeed = 28,
		JumpPower = 50,
		Damage = 6,
		AttackRange = 6,
		AttackSpeed = 4,
		AttackSpeedVariance = 0.6,
		WindupTime = 0.65,
		WindupVariance = 0.15,
		HeavyAttackChance = 0.15,
		HeavyWindupTime = 1.0,
		HeavyDamage = 14,
		SeekRange = 50,
		ConeAngle = 70,
		ConeLength = 40,
		PatrolMode = "WANDER",
		WanderRadius = 30,
		AttackSequence = "RANDOM",
		LiturgyWorth = 45,
		ItemDrop = nil,
		ItemDropChance = 0,
		IchorChance = 0.1,
		IchorAmount = { 1, 1 },
		QuestId = nil,
		XPWeapon = "Dagger",
		XPAmount = 6,
		RespawnTime = 30,
		CastShadow = true,
		NPCHideRange = 300,
		IsBoss = false,
		PackID = "Nurse",
		PackAlertRadius = 45,
		PackSenseRadius = 90,
		Animations = {
			Idle = "rbxassetid://180435792",
			SlowWalk = "rbxassetid://15349948682",
			Walk = "rbxassetid://105201727892762",
			Attack = {
				"rbxassetid://107735102417104",
				"rbxassetid://135822985225410",
			},
			Heavy = "rbxassetid://90274625983274",
		},
	},

	["Beartrap"] = {
		Health = 85,
		WalkSpeed = 28,
		JumpPower = 50,
		Damage = 6,
		AttackRange = 6,
		AttackSpeed = 4,
		AttackSpeedVariance = 0.3,
		WindupTime = 0.65,
		WindupVariance = 0.1,
		HeavyAttackChance = 0.15,
		HeavyWindupTime = 1.0,
		HeavyDamage = 14,
		SeekRange = 50,
		ConeAngle = 70,
		ConeLength = 40,
		PatrolMode = "WANDER",
		WanderRadius = 30,
		AttackSequence = "RANDOM",
		LiturgyWorth = 45,
		ItemDrop = nil,
		ItemDropChance = 0,
		IchorChance = 0.1,
		IchorAmount = { 1, 1 },
		QuestId = nil,
		XPWeapon = "Fists",
		XPAmount = 6,
		RespawnTime = 30,
		CastShadow = true,
		NPCHideRange = 300,
		IsBoss = false,
		PackID = "Beartrap",
		PackAlertRadius = 35,
		PackSenseRadius = 70,
		Animations = {
			Idle = "rbxassetid://180435792",
			SlowWalk = "rbxassetid://15349948682",
			Walk = "rbxassetid://105201727892762",
			Attack = {
				"rbxassetid://107735102417104",
				"rbxassetid://135822985225410",
			},
			Heavy = "rbxassetid://90274625983274",
		},
	},

	["WoodGolem"] = {
		Health = 150,
		WalkSpeed = 30,
		JumpPower = 50,
		Damage = 7,
		AttackRange = 7,
		AttackSpeed = 2,
		AttackSpeedVariance = 0.4,
		WindupTime = 0.65,
		WindupVariance = 0.1,
		HeavyAttackChance = 0.20,
		HeavyWindupTime = 1.2,
		HeavyDamage = 16,
		SeekRange = 50,
		ConeAngle = 70,
		ConeLength = 42,
		PatrolMode = "WANDER",
		WanderRadius = 80,
		AttackSequence = "RANDOM",
		LiturgyWorth = 55,
		ItemDrop = nil,
		ItemDropChance = 0,
		IchorChance = 0.1,
		IchorAmount = { 1, 1 },
		QuestId = nil,
		XPWeapon = "Greatsword",
		XPAmount = 7,
		RespawnTime = 75,
		CastShadow = true,
		NPCHideRange = 300,
		IsBoss = false,
		PackID = "Golem",
		PackAlertRadius = 40,
		PackSenseRadius = 80,
		Animations = {
			Idle = "rbxassetid://180435792",
			SlowWalk = "rbxassetid://15349948682",
			Walk = "rbxassetid://105201727892762",
			Attack = {
				"rbxassetid://72861040678349",
			},
			Heavy = "rbxassetid://105812961140485",
		},
	},

	["AmalgamGolem"] = {
		Health = 350,
		WalkSpeed = 34,
		JumpPower = 50,
		Damage = 15,
		AttackRange = 8,
		AttackSpeed = 2,
		AttackSpeedVariance = 0.5,
		WindupTime = 0.65,
		WindupVariance = 0.15,
		HeavyAttackChance = 0.30,
		HeavyWindupTime = 1.4,
		HeavyDamage = 32,
		SeekRange = 50,
		ConeAngle = 75,
		ConeLength = 45,
		PatrolMode = "WANDER",
		WanderRadius = 120,
		AttackSequence = "RANDOM",
		LiturgyWorth = 180,
		ItemDrop = nil,
		ItemDropChance = 0,
		IchorChance = 0.5,
		IchorAmount = { 2, 3 },
		QuestId = nil,
		XPWeapon = "Greatsword",
		XPAmount = 22,
		RespawnTime = 75,
		CastShadow = true,
		NPCHideRange = 300,
		IsBoss = false,
		PackID = "Golem",
		PackAlertRadius = 45,
		PackSenseRadius = 90,
		Animations = {
			Idle = "rbxassetid://180435792",
			SlowWalk = "rbxassetid://15349948682",
			Walk = "rbxassetid://105201727892762",
			Attack = {
				"rbxassetid://72861040678349",
			},
			Heavy = "rbxassetid://105812961140485",
		},
	},
}

-- Hierophant Caelis, the Void storyline's last boss (StoryBoss in VoidStoryServer). She
-- fights like a Master Knight, harder and faster, in her own model
-- (ServerStorage.Mobs.Caelis). She is no Fort Dusk knight, so she counts toward no
-- Knight1 kill, and she drops no Liturgy: the quest pays.
do
	local caelis = table.clone(MobConfig.Mobs.MasterKnight)
	caelis.Health = 900
	caelis.WalkSpeed = 30
	caelis.Damage = 15
	caelis.HeavyDamage = 34
	caelis.M1Damage = 18
	caelis.LiturgyWorth = 0
	caelis.QuestId = nil
	caelis.IchorChance = 1
	caelis.IchorAmount = { 10, 14 }
	caelis.XPAmount = 80
	caelis.NPCHideRange = 400
	-- A duelist: she waits for the swing, parries, and trades.
	caelis.Aggression = 4
	MobConfig.Mobs.Caelis = caelis
end

-- Castellan Hadrien, the boss of Fort Dusk's second chapter (StoryBoss in
-- SideStoryServer), in his own model (ServerStorage.Mobs.Castellan). He fights like a
-- Master Knight who still holds the gate: slower, with a stronger guard. He counts toward
-- no Knight1 kill and no Master Knight daily, and he drops no Liturgy: the quest pays.
do
	local castellan = table.clone(MobConfig.Mobs.MasterKnight)
	castellan.Health = 600
	castellan.WalkSpeed = 26
	castellan.M1Damage = 16
	castellan.CritDamage = 28
	-- He holds the gate: the most patient boss, with the most parries and trades.
	castellan.Aggression = 3
	castellan.BlockChance = 0.55
	castellan.BlockMax = 2.2
	castellan.BlockCounterChance = 0.75
	castellan.LiturgyWorth = 0
	castellan.QuestId = nil
	castellan.IchorAmount = { 6, 9 }
	castellan.XPAmount = 60
	castellan.NPCHideRange = 400
	MobConfig.Mobs.Castellan = castellan
end

-- The Oni in his trial form, for the Trial of the Mara (MaraTrialServer). He fights with
-- the Shackles: their M1s, M2, and E, Gohadoken, Asura Glide in place of a roll, and
-- Messatsu. He has no AOE attacks and drops nothing: the trial pays. At half health the
-- Mara wakes: he burns with the Asura aura and fights faster and harder.
do
	local oni = table.clone(MobConfig.Mobs.MasterKnight)
	oni.Health = 1500
	oni.WalkSpeed = 30
	oni.M1Damage = 13
	oni.M1Windup = 0.45
	oni.M1HitGap = 0.3
	oni.CritDamage = 24
	oni.EDamage = 16
	oni.ERange = 22
	-- A measured trainer until the Mara wakes (see Phases).
	oni.Aggression = 4
	oni.LiturgyWorth = 0
	oni.QuestId = nil
	oni.XPWeapon = "Fists"
	oni.XPAmount = 0
	oni.IchorChance = 0
	oni.NPCHideRange = 400
	oni.AOEAttacks = nil

	oni.Kit = "Shackles"
	oni.GohadokenDamage = 16
	oni.GohadokenCooldown = 7
	oni.GohadokenRange = 60
	oni.GlideCooldown = 2.5
	oni.GlideRange = 32
	oni.GlideSpeed = 60
	oni.MessatsuDamage = 70
	oni.MessatsuCooldown = 18
	oni.MessatsuChance = 0.35
	oni.MessatsuWindup = 1.5

	oni.Animations = {
		Idle = "rbxassetid://76184287408728", -- The Shackles idle.
		SlowWalk = "rbxassetid://15349948682",
		Walk = "rbxassetid://15349948682",
		Attack = { "rbxassetid://91594781717410" },
		M1Chain = {
			"rbxassetid://91594781717410",
			"rbxassetid://85174374982448",
			"rbxassetid://126029733860542",
			"rbxassetid://83421056516300",
			"rbxassetid://127652739314319",
		},
		Crit = "rbxassetid://112488887193091", -- The Shackles M2.
		EStrike = "rbxassetid://129341879780968", -- The Shackles E.
		Dash = "rbxassetid://84494630442432", -- Asura Glide.
		Gohadoken = "rbxassetid://97583385902594",
		MessatsuWindup = "rbxassetid://108425878268854",
		MessatsuDash = "rbxassetid://89337388294441",
		MessatsuGrab = "rbxassetid://101513335589823",
		Block = "rbxassetid://90274625983274", -- The Shackles block.
		Parry = "rbxassetid://12075933616",
		Air = "rbxassetid://131630220640395",
	}
	oni.Phases = {
		{
			At = 0.5,
			Title = "The Mara Wakes",
			Body = "The chains come off.",
			Aura = "Asura",
			Overrides = {
				WalkSpeed = 34,
				M1Windup = 0.36,
				M1HitGap = 0.22,
				GohadokenVolley = 2,
				GohadokenCooldown = 5,
				MessatsuCooldown = 10,
				MessatsuChance = 0.5,
				Aggression = 8,
				ReactMin = 0.12,
				ReactMax = 0.24,
			},
		},
	}
	MobConfig.Mobs.OniTrial = oni
end

return MobConfig
