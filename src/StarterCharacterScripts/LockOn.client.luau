-- SPDX-License-Identifier: MIT
--
-- Souls-like Lock-On System (G / R3 / MMB):
-- - Press G to lock onto the best target in front of the camera.
-- - Press G again to immediately unlock.
-- - Hold A/D (or stick left/right) and press G to switch targets in screen space.
-- - Smoothly frames player and target in spherical coordinates; immune to close-proximity spins and NaNs.
-- - Uses CameraType = Scriptable while locked so Roblox's CameraModule never fights camera CFrame.
-- - Distance-smoothed wall collision raycast prevents camera from clipping or twitching near geometry.
-- - Auto-switches to the next nearest enemy on target death or invalidation (Dark Souls / Elden Ring behavior).
-- - Guaranteed AutoRotate recovery watcher prevents character from ever getting stuck facing one direction.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local toggleShiftLockEvent = ReplicatedStorage.remotes:WaitForChild("ToggleShiftLock")
local StateHandler = require(ReplicatedStorage.modules.stateHandler)

local CONFIG = {
	Keybind = Enum.KeyCode.G,
	AltKeybinds = { Enum.KeyCode.ButtonR3, Enum.UserInputType.MouseButton3 },
	MaxDistance = 90, -- Maximum distance to acquire lock
	BreakDistance = 115, -- Maximum distance before lock breaks
	TargetFolder = Workspace:WaitForChild("plrManager"):WaitForChild("alive"),

	-- Souls Camera Tuning
	DefaultDistance = 13, -- Normal camera distance behind player
	MinDistance = 6, -- Minimum distance during extreme closeups
	MaxDistancePullout = 17, -- Max distance pullout for distant/huge enemies
	HeightOffset = 2.0, -- Vertical elevation above the focus point
	ShoulderOffset = 1.6, -- Subtle shoulder bias to the right
	PitchAngle = 13, -- Downward pitch angle (degrees) to frame the action

	-- Occlusion & Grace
	LosGracePeriod = 1.5, -- Seconds a target can be occluded by walls before lock breaks

	-- Reticle
	ReticleImage = "rbxassetid://12389946814",
	ReticleColor = Color3.fromRGB(245, 65, 65),
	ReticleSize = UDim2.new(0, 36, 0, 36),
}

local isLockedOn = false
local currentTarget: Model? = nil
local targetConnections: { RBXScriptConnection } = {}
local losLostTime: number? = nil
local previousCameraType = Enum.CameraType.Custom

-- Camera smoothing state
local currentCamYaw = 0
local smoothedDist = CONFIG.DefaultDistance

-- Reticle Billboard GUI
local reticleGui = Instance.new("BillboardGui")
reticleGui.Name = "LockOnReticle"
reticleGui.Size = CONFIG.ReticleSize
reticleGui.AlwaysOnTop = true
reticleGui.Enabled = false
reticleGui.StudsOffsetWorldSpace = Vector3.new(0, 1.2, 0) -- Aim at chest height
reticleGui.ResetOnSpawn = false

local reticleImage = Instance.new("ImageLabel")
reticleImage.Name = "Reticle"
reticleImage.Parent = reticleGui
reticleImage.BackgroundTransparency = 1
reticleImage.Size = UDim2.new(1, 0, 1, 0)
reticleImage.Image = CONFIG.ReticleImage
reticleImage.ImageColor3 = CONFIG.ReticleColor

reticleGui.Parent = player:WaitForChild("PlayerGui")

-- Helper: checks if all components of a vector are valid numbers (not NaN / inf).
local function isFiniteVector(v: Vector3): boolean
	return v.X == v.X
		and v.Y == v.Y
		and v.Z == v.Z
		and v.X ~= math.huge
		and v.X ~= -math.huge
		and v.Y ~= math.huge
		and v.Y ~= -math.huge
		and v.Z ~= math.huge
		and v.Z ~= -math.huge
end

-- Restores Humanoid.AutoRotate = true safely. If the character is currently root-owned
-- (e.g. execution finishing, grab recovery, knockdown getting up), watches until root
-- ownership clears, then guarantees AutoRotate is restored.
local function restoreAutoRotate()
	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChild("Humanoid") :: Humanoid?
	if not hum or hum.Health <= 0 then
		return
	end

	-- If root is not owned, restore immediately.
	if not StateHandler.IsRootOwned(char) and not char:GetAttribute("Ragdolled") then
		hum.AutoRotate = true
		return
	end

	-- Root is temporarily owned; wait until the action completes.
	task.spawn(function()
		local timeout = os.clock() + 4.0
		while os.clock() < timeout do
			task.wait(0.1)
			if isLockedOn then
				return
			end
			if not player.Character or player.Character ~= char then
				return
			end
			if not StateHandler.IsRootOwned(char) and not char:GetAttribute("Ragdolled") then
				if hum and hum.Parent then
					hum.AutoRotate = true
				end
				return
			end
		end
		-- Fallback: ensure AutoRotate is restored if not downed or ragdolled
		if not char:GetAttribute("Downed") and not char:GetAttribute("Ragdolled") then
			if hum and hum.Parent then
				hum.AutoRotate = true
			end
		end
	end)
end

-- Returns whether the local player may hold or acquire a lock.
-- Grabs, executions in progress, and ragdolls do NOT break self lock!
local function canSelfLock(): boolean
	local char = player.Character
	if not char then
		return false
	end

	local hum = char:FindFirstChild("Humanoid") :: Humanoid?
	if not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then
		return false
	end

	if char:GetAttribute("Downed") then
		return false
	end

	if char:GetAttribute("BeingExecuted") then
		return false
	end

	return true
end

-- Returns whether a target model is valid to lock onto.
local function isValidTarget(enemy: Instance?): boolean
	if not enemy or not enemy.Parent then
		return false
	end

	if not enemy:IsDescendantOf(Workspace) then
		return false
	end

	local hum = enemy:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then
		return false
	end

	-- Dead mob / dummy threshold check
	if hum.Health <= 3 and hum.MaxHealth > 10 then
		return false
	end

	if not enemy:FindFirstChild("HumanoidRootPart") then
		return false
	end

	if enemy:GetAttribute("Dead") or enemy:GetAttribute("Died") then
		return false
	end
	if enemy:GetAttribute("Downed") then
		return false
	end
	if enemy:GetAttribute("Carried") then
		return false
	end
	if enemy:GetAttribute("BeingExecuted") then
		return false
	end

	return true
end

-- Returns whether the lock-on script should rotate the character root.
-- Must be FALSE during grabs (Messatsu, Vampire Drain), executions, ragdolls, or when anchored!
local function shouldRotateCharacter(char: Model): boolean
	if not char or not char.Parent then
		return false
	end
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or root.Anchored then
		return false
	end

	-- Any root-owned state (ragdoll, execution, carry, downed) prevents rotation writes
	if StateHandler.IsRootOwned(char) then
		return false
	end

	-- Check for active grab weld constraints on root (attacker or victim)
	for _, v in ipairs(char:GetChildren()) do
		if v:IsA("WeldConstraint") and v.Enabled and (v.Part0 == root or v.Part1 == root) then
			return false
		end
	end
	for _, v in ipairs(root:GetJoints()) do
		if v:IsA("WeldConstraint") and v.Enabled then
			local other = (v.Part0 == root) and v.Part1 or v.Part0
			if other and not other:IsDescendantOf(char) then
				return false
			end
		end
	end

	return true
end

-- Line of Sight Raycast check
local function hasLineOfSight(target: Model): boolean
	local char = player.Character
	if not char or not target then
		return false
	end
	local myRoot = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local targetRoot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not myRoot or not targetRoot then
		return false
	end

	local origin = myRoot.Position + Vector3.new(0, 2, 0)
	local dest = targetRoot.Position + Vector3.new(0, 1.5, 0)
	local dir = dest - origin
	local dist = dir.Magnitude

	-- Targets within 10 studs always have LOS
	if dist <= 10 then
		return true
	end

	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char, target, CONFIG.TargetFolder }
	params.FilterType = Enum.RaycastFilterType.Exclude

	local hit = Workspace:Raycast(origin, dir, params)
	if not hit or hit.Instance:IsDescendantOf(target) then
		return true
	end

	return false
end

-- Returns all valid targets currently alive and within range.
local function getAllValidTargets(): { Model }
	local targets = {}
	local char = player.Character
	if not char then
		return targets
	end
	local myRoot = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not myRoot then
		return targets
	end

	local myPos = myRoot.Position

	for _, enemy in ipairs(CONFIG.TargetFolder:GetChildren()) do
		if enemy:IsA("Model") and enemy ~= char and isValidTarget(enemy) then
			local root = enemy:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local dist = (root.Position - myPos).Magnitude
				if dist <= CONFIG.MaxDistance and hasLineOfSight(enemy) then
					table.insert(targets, enemy)
				end
			end
		end
	end

	return targets
end

-- Scores a target candidate based on screen-center alignment and distance (Souls-style)
local function scoreCandidate(enemy: Model, myPos: Vector3, camCFrame: CFrame): number
	local root = enemy:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return -math.huge
	end

	local targetPos = root.Position + Vector3.new(0, 1.5, 0)
	local toEnemy = targetPos - camCFrame.Position
	local dist = toEnemy.Magnitude
	if dist < 0.1 or dist > CONFIG.MaxDistance then
		return -math.huge
	end

	local dir = toEnemy.Unit
	local dot = camCFrame.LookVector:Dot(dir)

	-- Targets behind camera cannot be locked unless right next to the player (< 12 studs)
	if dot < 0.1 and dist > 12 then
		return -math.huge
	end

	-- Score prioritizes screen center (dot product) and prefers closer enemies
	local normDist = math.clamp(dist / CONFIG.MaxDistance, 0, 1)
	local score = (dot * 2.0) + ((1.0 - normDist) * 1.0)
	return score
end

-- Finds the best valid target to lock onto
local function getBestTarget(excludeTarget: Model?): Model?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end

	local targets = getAllValidTargets()
	local bestTarget: Model? = nil
	local bestScore = -math.huge
	local myPos = root.Position
	local camCFrame = camera.CFrame

	for _, t in ipairs(targets) do
		if t ~= excludeTarget then
			local s = scoreCandidate(t, myPos, camCFrame)
			if s > bestScore then
				bestScore = s
				bestTarget = t
			end
		end
	end

	return bestTarget
end

-- Returns the nearest target on the left (-1) or right (1) in viewport screen space
local function getDirectionalTarget(direction: number): Model?
	if not currentTarget then
		return getBestTarget()
	end

	local currentRoot = currentTarget:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not currentRoot then
		return getBestTarget()
	end

	local currentScreenPos, currentOnScreen = camera:WorldToViewportPoint(currentRoot.Position)
	local targets = getAllValidTargets()

	local bestCandidate: Model? = nil
	local bestScreenDist = math.huge

	for _, t in ipairs(targets) do
		if t ~= currentTarget then
			local root = t:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local screenPos, onScreen = camera:WorldToViewportPoint(root.Position)
				if onScreen and screenPos.Z > 0 then
					local dx = screenPos.X - currentScreenPos.X
					local isCorrectSide = (direction > 0 and dx > 20)
						or (direction < 0 and dx < -20)
					if isCorrectSide then
						local dist = math.abs(dx)
						if dist < bestScreenDist then
							bestScreenDist = dist
							bestCandidate = t
						end
					end
				end
			end
		end
	end

	-- Fallback to world-space dot product if not on screen
	if not bestCandidate then
		local camRight = camera.CFrame.RightVector
		local currentPos = currentRoot.Position
		local minWorldDist = math.huge

		for _, t in ipairs(targets) do
			if t ~= currentTarget then
				local root = t:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					local delta = root.Position - currentPos
					local dot = camRight:Dot(delta)
					local isCorrectSide = (direction > 0 and dot > 2)
						or (direction < 0 and dot < -2)
					if isCorrectSide and delta.Magnitude < minWorldDist then
						minWorldDist = delta.Magnitude
						bestCandidate = t
					end
				end
			end
		end
	end

	return bestCandidate
end

local function disconnectTarget()
	for _, c in ipairs(targetConnections) do
		if c.Connected then
			c:Disconnect()
		end
	end
	table.clear(targetConnections)
end

-- Forward declarations
local lockCamera: (target: Model) -> ()
local unlockCamera: () -> ()

-- Handles death or loss of the current target by automatically acquiring the next enemy
local function onCurrentTargetDied()
	if not isLockedOn then
		return
	end

	local nextTarget = getBestTarget(currentTarget)
	if nextTarget and isValidTarget(nextTarget) then
		lockCamera(nextTarget)
	else
		unlockCamera()
	end
end

-- Main camera and character update step (bound at Camera priority)
local function updateCamera(dt: number)
	if not isLockedOn or not currentTarget then
		return
	end

	-- Self validity
	if not canSelfLock() then
		unlockCamera()
		return
	end

	-- Target validity
	if not isValidTarget(currentTarget) then
		onCurrentTargetDied()
		return
	end

	local char = player.Character
	if not char then
		return
	end
	local myRoot = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char:FindFirstChild("Humanoid") :: Humanoid?
	local targetRoot = currentTarget:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not myRoot or not hum or not targetRoot then
		return
	end

	local myPos = myRoot.Position + Vector3.new(0, 1.5, 0)
	local targetPos = targetRoot.Position + Vector3.new(0, 1.2, 0)
	local delta = targetPos - myPos
	local dist = delta.Magnitude

	-- Exceeded break distance
	if dist > CONFIG.BreakDistance then
		unlockCamera()
		return
	end

	-- Line of sight grace check
	if not hasLineOfSight(currentTarget) then
		if not losLostTime then
			losLostTime = os.clock()
		elseif os.clock() - losLostTime > CONFIG.LosGracePeriod then
			unlockCamera()
			return
		end
	else
		losLostTime = nil
	end

	local dtClamped = math.clamp(dt, 0.001, 0.05)

	-- 1. Character Rotation:
	-- Only turns the character if free; NEVER during grabs, executions, ragdolls, or anchors!
	-- Modifies ONLY orientation (Yaw) without modifying myRoot.Position to eliminate physics jitter.
	if shouldRotateCharacter(char) then
		hum.AutoRotate = false
		local toTargetFlat = Vector3.new(delta.X, 0, delta.Z)
		if toTargetFlat.Magnitude > 0.5 then
			local targetYaw = math.atan2(-toTargetFlat.X, -toTargetFlat.Z)
			local currentYaw = select(2, myRoot.CFrame:ToOrientation())
			local yawDiff =
				math.atan2(math.sin(targetYaw - currentYaw), math.cos(targetYaw - currentYaw))
			local newYaw = currentYaw + yawDiff * math.clamp(dtClamped * 14, 0.15, 0.4)
			myRoot.CFrame = CFrame.new(myRoot.Position) * CFrame.Angles(0, newYaw, 0)
		end
	end

	-- 2. Camera Orientation (Yaw derivation with close-quarters stability):
	local flatDist = math.sqrt(delta.X * delta.X + delta.Z * delta.Z)
	if flatDist >= 2.0 then
		local desiredYaw = math.atan2(-delta.X, -delta.Z)
		local yawDiff =
			math.atan2(math.sin(desiredYaw - currentCamYaw), math.cos(desiredYaw - currentCamYaw))
		currentCamYaw = currentCamYaw + yawDiff * math.clamp(dtClamped * 12, 0.12, 0.35)
	end

	-- 3. Camera Position (Spherical coordinates around combat focus point):
	local focusPos = myPos:Lerp(targetPos, 0.32)

	local pitchRad = math.rad(CONFIG.PitchAngle)
	local cosPitch = math.cos(pitchRad)
	local sinPitch = math.sin(pitchRad)
	local cosYaw = math.cos(currentCamYaw)
	local sinYaw = math.sin(currentCamYaw)

	local camOffsetDir = Vector3.new(sinYaw * cosPitch, sinPitch, cosYaw * cosPitch)
	local camRight = Vector3.new(cosYaw, 0, -sinYaw)

	-- Dynamic distance pullout
	local targetDist = CONFIG.DefaultDistance
	if dist > 22 then
		targetDist = math.clamp(
			CONFIG.DefaultDistance + (dist - 22) * 0.25,
			CONFIG.DefaultDistance,
			CONFIG.MaxDistancePullout
		)
	elseif dist < 5 then
		targetDist = math.clamp(
			CONFIG.DefaultDistance - (5 - dist) * 0.4,
			CONFIG.MinDistance,
			CONFIG.DefaultDistance
		)
	end

	-- 4. Wall Collision Raycast with Hysteresis (Cast from player upper body to prevent body clipping):
	local rayOrigin = myPos + Vector3.new(0, 0.5, 0)
	local desiredPos = focusPos
		+ (camOffsetDir * targetDist)
		+ (camRight * CONFIG.ShoulderOffset)
		+ Vector3.new(0, CONFIG.HeightOffset, 0)

	local rayVec = desiredPos - rayOrigin
	local rayParams = RaycastParams.new()
	rayParams.FilterDescendantsInstances = { char, currentTarget, CONFIG.TargetFolder }
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local hit = Workspace:Raycast(rayOrigin, rayVec, rayParams)
	local safeDist = targetDist
	if hit and hit.Instance and hit.Instance.CanCollide then
		local hitDist = (hit.Position - rayOrigin).Magnitude - 0.4
		safeDist = math.clamp(hitDist, CONFIG.MinDistance, targetDist)
	end

	-- Smooth distance adjustment (instant pop-in when blocked, smooth ease-out when freed)
	if safeDist < smoothedDist then
		smoothedDist = safeDist
	else
		smoothedDist = smoothedDist
			+ (safeDist - smoothedDist) * math.clamp(dtClamped * 8, 0.08, 0.3)
	end

	local finalCamPos = focusPos
		+ (camOffsetDir * smoothedDist)
		+ (camRight * CONFIG.ShoulderOffset)
		+ Vector3.new(0, CONFIG.HeightOffset, 0)

	-- 5. Camera LookAt & Smoothing:
	local aimPos = targetPos + Vector3.new(0, 0.3, 0)
	if
		isFiniteVector(finalCamPos)
		and isFiniteVector(aimPos)
		and (aimPos - finalCamPos).Magnitude > 0.01
	then
		local goalCFrame = CFrame.lookAt(finalCamPos, aimPos)
		if isFiniteVector(goalCFrame.Position) and isFiniteVector(goalCFrame.LookVector) then
			camera.CFrame = camera.CFrame:Lerp(goalCFrame, math.clamp(dtClamped * 16, 0.15, 0.45))
		end
	end
end

lockCamera = function(target: Model)
	if not target or not isValidTarget(target) or not canSelfLock() then
		return
	end

	disconnectTarget()

	isLockedOn = true
	currentTarget = target
	losLostTime = nil

	local targetRoot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	reticleGui.Adornee = targetRoot
	reticleGui.Enabled = true

	-- Switch to Scriptable camera so Roblox's CameraModule never fights our CFrame writes
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		previousCameraType = camera.CameraType
		camera.CameraType = Enum.CameraType.Scriptable
	end

	-- Initialize camera yaw towards target
	local char = player.Character
	local myRoot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if myRoot and targetRoot then
		local toTarget = targetRoot.Position - myRoot.Position
		local flat = Vector3.new(toTarget.X, 0, toTarget.Z)
		if flat.Magnitude > 1 then
			currentCamYaw = math.atan2(-flat.X, -flat.Z)
		else
			local _, camY, _ = camera.CFrame:ToOrientation()
			currentCamYaw = camY
		end
		smoothedDist = CONFIG.DefaultDistance
	end

	toggleShiftLockEvent:FireServer(false)

	if char then
		char:SetAttribute("LockTarget", target.Name)
	end

	-- Listen for immediate target death and removal
	local hum = target:FindFirstChildOfClass("Humanoid")
	if hum then
		table.insert(
			targetConnections,
			hum.Died:Connect(function()
				onCurrentTargetDied()
			end)
		)
		table.insert(
			targetConnections,
			hum.HealthChanged:Connect(function(newHealth)
				if newHealth <= 3 and hum.MaxHealth > 10 then
					onCurrentTargetDied()
				end
			end)
		)
	end

	table.insert(
		targetConnections,
		target.AncestryChanged:Connect(function(_, parent)
			if not parent then
				onCurrentTargetDied()
			end
		end)
	)

	for _, attr in ipairs({ "Downed", "Dead", "Died", "BeingExecuted", "Carried" }) do
		table.insert(
			targetConnections,
			target:GetAttributeChangedSignal(attr):Connect(function()
				if target:GetAttribute(attr) then
					onCurrentTargetDied()
				end
			end)
		)
	end

	-- Bind to render step at Camera priority
	RunService:BindToRenderStep("LockOnCamera", Enum.RenderPriority.Camera.Value + 1, updateCamera)
end

unlockCamera = function()
	if not isLockedOn then
		return
	end

	pcall(function()
		RunService:UnbindFromRenderStep("LockOnCamera")
	end)

	disconnectTarget()

	isLockedOn = false
	currentTarget = nil
	losLostTime = nil
	reticleGui.Adornee = nil
	reticleGui.Enabled = false

	-- Restore camera mode cleanly
	camera.CameraType = previousCameraType or Enum.CameraType.Custom

	toggleShiftLockEvent:FireServer(true)

	local char = player.Character
	if char then
		char:SetAttribute("LockTarget", nil)
	end

	restoreAutoRotate()
end

-- Character Attribute & Death Watchers
local function hookCharacter(char: Model)
	for _, key in ipairs({ "Downed", "BeingExecuted" }) do
		char:GetAttributeChangedSignal(key):Connect(function()
			if char:GetAttribute(key) and isLockedOn then
				unlockCamera()
			end
		end)
	end

	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	if hum then
		hum.Died:Connect(function()
			if isLockedOn then
				unlockCamera()
			end
		end)
	end
end

if player.Character then
	hookCharacter(player.Character)
end

player.CharacterAdded:Connect(function(char)
	isLockedOn = false
	currentTarget = nil
	reticleGui.Adornee = nil
	reticleGui.Enabled = false
	disconnectTarget()
	pcall(function()
		RunService:UnbindFromRenderStep("LockOnCamera")
	end)
	camera.CameraType = Enum.CameraType.Custom
	hookCharacter(char)
end)

-- Keybind Checking
local function isLockKey(input: InputObject): boolean
	if input.KeyCode == CONFIG.Keybind then
		return true
	end
	for _, alt in ipairs(CONFIG.AltKeybinds) do
		if input.KeyCode == alt or input.UserInputType == alt then
			return true
		end
	end
	return false
end

-- Instant responsive toggle on InputBegan:
-- - Tapping G when not locked -> locks onto best target.
-- - Tapping G when locked -> immediately toggles lock off.
-- - Holding A or D + tapping G when locked -> cycles target left / right.
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	if isLockKey(input) then
		local char = player.Character
		local hum = char and char:FindFirstChild("Humanoid") :: Humanoid?
		local moveDir = hum and hum.MoveDirection or Vector3.zero

		if not isLockedOn then
			if canSelfLock() then
				local target = getBestTarget()
				if target then
					lockCamera(target)
				end
			end
		else
			-- Already locked: check if strafe switching (A + G or D + G)
			local relativeMove = camera.CFrame:VectorToObjectSpace(moveDir)
			if relativeMove.X < -0.4 then
				local newTarget = getDirectionalTarget(-1)
				if newTarget then
					lockCamera(newTarget)
				end
			elseif relativeMove.X > 0.4 then
				local newTarget = getDirectionalTarget(1)
				if newTarget then
					lockCamera(newTarget)
				end
			else
				-- Deliberate tap without strafe: toggle lock off immediately!
				unlockCamera()
			end
		end
	end
end)
