-- SPDX-License-Identifier: MIT
--
-- Every player setting in the Options menu: its kind and default. The server saves only
-- the keys listed here, checks the kind, and clamps numbers to Min and Max. A setting
-- reaches the client as the player attribute "Setting_<key>"; see the Settings module.

local SettingsConfig = {}

export type Definition = {
	Kind: "boolean" | "number",
	Default: boolean | number,
	Min: number?,
	Max: number?,
}

SettingsConfig.Definitions = {
	-- Hides every HUD element below at once.
	MinimalUI = { Kind = "boolean", Default = false },

	-- HUD elements, one switch each.
	ShowMinimap = { Kind = "boolean", Default = true },
	ShowIndex = { Kind = "boolean", Default = true },
	ShowTracker = { Kind = "boolean", Default = true },
	ShowCurrency = { Kind = "boolean", Default = true },
	ShowXPBar = { Kind = "boolean", Default = true },
	ShowZoneBanners = { Kind = "boolean", Default = true },
	ShowPeriodBanners = { Kind = "boolean", Default = true },
	ShowClock = { Kind = "boolean", Default = true },

	-- Combat.
	DamageNumbers = { Kind = "boolean", Default = true },
	CameraShake = { Kind = "boolean", Default = true },

	-- Graphics & Performance (for low-end hardware & potato PCs).
	PotatoMode = { Kind = "boolean", Default = false },
	GlobalShadows = { Kind = "boolean", Default = true },
	ParticleEffects = { Kind = "boolean", Default = true },
	PostProcessing = { Kind = "boolean", Default = true },
	TerrainGrass = { Kind = "boolean", Default = true },
	SmartBonePhysics = { Kind = "boolean", Default = true },
	CharacterIK = { Kind = "boolean", Default = true },

	-- Audio, as a share of full volume.
	MusicVolume = { Kind = "number", Default = 1, Min = 0, Max = 1 },
	SFXVolume = { Kind = "number", Default = 1, Min = 0, Max = 1 },
}

-- SettingsConfig.Clean() - check a value for a setting
-- @key: the setting key
-- @value: the value to check
--
-- Return: the value to save (a clamped number or a boolean), or nil if it is not valid.
function SettingsConfig.Clean(key: string, value: any): any
	local definition = SettingsConfig.Definitions[key]
	if not definition or typeof(value) ~= definition.Kind then
		return nil
	end
	if definition.Kind == "number" then
		if value ~= value then
			return nil
		end
		return math.clamp(value, definition.Min or -math.huge, definition.Max or math.huge)
	end
	return value
end

return SettingsConfig
