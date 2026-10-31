-- SPDX-License-Identifier: MIT
--
-- Applies fall damage. The server finds each landing itself with a ground ray and
-- measures the fall from the takeoff height, so a client cannot skip the damage. The
-- client report only adds the roll and the falls the server cannot measure, such as a
-- drop from a climb. A roll reduces the damage, and a fall that would kill knocks the
-- player down instead.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage").remotes

local fallEvent = ReplicatedStorage:WaitForChild("FallDmg")

local minFallDamageHeight = 30
local fatalFallHeight = 200
local rollDamageReduction = 0.75

-- An R6 root part rests about 3 studs above the floor.
local groundRayLength = 4.5
-- A larger move in one step is a teleport that no script reported, not a fall.
local teleportStep = 50
-- The client reports its landing about when the server sees it. A report counts this many
-- seconds around the server landing, and the server waits this long for it.
local reportWindow = 0.75
local reportWait = 0.3

local ragdoll = require(game.ServerScriptService.modules.ragdollManager)
local stateHandler = require(game.ReplicatedStorage.modules.stateHandler)
local DownedManager = require(game.ServerScriptService.modules.DownedManager)
local FallTracker = require(game.ServerScriptService.modules.FallTracker)

-- Lower the destroy height so underground arenas below the void never cause Roblox to kill players.
pcall(function()
	workspace.FallenPartsDestroyHeight = math.min(workspace.FallenPartsDestroyHeight, -50000)
end)

local function calculateDamage(height)
	if height < minFallDamageHeight then
		return 0
	end

	local damageRatio = (height - minFallDamageHeight) / (fatalFallHeight - minFallDamageHeight)
	local damage = damageRatio * 100

	return math.clamp(damage, 0, 1000)
end

-- Puffs dust from both legs. A rig without R6 legs gets no dust.
local function emitDust(character)
	for _, legName in ipairs({ "Right Leg", "Left Leg" }) do
		local leg = character:FindFirstChild(legName)
		if leg then
			local eff = game.ReplicatedStorage.assets.FX.DUST:Clone()
			eff.Parent = leg
			eff:Emit(10)
		end
	end
end

local function applyFall(character, fallDistance, isRolling)
	local humanoid = character:FindFirstChild("Humanoid")
	if not humanoid then
		return
	end

	if FallTracker.IsImmune(character) then
		return
	end

	if stateHandler.GetState(character, "Sliding") == true then
		return
	end

	-- A downed player is not hit again.
	if stateHandler.GetState(character, "Downed") then
		return
	end

	local baseDamage = calculateDamage(fallDistance)

	if baseDamage > 5 then
		if isRolling then
			local reducedDamage = baseDamage * (1 - rollDamageReduction)

			if reducedDamage > 10 then
				humanoid:TakeDamage(reducedDamage)
			end

			emitDust(character)
		else
			local willDown = (baseDamage > (0.9 * humanoid.MaxHealth))
				or (humanoid.Health - baseDamage <= 0)

			if willDown then
				humanoid.Health = math.max(5, humanoid.MaxHealth * 0.1)
				DownedManager.KnockDown(character)
			else
				humanoid:TakeDamage(baseDamage)
			end

			DownedManager.DropIfCarrying(character)

			local sound = game.ReplicatedStorage.assets.sounds.Bonebreak:Clone()
			sound.Parent = character:FindFirstChild("HumanoidRootPart") or character
			sound:Play()
			game.Debris:AddItem(sound, sound.TimeLength + 1)

			emitDust(character)

			if not willDown then
				ragdoll.Ragdoll(character, 1)
				stateHandler.SetStun(character, true, 1)
			end
		end
	end
end

-- The last landing each client reported.
local reports = {}

FallTracker.onReset = function(player)
	reports[player] = nil
end

fallEvent.OnServerEvent:Connect(function(player, clientDistance, isRolling)
	if typeof(clientDistance) ~= "number" or clientDistance ~= clientDistance then
		return
	end
	if FallTracker.IsImmune(player.Character) then
		return
	end
	local pImmune = player:GetAttribute("FallImmuneUntil")
	if pImmune and os.clock() < pImmune then
		return
	end
	reports[player] = {
		time = os.clock(),
		distance = clientDistance,
		rolling = isRolling == true,
	}
end)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

-- Whether a world point holds terrain water.
local function isPointInWater(position: Vector3): boolean
	local cell = Vector3.new(
		math.floor(position.X / 4) * 4,
		math.floor(position.Y / 4) * 4,
		math.floor(position.Z / 4) * 4
	)
	local materials, occupancies =
		workspace.Terrain:ReadVoxels(Region3.new(cell, cell + Vector3.new(4, 4, 4)), 4)
	return materials[1][1][1] == Enum.Material.Water and occupancies[1][1][1] > 0
end

-- Checks whether the character is submerged in water or swimming.
local function checkWater(character, root): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		if humanoid:GetState() == Enum.HumanoidStateType.Swimming then
			return true
		end
		if humanoid.FloorMaterial == Enum.Material.Water then
			return true
		end
	end
	if not root then
		return false
	end
	local pos = root.Position
	if
		isPointInWater(pos)
		or isPointInWater(pos + Vector3.new(0, 2, 0))
		or isPointInWater(pos - Vector3.new(0, 2, 0))
	then
		return true
	end
	return false
end

-- Returns whether the root part is over a floor, and whether the character is in water.
local function probeGround(character, root)
	rayParams.FilterDescendantsInstances = { character }
	local result = workspace:Raycast(root.Position, Vector3.new(0, -groundRayLength, 0), rayParams)
	local inWater = checkWater(character, root)
		or (result ~= nil and result.Material == Enum.Material.Water)
	if not result then
		return false, inWater
	end
	return true, inWater
end

local function onLanded(player, character, serverDistance)
	local landedAt = os.clock()
	task.wait(reportWait)
	if player.Character ~= character then
		return
	end

	if FallTracker.IsImmune(character) then
		reports[player] = nil
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if root and checkWater(character, root) then
		reports[player] = nil
		return
	end

	-- The client measures from its own Freefall start, which can be higher than the
	-- server takeoff, for example after a climb. A report never lowers the distance.
	local distance = serverDistance
	local isRolling = false
	local report = reports[player]
	if report and math.abs(report.time - landedAt) <= reportWindow then
		distance = math.max(distance, report.distance)
		isRolling = report.rolling
		reports[player] = nil
	end

	applyFall(character, distance, isRolling)
end

local tracked = FallTracker.tracked

RunService.Heartbeat:Connect(function()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			continue
		end

		local pos = root.Position
		local y = pos.Y
		local t = tracked[character]
		if not t then
			t = {}
			tracked[character] = t
		end
		-- A new or reset entry starts from here.
		if t.lastPos == nil then
			t.airborne = false
			t.startY = y
			t.lastPos = pos
		end

		local teleported = (pos - t.lastPos).Magnitude > teleportStep
		t.lastPos = pos
		local grounded, inWater = probeGround(character, root)
		local isImmune = FallTracker.IsImmune(character)

		-- No fall counts in the menu, in a ragdoll, across a teleport, just after a
		-- script moved the character, while immune, while in water, or under the map.
		if
			teleported
			or isImmune
			or not player:GetAttribute("HasPressedPlay")
			or stateHandler.GetState(character, "Ragdolled")
			or inWater
			or y < -100
		then
			t.startY = y
			t.airborne = false
			if isImmune then
				reports[player] = nil
			end
		elseif not grounded then
			if not t.airborne then
				t.airborne = true
				t.startY = y
			end
		elseif t.airborne then
			t.airborne = false
			if not inWater then
				task.spawn(onLanded, player, character, t.startY - y)
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	reports[player] = nil
end)
