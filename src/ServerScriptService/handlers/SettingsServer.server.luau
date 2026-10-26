-- SPDX-License-Identifier: MIT
--
-- Saves the Options menu settings. The client sends one setting at a time; only keys in
-- SettingsConfig are kept, and each value is checked and clamped there first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DataManager = require(ServerScriptService.modules.dataManager)
local SettingsConfig = require(ReplicatedStorage.modules.SettingsConfig)

local remotes = ReplicatedStorage:WaitForChild("remotes")
local settingsRemote = remotes:FindFirstChild("SettingsUpdate")
if not settingsRemote then
	settingsRemote = Instance.new("RemoteEvent")
	settingsRemote.Name = "SettingsUpdate"
	settingsRemote.Parent = remotes
end

settingsRemote.OnServerEvent:Connect(function(player, key, value)
	if type(key) ~= "string" then
		return
	end
	local clean = SettingsConfig.Clean(key, value)
	if clean == nil then
		return
	end
	DataManager.SetSetting(player, key, clean)
end)
