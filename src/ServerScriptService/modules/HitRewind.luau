-- SPDX-License-Identifier: MIT
--
-- Checks player hits against what the attacker saw. A server hitbox welded to a
-- player's body tests every target twice each frame: where the server has the target
-- now (HitboxClass's own check), and where the attacker saw it, rewound through Chrono's
-- history by the attacker's ping and interpolation delay. The rewound box rides the
-- attacker's root where their client last put it. A target that either check finds is
-- hit once, through HitboxClass's own tagging and debounce.
--
-- HitboxClass is third-party and stays unedited: Install wraps Hitbox.Start at run time.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local HitboxClass = require(ReplicatedStorage.modules.hitboxClass)
local ChronoService = require(ServerScriptService.modules.ChronoService)

local HitRewind = {}

-- Studs past a box's reach in which a target is worth a precise check.
local broadMargin = 12

local aliveFolder = workspace:WaitForChild("plrManager"):WaitForChild("alive")
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include

local function ownerOf(part: BasePart?): Player?
	local model = part and part:FindFirstAncestorOfClass("Model")
	return model and Players:GetPlayerFromCharacter(model)
end

-- Whether the target, put back where it was, overlaps the box. Rather than move the
-- target, this moves the box by the inverse of the target's travel since then, and
-- tests the target's real parts in their present pose.
local function overlaps(hitbox, box: CFrame, target: Model, root: BasePart, seen: CFrame): boolean
	local back = root.CFrame * seen:Inverse()
	if hitbox.Mode == "Magnitude" then
		local primary = target.PrimaryPart or root
		local seenPrimary = back:Inverse() * primary.Position
		return (box.Position - seenPrimary).Magnitude <= hitbox.Size
	end
	local moved = back * box
	overlapParams.FilterDescendantsInstances = { target }
	if hitbox.SpatialOption == "InBox" then
		return #workspace:GetPartBoundsInBox(moved, hitbox.Size, overlapParams) > 0
	elseif hitbox.SpatialOption == "InRadius" then
		return #workspace:GetPartBoundsInRadius(moved.Position, hitbox.Size, overlapParams) > 0
	end
	return false
end

local function reach(hitbox): number
	if typeof(hitbox.Size) == "Vector3" then
		return hitbox.Size.Magnitude / 2
	end
	return hitbox.Size
end

local function sweep(hitbox, attacker: Player)
	local weld = hitbox.PartWeld
	local character = attacker.Character
	local attackerRoot = character and character:FindFirstChild("HumanoidRootPart")
	if not weld or not weld.Parent or not attackerRoot then
		return
	end
	local seenRoot = ChronoService.LatestRoot(character) or attackerRoot.CFrame
	local box = seenRoot
		* attackerRoot.CFrame:ToObjectSpace(weld.CFrame)
		* (hitbox.PartWeldOffset or CFrame.identity)
	local at = os.clock() - ChronoService.ViewDelay(attacker)
	local broad = reach(hitbox) + broadMargin

	for _, target in ipairs(aliveFolder:GetChildren()) do
		if target == character or not target:IsA("Model") or not target.PrimaryPart then
			continue
		end
		if not target:FindFirstChildOfClass("Humanoid") then
			continue
		end
		if hitbox.TaggedChars[target] or table.find(hitbox.SendingChars, target) then
			continue
		end
		if hitbox.Blacklist and table.find(hitbox.Blacklist, target) then
			continue
		end
		local root = target:FindFirstChild("HumanoidRootPart")
		local seen = root and ChronoService.RootAt(target, at)
		if not seen or (seen.Position - box.Position).Magnitude > broad then
			continue
		end
		if overlaps(hitbox, box, target, root, seen) then
			table.insert(hitbox.SendingChars, target)
		end
	end
	hitbox:_SiftThroughSendingCharsAndFire()
end

local function watch(hitbox, attacker: Player)
	local connection
	connection = RunService.Heartbeat:Connect(function()
		-- Stop and Destroy both drop the hitbox's own connection.
		if not hitbox.RunServiceConnection then
			connection:Disconnect()
			return
		end
		sweep(hitbox, attacker)
	end)
end

-- HitRewind.Install() - make server hitboxes on players' bodies check the past too
--
-- Covers every hitbox that is welded to a part of a player's character and looks for
-- Humanoids with a box, a radius, or a distance. Call it once, on the server.
--
-- Return: nothing.
function HitRewind.Install()
	local start = HitboxClass.Start
	function HitboxClass:Start()
		start(self)
		if self.Client or self.LookingFor ~= "Humanoid" or self.SpatialOption == "InPart" then
			return
		end
		local attacker = ownerOf(self.PartWeld)
		if attacker then
			watch(self, attacker)
		end
	end
end

return HitRewind
