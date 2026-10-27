--!strict
-- SPDX-License-Identifier: MIT
--
-- Moves the floating pieces of the Void on this client, so the server sends none of the
-- motion. VoidVisuals tags the parts and sets their inputs as attributes:
--
--   VoidFloat: bobs and turns in place around BaseCFrame (BobHeight, BobSpeed,
--   SpinSpeed, Phase). A child part named Aura follows it.
--   VoidOrbit: circles Center at Radius and Height (Speed, Phase, Spin).
--
-- The parts are anchored, so setting their CFrame here changes only what this client
-- sees.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local floats: { [BasePart]: true } = {}
local orbits: { [BasePart]: true } = {}

local function track(set: { [BasePart]: true }, tag: string)
	local function add(instance: Instance)
		if instance:IsA("BasePart") then
			set[instance] = true
		end
	end
	for _, instance in ipairs(CollectionService:GetTagged(tag)) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		set[instance :: BasePart] = nil
	end)
end

track(floats, "VoidFloat")
track(orbits, "VoidOrbit")

RunService.RenderStepped:Connect(function()
	local t = os.clock()

	for part in pairs(floats) do
		local base = part:GetAttribute("BaseCFrame")
		if typeof(base) ~= "CFrame" or not part.Anchored then
			continue
		end
		local phase = part:GetAttribute("Phase") or 0
		local bob = math.sin(t * (part:GetAttribute("BobSpeed") or 1) + phase)
			* (part:GetAttribute("BobHeight") or 0)
		local spin = t * (part:GetAttribute("SpinSpeed") or 0)
		local cframe = (base :: CFrame) * CFrame.new(0, bob, 0) * CFrame.Angles(0, spin, 0)
		part.CFrame = cframe
		local aura = part:FindFirstChild("Aura")
		if aura and aura:IsA("BasePart") then
			aura.CFrame = cframe
		end
	end

	for part in pairs(orbits) do
		local center = part:GetAttribute("Center")
		if typeof(center) ~= "Vector3" or not part.Anchored then
			continue
		end
		local angle = t * (part:GetAttribute("Speed") or 0.2) + (part:GetAttribute("Phase") or 0)
		local radius = part:GetAttribute("Radius") or 10
		local height = (part:GetAttribute("Height") or 10) + math.sin(t * 0.7 + angle) * 0.8
		local spin = t * (part:GetAttribute("Spin") or 1)
		part.CFrame = CFrame.new(
			(center :: Vector3)
				+ Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
		) * CFrame.Angles(spin, spin * 0.7, 0)
	end
end)
