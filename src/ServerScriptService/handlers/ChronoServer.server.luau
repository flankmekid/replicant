-- SPDX-License-Identifier: MIT
--
-- Starts Chrono on the server, and makes player hits count where the attacker saw the
-- target.

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

require(ServerScriptService.modules.ChronoService)
require(ServerScriptService.modules.HitRewind).Install()

-- Consume Chrono client death notifications so Roblox does not drop the event with a warning.
local chronoDeathRemote = ReplicatedStorage:WaitForChild("Packages")
	:WaitForChild("chrono")
	:WaitForChild("Shared")
	:WaitForChild("Remotes")
	:FindFirstChild("Death")

if chronoDeathRemote and chronoDeathRemote:IsA("RemoteEvent") then
	chronoDeathRemote.OnServerEvent:Connect(function()
		-- Handled by Replicant's native character death pipeline.
	end)
end
