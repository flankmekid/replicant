-- SPDX-License-Identifier: MIT
--
-- Starts SmartBone, the third-party bone physics library, on the client.
-- Can be paused or stopped based on the SmartBonePhysics and PotatoMode settings.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))
local BonePhysics = require(ReplicatedStorage:WaitForChild("modules"):WaitForChild("SmartBone"))

local runner: { Stop: () -> () }? = nil

local function updateSmartBone()
	local enabled = Settings.Get("SmartBonePhysics") and not Settings.Get("PotatoMode")
	if enabled and not runner then
		runner = BonePhysics.Start()
	elseif not enabled and runner then
		runner.Stop()
		runner = nil
	end
end

updateSmartBone()
Settings.Changed("SmartBonePhysics", updateSmartBone)
Settings.Changed("PotatoMode", updateSmartBone)
