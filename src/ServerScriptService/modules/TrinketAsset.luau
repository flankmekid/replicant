--!strict
-- SPDX-License-Identifier: MIT
--
-- Builds and registers the physical Tools and 3D visual models for all trinkets into
-- ServerStorage.Equipment so the inventory and hotbar systems can equip, stack, and save them.
-- Also creates world-spawned pickup instances with custom visuals and ProximityPrompts.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local TrinketConfig = require(ReplicatedStorage.modules.TrinketConfig)
local PrimalOfferingAsset = require(script.Parent.PrimalOfferingAsset)

local TrinketAsset = {}

local function ensureEquipmentFolder(): Folder
	local folder = ServerStorage:FindFirstChild("Equipment")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Equipment"
		folder.Parent = ServerStorage
	end
	return folder :: Folder
end

-- Helper to construct a base part
local function createPart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	return part
end

local function weldParts(part0: BasePart, part1: BasePart): WeldConstraint
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part0
	weld.Part1 = part1
	weld.Parent = part1
	return weld
end

-- Constructs the physical Tool instance for a trinket
function TrinketAsset.CreateTrinketTool(trinketDef: TrinketConfig.Trinket): Tool
	if trinketDef.Id == "PrimalOffering" or trinketDef.Name == "Primal Offering" then
		return PrimalOfferingAsset.GetOrCreate()
	end

	local tool = Instance.new("Tool")
	tool.Name = trinketDef.Name
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ManualActivationOnly = false
	tool.ToolTip = trinketDef.Description

	tool:SetAttribute("IsStackable", true)
	tool:SetAttribute("MaxStack", trinketDef.MaxStack or 20)
	tool:SetAttribute("ItemType", "Trinket")
	tool:SetAttribute("Rarity", trinketDef.Rarity)
	tool:SetAttribute("Description", trinketDef.Description)
	tool:SetAttribute("SellValue", trinketDef.SellValue)
	if trinketDef.BonusShards then
		tool:SetAttribute("BonusShards", trinketDef.BonusShards)
	end

	-- Forward grip for R6 hand
	tool.Grip = CFrame.new(0, -0.15, 0) * CFrame.Angles(0, math.rad(90), 0)

	local handle = createPart(
		"Handle",
		Vector3.new(0.5, 0.5, 0.5),
		trinketDef.Color,
		Enum.Material.SmoothPlastic
	)
	handle.Parent = tool

	-- Build specific visual flair based on trinket type
	if trinketDef.Id == "AncientCoin" then
		handle.Size = Vector3.new(0.4, 0.08, 0.4)
		handle.Shape = Enum.PartType.Cylinder
		handle.Material = Enum.Material.Metal
		handle.Color = trinketDef.Color

		local rim = createPart(
			"Rim",
			Vector3.new(0.44, 0.06, 0.44),
			Color3.fromRGB(135, 95, 50),
			Enum.Material.CorrodedMetal,
			Enum.PartType.Cylinder
		)
		rim.CFrame = handle.CFrame
		rim.Parent = tool
		weldParts(handle, rim)
	elseif trinketDef.Id == "SilverGoblet" then
		handle.Size = Vector3.new(0.35, 0.7, 0.35)
		handle.Material = Enum.Material.Metal
		handle.Color = trinketDef.Color

		local cup = createPart(
			"Cup",
			Vector3.new(0.5, 0.4, 0.5),
			trinketDef.Color,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		cup.CFrame = handle.CFrame * CFrame.new(0, 0.35, 0) * CFrame.Angles(0, 0, math.rad(90))
		cup.Parent = tool
		weldParts(handle, cup)

		local base = createPart(
			"Base",
			Vector3.new(0.45, 0.1, 0.45),
			Color3.fromRGB(140, 150, 160),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		base.CFrame = handle.CFrame * CFrame.new(0, -0.35, 0) * CFrame.Angles(0, 0, math.rad(90))
		base.Parent = tool
		weldParts(handle, base)
	elseif trinketDef.Id == "IvoryCarving" then
		handle.Size = Vector3.new(0.35, 0.75, 0.35)
		handle.Material = Enum.Material.Marble
		handle.Color = trinketDef.Color

		local head = createPart(
			"FigurineHead",
			Vector3.new(0.4, 0.4, 0.4),
			trinketDef.Color,
			Enum.Material.Marble,
			Enum.PartType.Ball
		)
		head.CFrame = handle.CFrame * CFrame.new(0, 0.4, 0)
		head.Parent = tool
		weldParts(handle, head)
	elseif trinketDef.Id == "GildedCandelabra" then
		handle.Size = Vector3.new(0.2, 0.8, 0.2)
		handle.Material = Enum.Material.Metal
		handle.Color = trinketDef.Color

		local armLeft =
			createPart("ArmLeft", Vector3.new(0.4, 0.1, 0.1), trinketDef.Color, Enum.Material.Metal)
		armLeft.CFrame = handle.CFrame * CFrame.new(-0.25, 0.2, 0)
		armLeft.Parent = tool
		weldParts(handle, armLeft)

		local armRight = createPart(
			"ArmRight",
			Vector3.new(0.4, 0.1, 0.1),
			trinketDef.Color,
			Enum.Material.Metal
		)
		armRight.CFrame = handle.CFrame * CFrame.new(0.25, 0.2, 0)
		armRight.Parent = tool
		weldParts(handle, armRight)

		local flame = createPart(
			"Flame",
			Vector3.new(0.15, 0.2, 0.15),
			Color3.fromRGB(255, 170, 40),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		flame.CFrame = handle.CFrame * CFrame.new(0, 0.5, 0)
		flame.Parent = tool
		weldParts(handle, flame)
	elseif trinketDef.Id == "BloodstoneGem" then
		handle.Size = Vector3.new(0.4, 0.45, 0.4)
		handle.Material = Enum.Material.Glass
		handle.Color = trinketDef.Color
		handle.Transparency = 0.2

		local innerCore = createPart(
			"GemCore",
			Vector3.new(0.25, 0.3, 0.25),
			Color3.fromRGB(255, 60, 70),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		innerCore.CFrame = handle.CFrame
		innerCore.Parent = tool
		weldParts(handle, innerCore)
	elseif trinketDef.Id == "AncientLocket" then
		handle.Size = Vector3.new(0.45, 0.5, 0.15)
		handle.Material = Enum.Material.Metal
		handle.Color = Color3.fromRGB(180, 190, 205)

		local runeGem = createPart(
			"RuneGem",
			Vector3.new(0.2, 0.2, 0.2),
			trinketDef.Color,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		runeGem.CFrame = handle.CFrame * CFrame.new(0, 0, 0.08)
		runeGem.Parent = tool
		weldParts(handle, runeGem)
	elseif trinketDef.Id == "AmethystGeode" then
		handle.Size = Vector3.new(0.55, 0.55, 0.55)
		handle.Material = Enum.Material.Slate
		handle.Color = Color3.fromRGB(50, 45, 55)

		local crystal = createPart(
			"CrystalFacet",
			Vector3.new(0.35, 0.35, 0.35),
			trinketDef.Color,
			Enum.Material.Neon
		)
		crystal.CFrame = handle.CFrame * CFrame.Angles(math.rad(45), math.rad(45), 0)
		crystal.Parent = tool
		weldParts(handle, crystal)
	elseif trinketDef.Id == "RelicSkull" then
		handle.Size = Vector3.new(0.5, 0.6, 0.55)
		handle.Material = Enum.Material.Limestone
		handle.Color = Color3.fromRGB(225, 215, 195)

		local crown = createPart(
			"GoldCrown",
			Vector3.new(0.55, 0.15, 0.6),
			trinketDef.Color,
			Enum.Material.Metal
		)
		crown.CFrame = handle.CFrame * CFrame.new(0, 0.3, 0)
		crown.Parent = tool
		weldParts(handle, crown)
	elseif trinketDef.Id == "VoidPearl" then
		handle.Size = Vector3.new(0.5, 0.5, 0.5)
		handle.Shape = Enum.PartType.Ball
		handle.Material = Enum.Material.Glass
		handle.Color = Color3.fromRGB(15, 10, 22)

		local voidCore = createPart(
			"VoidCore",
			Vector3.new(0.3, 0.3, 0.3),
			trinketDef.Color,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		voidCore.CFrame = handle.CFrame
		voidCore.Parent = tool
		weldParts(handle, voidCore)
	end

	return tool
end

-- Ensures all trinket tools exist in ServerStorage.Equipment
function TrinketAsset.EnsureAllTools()
	local equipmentFolder = ensureEquipmentFolder()

	for _, trinket in ipairs(TrinketConfig.Trinkets) do
		local existing = equipmentFolder:FindFirstChild(trinket.Name)
		if not existing then
			local tool = TrinketAsset.CreateTrinketTool(trinket)
			tool.Parent = equipmentFolder
		end
	end

	-- Also ensure Primal Offering
	PrimalOfferingAsset.GetOrCreate()
end

-- Constructs a world pickup instance for a trinket
function TrinketAsset.CreateTrinketWorldPickup(
	trinketDef: TrinketConfig.Trinket,
	position: Vector3
): Model
	local model = Instance.new("Model")
	model.Name = "TrinketPickup_" .. trinketDef.Id
	model:SetAttribute("TrinketId", trinketDef.Id)
	model:SetAttribute("TrinketName", trinketDef.Name)
	model:SetAttribute("SellValue", trinketDef.SellValue)
	model:SetAttribute("Rarity", trinketDef.Rarity)

	local basePart = Instance.new("Part")
	basePart.Name = "PickupCore"
	basePart.Size = Vector3.new(0.8, 0.8, 0.8)
	basePart.Shape = Enum.PartType.Ball
	basePart.CFrame = CFrame.new(position + Vector3.new(0, 0.9, 0))
	basePart.Color = trinketDef.Color
	basePart.Material = Enum.Material.Neon
	basePart.Transparency = 0.3
	basePart.Anchored = true
	basePart.CanCollide = false
	basePart.Parent = model
	model.PrimaryPart = basePart

	-- Soft ambient point light
	local light = Instance.new("PointLight")
	light.Color = trinketDef.Color
	light.Range = 9
	light.Brightness = 1.8
	light.Parent = basePart

	-- Shimmer particle emitter
	local attachment = Instance.new("Attachment")
	attachment.Parent = basePart

	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 3
	emitter.Lifetime = NumberRange.new(1.0, 1.8)
	emitter.Speed = NumberRange.new(0.5, 1.2)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Color = ColorSequence.new(trinketDef.Color, Color3.fromRGB(255, 255, 255))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.5, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.5, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.LightEmission = 0.9
	emitter.Parent = attachment

	-- Add ProximityPrompt for world collection
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Collect Relic"
	prompt.ObjectText = trinketDef.Name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 9.5
	prompt.RequiresLineOfSight = false
	prompt.Parent = basePart

	-- Gentle hovering animation loop
	local initialY = basePart.Position.Y
	task.spawn(function()
		local t = math.random() * math.pi * 2
		while model.Parent do
			t += 0.05
			if basePart and basePart.Parent then
				basePart.CFrame = CFrame.new(
					basePart.Position.X,
					initialY + math.sin(t) * 0.18,
					basePart.Position.Z
				) * CFrame.Angles(0, t * 0.8, 0)
			end
			task.wait(0.04)
		end
	end)

	return model
end

return TrinketAsset
