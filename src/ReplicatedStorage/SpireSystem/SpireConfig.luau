-- SPDX-License-Identifier: MIT
--
-- The spires and the teleport cost between them.

local SpireConfig = {}

-- Each spire has an Id (the key saved for attunement), a Name (shown on the world
-- map), a Zone (shown under the name), and a PartName (the Workspace part that holds
-- the ProximityPrompt).

SpireConfig.Spires = {
	{
		Id = "Spire_VaelsRest",
		Name = "Spire of Vael's Rest",
		Zone = "Vael's Rest",
		PartName = "Spire_VaelsRest",
		Position = Vector3.new(-136.025, 159.245, 631.513),
	},
	{
		Id = "Spire_Ashenmere",
		Name = "Spire of Ashenmere",
		Zone = "Ashenmere",
		PartName = "Spire_Ashenmere",
		Position = Vector3.new(1195.417, 223.328, -740.697),
	},
	{
		Id = "Spire_FortDusk",
		Name = "Spire of Fort Dusk",
		Zone = "Fort Dusk",
		PartName = "Spire_FortDusk",
		Position = Vector3.new(-881.602, 68.602, -1027.504),
	},
	{
		Id = "Spire_Redmore",
		Name = "Spire of Redmore",
		Zone = "The Verdant Wound",
		PartName = "Spire_Redmore",
		Position = Vector3.new(638.208, 134.273, -3162.223),
	},
	{
		Id = "Spire_Azim",
		Name = "Spire of the Azim",
		Zone = "The Verdant Wound",
		PartName = "Spire_Azim",
		Position = Vector3.new(1218.622, 140.970, -6510.332),
	},
}

SpireConfig.TeleportCost = 250
SpireConfig.BossShrineCost = 500

function SpireConfig.GetSpire(spireId: string)
	for _, spire in ipairs(SpireConfig.Spires) do
		if spire.Id == spireId then
			return spire
		end
	end
	return nil
end

SpireConfig.BossShrines = {
	{
		Id = "Shrine_Castellan",
		Name = "Shrine of Castellan Hadrien",
		BossName = "Castellan Hadrien",
		Zone = "Fort Dusk",
		AltarName = "CastellanAltar",
		Event = "FallenCastellan",
		QuestId = "FortDusk2",
		DefaultPosition = Vector3.new(-1670, 101, -77),
	},
	{
		Id = "Shrine_HollowCrown",
		Name = "Shrine of Hierophant Caelis",
		BossName = "Hierophant Caelis",
		Zone = "Spire of the Azim",
		AltarName = "HollowCrownAltar",
		Event = "HollowCrown",
		QuestId = "VoidStory4",
		DefaultPosition = Vector3.new(1258, 143, -6464),
	},
	{
		Id = "Shrine_Mara",
		Name = "Shrine of the Oni",
		BossName = "The Oni",
		Zone = "Mara's Isle",
		AltarName = "MaraAltar",
		Event = "MaraTrial",
		QuestId = "MaraTrial",
		DefaultPosition = Vector3.new(2210, -78, 2156),
	},
	{
		Id = "Shrine_Aelana",
		Name = "Shrine of Aelana",
		BossName = "Aelana",
		Zone = "Skybreaker Peak",
		AltarName = "AelanaAltar",
		Event = "AelanaBoss",
		QuestId = "Lineage_Aegir",
		DefaultPosition = Vector3.new(-1474.9, 468.7, 1095.3),
	},
	{
		Id = "Shrine_PrimalMaw",
		Name = "Shrine of the Primal Maw",
		BossName = "THE PRIMAL MAW",
		Zone = "Ruined Plateau",
		AltarName = "PrimalMawAltar",
		Event = "PrimalMaw",
		QuestId = "Lineage_Maw",
		DefaultPosition = Vector3.new(469.7, 181.047, 1399.6),
	},
	{
		Id = "Shrine_Arcueid",
		Name = "Arcueid, True Ancestor",
		BossName = "Arcueid",
		Zone = "Ancestral Sanctum",
		AltarName = "ArcAltar",
		NpcModel = "arcBossFight",
		NpcPath = { "bossNPCs", "ancestor", "arcBossFight" },
		Event = "ArcBoss",
		QuestId = "Lineage_Ancestor",
		DefaultPosition = Vector3.new(202.8, 499.5, -4183.2),
	},
	{
		Id = "Shrine_Seer",
		Name = "Master Lindamea",
		BossName = "Master Lindamea",
		Zone = "Fort Dusk Cliff",
		AltarName = "SeerAltar",
		NpcModel = "seerBoss",
		NpcPath = { "bossNPCs", "seer", "seerBoss" },
		Event = "SeerBoss",
		QuestId = "Lineage_Seer",
		DefaultPosition = Vector3.new(-1671.8, 322.6, -1021.3),
		TeleportBehind = true,
	},
}

return SpireConfig
