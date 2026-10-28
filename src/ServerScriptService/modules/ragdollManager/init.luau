-- SPDX-License-Identifier: MIT
--
-- The server entry point for ragdolls. NPCs are ragdolled here, and players are told
-- to ragdoll on their own client through the Ragdoll remote.

local Manager = {}
local M = require(script.RagdollModule)
local ChronoService = require(game:GetService("ServerScriptService").modules.ChronoService)

-- Only the network owner runs a Humanoid's states, and a client near an NPC usually owns
-- it. So the server holds a ragdolled NPC until it stands again. Without that, the
-- client ignores Physics and GettingUp, and a body that the server laid down while it
-- owned it (after a grab, say) stays down when a client takes it back.

-- The latest hold on each NPC, so an older ragdoll cannot give back a body that a
-- newer one still holds.
local holds = setmetatable({}, { __mode = "k" })
-- Seconds from GettingUp until the body goes back to its usual owner.
local standTime = 1

local function holdOnServer(root)
	if root and root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
end

-- ragdollManager.Ragdoll() - ragdoll a character
-- @self: the character, passed as the first argument
-- @Duration: seconds until the character gets up, or nil to stay down
--
-- Return: nothing.
function Manager:Ragdoll(Duration)
	-- A downed body never gets up on its own. DownedManager decides when, so the
	-- duration is ignored.
	if self:GetAttribute("Downed") then
		Duration = nil
	else
		-- A party member's hit just landed, and allies never knock each other down.
		local immuneUntil = self:GetAttribute("StunImmuneUntil")
		if immuneUntil and workspace:GetServerTimeNow() < immuneUntil then
			return
		end
	end

	M.Ragdoll(self, Duration)

	if not game.Players:GetPlayerFromCharacter(self) then
		local Hum = self:FindFirstChildWhichIsA("Humanoid")
		if not Hum then
			return
		end
		local root = self:FindFirstChild("HumanoidRootPart")
		local hold = (holds[self] or 0) + 1
		holds[self] = hold
		holdOnServer(root)

		Hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
		-- The last get-up turned Physics off.
		Hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
		Hum:ChangeState(Enum.HumanoidStateType.Physics)

		if Duration then
			task.delay(Duration, function()
				-- The NPC may have gone down during the ragdoll.
				if not self.Parent then
					return
				end
				if self:GetAttribute("Downed") then
					return
				end
				holdOnServer(root)
				Hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
				Hum:ChangeState(Enum.HumanoidStateType.GettingUp)
				Hum:SetStateEnabled(Enum.HumanoidStateType.Physics, false)

				task.delay(standTime, function()
					if holds[self] ~= hold or not self.Parent or self:GetAttribute("Ragdolled") then
						return
					end
					holds[self] = nil
					ChronoService.ReturnOwnership(self)
				end)
			end)
		end
	else
		game.ReplicatedStorage.remotes.Ragdoll:FireClient(
			game.Players:GetPlayerFromCharacter(self),
			Duration
		)
	end
end

-- ragdollManager.UnRagdoll() - end a character's ragdoll
-- @self: the character, passed as the first argument
-- @force: true for a deliberate teardown by DownedManager (revive, execute, pickup).
--         Without it, a Downed body is left alone.
--
-- Return: nothing.
function Manager:UnRagdoll(force)
	M.UnRagdoll(self, force)
end

return Manager
