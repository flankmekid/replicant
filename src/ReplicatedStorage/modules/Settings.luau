-- SPDX-License-Identifier: MIT
--
-- Reads and changes the local player's settings on the client. The server keeps the
-- saved values and mirrors each one to the player attribute "Setting_<key>", so any
-- client script can read a setting and listen for changes without a remote of its own.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SettingsConfig = require(ReplicatedStorage.modules.SettingsConfig)

local Settings = {}

local player = Players.LocalPlayer

-- The HUD elements that Minimal UI hides, by their ShowX key.
local hudKeys = {
	"ShowMinimap",
	"ShowIndex",
	"ShowTracker",
	"ShowCurrency",
	"ShowXPBar",
	"ShowZoneBanners",
	"ShowPeriodBanners",
	"ShowClock",
}

local function attributeName(key: string): string
	return "Setting_" .. key
end

-- Settings.Get() - read a setting
-- @key: a key in SettingsConfig.Definitions
--
-- Return: the saved value, or the default before the save loads.
function Settings.Get(key: string): any
	local value = player:GetAttribute(attributeName(key))
	if value == nil then
		local definition = SettingsConfig.Definitions[key]
		return definition and definition.Default
	end
	return value
end

-- Settings.Set() - change a setting and save it
-- @key: a key in SettingsConfig.Definitions
-- @value: the new value
--
-- The attribute changes at once on this client, so the game reacts without waiting for
-- the server, which saves the value and sets the same attribute.
--
-- Return: nothing.
function Settings.Set(key: string, value: any)
	local clean = SettingsConfig.Clean(key, value)
	if clean == nil then
		return
	end
	player:SetAttribute(attributeName(key), clean)
	local remote = ReplicatedStorage:WaitForChild("remotes"):WaitForChild("SettingsUpdate")
	remote:FireServer(key, clean)
end

-- Settings.Changed() - listen for a change of a setting
-- @key: a key in SettingsConfig.Definitions
-- @callback: called with the new value
--
-- Return: the connection.
function Settings.Changed(key: string, callback: (any) -> ()): RBXScriptConnection
	return player:GetAttributeChangedSignal(attributeName(key)):Connect(function()
		callback(Settings.Get(key))
	end)
end

-- Settings.HudVisible() - check whether a HUD element should show
-- @name: the element, such as "Minimap" for ShowMinimap
--
-- Return: false when Minimal UI is on or the element's own switch is off.
function Settings.HudVisible(name: string): boolean
	return not Settings.Get("MinimalUI") and Settings.Get("Show" .. name) ~= false
end

-- Settings.OnHudChanged() - listen for anything that can show or hide a HUD element
-- @name: the element, such as "Minimap"
-- @callback: called with the element's new visibility
--
-- Return: nothing.
function Settings.OnHudChanged(name: string, callback: (boolean) -> ())
	local function fire()
		callback(Settings.HudVisible(name))
	end
	Settings.Changed("MinimalUI", fire)
	Settings.Changed("Show" .. name, fire)
end

Settings.HudKeys = hudKeys

return Settings
