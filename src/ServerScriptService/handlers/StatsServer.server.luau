-- SPDX-License-Identifier: MIT
--
-- Answers the Journal's Stats tab (StatsClient) with a summary of the player: the
-- character's race, health, mana, and multipliers, the attribute points, the combat
-- record, and their progress. Everything is read from the save and the character, so
-- the tab shows what the game actually uses.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DataManager = require(ServerScriptService.modules.dataManager)
local TitleManager = require(ServerScriptService.modules.TitleManager)
local LoreConfig = require(ReplicatedStorage.modules.LoreConfig)
local RaceConfig = require(ReplicatedStorage.modules.RaceConfig)
local SkillConfig = require(ReplicatedStorage.modules.SkillConfig)

local remotes = ReplicatedStorage:WaitForChild("remotes")
local statsRemote = remotes:FindFirstChild("RequestStats")
if not statsRemote then
	statsRemote = Instance.new("RemoteFunction")
	statsRemote.Name = "RequestStats"
	statsRemote.Parent = remotes
end

local maxWeaponLevel = 25

local function count(map): number
	local n = 0
	for _ in pairs(map) do
		n += 1
	end
	return n
end

-- Titles a player can earn; the developer titles are given by UserId and do not count.
local earnableTitles = 0
for _, def in pairs(TitleManager.Titles) do
	if not def.UserId then
		earnableTitles += 1
	end
end

statsRemote.OnServerInvoke = function(player)
	local profile = DataManager.GetProfile(player)
	if not profile then
		return nil
	end
	local data = profile.Data
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local playerStats = player:FindFirstChild("PlayerStats")
	local maxMana = playerStats and playerStats:FindFirstChild("MaxMana")

	-- The live multipliers, armor and buffs included, are attributes on the character.
	local function attribute(name: string, default: number): number
		local value = character and character:GetAttribute(name)
		return if type(value) == "number" then value else default
	end

	local mastered = 0
	local families = {}
	for _, family in pairs(SkillConfig.WeaponFamily) do
		if not families[family] and not SkillConfig.HybridParents[family] then
			families[family] = true
			if DataManager.GetWeaponLevel(player, family) >= maxWeaponLevel then
				mastered += 1
			end
		end
	end

	local earnedTitles = 0
	for _, title in ipairs(data.UnlockedTitles) do
		local def = TitleManager.Titles[title]
		if def and not def.UserId then
			earnedTitles += 1
		end
	end

	local kills = data.PlayerKills or 0
	local deaths = data.PlayerDeaths or 0

	return {
		Character = {
			Race = data.Race or "Human",
			MaxHealth = humanoid and math.floor(humanoid.MaxHealth) or 0,
			MaxMana = maxMana and math.floor(maxMana.Value) or 0,
			Damage = attribute("DamageMultiplier", 1),
			Defense = attribute("DefenseMultiplier", 1),
			Regen = attribute("RegenMultiplier", 1),
			LiturgyGain = data.LiturgyMultiplier or 1,
			Dash = data.DashDuration or 0.2,
			Slide = data.SlideDuration or 2,
			Armor = data.CurrentArmor or "Rags",
		},
		Attributes = {
			Vitality = data.Stats.Vitality or 0,
			Stamina = data.Stats.Stamina or 0,
			Strength = data.Stats.Strength or 0,
			Dexterity = data.Stats.Dexterity or 0,
			Magic = data.Stats.Magic or 0,
			Unspent = DataManager.GetAvailableSkillPoints(player),
		},
		Combat = {
			Kills = kills,
			Deaths = deaths,
			Ratio = if deaths > 0 then kills / deaths else kills,
		},
		Progress = {
			Quests = #data.Quest.Completed,
			Lore = #data.LoreFound,
			LoreTotal = count(LoreConfig.Entries),
			Titles = earnedTitles,
			TitlesTotal = earnableTitles,
			Races = #data.RacesSeen,
			RacesTotal = count(RaceConfig.Races),
			Mastered = mastered,
			Weapons = count(families),
			Liturgy = data.Liturgy or 0,
			Shards = data.Ichor or 0,
		},
	}
end
