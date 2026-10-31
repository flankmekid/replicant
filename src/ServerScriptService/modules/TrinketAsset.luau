--!strict
-- SPDX-License-Identifier: MIT
--
-- Builds, registers, and manages 3D visual models and physical Tools for all trinkets.
-- Populates ServerStorage.Equipment so the inventory and hotbar systems can equip, stack, and save them.
-- Also constructs world-spawned pickup instances featuring the full detailed 3D trinket model
-- with rarity lighting, shimmer particles, gentle hover/spin animation, and ProximityPrompts.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrinketConfig = require(ReplicatedStorage.modules.TrinketConfig)
local PrimalOfferingAsset = require(script.Parent.PrimalOfferingAsset)

local TrinketAsset = {}

-- Context-aware R6 grips tailored per trinket geometry (all tools use an unrotated root Handle)
TrinketAsset.Grips = {
	AncientCoin = CFrame.new(0, -0.12, 0.22),
	SilverGoblet = CFrame.new(0, -0.15, 0),
	IvoryCarving = CFrame.new(0, -0.18, 0.18),
	GildedCandelabra = CFrame.new(0, -0.22, 0),
	BloodstoneGem = CFrame.new(0, -0.12, 0.22),
	AncientLocket = CFrame.new(0, -0.14, 0.22),
	AmethystGeode = CFrame.new(0, -0.14, 0.22) * CFrame.Angles(math.rad(25), 0, 0),
	RelicSkull = CFrame.new(0, -0.18, 0.22),
	VoidPearl = CFrame.new(0, 0.05, 0.22),
	PrimalOffering = CFrame.new(0, -0.15, 0),
}

local function ensureEquipmentFolder(): Folder
	local folder = ServerStorage:FindFirstChild("Equipment")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Equipment"
		folder.Parent = ServerStorage
	end
	return folder :: Folder
end

local function getTrinketTemplatesFolder(): Folder?
	local assets = ReplicatedStorage:FindFirstChild("assets")
	if not assets then
		return nil
	end
	local trinkets = assets:FindFirstChild("trinkets")
	if trinkets and trinkets:IsA("Folder") then
		return trinkets :: Folder
	end
	return nil
end

local function makePart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	trans: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	if trans then
		p.Transparency = trans
	end
	return p
end

local function makeWedge(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = material
	w.CanCollide = false
	w.Massless = true
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	return w
end

local function weld(p0: BasePart, p1: BasePart): WeldConstraint
	local w = Instance.new("WeldConstraint")
	w.Part0 = p0
	w.Part1 = p1
	w.Parent = p1
	return w
end

local function createRootHandle(model: Model): Part
	local handle = makePart(
		"Handle",
		Vector3.new(0.2, 0.2, 0.2),
		CFrame.new(0, 0, 0),
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic,
		nil,
		1
	)
	handle.Parent = model
	model.PrimaryPart = handle
	return handle
end

--------------------------------------------------------------------------------
-- Procedural 3D Micro-Models (Zero Z-Clipping & Standard Root Handle)
--------------------------------------------------------------------------------

local function buildAncientCoin(): Model
	local model = Instance.new("Model")
	model.Name = "AncientCoin"
	local handle = createRootHandle(model)
	local upCf = CFrame.Angles(0, 0, math.rad(90))

	-- Base disc: thickness 0.06, diameter 0.58 (Y from -0.03 to +0.03)
	local disc = makePart(
		"CoinDisc",
		Vector3.new(0.06, 0.58, 0.58),
		upCf,
		Color3.fromRGB(185, 135, 75),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	disc.Parent = model
	weld(handle, disc)

	-- Outer rim: thickness 0.09, diameter 0.64 (Y from -0.045 to +0.045, +0.015 step over disc)
	local rim = makePart(
		"OuterRim",
		Vector3.new(0.09, 0.64, 0.64),
		upCf,
		Color3.fromRGB(120, 85, 45),
		Enum.Material.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	rim.Parent = model
	weld(handle, rim)

	-- Inset center square cutout
	local sq = makePart(
		"CenterCutout",
		Vector3.new(0.18, 0.062, 0.18),
		CFrame.new(0, 0, 0),
		Color3.fromRGB(35, 30, 32),
		Enum.Material.Slate
	)
	sq.Parent = model
	weld(handle, sq)

	-- Center boss dome
	local boss = makePart(
		"CenterBoss",
		Vector3.new(0.11, 0.10, 0.10),
		upCf,
		Color3.fromRGB(215, 175, 70),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	boss.Parent = model
	weld(handle, boss)

	-- 4 Crest rays on TOP face ONLY (Y: +0.030 to +0.054)
	local rayOffsets = {
		{ Vector3.new(0, 0.042, 0.20), CFrame.Angles(0, 0, 0) },
		{ Vector3.new(0, 0.042, -0.20), CFrame.Angles(0, math.rad(180), 0) },
		{ Vector3.new(0.20, 0.042, 0), CFrame.Angles(0, math.rad(-90), 0) },
		{ Vector3.new(-0.20, 0.042, 0), CFrame.Angles(0, math.rad(90), 0) },
	}
	for i, ro in ipairs(rayOffsets) do
		local ray = makeWedge(
			"CrestRay" .. i,
			Vector3.new(0.05, 0.024, 0.10),
			CFrame.new(ro[1]) * ro[2],
			Color3.fromRGB(215, 175, 70),
			Enum.Material.Metal
		)
		ray.Parent = model
		weld(handle, ray)
	end

	-- Verdigris patina flakes on top face only
	local fl1 = makePart(
		"Verdigris1",
		Vector3.new(0.10, 0.012, 0.12),
		CFrame.new(0.12, 0.036, 0.10),
		Color3.fromRGB(85, 140, 115),
		Enum.Material.Slate
	)
	fl1.Parent = model
	weld(handle, fl1)

	local fl2 = makePart(
		"Verdigris2",
		Vector3.new(0.08, 0.012, 0.10),
		CFrame.new(-0.10, 0.036, -0.12),
		Color3.fromRGB(75, 130, 105),
		Enum.Material.Slate
	)
	fl2.Parent = model
	weld(handle, fl2)

	return model
end

local function buildSilverGoblet(): Model
	local model = Instance.new("Model")
	model.Name = "SilverGoblet"
	local handle = createRootHandle(model)
	local upCf = CFrame.Angles(0, 0, math.rad(90))

	-- Base plinth (Y: -0.36 to -0.28, diameter 0.48)
	local base1 = makePart(
		"BasePlinth",
		Vector3.new(0.08, 0.48, 0.48),
		CFrame.new(0, -0.32, 0) * upCf,
		Color3.fromRGB(140, 150, 160),
		Enum.Material.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	base1.Parent = model
	weld(handle, base1)

	-- Base step (Y: -0.28 to -0.22, diameter 0.36)
	local base2 = makePart(
		"BaseStep",
		Vector3.new(0.06, 0.36, 0.36),
		CFrame.new(0, -0.25, 0) * upCf,
		Color3.fromRGB(195, 205, 215),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	base2.Parent = model
	weld(handle, base2)

	-- Base gold ring (Y: -0.22 to -0.18, diameter 0.24)
	local baseRing = makePart(
		"BaseGoldRing",
		Vector3.new(0.04, 0.24, 0.24),
		CFrame.new(0, -0.20, 0) * upCf,
		Color3.fromRGB(200, 170, 70),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	baseRing.Parent = model
	weld(handle, baseRing)

	-- Stem shaft (Y: -0.18 to +0.18, diameter 0.14)
	local stem = makePart(
		"StemShaft",
		Vector3.new(0.36, 0.14, 0.14),
		CFrame.new(0, 0, 0) * upCf,
		Color3.fromRGB(195, 205, 215),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	stem.Parent = model
	weld(handle, stem)

	-- Stem knop (Sphere diameter 0.24 at Y = 0)
	local knop = makePart(
		"StemKnop",
		Vector3.new(0.24, 0.24, 0.24),
		CFrame.new(0, 0, 0),
		Color3.fromRGB(195, 205, 215),
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	knop.Parent = model
	weld(handle, knop)

	local knopRing = makePart(
		"KnopRing",
		Vector3.new(0.04, 0.28, 0.28),
		CFrame.new(0, 0, 0) * upCf,
		Color3.fromRGB(200, 170, 70),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	knopRing.Parent = model
	weld(handle, knopRing)

	-- Bowl base (Y: +0.18 to +0.28, diameter 0.30)
	local bowlBase = makePart(
		"BowlBase",
		Vector3.new(0.10, 0.30, 0.30),
		CFrame.new(0, 0.23, 0) * upCf,
		Color3.fromRGB(195, 205, 215),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	bowlBase.Parent = model
	weld(handle, bowlBase)

	-- Bowl main (Y: +0.28 to +0.60, diameter 0.52)
	local bowlMain = makePart(
		"BowlMain",
		Vector3.new(0.32, 0.52, 0.52),
		CFrame.new(0, 0.44, 0) * upCf,
		Color3.fromRGB(195, 205, 215),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	bowlMain.Parent = model
	weld(handle, bowlMain)

	-- Bowl lip (Y: +0.58 to +0.62, diameter 0.56)
	local bowlLip = makePart(
		"BowlLip",
		Vector3.new(0.04, 0.56, 0.56),
		CFrame.new(0, 0.60, 0) * upCf,
		Color3.fromRGB(140, 150, 160),
		Enum.Material.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	bowlLip.Parent = model
	weld(handle, bowlLip)

	-- Wine pool inside bowl
	local wine = makePart(
		"WinePool",
		Vector3.new(0.04, 0.46, 0.46),
		CFrame.new(0, 0.54, 0) * upCf,
		Color3.fromRGB(120, 15, 30),
		Enum.Material.Glass,
		Enum.PartType.Cylinder,
		0.15
	)
	wine.Parent = model
	weld(handle, wine)

	-- Side bosses
	local bossL = makePart(
		"BossL",
		Vector3.new(0.08, 0.08, 0.08),
		CFrame.new(-0.27, 0.44, 0),
		Color3.fromRGB(200, 170, 70),
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	bossL.Parent = model
	weld(handle, bossL)

	local bossR = makePart(
		"BossR",
		Vector3.new(0.08, 0.08, 0.08),
		CFrame.new(0.27, 0.44, 0),
		Color3.fromRGB(200, 170, 70),
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	bossR.Parent = model
	weld(handle, bossR)

	return model
end

local function buildIvoryCarving(): Model
	local model = Instance.new("Model")
	model.Name = "IvoryCarving"
	local handle = createRootHandle(model)

	-- Pedestal base (Y: -0.39 to -0.29)
	local base1 = makePart(
		"PedestalBase",
		Vector3.new(0.48, 0.10, 0.42),
		CFrame.new(0, -0.34, 0),
		Color3.fromRGB(42, 38, 45),
		Enum.Material.Slate
	)
	base1.Parent = model
	weld(handle, base1)

	-- Pedestal moulding (Y: -0.29 to -0.23, width 0.40 inset from 0.48)
	local base2 = makePart(
		"PedestalMoulding",
		Vector3.new(0.40, 0.06, 0.34),
		CFrame.new(0, -0.26, 0),
		Color3.fromRGB(42, 38, 45),
		Enum.Material.Slate
	)
	base2.Parent = model
	weld(handle, base2)

	-- Torso (Y: -0.23 to +0.23, width 0.32)
	local torso = makePart(
		"TorsoCore",
		Vector3.new(0.32, 0.46, 0.24),
		CFrame.new(0, 0, 0),
		Color3.fromRGB(235, 228, 210),
		Enum.Material.SmoothPlastic
	)
	torso.Parent = model
	weld(handle, torso)

	-- Robe skirt: width 0.36 (wider than torso 0.32, no coplanar sides!)
	local robe = makeWedge(
		"RobeFlare",
		Vector3.new(0.36, 0.28, 0.18),
		CFrame.new(0, -0.10, 0.04),
		Color3.fromRGB(215, 205, 185),
		Enum.Material.Marble
	)
	robe.Parent = model
	weld(handle, robe)

	-- Shoulders
	local shL = makeWedge(
		"ShoulderL",
		Vector3.new(0.08, 0.22, 0.26),
		CFrame.new(-0.18, 0.12, 0) * CFrame.Angles(0, math.rad(-90), 0),
		Color3.fromRGB(215, 205, 185),
		Enum.Material.Marble
	)
	shL.Parent = model
	weld(handle, shL)

	local shR = makeWedge(
		"ShoulderR",
		Vector3.new(0.08, 0.22, 0.26),
		CFrame.new(0.18, 0.12, 0) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(215, 205, 185),
		Enum.Material.Marble
	)
	shR.Parent = model
	weld(handle, shR)

	-- Hood / Cowl (Y: +0.17 to +0.47, Z: -0.14 to +0.14)
	local hood = makePart(
		"HoodCowl",
		Vector3.new(0.34, 0.30, 0.28),
		CFrame.new(0, 0.32, 0),
		Color3.fromRGB(235, 228, 210),
		Enum.Material.SmoothPlastic
	)
	hood.Parent = model
	weld(handle, hood)

	-- Face cavity inset (Z front at 0.14)
	local faceVoid = makePart(
		"FaceVoid",
		Vector3.new(0.20, 0.20, 0.08),
		CFrame.new(0, 0.32, 0.10),
		Color3.fromRGB(38, 34, 40),
		Enum.Material.Slate
	)
	faceVoid.Parent = model
	weld(handle, faceVoid)

	-- Carved visage steps forward (Z front at 0.195, clear step past FaceVoid 0.14!)
	local visage = makeWedge(
		"Visage",
		Vector3.new(0.16, 0.16, 0.07),
		CFrame.new(0, 0.31, 0.16),
		Color3.fromRGB(235, 228, 210),
		Enum.Material.Marble
	)
	visage.Parent = model
	weld(handle, visage)

	-- Crossed hands (protrudes +0.02 past torso)
	local hands = makePart(
		"CrossedHands",
		Vector3.new(0.24, 0.08, 0.10),
		CFrame.new(0, -0.02, 0.14),
		Color3.fromRGB(235, 228, 210),
		Enum.Material.SmoothPlastic
	)
	hands.Parent = model
	weld(handle, hands)

	-- Sacred talisman (protrudes +0.05 past hands)
	local talisman = makePart(
		"Talisman",
		Vector3.new(0.12, 0.12, 0.12),
		CFrame.new(0, -0.02, 0.19),
		Color3.fromRGB(160, 120, 65),
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	talisman.Parent = model
	weld(handle, talisman)

	return model
end

local function buildGildedCandelabra(): Model
	local model = Instance.new("Model")
	model.Name = "GildedCandelabra"
	local handle = createRootHandle(model)
	local upCf = CFrame.Angles(0, 0, math.rad(90))

	-- Base plinth (Y: -0.40 to -0.32, diameter 0.46)
	local base1 = makePart(
		"BasePlinth",
		Vector3.new(0.08, 0.46, 0.46),
		CFrame.new(0, -0.36, 0) * upCf,
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	base1.Parent = model
	weld(handle, base1)

	-- Base tier (Y: -0.32 to -0.26, diameter 0.32)
	local base2 = makePart(
		"BaseTier",
		Vector3.new(0.06, 0.32, 0.32),
		CFrame.new(0, -0.29, 0) * upCf,
		Color3.fromRGB(155, 125, 55),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	base2.Parent = model
	weld(handle, base2)

	-- Central stem shaft (Y: -0.26 to +0.42, diameter 0.14)
	local stem = makePart(
		"StemShaft",
		Vector3.new(0.68, 0.14, 0.14),
		CFrame.new(0, 0.08, 0) * upCf,
		Color3.fromRGB(155, 125, 55),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	stem.Parent = model
	weld(handle, stem)

	-- Mid knop sphere
	local knop = makePart(
		"MidKnop",
		Vector3.new(0.22, 0.22, 0.22),
		CFrame.new(0, -0.06, 0),
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	knop.Parent = model
	weld(handle, knop)

	-- Left branch
	local armL1 = makePart(
		"ArmL_Horiz",
		Vector3.new(0.24, 0.08, 0.08),
		CFrame.new(-0.15, 0.12, 0),
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal
	)
	armL1.Parent = model
	weld(handle, armL1)

	local armL2 = makePart(
		"ArmL_Vert",
		Vector3.new(0.18, 0.09, 0.09),
		CFrame.new(-0.27, 0.20, 0) * upCf,
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	armL2.Parent = model
	weld(handle, armL2)

	-- Right branch
	local armR1 = makePart(
		"ArmR_Horiz",
		Vector3.new(0.24, 0.08, 0.08),
		CFrame.new(0.15, 0.12, 0),
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal
	)
	armR1.Parent = model
	weld(handle, armR1)

	local armR2 = makePart(
		"ArmR_Vert",
		Vector3.new(0.18, 0.09, 0.09),
		CFrame.new(0.27, 0.20, 0) * upCf,
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	armR2.Parent = model
	weld(handle, armR2)

	-- 3 Drip pans
	local panC = makePart(
		"PanCenter",
		Vector3.new(0.04, 0.22, 0.22),
		CFrame.new(0, 0.42, 0) * upCf,
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	panC.Parent = model
	weld(handle, panC)

	local panL = makePart(
		"PanLeft",
		Vector3.new(0.04, 0.20, 0.20),
		CFrame.new(-0.27, 0.29, 0) * upCf,
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	panL.Parent = model
	weld(handle, panL)

	local panR = makePart(
		"PanRight",
		Vector3.new(0.04, 0.20, 0.20),
		CFrame.new(0.27, 0.29, 0) * upCf,
		Color3.fromRGB(225, 185, 60),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	panR.Parent = model
	weld(handle, panR)

	-- 3 Candles (embedded into pans by 0.01)
	local candleC = makePart(
		"CandleCenter",
		Vector3.new(0.22, 0.10, 0.10),
		CFrame.new(0, 0.54, 0) * upCf,
		Color3.fromRGB(240, 235, 220),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	candleC.Parent = model
	weld(handle, candleC)

	local candleL = makePart(
		"CandleLeft",
		Vector3.new(0.18, 0.09, 0.09),
		CFrame.new(-0.27, 0.39, 0) * upCf,
		Color3.fromRGB(240, 235, 220),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	candleL.Parent = model
	weld(handle, candleL)

	local candleR = makePart(
		"CandleRight",
		Vector3.new(0.18, 0.09, 0.09),
		CFrame.new(0.27, 0.39, 0) * upCf,
		Color3.fromRGB(240, 235, 220),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	candleR.Parent = model
	weld(handle, candleR)

	-- 3 Flames
	local flameC = makePart(
		"FlameCenter",
		Vector3.new(0.14, 0.18, 0.14),
		CFrame.new(0, 0.69, 0),
		Color3.fromRGB(255, 175, 45),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	flameC.Parent = model
	weld(handle, flameC)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 180, 50)
	light.Brightness = 1.6
	light.Range = 7
	light.Parent = flameC

	local flameL = makePart(
		"FlameLeft",
		Vector3.new(0.12, 0.15, 0.12),
		CFrame.new(-0.27, 0.52, 0),
		Color3.fromRGB(255, 175, 45),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	flameL.Parent = model
	weld(handle, flameL)

	local flameR = makePart(
		"FlameRight",
		Vector3.new(0.12, 0.15, 0.12),
		CFrame.new(0.27, 0.52, 0),
		Color3.fromRGB(255, 175, 45),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	flameR.Parent = model
	weld(handle, flameR)

	return model
end

local function buildBloodstoneGem(): Model
	local model = Instance.new("Model")
	model.Name = "BloodstoneGem"
	local handle = createRootHandle(model)

	-- Matrix rock bed on bottom (Y: -0.28 to -0.10)
	local matrix = makePart(
		"MatrixBasalt",
		Vector3.new(0.46, 0.18, 0.46),
		CFrame.new(0, -0.19, 0),
		Color3.fromRGB(28, 24, 32),
		Enum.Material.Basalt
	)
	matrix.Parent = model
	weld(handle, matrix)

	-- Central glass body (Y: -0.10 to +0.26)
	local gem = makePart(
		"GemBody",
		Vector3.new(0.36, 0.36, 0.36),
		CFrame.new(0, 0.08, 0),
		Color3.fromRGB(195, 30, 45),
		Enum.Material.Glass,
		nil,
		0.2
	)
	gem.Parent = model
	weld(handle, gem)

	-- Radiant inner neon heart (safely enclosed inside, no contact with outer faces)
	local inner = makePart(
		"InnerHeart",
		Vector3.new(0.22, 0.22, 0.22),
		CFrame.new(0, 0.08, 0),
		Color3.fromRGB(255, 60, 75),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	inner.Parent = model
	weld(handle, inner)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 45, 60)
	light.Range = 6
	light.Brightness = 1.6
	light.Parent = inner

	-- Faceted crystal pyramid wedges on top (Y: +0.26 to +0.44)
	local facetTopF = makeWedge(
		"FacetTopF",
		Vector3.new(0.36, 0.18, 0.18),
		CFrame.new(0, 0.35, 0.09),
		Color3.fromRGB(195, 30, 45),
		Enum.Material.Glass
	)
	facetTopF.Transparency = 0.2
	facetTopF.Parent = model
	weld(handle, facetTopF)

	local facetTopB = makeWedge(
		"FacetTopB",
		Vector3.new(0.36, 0.18, 0.18),
		CFrame.new(0, 0.35, -0.09) * CFrame.Angles(0, math.rad(180), 0),
		Color3.fromRGB(195, 30, 45),
		Enum.Material.Glass
	)
	facetTopB.Transparency = 0.2
	facetTopB.Parent = model
	weld(handle, facetTopB)

	-- Matrix claws gripping sides
	local clawL = makeWedge(
		"ClawL",
		Vector3.new(0.10, 0.20, 0.18),
		CFrame.new(-0.21, -0.05, 0) * CFrame.Angles(0, math.rad(-90), 0),
		Color3.fromRGB(42, 38, 48),
		Enum.Material.Slate
	)
	clawL.Parent = model
	weld(handle, clawL)

	local clawR = makeWedge(
		"ClawR",
		Vector3.new(0.10, 0.20, 0.18),
		CFrame.new(0.21, -0.05, 0) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(42, 38, 48),
		Enum.Material.Slate
	)
	clawR.Parent = model
	weld(handle, clawR)

	local spur = makeWedge(
		"BloodstoneSpur",
		Vector3.new(0.12, 0.16, 0.12),
		CFrame.new(0.10, 0.45, 0) * CFrame.Angles(0, math.rad(45), 0),
		Color3.fromRGB(145, 20, 35),
		Enum.Material.Metal
	)
	spur.Parent = model
	weld(handle, spur)

	return model
end

local function buildAncientLocket(): Model
	local model = Instance.new("Model")
	model.Name = "AncientLocket"
	local handle = createRootHandle(model)
	local upCf = CFrame.Angles(0, 0, math.rad(90))

	-- Back case (Z: -0.06 to -0.02, diameter 0.52)
	local back = makePart(
		"BackCase",
		Vector3.new(0.04, 0.52, 0.52),
		CFrame.new(0, 0, -0.04) * upCf,
		Color3.fromRGB(100, 110, 125),
		Enum.Material.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	back.Parent = model
	weld(handle, back)

	-- Main medallion body (Z: -0.04 to +0.04, diameter 0.50)
	local body = makePart(
		"MedallionBody",
		Vector3.new(0.08, 0.50, 0.50),
		CFrame.new(0, 0, 0) * upCf,
		Color3.fromRGB(180, 195, 210),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	body.Parent = model
	weld(handle, body)

	-- Bezel ring (Z: +0.03 to +0.07, diameter 0.46)
	local bezel = makePart(
		"BezelRing",
		Vector3.new(0.04, 0.46, 0.46),
		CFrame.new(0, 0, 0.05) * upCf,
		Color3.fromRGB(180, 195, 210),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	bezel.Parent = model
	weld(handle, bezel)

	-- Rune face (recessed inside BezelRing, diameter 0.38, front at 0.055)
	local runeFace = makePart(
		"RuneFace",
		Vector3.new(0.03, 0.38, 0.38),
		CFrame.new(0, 0, 0.04) * upCf,
		Color3.fromRGB(35, 40, 48),
		Enum.Material.Slate,
		Enum.PartType.Cylinder
	)
	runeFace.Parent = model
	weld(handle, runeFace)

	-- Glowing cyan rune lens (prominently protruding at Z = 0.075)
	local lens = makePart(
		"RuneLens",
		Vector3.new(0.18, 0.18, 0.18),
		CFrame.new(0, 0, 0.075),
		Color3.fromRGB(80, 210, 240),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	lens.Parent = model
	weld(handle, lens)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(80, 210, 240)
	light.Range = 5
	light.Brightness = 1.4
	light.Parent = lens

	-- Top bail loop
	local bail = makePart(
		"BailRing",
		Vector3.new(0.08, 0.18, 0.18),
		CFrame.new(0, 0.30, 0) * upCf,
		Color3.fromRGB(180, 195, 210),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	bail.Parent = model
	weld(handle, bail)

	local bailHole = makePart(
		"BailCutout",
		Vector3.new(0.09, 0.09, 0.09),
		CFrame.new(0, 0.30, 0) * upCf,
		Color3.fromRGB(35, 40, 48),
		Enum.Material.Slate,
		Enum.PartType.Cylinder
	)
	bailHole.Parent = model
	weld(handle, bailHole)

	-- Side hinge peg
	local hinge = makePart(
		"HingePeg",
		Vector3.new(0.08, 0.20, 0.08),
		CFrame.new(-0.25, 0, 0) * upCf,
		Color3.fromRGB(100, 110, 125),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	hinge.Parent = model
	weld(handle, hinge)

	-- Warding studs
	local wardL = makePart(
		"WardGemL",
		Vector3.new(0.06, 0.06, 0.06),
		CFrame.new(-0.14, 0.14, 0.07),
		Color3.fromRGB(120, 235, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	wardL.Parent = model
	weld(handle, wardL)

	local wardR = makePart(
		"WardGemR",
		Vector3.new(0.06, 0.06, 0.06),
		CFrame.new(0.14, 0.14, 0.07),
		Color3.fromRGB(120, 235, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	wardR.Parent = model
	weld(handle, wardR)

	-- Top chain link
	local chain = makePart(
		"ChainLink",
		Vector3.new(0.06, 0.14, 0.14),
		CFrame.new(0, 0.40, 0) * upCf,
		Color3.fromRGB(90, 100, 115),
		Enum.Material.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	chain.Parent = model
	weld(handle, chain)

	return model
end

local function buildAmethystGeode(): Model
	local model = Instance.new("Model")
	model.Name = "AmethystGeode"
	local handle = createRootHandle(model)
	local upCf = CFrame.Angles(0, 0, math.rad(90))

	-- Basalt outer shell
	local shell = makePart(
		"Shell",
		Vector3.new(0.60, 0.52, 0.60),
		CFrame.new(0, 0, 0),
		Color3.fromRGB(48, 44, 52),
		Enum.Material.Basalt,
		Enum.PartType.Ball
	)
	shell.Parent = model
	weld(handle, shell)

	-- Outer cracked crust wedges
	local huskTop = makeWedge(
		"HuskTop",
		Vector3.new(0.46, 0.24, 0.30),
		CFrame.new(0, 0.22, -0.08) * CFrame.Angles(0, math.rad(180), 0),
		Color3.fromRGB(75, 70, 80),
		Enum.Material.Slate
	)
	huskTop.Parent = model
	weld(handle, huskTop)

	local huskBot = makeWedge(
		"HuskBot",
		Vector3.new(0.46, 0.24, 0.30),
		CFrame.new(0, -0.22, -0.08) * CFrame.Angles(math.rad(180), math.rad(180), 0),
		Color3.fromRGB(75, 70, 80),
		Enum.Material.Slate
	)
	huskBot.Parent = model
	weld(handle, huskBot)

	-- Cavity bed (Z: 0.05 to 0.15, diameter 0.40)
	local cavity = makePart(
		"CavityBed",
		Vector3.new(0.10, 0.40, 0.40),
		CFrame.new(0, 0, 0.10) * upCf,
		Color3.fromRGB(32, 28, 36),
		Enum.Material.Slate,
		Enum.PartType.Cylinder
	)
	cavity.Parent = model
	weld(handle, cavity)

	-- Quartz border (Z: 0.13 to 0.19, diameter 0.48 - steps +0.04 past cavity!)
	local quartz = makePart(
		"QuartzBorder",
		Vector3.new(0.06, 0.48, 0.48),
		CFrame.new(0, 0, 0.16) * upCf,
		Color3.fromRGB(225, 220, 230),
		Enum.Material.Marble,
		Enum.PartType.Cylinder
	)
	quartz.Parent = model
	weld(handle, quartz)

	-- Central radiant violet crystal prism
	local crystalCenter = makeWedge(
		"CrystalCenter",
		Vector3.new(0.16, 0.28, 0.16),
		CFrame.new(0, 0, 0.22) * CFrame.Angles(math.rad(-20), 0, 0),
		Color3.fromRGB(185, 80, 255),
		Enum.Material.Neon
	)
	crystalCenter.Parent = model
	weld(handle, crystalCenter)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(185, 80, 255)
	light.Range = 6.5
	light.Brightness = 1.8
	light.Parent = crystalCenter

	local cN = makeWedge(
		"CrystalN",
		Vector3.new(0.12, 0.22, 0.12),
		CFrame.new(0, 0.14, 0.18) * CFrame.Angles(math.rad(15), 0, 0),
		Color3.fromRGB(130, 40, 195),
		Enum.Material.Glass
	)
	cN.Parent = model
	weld(handle, cN)

	local cS = makeWedge(
		"CrystalS",
		Vector3.new(0.12, 0.20, 0.12),
		CFrame.new(0, -0.14, 0.18) * CFrame.Angles(math.rad(-15), 0, 0),
		Color3.fromRGB(130, 40, 195),
		Enum.Material.Glass
	)
	cS.Parent = model
	weld(handle, cS)

	local cE = makeWedge(
		"CrystalE",
		Vector3.new(0.12, 0.24, 0.12),
		CFrame.new(0.14, 0, 0.19) * CFrame.Angles(0, 0, math.rad(-15)),
		Color3.fromRGB(185, 80, 255),
		Enum.Material.Neon
	)
	cE.Parent = model
	weld(handle, cE)

	local cW = makeWedge(
		"CrystalW",
		Vector3.new(0.12, 0.20, 0.12),
		CFrame.new(-0.14, 0, 0.19) * CFrame.Angles(0, 0, math.rad(15)),
		Color3.fromRGB(130, 40, 195),
		Enum.Material.Glass
	)
	cW.Parent = model
	weld(handle, cW)

	return model
end

local function buildRelicSkull(): Model
	local model = Instance.new("Model")
	model.Name = "RelicSkull"
	local handle = createRootHandle(model)
	local upCf = CFrame.Angles(0, 0, math.rad(90))

	-- Cranium dome: ball diameter 0.48 x 0.46 x 0.50
	local cranium = makePart(
		"CraniumVault",
		Vector3.new(0.48, 0.46, 0.50),
		CFrame.new(0, 0.08, -0.04),
		Color3.fromRGB(225, 215, 195),
		Enum.Material.Limestone,
		Enum.PartType.Ball
	)
	cranium.Parent = model
	weld(handle, cranium)

	-- Gold martial crown: diameter 0.56 (clears cranium 0.48/0.50 with +0.06 clearance!)
	local crown = makePart(
		"CrownBand",
		Vector3.new(0.10, 0.56, 0.56),
		CFrame.new(0, 0.28, -0.04) * upCf,
		Color3.fromRGB(240, 205, 90),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	crown.Parent = model
	weld(handle, crown)

	local spikeC = makeWedge(
		"CrownSpikeC",
		Vector3.new(0.12, 0.22, 0.08),
		CFrame.new(0, 0.42, 0.22),
		Color3.fromRGB(240, 205, 90),
		Enum.Material.Metal
	)
	spikeC.Parent = model
	weld(handle, spikeC)

	local spikeL = makeWedge(
		"CrownSpikeL",
		Vector3.new(0.10, 0.16, 0.08),
		CFrame.new(-0.18, 0.38, 0.16) * CFrame.Angles(0, math.rad(-25), 0),
		Color3.fromRGB(240, 205, 90),
		Enum.Material.Metal
	)
	spikeL.Parent = model
	weld(handle, spikeL)

	local spikeR = makeWedge(
		"CrownSpikeR",
		Vector3.new(0.10, 0.16, 0.08),
		CFrame.new(0.18, 0.38, 0.16) * CFrame.Angles(0, math.rad(25), 0),
		Color3.fromRGB(240, 205, 90),
		Enum.Material.Metal
	)
	spikeR.Parent = model
	weld(handle, spikeR)

	-- Brow ridge
	local brow = makePart(
		"BrowRidge",
		Vector3.new(0.44, 0.12, 0.18),
		CFrame.new(0, 0.14, 0.18),
		Color3.fromRGB(195, 185, 165),
		Enum.Material.Marble
	)
	brow.Parent = model
	weld(handle, brow)

	-- Cheeks
	local cheekL = makeWedge(
		"CheekL",
		Vector3.new(0.12, 0.20, 0.16),
		CFrame.new(-0.16, -0.06, 0.16) * CFrame.Angles(0, math.rad(-90), 0),
		Color3.fromRGB(195, 185, 165),
		Enum.Material.Marble
	)
	cheekL.Parent = model
	weld(handle, cheekL)

	local cheekR = makeWedge(
		"CheekR",
		Vector3.new(0.12, 0.20, 0.16),
		CFrame.new(0.16, -0.06, 0.16) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(195, 185, 165),
		Enum.Material.Marble
	)
	cheekR.Parent = model
	weld(handle, cheekR)

	-- Nasal bone
	local nasal = makeWedge(
		"NasalBone",
		Vector3.new(0.08, 0.16, 0.12),
		CFrame.new(0, 0.04, 0.22),
		Color3.fromRGB(225, 215, 195),
		Enum.Material.Limestone
	)
	nasal.Parent = model
	weld(handle, nasal)

	-- Upper jaw (Y: -0.21 to -0.07, Z front at 0.22)
	local jaw = makePart(
		"UpperJaw",
		Vector3.new(0.34, 0.14, 0.20),
		CFrame.new(0, -0.14, 0.12),
		Color3.fromRGB(225, 215, 195),
		Enum.Material.Limestone
	)
	jaw.Parent = model
	weld(handle, jaw)

	-- Teeth row (protrudes cleanly at Y = -0.21, Z front at 0.23)
	local teeth = makePart(
		"TeethRow",
		Vector3.new(0.30, 0.07, 0.08),
		CFrame.new(0, -0.21, 0.19),
		Color3.fromRGB(240, 235, 220),
		Enum.Material.Marble
	)
	teeth.Parent = model
	weld(handle, teeth)

	-- Eye sockets
	local eyeL = makePart(
		"EyeSocketL",
		Vector3.new(0.13, 0.13, 0.10),
		CFrame.new(-0.12, 0.08, 0.21),
		Color3.fromRGB(25, 22, 25),
		Enum.Material.Slate,
		Enum.PartType.Ball
	)
	eyeL.Parent = model
	weld(handle, eyeL)

	local eyeR = makePart(
		"EyeSocketR",
		Vector3.new(0.13, 0.13, 0.10),
		CFrame.new(0.12, 0.08, 0.21),
		Color3.fromRGB(25, 22, 25),
		Enum.Material.Slate,
		Enum.PartType.Ball
	)
	eyeR.Parent = model
	weld(handle, eyeR)

	-- Soul embers inside eye sockets
	local emberL = makePart(
		"SoulEmberL",
		Vector3.new(0.06, 0.06, 0.06),
		CFrame.new(-0.12, 0.08, 0.23),
		Color3.fromRGB(255, 180, 50),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	emberL.Parent = model
	weld(handle, emberL)

	local emberR = makePart(
		"SoulEmberR",
		Vector3.new(0.06, 0.06, 0.06),
		CFrame.new(0.12, 0.08, 0.23),
		Color3.fromRGB(255, 180, 50),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	emberR.Parent = model
	weld(handle, emberR)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(245, 185, 55)
	light.Range = 5
	light.Brightness = 1.3
	light.Parent = emberR

	return model
end

local function buildVoidPearl(): Model
	local model = Instance.new("Model")
	model.Name = "VoidPearl"
	local handle = createRootHandle(model)
	local upCf = CFrame.Angles(0, 0, math.rad(90))

	-- Pitch black glass sphere
	local pearl = makePart(
		"PearlGlass",
		Vector3.new(0.52, 0.52, 0.52),
		CFrame.new(0, 0, 0),
		Color3.fromRGB(12, 8, 18),
		Enum.Material.Glass,
		Enum.PartType.Ball,
		0.15
	)
	pearl.Parent = model
	weld(handle, pearl)

	-- Pulsing inner void singularity
	local core = makePart(
		"SingularityCore",
		Vector3.new(0.32, 0.32, 0.32),
		CFrame.new(0, 0, 0),
		Color3.fromRGB(140, 50, 220),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	core.Parent = model
	weld(handle, core)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(150, 60, 230)
	light.Range = 7.5
	light.Brightness = 1.6
	light.Parent = core

	-- Gyroscopic brass orbital rings
	local ringEq = makePart(
		"RingEquatorial",
		Vector3.new(0.035, 0.62, 0.62),
		upCf,
		Color3.fromRGB(170, 135, 70),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	ringEq.Parent = model
	weld(handle, ringEq)

	local ringMer = makePart(
		"RingMeridian",
		Vector3.new(0.035, 0.62, 0.62),
		CFrame.Angles(math.rad(90), 0, 0),
		Color3.fromRGB(170, 135, 70),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	ringMer.Parent = model
	weld(handle, ringMer)

	local nodeN = makePart(
		"NodeNorth",
		Vector3.new(0.10, 0.10, 0.10),
		CFrame.new(0, 0.31, 0),
		Color3.fromRGB(170, 65, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	nodeN.Parent = model
	weld(handle, nodeN)

	local nodeS = makePart(
		"NodeSouth",
		Vector3.new(0.10, 0.10, 0.10),
		CFrame.new(0, -0.31, 0),
		Color3.fromRGB(170, 65, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	nodeS.Parent = model
	weld(handle, nodeS)

	-- 4 Basalt talons
	local talonNL = makeWedge(
		"TalonNL",
		Vector3.new(0.07, 0.20, 0.10),
		CFrame.new(-0.24, 0.14, 0) * CFrame.Angles(0, 0, math.rad(-30)),
		Color3.fromRGB(24, 20, 28),
		Enum.Material.Basalt
	)
	talonNL.Parent = model
	weld(handle, talonNL)

	local talonNR = makeWedge(
		"TalonNR",
		Vector3.new(0.07, 0.20, 0.10),
		CFrame.new(0.24, 0.14, 0) * CFrame.Angles(0, 0, math.rad(30)),
		Color3.fromRGB(24, 20, 28),
		Enum.Material.Basalt
	)
	talonNR.Parent = model
	weld(handle, talonNR)

	local talonSL = makeWedge(
		"TalonSL",
		Vector3.new(0.07, 0.20, 0.10),
		CFrame.new(-0.24, -0.14, 0) * CFrame.Angles(math.rad(180), 0, math.rad(30)),
		Color3.fromRGB(24, 20, 28),
		Enum.Material.Basalt
	)
	talonSL.Parent = model
	weld(handle, talonSL)

	local talonSR = makeWedge(
		"TalonSR",
		Vector3.new(0.07, 0.20, 0.10),
		CFrame.new(0.24, -0.14, 0) * CFrame.Angles(math.rad(180), 0, math.rad(-30)),
		Color3.fromRGB(24, 20, 28),
		Enum.Material.Basalt
	)
	talonSR.Parent = model
	weld(handle, talonSR)

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "VoidMotes"
	emitter.Rate = 2.5
	emitter.Lifetime = NumberRange.new(1.0, 1.8)
	emitter.Speed = NumberRange.new(0.2, 0.6)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Color = ColorSequence.new(Color3.fromRGB(140, 50, 220), Color3.fromRGB(200, 100, 255))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.5, 0.18),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.5, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.LightEmission = 0.95
	emitter.Parent = core

	return model
end

local function buildPrimalOffering(): Model
	local model = Instance.new("Model")
	model.Name = "PrimalOffering"
	local handle = createRootHandle(model)
	local upCf = CFrame.Angles(0, 0, math.rad(90))

	-- Spine shaft (Y: -0.55 to +0.55, diameter 0.32)
	local spine = makePart(
		"SpineShaft",
		Vector3.new(1.10, 0.32, 0.32),
		CFrame.new(0, 0, 0) * upCf,
		Color3.fromRGB(28, 24, 34),
		Enum.Material.Slate,
		Enum.PartType.Cylinder
	)
	spine.Parent = model
	weld(handle, spine)

	-- Spine rings
	local ringUpper = makePart(
		"SpineRingUpper",
		Vector3.new(0.12, 0.44, 0.44),
		CFrame.new(0, 0.40, 0) * upCf,
		Color3.fromRGB(20, 16, 24),
		Enum.Material.Basalt,
		Enum.PartType.Cylinder
	)
	ringUpper.Parent = model
	weld(handle, ringUpper)

	local ringLower = makePart(
		"SpineRingLower",
		Vector3.new(0.12, 0.44, 0.44),
		CFrame.new(0, -0.40, 0) * upCf,
		Color3.fromRGB(20, 16, 24),
		Enum.Material.Basalt,
		Enum.PartType.Cylinder
	)
	ringLower.Parent = model
	weld(handle, ringLower)

	-- Upper Maw Jaws
	local upJawL = makeWedge(
		"UpperJawL",
		Vector3.new(0.16, 0.55, 0.28),
		CFrame.new(-0.20, 0.35, 0.08) * CFrame.Angles(math.rad(15), 0, math.rad(-18)),
		Color3.fromRGB(230, 222, 205),
		Enum.Material.SmoothPlastic
	)
	upJawL.Parent = model
	weld(handle, upJawL)

	local upJawR = makeWedge(
		"UpperJawR",
		Vector3.new(0.16, 0.55, 0.28),
		CFrame.new(0.20, 0.35, 0.08) * CFrame.Angles(math.rad(15), 0, math.rad(18)),
		Color3.fromRGB(230, 222, 205),
		Enum.Material.SmoothPlastic
	)
	upJawR.Parent = model
	weld(handle, upJawR)

	-- Lower Maw Jaws
	local lowJawL = makeWedge(
		"LowerJawL",
		Vector3.new(0.16, 0.45, 0.25),
		CFrame.new(-0.18, -0.32, 0.08) * CFrame.Angles(math.rad(-15), 0, math.rad(-18)),
		Color3.fromRGB(205, 195, 180),
		Enum.Material.SmoothPlastic
	)
	lowJawL.Parent = model
	weld(handle, lowJawL)

	local lowJawR = makeWedge(
		"LowerJawR",
		Vector3.new(0.16, 0.45, 0.25),
		CFrame.new(0.18, -0.32, 0.08) * CFrame.Angles(math.rad(-15), 0, math.rad(18)),
		Color3.fromRGB(205, 195, 180),
		Enum.Material.SmoothPlastic
	)
	lowJawR.Parent = model
	weld(handle, lowJawR)

	-- 4 Fangs
	local fang1 = makeWedge(
		"FangTL",
		Vector3.new(0.08, 0.22, 0.10),
		CFrame.new(-0.12, 0.20, 0.20) * CFrame.Angles(math.rad(25), 0, math.rad(-10)),
		Color3.fromRGB(250, 245, 235),
		Enum.Material.SmoothPlastic
	)
	fang1.Parent = model
	weld(handle, fang1)

	local fang2 = makeWedge(
		"FangTR",
		Vector3.new(0.08, 0.22, 0.10),
		CFrame.new(0.12, 0.20, 0.20) * CFrame.Angles(math.rad(25), 0, math.rad(10)),
		Color3.fromRGB(250, 245, 235),
		Enum.Material.SmoothPlastic
	)
	fang2.Parent = model
	weld(handle, fang2)

	local fang3 = makeWedge(
		"FangBL",
		Vector3.new(0.08, 0.20, 0.10),
		CFrame.new(-0.10, -0.18, 0.18) * CFrame.Angles(math.rad(-25), 0, math.rad(-10)),
		Color3.fromRGB(250, 245, 235),
		Enum.Material.SmoothPlastic
	)
	fang3.Parent = model
	weld(handle, fang3)

	local fang4 = makeWedge(
		"FangBR",
		Vector3.new(0.08, 0.20, 0.10),
		CFrame.new(0.10, -0.18, 0.18) * CFrame.Angles(math.rad(-25), 0, math.rad(10)),
		Color3.fromRGB(250, 245, 235),
		Enum.Material.SmoothPlastic
	)
	fang4.Parent = model
	weld(handle, fang4)

	-- Marrow core
	local mawCore = makePart(
		"MawCore",
		Vector3.new(0.28, 0.28, 0.28),
		CFrame.new(0, 0, 0.10),
		Color3.fromRGB(165, 65, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	mawCore.Parent = model
	weld(handle, mawCore)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(165, 65, 255)
	light.Range = 8
	light.Brightness = 1.9
	light.Parent = mawCore

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "MawShimmer"
	emitter.Rate = 2.5
	emitter.Lifetime = NumberRange.new(1.0, 1.8)
	emitter.Speed = NumberRange.new(0.3, 0.8)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Color = ColorSequence.new(Color3.fromRGB(165, 65, 255), Color3.fromRGB(235, 140, 255))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.5, 0.22),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.5, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.LightEmission = 0.9
	emitter.Parent = mawCore

	return model
end

-- Map of procedural builders by ID
local BUILDERS: { [string]: () -> Model } = {
	AncientCoin = buildAncientCoin,
	SilverGoblet = buildSilverGoblet,
	IvoryCarving = buildIvoryCarving,
	GildedCandelabra = buildGildedCandelabra,
	BloodstoneGem = buildBloodstoneGem,
	AncientLocket = buildAncientLocket,
	AmethystGeode = buildAmethystGeode,
	RelicSkull = buildRelicSkull,
	VoidPearl = buildVoidPearl,
	PrimalOffering = buildPrimalOffering,
}

--------------------------------------------------------------------------------
-- Template Retrieval & Tool Construction
--------------------------------------------------------------------------------

-- Retrieves an existing template model from ReplicatedStorage.assets.trinkets or constructs a new one
function TrinketAsset.GetTemplateModel(trinketDef: TrinketConfig.Trinket): Model
	local templatesFolder = getTrinketTemplatesFolder()
	if templatesFolder then
		local existing = templatesFolder:FindFirstChild(trinketDef.Id)
		if existing and existing:IsA("Model") then
			return existing:Clone()
		end
	end

	local builder = BUILDERS[trinketDef.Id]
	if builder then
		return builder()
	end

	local fallback = Instance.new("Model")
	fallback.Name = trinketDef.Id
	local h = createRootHandle(fallback)
	return fallback
end

-- Constructs the physical Tool instance for a trinket
function TrinketAsset.CreateTrinketTool(trinketDef: TrinketConfig.Trinket): Tool
	if trinketDef.Id == "PrimalOffering" or trinketDef.Name == "Primal Offering" then
		return PrimalOfferingAsset.GetOrCreate()
	end

	local equipFolder = ensureEquipmentFolder()
	local existingTool = equipFolder:FindFirstChild(trinketDef.Name)
	if existingTool and existingTool:IsA("Tool") then
		return existingTool:Clone()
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

	-- Context-aware grip
	tool.Grip = TrinketAsset.Grips[trinketDef.Id] or CFrame.new(0, -0.15, 0)

	-- Clone parts from template model into the Tool
	local template = TrinketAsset.GetTemplateModel(trinketDef)
	local handle = template:FindFirstChild("Handle")
	if handle then
		handle.Parent = tool
		for _, child in ipairs(template:GetChildren()) do
			child.Parent = tool
		end
	end
	template:Destroy()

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

	PrimalOfferingAsset.GetOrCreate()
end

--------------------------------------------------------------------------------
-- World Pickups with Actual 3D Trinket Models & Rarity FX
--------------------------------------------------------------------------------

-- Constructs a world pickup instance for a trinket showing its real 3D model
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

	-- Root anchor part that coordinates hover, spin, and collection prompt
	local anchorPart = Instance.new("Part")
	anchorPart.Name = "PickupAnchor"
	anchorPart.Size = Vector3.new(0.6, 0.6, 0.6)
	anchorPart.CFrame = CFrame.new(position + Vector3.new(0, 0.9, 0))
	anchorPart.Transparency = 1
	anchorPart.Anchored = true
	anchorPart.CanCollide = false
	anchorPart.CanTouch = false
	anchorPart.CanQuery = true
	anchorPart.Parent = model
	model.PrimaryPart = anchorPart

	-- Soft ambient point light matching rarity color
	local light = Instance.new("PointLight")
	light.Color = trinketDef.Color
	light.Range = 8.5
	light.Brightness = 1.6
	light.Parent = anchorPart

	-- Shimmer particle emitter
	local attachment = Instance.new("Attachment")
	attachment.Parent = anchorPart

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "RarityShimmer"
	emitter.Rate = 2.8
	emitter.Lifetime = NumberRange.new(1.0, 1.8)
	emitter.Speed = NumberRange.new(0.4, 0.9)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Color = ColorSequence.new(trinketDef.Color, Color3.fromRGB(255, 255, 255))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.5, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.5, 0.25),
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
	prompt.Parent = anchorPart

	-- Clone the detailed 3D trinket model and weld its parts to anchorPart
	local visualModel = TrinketAsset.GetTemplateModel(trinketDef)
	local vHandle = visualModel:FindFirstChild("Handle")
	if vHandle and vHandle:IsA("BasePart") then
		vHandle.CFrame = anchorPart.CFrame
		vHandle.Anchored = false
		vHandle.CanCollide = false
		vHandle.Massless = true
		vHandle.Parent = model
		weld(anchorPart, vHandle)

		for _, child in ipairs(visualModel:GetChildren()) do
			if child:IsA("BasePart") then
				child.Anchored = false
				child.CanCollide = false
				child.Massless = true
				child.Parent = model
			end
		end
	end
	visualModel:Destroy()

	-- Smooth hovering & rotation loop
	local initialY = anchorPart.Position.Y
	task.spawn(function()
		local t = math.random() * math.pi * 2
		while model.Parent do
			t += 0.04
			if anchorPart and anchorPart.Parent then
				anchorPart.CFrame = CFrame.new(
					anchorPart.Position.X,
					initialY + math.sin(t) * 0.15,
					anchorPart.Position.Z
				) * CFrame.Angles(0, t * 0.75, 0)
			end
			task.wait(0.03)
		end
	end)

	return model
end

return TrinketAsset
