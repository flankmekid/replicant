-- SPDX-License-Identifier: MIT
--
-- Builds and manages the physical Tool and 3D visual model for the Primal Offering.
-- Stored under ServerStorage.Equipment so the inventory system and DataManager can
-- give it to players, stack it, and save it.

local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local PrimalOfferingAsset = {}

local ITEM_NAME = "Primal Offering"
local MAW_VIOLET = Color3.fromRGB(165, 65, 255)
local BONE_IVORY = Color3.fromRGB(230, 222, 205)
local AGED_BONE = Color3.fromRGB(205, 195, 180)
local SHARP_FANG = Color3.fromRGB(250, 245, 235)
local OBSIDIAN_STONE = Color3.fromRGB(28, 24, 34)

-- Creates the interactive client script placed inside the Tool.
local function createClientScript(): LocalScript
	local script = Instance.new("LocalScript")
	script.Name = "OfferingInteraction"
	script.Source = [=[
local Tool = script.Parent
local Handle = Tool:WaitForChild("Handle")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local humSound = Handle:FindFirstChild("AbyssalHum")
local marrowPart = Tool:FindFirstChild("PrimordialMarrow")
local marrowLight = marrowPart and marrowPart:FindFirstChild("MarrowGlow")

local debounce = false

Tool.Equipped:Connect(function()
	if humSound and not humSound.IsPlaying then
		humSound:Play()
	end
end)

Tool.Unequipped:Connect(function()
	if humSound and humSound.IsPlaying then
		humSound:Stop()
	end
end)

Tool.Activated:Connect(function()
	if debounce then
		return
	end
	debounce = true

	if marrowLight then
		local origBrightness = marrowLight.Brightness
		local origRange = marrowLight.Range
		local tweenUp = TweenService:Create(marrowLight, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Brightness = origBrightness * 2.2,
			Range = origRange * 1.5,
		})
		local tweenDown = TweenService:Create(marrowLight, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Brightness = origBrightness,
			Range = origRange,
		})
		tweenUp:Play()
		tweenUp.Completed:Connect(function()
			tweenDown:Play()
		end)
	end

	-- Check proximity to the Altar of the Primal Maw
	local altar = Workspace:FindFirstChild("PrimalMawAltar")
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local dist = if (root and altar and altar.PrimaryPart) then (root.Position - altar.PrimaryPart.Position).Magnitude else math.huge

	local WorldEventsRemote = game:GetService("ReplicatedStorage"):WaitForChild("remotes"):FindFirstChild("WorldEvents")
	-- Subtle click feedback
	task.delay(1.5, function()
		debounce = false
	end)
end)
]=]
	return script
end

-- Constructs the physical Tool instance and its 3D aesthetic model.
function PrimalOfferingAsset.CreateOfferingTool(): Tool
	local tool = Instance.new("Tool")
	tool.Name = ITEM_NAME
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ManualActivationOnly = false
	tool.ToolTip = "A ritual offering of ancient marrow and abyssal bone."

	-- Inventory system attributes
	tool:SetAttribute("IsStackable", true)
	tool:SetAttribute("MaxStack", 10)
	tool:SetAttribute("ItemType", "Offering")
	tool:SetAttribute("Rarity", "Legendary")
	tool:SetAttribute(
		"Description",
		"A sacred ritual offering carved from ancient abyssal bone and primordial marrow. An offering to THE PRIMAL MAW."
	)

	-- Upright forward grip for R6 character hand
	tool.Grip = CFrame.new(0, -0.2, 0) * CFrame.Angles(0, math.rad(90), 0)

	-- Root handle part
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 1.2, 0.4)
	handle.Material = Enum.Material.Slate
	handle.Color = OBSIDIAN_STONE
	handle.CanCollide = false
	handle.Massless = true
	handle.TopSurface = Enum.SurfaceType.Smooth
	handle.BottomSurface = Enum.SurfaceType.Smooth
	handle.Parent = tool

	local function addPart(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = handle.CFrame * offset
		part.Color = color
		part.Material = material
		part.CanCollide = false
		part.Massless = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		if shape then
			part.Shape = shape
		end
		part.Parent = tool

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
		return part
	end

	local function addWedge(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material
	): WedgePart
		local wedge = Instance.new("WedgePart")
		wedge.Name = name
		wedge.Size = size
		wedge.CFrame = handle.CFrame * offset
		wedge.Color = color
		wedge.Material = material
		wedge.CanCollide = false
		wedge.Massless = true
		wedge.TopSurface = Enum.SurfaceType.Smooth
		wedge.BottomSurface = Enum.SurfaceType.Smooth
		wedge.Parent = tool

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = wedge
		weld.Parent = wedge
		return wedge
	end

	-- Spine & binding rings
	addPart(
		"SpineShaft",
		Vector3.new(0.35, 1.3, 0.35),
		CFrame.new(0, 0, 0),
		Color3.fromRGB(45, 38, 52),
		Enum.Material.Slate
	)
	addPart(
		"SpineRingUpper",
		Vector3.new(0.48, 0.14, 0.48),
		CFrame.new(0, 0.45, 0),
		OBSIDIAN_STONE,
		Enum.Material.Basalt
	)
	addPart(
		"SpineRingLower",
		Vector3.new(0.48, 0.14, 0.48),
		CFrame.new(0, -0.45, 0),
		OBSIDIAN_STONE,
		Enum.Material.Basalt
	)

	-- Upper Maw Jaws (ivory bone curves jutting forward and upward)
	addWedge(
		"UpperJawL",
		Vector3.new(0.18, 0.65, 0.3),
		CFrame.new(-0.24, 0.42, 0.08) * CFrame.Angles(math.rad(15), 0, math.rad(-18)),
		BONE_IVORY,
		Enum.Material.SmoothPlastic
	)
	addWedge(
		"UpperJawR",
		Vector3.new(0.18, 0.65, 0.3),
		CFrame.new(0.24, 0.42, 0.08) * CFrame.Angles(math.rad(15), 0, math.rad(18)),
		BONE_IVORY,
		Enum.Material.SmoothPlastic
	)

	-- Lower Maw Jaws (aged bone curving downward and forward)
	addWedge(
		"LowerJawL",
		Vector3.new(0.18, 0.55, 0.28),
		CFrame.new(-0.22, -0.35, 0.08) * CFrame.Angles(math.rad(-15), math.rad(180), math.rad(-15)),
		AGED_BONE,
		Enum.Material.SmoothPlastic
	)
	addWedge(
		"LowerJawR",
		Vector3.new(0.18, 0.55, 0.28),
		CFrame.new(0.22, -0.35, 0.08) * CFrame.Angles(math.rad(-15), math.rad(180), math.rad(15)),
		AGED_BONE,
		Enum.Material.SmoothPlastic
	)

	-- Sharp interlocking bone teeth
	addWedge(
		"FangUpperL",
		Vector3.new(0.1, 0.3, 0.1),
		CFrame.new(-0.12, 0.22, 0.16) * CFrame.Angles(math.rad(180), 0, math.rad(-10)),
		SHARP_FANG,
		Enum.Material.SmoothPlastic
	)
	addWedge(
		"FangUpperR",
		Vector3.new(0.1, 0.3, 0.1),
		CFrame.new(0.12, 0.22, 0.16) * CFrame.Angles(math.rad(180), 0, math.rad(10)),
		SHARP_FANG,
		Enum.Material.SmoothPlastic
	)
	addWedge(
		"FangLowerL",
		Vector3.new(0.1, 0.28, 0.1),
		CFrame.new(-0.1, -0.12, 0.16) * CFrame.Angles(0, 0, math.rad(-10)),
		SHARP_FANG,
		Enum.Material.SmoothPlastic
	)
	addWedge(
		"FangLowerR",
		Vector3.new(0.1, 0.28, 0.1),
		CFrame.new(0.1, -0.12, 0.16) * CFrame.Angles(0, 0, math.rad(10)),
		SHARP_FANG,
		Enum.Material.SmoothPlastic
	)

	-- Pulsing Void Marrow (Center Relic Heart)
	local marrow = addPart(
		"PrimordialMarrow",
		Vector3.new(0.38, 0.45, 0.38),
		CFrame.new(0, 0.05, 0.06),
		MAW_VIOLET,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)

	-- PointLight glow
	local light = Instance.new("PointLight")
	light.Name = "MarrowGlow"
	light.Color = MAW_VIOLET
	light.Brightness = 2.0
	light.Range = 9
	light.Shadows = false
	light.Parent = marrow

	-- Void particle embers
	local particles = Instance.new("ParticleEmitter")
	particles.Name = "VoidWisps"
	particles.Texture = "rbxassetid://7184288673"
	particles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(210, 130, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(155, 60, 240)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 15, 120)),
	})
	particles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.6, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	particles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.7, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	particles.Lifetime = NumberRange.new(0.8, 1.4)
	particles.Rate = 6
	particles.Speed = NumberRange.new(0.3, 0.8)
	particles.SpreadAngle = Vector2.new(30, 30)
	particles.Acceleration = Vector3.new(0, 1.0, 0)
	particles.LightEmission = 0.85
	particles.LightInfluence = 0
	particles.Parent = marrow

	-- Ambient resonance hum
	local sound = Instance.new("Sound")
	sound.Name = "AbyssalHum"
	sound.SoundId = "rbxassetid://9114223171"
	sound.Volume = 0.15
	sound.Looped = true
	sound.RollOffMaxDistance = 18
	sound.RollOffMinDistance = 2
	sound.Parent = handle

	-- Interaction script
	local clientScript = createClientScript()
	clientScript.Parent = tool

	return tool
end

-- Ensures ServerStorage.Equipment contains the Primal Offering tool prefab.
function PrimalOfferingAsset.GetOrCreate(): Tool
	local equipmentFolder = ServerStorage:FindFirstChild("Equipment")
	if not equipmentFolder then
		equipmentFolder = Instance.new("Folder")
		equipmentFolder.Name = "Equipment"
		equipmentFolder.Parent = ServerStorage
	end

	local existing = equipmentFolder:FindFirstChild(ITEM_NAME)
	if existing and existing:IsA("Tool") then
		return existing
	end

	local tool = PrimalOfferingAsset.CreateOfferingTool()
	tool.Parent = equipmentFolder
	return tool
end

return PrimalOfferingAsset
