-- SPDX-License-Identifier: MIT
--
-- Owns the spires: attunement, resting (a safe heal that opens the rest menu),
-- teleport between attuned spires, and the rest-menu remotes for stats, the
-- spellbook, and the armory. Every menu action works only while resting.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SpireConfig = require(ReplicatedStorage.SpireSystem.SpireConfig)
local DataManager = require(ServerScriptService.modules.dataManager)
local FallTracker = require(ServerScriptService.modules.FallTracker)
local SpireRemote = ReplicatedStorage.SpireSystem:WaitForChild("SpireAction")
local SpireUpdate = ReplicatedStorage.SpireSystem:WaitForChild("SpireUpdate")
local StateHandler = require(ReplicatedStorage.modules:WaitForChild("stateHandler"))
local WorldAnchors = require(ReplicatedStorage.modules.WorldAnchors)

-- Lower the destroy height so underground boss arenas below the void never cause Roblox to kill players.
pcall(function()
	workspace.FallenPartsDestroyHeight = math.min(workspace.FallenPartsDestroyHeight, -50000)
end)

-- Declared here because the rest helpers below use them.
local getSpireDef, isNearSpire

-- The spire part each player rests at, for the proximity check and cleanup on death
-- or leave.
local restingPlayers = {}

-- The Void Spire tool opens the travel map away from a spire. The server owns its
-- cooldown, so a client cannot skip it. The tool's own 60 s timer is for display only.
local voidSpireName = "Void Spire"
local voidSpireCooldown = 60
local voidSpireReadyAt = {}

-- Restores HP and mana to full, the same as on spawn.
local function fullRestore(player)
	local character = player.Character
	if not character then
		return
	end
	local hum = character:FindFirstChild("Humanoid")
	if hum and hum.Health > 0 then
		hum.Health = hum.MaxHealth
	end
	local stats = player:FindFirstChild("PlayerStats")
	if stats then
		local mana = stats:FindFirstChild("Mana")
		local maxMana = stats:FindFirstChild("MaxMana")
		if mana and maxMana then
			mana.Value = maxMana.Value
		end
	end
end

-- Starts a rest: locks the character in place, removes it from PvP and aggro, and heals
-- it to full. Refused in combat.
local function beginRest(player, spireId)
	local spireDef = getSpireDef(spireId)
	if not spireDef then
		return false, "Invalid Spire."
	end
	if not DataManager.IsAttuned(player, spireId) then
		return false, "You are not attuned to that Spire."
	end
	if not isNearSpire(player, spireDef) then
		return false, "You are too far from the Spire."
	end

	local character = player.Character
	if not character then
		return false, "Character not found."
	end
	if character:GetAttribute("InCombat") then
		return false, "You cannot rest while in combat."
	end
	-- A rest takes the body out of PvP, which would make the Bearer safe.
	if character:GetAttribute("RiftBearer") then
		return false, "You cannot rest while bearing the Rift Cache."
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	local hum = character:FindFirstChild("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return false, "Character not ready."
	end

	-- Resting needs the ground, so a player cannot rest off a ledge, during a jump, or
	-- while ragdolled.
	local restHumState = hum:GetState()
	if
		restHumState == Enum.HumanoidStateType.Jumping
		or restHumState == Enum.HumanoidStateType.Freefall
		or restHumState == Enum.HumanoidStateType.FallingDown
		or restHumState == Enum.HumanoidStateType.Ragdoll
		or restHumState == Enum.HumanoidStateType.Flying
	then
		return false, "You must be on the ground to rest."
	end

	-- Leave plrManager.alive, which mobs, bosses, lock-on, and ESP scan.
	if workspace:FindFirstChild("plrManager") and workspace.plrManager:FindFirstChild("noPVP") then
		character.Parent = workspace.plrManager.noPVP
	end

	-- Lock actions and movement with CantAnything and Anchored, not with Stunned.
	StateHandler.SetState(character, "CantAnything", true)
	StateHandler.SetState(character, "Resting", true)
	hum:UnequipTools()
	root.Anchored = true

	fullRestore(player)
	restingPlayers[player] = { spireId = spireId }
	DataManager.SetLastSpireRested(player, spireId)
	return true, nil
end

-- Ends a rest: unlocks the character and moves it back to plrManager.alive, which runs
-- applyStats again.
local function endRest(player)
	if not restingPlayers[player] then
		return
	end
	restingPlayers[player] = nil

	local character = player.Character
	if not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")

	-- Clear the rest lock before the move, so applyStats runs clean.
	StateHandler.RemoveStates(character, "CantAnything")
	StateHandler.RemoveStates(character, "Resting")
	if root then
		root.Anchored = false
	end

	if workspace:FindFirstChild("plrManager") and workspace.plrManager:FindFirstChild("alive") then
		character.Parent = workspace.plrManager.alive
	end
end

-- A resting player who dies loses their rest entry.
Players.PlayerRemoving:Connect(function(player)
	restingPlayers[player] = nil
	voidSpireReadyAt[player] = nil
end)

getSpireDef = function(spireId)
	for _, s in ipairs(SpireConfig.Spires) do
		if s.Id == spireId then
			return s
		end
	end
	return nil
end

local function getBossShrineDef(shrineId)
	if not SpireConfig.BossShrines then
		return nil
	end
	for _, b in ipairs(SpireConfig.BossShrines) do
		if
			b.Id == shrineId
			or b.AltarName == shrineId
			or b.Event == shrineId
			or (b.NpcModel and b.NpcModel == shrineId)
		then
			return b
		end
	end
	return nil
end

-- The spire prompt reaches 16 studs. The extra distance covers latency.
local spireRange = 22

-- Returns true if the player stands within spireRange of the spire part.
isNearSpire = function(player, spireDef)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local part = workspace:FindFirstChild(spireDef.PartName, true)
	if not root or not part or not part:IsA("BasePart") then
		return false
	end
	return (root.Position - part.Position).Magnitude <= spireRange
end

local function teleportToSpire(player, spireId)
	local spireDef = getSpireDef(spireId)
	if not spireDef then
		return false, "Invalid Spire."
	end

	if not DataManager.IsAttuned(player, spireId) then
		return false, "You are not attuned to that Spire."
	end

	local success = DataManager.RemoveLiturgy(player, SpireConfig.TeleportCost)
	if not success then
		return false,
			"Not enough Liturgy. Teleportation costs " .. SpireConfig.TeleportCost .. " L."
	end

	local targetPart = workspace:FindFirstChild(spireDef.PartName, true)
	if not targetPart then
		DataManager.AddLiturgy(player, SpireConfig.TeleportCost)
		return false, "Spire location not found."
	end

	local character = player.Character
	if not character then
		DataManager.AddLiturgy(player, SpireConfig.TeleportCost)
		return false, "Character not found."
	end

	if character:GetAttribute("InCombat") then
		DataManager.AddLiturgy(player, SpireConfig.TeleportCost)
		return false, "You cannot teleport while in combat."
	end

	if character:GetAttribute("RiftBearer") then
		DataManager.AddLiturgy(player, SpireConfig.TeleportCost)
		return false, "The Rift Cache cannot be carried through a spire."
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		DataManager.AddLiturgy(player, SpireConfig.TeleportCost)
		return false, "Character not ready."
	end

	FallTracker.Reset(character, 10)
	local targetCF = targetPart.CFrame * CFrame.new(0, 3, 6)
	pcall(function()
		player:RequestStreamAroundAsync(targetCF.Position, 5)
	end)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = targetCF
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	return true, nil
end

-- Resolves the destination model/part and CFrame for a boss shrine or NPC trigger.
local function resolveShrineTarget(shrineDef): (CFrame?, BasePart?, Model?)
	local targetModel: Model? = nil
	local targetPart: BasePart? = nil
	local targetCFrame: CFrame? = nil

	-- 1. Try resolving by shrine name or ID in workspace / WorldAnchors (e.g. "Shrine_PrimalMaw", "PrimalMawShrine", "Shrine of the Primal Maw")
	local shrineCandidates = {
		shrineDef.Id,
		shrineDef.Name,
	}
	if shrineDef.Id then
		table.insert(shrineCandidates, (shrineDef.Id:gsub("Shrine_", "") .. "Shrine"))
	end

	for _, name in ipairs(shrineCandidates) do
		local anchor = WorldAnchors.Get("Story", name)
		if anchor then
			targetPart = anchor
			break
		end
		local found = workspace:FindFirstChild(name, true)
		if
			found and not found:IsDescendantOf(workspace:FindFirstChild("plrManager") or workspace)
		then
			if found:IsA("Model") then
				targetModel = found
				targetPart = found.PrimaryPart
					or found:FindFirstChild("HumanoidRootPart") :: BasePart?
					or found:FindFirstChildWhichIsA("BasePart")
				if targetPart then
					break
				end
			elseif found:IsA("BasePart") then
				targetPart = found
				break
			end
		end
	end

	-- 2. Try resolving through NpcPath if specified (e.g. { "bossNPCs", "seer", "seerBoss" })
	if not targetPart and shrineDef.NpcPath then
		local current: Instance? = workspace
		for _, seg in ipairs(shrineDef.NpcPath) do
			if current then
				current = current:FindFirstChild(seg)
			end
		end
		if current and current:IsA("Model") then
			targetModel = current
			targetPart = current.PrimaryPart
				or (current:FindFirstChild("HumanoidRootPart") :: BasePart?)
				or current:FindFirstChild("Torso") :: BasePart?
		elseif current and current:IsA("BasePart") then
			targetPart = current
		end
	end

	-- 3. Try resolving through NpcModel in workspace.bossNPCs
	if not targetPart and shrineDef.NpcModel then
		local bossFolder = workspace:FindFirstChild("bossNPCs")
		if bossFolder then
			local found = bossFolder:FindFirstChild(shrineDef.NpcModel, true)
			if found and found:IsA("Model") then
				targetModel = found
				targetPart = found.PrimaryPart
					or (found:FindFirstChild("HumanoidRootPart") :: BasePart?)
					or found:FindFirstChild("Torso") :: BasePart?
			elseif found and found:IsA("BasePart") then
				targetPart = found
			end
		end
	end

	-- 4. Try resolving through workspace:FindFirstChild(shrineDef.AltarName)
	if not targetPart and shrineDef.AltarName then
		local altar = workspace:FindFirstChild(shrineDef.AltarName)
		if altar and altar:IsA("Model") then
			targetModel = altar
			targetPart = altar.PrimaryPart or altar:FindFirstChildWhichIsA("BasePart") :: BasePart?
		elseif altar and altar:IsA("BasePart") then
			targetPart = altar
		end
	end

	-- 5. Try WorldAnchors
	if not targetPart and shrineDef.AltarName then
		local anchor = WorldAnchors.Get("Story", shrineDef.AltarName)
		if anchor then
			targetPart = anchor
		end
	end

	-- 6. Try StoryMarkers
	if not targetPart and shrineDef.AltarName then
		local markers = workspace:FindFirstChild("StoryMarkers")
		if markers then
			local m = markers:FindFirstChild(shrineDef.AltarName .. "Marker")
				or markers:FindFirstChild(shrineDef.AltarName)
			if m and m:IsA("BasePart") then
				targetPart = m
			end
		end
	end

	-- Check if target NPC is hidden underground (Arc during her boss fight)
	if targetPart then
		local isHidden = (targetModel and targetModel:GetAttribute("HiddenForBoss") == true)
		if isHidden then
			local markers = workspace:FindFirstChild("StoryMarkers")
			local marker = markers and markers:FindFirstChild(shrineDef.AltarName .. "Marker")
			if marker and marker:IsA("BasePart") then
				targetCFrame = marker.CFrame
			elseif shrineDef.DefaultPosition then
				targetCFrame = CFrame.new(shrineDef.DefaultPosition)
			else
				targetCFrame = targetPart.CFrame
			end
		else
			targetCFrame = targetPart.CFrame
		end
	elseif shrineDef.DefaultPosition then
		targetCFrame = CFrame.new(shrineDef.DefaultPosition)
	end

	return targetCFrame, targetPart, targetModel
end

-- Searches for stable, unobstructed ground near the boss shrine model, anchor, or NPC.
-- If shrineDef.TeleportBehind is true (e.g. Master Lindamea facing against a cliff edge),
-- the player is placed behind the target so they land on safe cliff ground, not off the cliff.
local function findStableShrineCFrame(shrineDef, character: Model): (boolean, CFrame?, string?)
	local targetCFrame, targetPart, targetModel = resolveShrineTarget(shrineDef)
	if not targetCFrame then
		return false, nil, "Boss shrine location not found."
	end

	-- Forward facing direction along horizontal plane
	local facing = targetCFrame.LookVector * Vector3.new(1, 0, 1)
	if facing.Magnitude < 0.01 then
		facing = Vector3.new(0, 0, -1)
	else
		facing = facing.Unit
	end

	-- If TeleportBehind is true (e.g. Master Lindamea facing a cliff), step backwards
	-- from the NPC so the player spawns firmly on the cliff ground behind them.
	local offsetDir = if shrineDef.TeleportBehind then -facing else facing

	local targetPos = targetCFrame.Position

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.RespectCanCollide = true

	local ignore = { character }
	if targetModel then
		table.insert(ignore, targetModel)
	end
	if targetPart and targetPart:IsA("Instance") then
		table.insert(ignore, targetPart)
	end
	for _, folderName in ipairs({
		"plrManager",
		"StoryMarkers",
		"Spawners",
		"bossNPCs",
		"VOID",
		"Void",
	}) do
		local folder = workspace:FindFirstChild(folderName)
		if folder then
			table.insert(ignore, folder)
		end
	end
	rayParams.FilterDescendantsInstances = ignore

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.RespectCanCollide = true
	local overlapIgnore = { character }
	if targetModel then
		table.insert(overlapIgnore, targetModel)
	end
	if targetPart and targetPart:IsA("Instance") then
		table.insert(overlapIgnore, targetPart)
	end
	for _, folderName in ipairs({
		"plrManager",
		"StoryMarkers",
		"Spawners",
		"bossNPCs",
		"VOID",
		"Void",
	}) do
		local folder = workspace:FindFirstChild(folderName)
		if folder then
			table.insert(overlapIgnore, folder)
		end
	end
	overlapParams.FilterDescendantsInstances = overlapIgnore

	local bestPos: Vector3? = nil
	local chosenDist = 4

	-- Candidate distances from the target (start close so we never step off a ledge or cliff)
	local candidateDistances = { 2, 3, 1, 0, 4, -2, -3, 5, 6 }
	for _, dist in ipairs(candidateDistances) do
		local targetFlat = targetPos + offsetDir * dist
		-- Cast from only 6 studs above targetFlat down 80 studs so we don't start above ceilings or void kill barriers
		local rayOrigin = targetFlat + Vector3.new(0, 6, 0)
		local rayResult = workspace:Raycast(rayOrigin, Vector3.new(0, -80, 0), rayParams)

		if
			rayResult
			and rayResult.Normal.Y >= 0.4
			and rayResult.Material ~= Enum.Material.Water
		then
			local hitInst = rayResult.Instance
			local isVoid = hitInst
				and (
					hitInst:FindFirstAncestor("VOID") ~= nil
					or hitInst:FindFirstAncestor("Void") ~= nil
					or hitInst.Name:lower():find("void") ~= nil
					or hitInst.Name:lower():find("kill") ~= nil
				)
			if not isVoid then
				local groundPos = rayResult.Position
				local candidateSpawn = groundPos + Vector3.new(0, 3.1, 0)

				-- Verify volume clearance so the player does not spawn inside a part
				local bounds = workspace:GetPartBoundsInBox(
					CFrame.new(candidateSpawn),
					Vector3.new(2.4, 4.8, 2.4),
					overlapParams
				)
				local obstructed = false
				for _, part in ipairs(bounds) do
					if part.CanCollide and part.Transparency < 1 then
						obstructed = true
						break
					end
				end

				if not obstructed then
					bestPos = candidateSpawn
					chosenDist = dist
					break
				elseif not bestPos then
					bestPos = candidateSpawn
				end
			end
		end
	end

	if not bestPos then
		local fallbackY = if targetPart and targetPart:IsA("BasePart")
			then (targetPart.Position.Y + targetPart.Size.Y / 2 + 3.1)
			else (targetPos.Y + 3.1)
		bestPos = Vector3.new(targetPos.X, fallbackY, targetPos.Z)
	end

	-- Orient the player facing the shrine/NPC
	local lookTarget = Vector3.new(targetPos.X, bestPos.Y, targetPos.Z)
	local finalCFrame = CFrame.lookAt(bestPos, lookTarget)

	return true, finalCFrame, nil
end

local function hasAttemptedShrine(player: Player, shrineDef): boolean
	if
		DataManager.HasAttemptedBoss(player, shrineDef.AltarName)
		or DataManager.HasAttemptedBoss(player, shrineDef.Id)
		or (shrineDef.Event and DataManager.HasAttemptedBoss(player, shrineDef.Event))
		or (shrineDef.NpcModel and DataManager.HasAttemptedBoss(player, shrineDef.NpcModel))
	then
		return true
	end

	-- Check completed quests and replay cooldowns as proof of previous attempts
	local questData = DataManager.GetQuestData(player)
	if questData then
		if shrineDef.QuestId and table.find(questData.Completed, shrineDef.QuestId) then
			DataManager.RecordBossAttempt(player, shrineDef.AltarName)
			return true
		end
		if
			shrineDef.Event
			and questData.Cooldowns
			and questData.Cooldowns["Replay:" .. shrineDef.Event]
		then
			DataManager.RecordBossAttempt(player, shrineDef.AltarName)
			return true
		end
	end

	return false
end

local function getAttemptedShrinesList(player: Player): { string }
	local result = {}
	if not SpireConfig.BossShrines then
		return result
	end
	for _, shrineDef in ipairs(SpireConfig.BossShrines) do
		if hasAttemptedShrine(player, shrineDef) then
			table.insert(result, shrineDef.Id)
			table.insert(result, shrineDef.AltarName)
			if shrineDef.Event then
				table.insert(result, shrineDef.Event)
			end
			if shrineDef.NpcModel then
				table.insert(result, shrineDef.NpcModel)
			end
		end
	end
	return result
end

local function teleportToShrine(player, shrineDef)
	if not hasAttemptedShrine(player, shrineDef) then
		return false, "You have not attempted this boss fight yet."
	end

	local cost = SpireConfig.BossShrineCost or 500
	local success = DataManager.RemoveLiturgy(player, cost)
	if not success then
		return false, "Not enough Liturgy. Teleportation costs " .. cost .. " L."
	end

	local character = player.Character
	if not character then
		DataManager.AddLiturgy(player, cost)
		return false, "Character not found."
	end

	if character:GetAttribute("InCombat") then
		DataManager.AddLiturgy(player, cost)
		return false, "You cannot teleport while in combat."
	end

	if character:GetAttribute("RiftBearer") then
		DataManager.AddLiturgy(player, cost)
		return false, "The Rift Cache cannot be carried through a spire."
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		DataManager.AddLiturgy(player, cost)
		return false, "Character not ready."
	end

	local ok, targetCFrame, err = findStableShrineCFrame(shrineDef, character)
	if not ok or not targetCFrame then
		DataManager.AddLiturgy(player, cost)
		return false, err or "Could not find a safe landing spot near the shrine."
	end

	pcall(function()
		player:RequestStreamAroundAsync(targetCFrame.Position, 5)
	end)

	FallTracker.Reset(character, 10)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(targetCFrame)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero

	local shield = character:FindFirstChild("TeleportShield")
	if not shield then
		shield = Instance.new("ForceField")
		shield.Name = "TeleportShield"
		shield.Visible = false
		shield.Parent = character
		game:GetService("Debris"):AddItem(shield, 8)
	end

	return true, nil
end

local function restoreSession(player)
	DataManager.YieldUntilLoaded(player)
	local attuned = DataManager.GetAttuned(player)
	local attempted = getAttemptedShrinesList(player)
	SpireUpdate:FireClient(player, "Restore", {
		attuned = attuned,
		attemptedShrines = attempted,
	})
end

Players.PlayerAdded:Connect(function(player)
	task.wait(0.5)
	restoreSession(player)
	player.CharacterAdded:Connect(function()
		task.wait(0.5)
		restoreSession(player)
	end)
end)

SpireRemote.OnServerEvent:Connect(function(player, action, spireId)
	if action == "Attune" then
		local spireDef = getSpireDef(spireId)
		if not spireDef or not isNearSpire(player, spireDef) then
			return
		end
		local wasNew = DataManager.AddAttuned(player, spireId)
		-- Attuning also starts a rest, so the menu opens with one press.
		local ok, err = beginRest(player, spireId)
		if ok then
			SpireUpdate:FireClient(player, "RestStarted", { spireId = spireId, wasNew = wasNew })
		else
			-- Tell the client about a new attunement even when the rest was refused.
			if wasNew then
				SpireUpdate:FireClient(player, "Attuned", spireId)
			end
			SpireUpdate:FireClient(player, "RestFailed", err)
		end
	elseif action == "Rest" then
		local ok, err = beginRest(player, spireId)
		if ok then
			SpireUpdate:FireClient(player, "RestStarted", { spireId = spireId, wasNew = false })
		else
			SpireUpdate:FireClient(player, "RestFailed", err)
		end
	elseif action == "EndRest" then
		endRest(player)
		SpireUpdate:FireClient(player, "RestEnded")
	elseif action == "QueryTravelState" then
		restoreSession(player)
	elseif action == "Teleport" then
		-- Travel needs a rest at a spire, or the Void Spire in the player's hand.
		local shrineDef = getBossShrineDef(spireId)
		local spireDef = not shrineDef and getSpireDef(spireId) or nil

		if not shrineDef and not spireDef then
			SpireUpdate:FireClient(player, "TeleportFailed", "Invalid destination.")
			return
		end

		local viaVoidSpire = false
		if not restingPlayers[player] then
			local character = player.Character
			if not (character and character:FindFirstChild(voidSpireName)) then
				SpireUpdate:FireClient(
					player,
					"TeleportFailed",
					"You must rest at a Spire to travel."
				)
				return
			end
			-- Teleporting to boss shrines has no cooldown check or restriction.
			-- Regular spire travel checks the Void Spire cooldown when away from a spire.
			if not shrineDef then
				local readyAt = voidSpireReadyAt[player]
				if readyAt and os.clock() < readyAt then
					local remaining = math.ceil(readyAt - os.clock())
					SpireUpdate:FireClient(
						player,
						"TeleportFailed",
						`The Void Spire is cooling down. {remaining}s remaining.`
					)
					return
				end
			end
			viaVoidSpire = true
		end

		-- Set the destination first, which works while anchored, then end the rest, so the
		-- player arrives free to move and back in plrManager.alive. endRest does nothing
		-- for a Void Spire trip, because that player is not resting.
		local success, err
		if shrineDef then
			success, err = teleportToShrine(player, shrineDef)
		else
			success, err = teleportToSpire(player, spireId)
		end

		if not success then
			SpireUpdate:FireClient(player, "TeleportFailed", err)
		else
			-- Boss shrine teleports have NO cooldown!
			-- Only regular spire teleports via Void Spire trigger the cooldown.
			if viaVoidSpire and not shrineDef then
				voidSpireReadyAt[player] = os.clock() + voidSpireCooldown
			end
			endRest(player)
			SpireUpdate:FireClient(player, "TeleportSuccess", spireId)
		end
	end
end)
-- A RemoteFunction, so the rest menu gets the result of a buy or respec at once.
local StatAction = ReplicatedStorage.SpireSystem:WaitForChild("StatAction")

-- Builds the snapshot that every reply carries: Liturgy, owned and available skill
-- points, each stat, and the next skill point cost.
local function statSnapshot(player, ok, reason, extra)
	local prof = DataManager.GetProfile(player)
	local snap = {
		ok = ok,
		reason = (not ok) and reason or nil,
		stats = prof and prof.Data.Stats or nil,
		liturgy = DataManager.GetLiturgy(player),
		owned = DataManager.GetSkillPointsOwned(player),
		available = DataManager.GetAvailableSkillPoints(player),
		maxSkillPoints = require(ReplicatedStorage.modules.StatScaling).MAX_SKILL_POINTS,
		nextCost = DataManager.GetNextSkillPointCost(player),
	}
	if extra then
		for k, v in pairs(extra) do
			snap[k] = v
		end
	end
	return snap
end

StatAction.OnServerInvoke = function(player, action, statName)
	if not restingPlayers[player] then
		return { ok = false, reason = "MustRest" }
	end

	if action == "BuySkill" then
		local ok, costOrReason = DataManager.BuySkillPoint(player)
		return statSnapshot(player, ok, costOrReason, { cost = ok and costOrReason or nil })
	elseif action == "Assign" then
		local ok, reason = DataManager.AssignStatPoint(player, statName)
		return statSnapshot(player, ok, reason)
	elseif action == "Respec" then
		local ok, reason = DataManager.RespecStats(player)
		return statSnapshot(player, ok, reason)
	elseif action == "Query" then
		return statSnapshot(player, true, nil)
	end

	return { ok = false, reason = "BadAction" }
end

-- Equips an owned skill into a slot of its family.
local EquipSkillAction = ReplicatedStorage.SpireSystem:WaitForChild("EquipSkillAction")
EquipSkillAction.OnServerInvoke = function(player, action, family, slotKey, skillName)
	if not restingPlayers[player] then
		return { ok = false, reason = "MustRest" }
	end

	if action == "Query" then
		return DataManager.GetSpellbookSnapshot(player)
	end

	if action == "Equip" then
		if type(family) ~= "string" or type(slotKey) ~= "string" or type(skillName) ~= "string" then
			return { ok = false, reason = "BadAction" }
		end
		local ok = DataManager.EquipSkill(player, family, slotKey, skillName)
		if not ok then
			return { ok = false, reason = "EquipFailed" }
		end
		local snap = DataManager.GetSpellbookSnapshot(player)
		snap.equippedSkill = skillName
		snap.equippedSlot = slotKey
		return snap
	end

	return { ok = false, reason = "BadAction" }
end

-- Lists owned armors, and handles Equip (stats and looks) and Transmog (looks only).
-- Stats always come from CurrentArmor, and looks from CurrentVanity, which falls back
-- to CurrentArmor.
local ArmorConfig = require(ReplicatedStorage.modules:WaitForChild("ArmorConfig"))
local ArmorAction = ReplicatedStorage.SpireSystem:WaitForChild("ArmorAction")

-- Shows an armor's clothing on the character. Looks only.
local function applyArmorVisuals(character, armorName)
	if not character then
		return
	end
	local data = ArmorConfig.Armors[armorName] or ArmorConfig.Armors["Rags"]
	local shirt = character:FindFirstChildOfClass("Shirt")
	if not shirt then
		shirt = Instance.new("Shirt")
		shirt.Name = "ArmorShirt"
		shirt.Parent = character
	end
	shirt.ShirtTemplate = data.ShirtID
	local pants = character:FindFirstChildOfClass("Pants")
	if not pants then
		pants = Instance.new("Pants")
		pants.Name = "ArmorPants"
		pants.Parent = character
	end
	pants.PantsTemplate = data.PantsID
end

-- Writes an armor's buff multipliers to ArmorBuffs. mainGameHandler listens to those
-- values and updates HP and attributes.
local function applyArmorStats(player, armorName)
	local stats = player:FindFirstChild("PlayerStats")
	if not stats then
		return
	end
	local buffs = stats:FindFirstChild("ArmorBuffs")
	if not buffs then
		return
	end
	local data = ArmorConfig.Armors[armorName] or ArmorConfig.Armors["Rags"]
	if buffs:FindFirstChild("HPBuff") then
		buffs.HPBuff.Value = data.HPBuff
	end
	if buffs:FindFirstChild("DefenseBuff") then
		buffs.DefenseBuff.Value = data.DefBuff
	end
	if buffs:FindFirstChild("DamageBuff") then
		buffs.DamageBuff.Value = data.DmgBuff
	end
end

-- Lists the owned armors with their stats, and the current stats and looks armor. The
-- client never sees armors that the player does not own.
local function armorSnapshot(player, ok, reason)
	local prof = DataManager.GetProfile(player)
	local owned, armors = {}, {}
	if prof then
		for _, name in ipairs(prof.Data.OwnedArmors) do
			local cfg = ArmorConfig.Armors[name]
			if cfg then
				table.insert(owned, name)
				armors[name] = {
					DisplayName = cfg.DisplayName or name,
					HPBuff = cfg.HPBuff,
					DefBuff = cfg.DefBuff,
					DmgBuff = cfg.DmgBuff,
					ShirtID = cfg.ShirtID,
					PantsID = cfg.PantsID,
				}
			end
		end
	end
	-- The Void armors the player does not own yet, so the armory can show them locked,
	-- with their price. Equip and Transmog still need ownership.
	local locked = {}
	for name, cfg in pairs(ArmorConfig.Armors) do
		if cfg.ShardCost and not armors[name] then
			table.insert(locked, name)
			armors[name] = {
				DisplayName = cfg.DisplayName or name,
				HPBuff = cfg.HPBuff,
				DefBuff = cfg.DefBuff,
				DmgBuff = cfg.DmgBuff,
				ShirtID = cfg.ShirtID,
				PantsID = cfg.PantsID,
				Locked = true,
				ShardCost = cfg.ShardCost,
			}
		end
	end
	table.sort(locked, function(a, b)
		return ArmorConfig.Armors[a].ShardCost < ArmorConfig.Armors[b].ShardCost
	end)
	return {
		ok = ok,
		reason = (not ok) and reason or nil,
		owned = owned,
		locked = locked,
		armors = armors,
		currentArmor = DataManager.GetCurrentArmor(player),
		currentVanity = DataManager.GetCurrentVanity(player),
	}
end

ArmorAction.OnServerInvoke = function(player, action, armorName)
	if not restingPlayers[player] then
		return { ok = false, reason = "MustRest" }
	end

	if action == "Query" then
		return armorSnapshot(player, true, nil)
	elseif action == "Equip" then
		if type(armorName) ~= "string" or not DataManager.OwnsArmor(player, armorName) then
			return { ok = false, reason = "NotOwned" }
		end
		-- Equip sets both stats and looks to this armor and clears the transmog.
		DataManager.SetCurrentArmor(player, armorName)
		DataManager.SetCurrentVanity(player, nil)
		applyArmorVisuals(player.Character, armorName)
		applyArmorStats(player, armorName)
		return armorSnapshot(player, true, nil)
	elseif action == "Transmog" then
		if type(armorName) ~= "string" or not DataManager.OwnsArmor(player, armorName) then
			return { ok = false, reason = "NotOwned" }
		end
		-- Transmog changes only the looks.
		DataManager.SetCurrentVanity(player, armorName)
		applyArmorVisuals(player.Character, armorName)
		return armorSnapshot(player, true, nil)
	end

	return { ok = false, reason = "BadAction" }
end
