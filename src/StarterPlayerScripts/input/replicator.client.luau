-- SPDX-License-Identifier: MIT
--
-- Receives the replicate remote and calls the named effect function of a client
-- module, such as the swing sound or hit FX of a weapon. A weapon without its own
-- module uses the _Shared one. It also resets the parry cooldown after a landed parry.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("remotes")
local remote = Remotes:WaitForChild("replicate")
local ReplicationFolder = ReplicatedStorage:WaitForChild("localHandler")

local plr = game.Players.LocalPlayer

local ParryCooldownClient = require(ReplicatedStorage.modules.ParryCooldownClient)
-- Requiring the shaker here starts it, and its CameraShake listener, at join.
local ClientCameraShake = require(ReplicatedStorage.modules.ClientCameraShake)
local animationHndlr = require(ReplicatedStorage.modules.animationHandler)
local WeaponConfig = require(ReplicatedStorage.modules.WeaponConfig)

local loadedClientModules = {}

remote.OnClientEvent:Connect(function(data, ...)
	local actionType = data.Type
	local moduleName = data.Action
	local funcName = data.Func
	local folderName

	-- The server fires a Combat "Parry" with (attacker, parrier). Re-do the parry animation,
	-- sound, and FX on each parried hit (including auto-parry frames), and reset cooldown.
	if actionType == "Combat" and funcName == "Parry" then
		local parrier = select(2, ...)
		if parrier and parrier:IsA("Model") then
			local tool = parrier:FindFirstChildOfClass("Tool")
			local weaponName = (tool and tool.Name) or data.FolderName
			local cfg = weaponName and WeaponConfig[weaponName]
			local blk = cfg and cfg.client and cfg.client.block
			if blk and blk.parryAnim then
				animationHndlr.StopAnim(parrier, "Parrying")
				animationHndlr.LoadAnim(parrier, "Parrying", blk.parryAnim, nil, false)
			end

			local sfx = ReplicatedStorage.assets.sounds:FindFirstChild("BlockStart")
			if sfx then
				if parrier == plr.Character then
					sfx:Play()
				else
					local targetPart = parrier:FindFirstChild("Torso")
						or parrier:FindFirstChild("HumanoidRootPart")
					if targetPart then
						local s3d = sfx:Clone()
						s3d.Parent = targetPart
						s3d:Play()
						game:GetService("Debris"):AddItem(s3d, s3d.TimeLength + 1)
					end
				end
			end

			if parrier == plr.Character and data.FolderName then
				ParryCooldownClient.Reset(data.FolderName .. "_Block")
				-- A short shake on the parrier's camera.
				ClientCameraShake.Bump()
			end
		end
	end

	-- The server sends only Combat replication, with the weapon folder name.
	folderName = data.FolderName
	if not folderName then
		warn(`[replicator] Combat replication arrived without FolderName.`)
		return
	end

	local typeFolder = ReplicationFolder:FindFirstChild(actionType)
	local actionFolder = typeFolder and typeFolder:FindFirstChild(folderName)

	local module = actionFolder and actionFolder:FindFirstChild(moduleName)

	-- A weapon without its own module uses the _Shared one.
	if not (module and module:IsA("ModuleScript")) then
		local sharedFolder = typeFolder and typeFolder:FindFirstChild("_Shared")
		module = sharedFolder and sharedFolder:FindFirstChild(moduleName)
	end

	if not module or not module:IsA("ModuleScript") then
		warn(`[replicator] Client module {moduleName} not found for {folderName}.`)
		return
	end

	loadedClientModules[actionType] = loadedClientModules[actionType] or {}
	loadedClientModules[actionType][folderName] = loadedClientModules[actionType][folderName] or {}
	loadedClientModules[actionType][folderName][moduleName] = loadedClientModules[actionType][folderName][moduleName]
		or require(module)

	local moduleTable = loadedClientModules[actionType][folderName][moduleName]

	if typeof(moduleTable[funcName]) == "function" then
		moduleTable[funcName](...)
	else
		warn(`[replicator] Function {moduleName}.{funcName} not found.`)
	end
end)
