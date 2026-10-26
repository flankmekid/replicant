-- SPDX-License-Identifier: MIT
--
-- Builds what the Void looks like in the world: black stone first, deep violet in the
-- seams. A rift is a corrupted spire, the spires' black twin, broken into three pieces
-- with chunks of stone circling it and a column of dark smoke rising from it. The cache
-- and the Bearer's burden are black shards in a violet shimmer.
--
-- The server builds the parts and anchors them. VoidAnimator, on each client, moves the
-- parts tagged VoidFloat and VoidOrbit, so the motion costs no network traffic. The
-- attributes on those parts are the animator's inputs.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")

local VoidVisuals = {}

VoidVisuals.Black = Color3.fromRGB(14, 11, 18)
VoidVisuals.Stone = Color3.fromRGB(30, 27, 34)
VoidVisuals.Violet = Color3.fromRGB(138, 86, 214)

local smokeTexture = "rbxasset://textures/particles/smoke_main.dds"

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	return part
end

-- A thin violet line along one edge of a stone, like the white seams of the spires.
local function addSeam(parent: Instance, cframe: CFrame, length: number, thickness: number)
	local seam = makePart({
		Name = "Seam",
		Size = Vector3.new(thickness, length, thickness),
		CFrame = cframe,
		Material = Enum.Material.Neon,
		Color = VoidVisuals.Violet,
	})
	seam.Parent = parent
	return seam
end

local function tagFloat(part: BasePart, bobHeight: number, bobSpeed: number, spinSpeed: number)
	part:SetAttribute("BaseCFrame", part.CFrame)
	part:SetAttribute("BobHeight", bobHeight)
	part:SetAttribute("BobSpeed", bobSpeed)
	part:SetAttribute("SpinSpeed", spinSpeed)
	part:SetAttribute("Phase", math.random() * math.pi * 2)
	CollectionService:AddTag(part, "VoidFloat")
end

-- VoidVisuals.BuildRift() - build a corrupted spire on the ground
-- @ground: the point on the ground under its middle
--
-- Return: a Folder with the spire, not yet parented.
function VoidVisuals.BuildRift(ground: Vector3): Folder
	local folder = Instance.new("Folder")
	folder.Name = "VoidRift"
	local spin = CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local base = CFrame.new(ground) * spin

	-- The stepped plinth, as the spires stand on.
	local steps = { { 20, 1.4 }, { 16, 1.4 }, { 12, 1.4 } }
	local y = 0
	for i, step in ipairs(steps) do
		local slab = makePart({
			Name = "Step" .. i,
			Size = Vector3.new(step[1], step[2], step[1]),
			CFrame = base * CFrame.new(0, y + step[2] / 2, 0),
			Material = Enum.Material.Slate,
			Color = VoidVisuals.Stone,
			CanCollide = true,
			CanQuery = true,
		})
		slab.Parent = folder
		y += step[2]
	end
	-- A violet seam runs around the top step.
	local topEdge = steps[#steps][1] / 2
	for _, corner in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		local along = if corner[1] ~= 0
			then CFrame.Angles(math.rad(90), 0, 0)
			else CFrame.Angles(0, 0, math.rad(90))
		addSeam(
			folder,
			base * CFrame.new(corner[1] * topEdge, y, corner[2] * topEdge) * along,
			steps[#steps][1],
			0.18
		)
	end

	-- The obelisk, broken in three: a leaning stump, a floating heart, and a crown that
	-- hangs above it all. The gaps between them glow.
	local width = 5.5
	local lean = CFrame.Angles(math.rad(6), 0, math.rad(-4))
	local stump = makePart({
		Name = "Stump",
		Size = Vector3.new(width, 12, width),
		CFrame = base * CFrame.new(0, y + 6, 0) * lean,
		Material = Enum.Material.Slate,
		Color = VoidVisuals.Black,
		CanCollide = true,
		CanQuery = true,
	})
	stump.Parent = folder
	addSeam(folder, stump.CFrame * CFrame.new(width / 2, 0, width / 2), 12, 0.15)

	local heart = makePart({
		Name = "Heart",
		Size = Vector3.new(width * 0.9, 10, width * 0.9),
		CFrame = base
			* CFrame.new(0.8, y + 20, -0.6)
			* CFrame.Angles(math.rad(-8), math.rad(20), math.rad(7)),
		Material = Enum.Material.Slate,
		Color = VoidVisuals.Black,
	})
	heart.Parent = folder
	tagFloat(heart, 1.2, 0.6, 0.15)

	-- The glowing core inside the break, which lights the stone around it.
	local core = makePart({
		Name = "Core",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3.4, 3.4, 3.4),
		CFrame = base * CFrame.new(0, y + 14, 0),
		Material = Enum.Material.Neon,
		Color = VoidVisuals.Violet,
	})
	core.Parent = folder
	local light = Instance.new("PointLight")
	light.Color = VoidVisuals.Violet
	light.Range = 34
	light.Brightness = 2.5
	light.Parent = core
	tagFloat(core, 0.6, 1.4, 0)

	local crown = makePart({
		Name = "Crown",
		Size = Vector3.new(width * 0.75, 7, width * 0.75),
		CFrame = base
			* CFrame.new(-0.5, y + 32, 0.5)
			* CFrame.Angles(math.rad(10), math.rad(-15), math.rad(-9)),
		Material = Enum.Material.Slate,
		Color = VoidVisuals.Black,
	})
	crown.Parent = folder
	tagFloat(crown, 1.8, 0.45, -0.2)

	-- Stone torn loose, circling the spire.
	for i = 1, 9 do
		local size = 1.2 + math.random() * 2.2
		local chunk = makePart({
			Name = "Chunk",
			Size = Vector3.new(size, size * (0.7 + math.random() * 0.6), size),
			CFrame = base * CFrame.new(0, y + 6 + math.random() * 26, 0),
			Material = Enum.Material.Slate,
			Color = if i % 3 == 0 then VoidVisuals.Black else VoidVisuals.Stone,
		})
		chunk:SetAttribute("Center", (base * CFrame.new(0, 0, 0)).Position)
		chunk:SetAttribute("Radius", 8 + math.random() * 8)
		chunk:SetAttribute("Height", y + 6 + math.random() * 26)
		chunk:SetAttribute("Speed", (0.12 + math.random() * 0.2) * (if i % 2 == 0 then 1 else -1))
		chunk:SetAttribute("Phase", i / 9 * math.pi * 2)
		chunk:SetAttribute("Spin", 0.4 + math.random())
		CollectionService:AddTag(chunk, "VoidOrbit")
		chunk.Parent = folder
	end

	-- The column of dark smoke that marks the rift from far away, with grit carried up
	-- in it. It rises from the crown.
	local vent = makePart({
		Name = "Vent",
		Size = Vector3.new(4, 1, 4),
		CFrame = base * CFrame.new(0, y + 34, 0),
		Transparency = 1,
	})
	vent.Parent = folder

	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Column"
	smoke.Texture = smokeTexture
	smoke.Color = ColorSequence.new(VoidVisuals.Black, Color3.fromRGB(34, 22, 48))
	smoke.LightEmission = 0
	smoke.LightInfluence = 0.2
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 6),
		NumberSequenceKeypoint.new(0.4, 22),
		NumberSequenceKeypoint.new(1, 44),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.7, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(13, 17)
	smoke.Rate = 6
	smoke.Speed = NumberRange.new(16, 22)
	smoke.SpreadAngle = Vector2.new(6, 6)
	smoke.Acceleration = Vector3.new(0, 2, 0)
	smoke.RotSpeed = NumberRange.new(-12, 12)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Parent = vent

	local grit = Instance.new("ParticleEmitter")
	grit.Name = "Grit"
	grit.Texture = smokeTexture
	grit.Color = ColorSequence.new(VoidVisuals.Black)
	grit.LightEmission = 0
	grit.Size = NumberSequence.new(0.9, 0.4)
	grit.Transparency = NumberSequence.new(0.1, 1)
	grit.Lifetime = NumberRange.new(8, 12)
	grit.Rate = 10
	grit.Speed = NumberRange.new(20, 30)
	grit.SpreadAngle = Vector2.new(12, 12)
	grit.EmissionDirection = Enum.NormalId.Top
	grit.Parent = vent

	return folder
end

-- VoidVisuals.Shatter() - break a rift apart and clear it away
-- @folder: the folder from BuildRift
--
-- The stones fly apart and fall, the smoke stops, and the folder is gone after a few
-- seconds.
--
-- Return: nothing.
function VoidVisuals.Shatter(folder: Instance)
	local origin = nil
	for _, part in ipairs(folder:GetDescendants()) do
		if part:IsA("ParticleEmitter") or part:IsA("PointLight") then
			part.Enabled = false
		elseif part:IsA("BasePart") then
			CollectionService:RemoveTag(part, "VoidFloat")
			CollectionService:RemoveTag(part, "VoidOrbit")
			origin = origin or part.Position
		end
	end
	for _, part in ipairs(folder:GetDescendants()) do
		if part:IsA("BasePart") and part.Transparency < 1 then
			part.Anchored = false
			part.CanCollide = false
			local away = (part.Position - (origin :: Vector3)) * Vector3.new(1, 0, 1)
			local direction = if away.Magnitude > 0.1 then away.Unit else Vector3.new(1, 0, 0)
			part.AssemblyLinearVelocity = direction * (18 + math.random() * 14)
				+ Vector3.new(0, 20 + math.random() * 18, 0)
			part.AssemblyAngularVelocity = Vector3.new(
				math.random() - 0.5,
				math.random() - 0.5,
				math.random() - 0.5
			) * 8
		end
	end
	Debris:AddItem(folder, 4)
end

-- VoidVisuals.MakeShard() - make a black void shard in a violet shimmer
-- @size: the height of the shard in studs
-- @anchored: true for a shard that sits in the world, false for one welded to a body
--
-- Return: the shard, with its shimmer welded to it as a child named Aura.
function VoidVisuals.MakeShard(size: number, anchored: boolean): Part
	local shard = makePart({
		Name = "RiftCache",
		Size = Vector3.new(size * 0.45, size, size * 0.45),
		Material = Enum.Material.Slate,
		Color = VoidVisuals.Black,
		Anchored = anchored,
		Massless = not anchored,
	})
	local aura = makePart({
		Name = "Aura",
		Size = shard.Size * 1.25,
		Material = Enum.Material.ForceField,
		Color = VoidVisuals.Violet,
		Anchored = anchored,
		Massless = true,
	})
	aura.CFrame = shard.CFrame
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = shard
	weld.Part1 = aura
	weld.Parent = aura
	aura.Parent = shard

	local light = Instance.new("PointLight")
	light.Color = VoidVisuals.Violet
	light.Range = 14
	light.Brightness = 1.6
	light.Parent = shard
	return shard
end

-- VoidVisuals.MakeFloating() - let a part bob and turn in place on every client
-- @part: an anchored part, already at its resting CFrame
--
-- Return: nothing.
function VoidVisuals.MakeFloating(part: BasePart)
	tagFloat(part, 0.5, 1.2, 0.8)
end

-- VoidVisuals.BuildCamp() - build the Void Merchant's camp around a spot
-- @spot: the CFrame of the spot on the ground, facing where customers come from
--
-- A rug where the merchant stands, an awning behind, crates with a shard on top, a
-- lantern post, and a broken black obelisk. The lantern's light is named CampLight, so
-- the caller can light it at night.
--
-- Return: the camp model, not yet parented.
function VoidVisuals.BuildCamp(spot: CFrame): Model
	local camp = Instance.new("Model")
	camp.Name = "VoidCamp"
	local wood = Color3.fromRGB(46, 34, 28)
	local cloth = Color3.fromRGB(38, 22, 54)
	local function add(
		name: string,
		size: Vector3,
		offset: CFrame,
		material: Enum.Material,
		color: Color3,
		solid: boolean?
	)
		local part = makePart({
			Name = name,
			Size = size,
			CFrame = spot * offset,
			Material = material,
			Color = color,
			CanCollide = solid == true,
			CanQuery = solid == true,
		})
		part.Parent = camp
		return part
	end

	add("Rug", Vector3.new(7, 0.2, 5), CFrame.new(0, -0.4, 0), Enum.Material.Fabric, cloth)

	-- The awning: two posts behind the merchant and a sloped cloth over them.
	for _, side in ipairs({ -1, 1 }) do
		add(
			"Post",
			Vector3.new(0.6, 8, 0.6),
			CFrame.new(side * 4.5, 3.5, 3),
			Enum.Material.Wood,
			wood,
			true
		)
	end
	add(
		"Awning",
		Vector3.new(10.5, 0.25, 6.5),
		CFrame.new(0, 7.2, 0.6) * CFrame.Angles(math.rad(-14), 0, 0),
		Enum.Material.Fabric,
		cloth
	)

	-- Crates to the merchant's right, with a shard of the Void set out on top.
	add(
		"Crate",
		Vector3.new(2.6, 2.6, 2.6),
		CFrame.new(-4.6, 0.8, -0.4) * CFrame.Angles(0, math.rad(12), 0),
		Enum.Material.WoodPlanks,
		wood,
		true
	)
	add(
		"Crate",
		Vector3.new(1.8, 1.8, 1.8),
		CFrame.new(-4.4, 3, -0.2) * CFrame.Angles(0, math.rad(-20), 0),
		Enum.Material.WoodPlanks,
		wood,
		true
	)
	local wares = VoidVisuals.MakeShard(1.3, true)
	wares.CFrame = spot * CFrame.new(-4.4, 5, -0.2)
	wares.Parent = camp
	VoidVisuals.MakeFloating(wares)

	-- The lantern post to the merchant's left.
	add(
		"LanternPost",
		Vector3.new(0.4, 7, 0.4),
		CFrame.new(4.6, 3, -1.2),
		Enum.Material.Wood,
		wood,
		true
	)
	add(
		"LanternArm",
		Vector3.new(1.6, 0.3, 0.3),
		CFrame.new(4.0, 6.3, -1.2),
		Enum.Material.Wood,
		wood
	)
	local lantern = add(
		"Lantern",
		Vector3.new(0.7, 0.9, 0.7),
		CFrame.new(3.4, 5.6, -1.2),
		Enum.Material.Neon,
		VoidVisuals.Violet
	)
	local light = Instance.new("PointLight")
	light.Name = "CampLight"
	light.Color = VoidVisuals.Violet
	light.Range = 18
	light.Brightness = 1.8
	light.Enabled = false
	light.Parent = lantern

	-- A broken black obelisk behind it all, cracked with a violet seam.
	local shard = add(
		"Obelisk",
		Vector3.new(2.6, 9, 2.6),
		CFrame.new(-2.5, 3.6, 5.5) * CFrame.Angles(math.rad(-9), math.rad(25), math.rad(7)),
		Enum.Material.Slate,
		VoidVisuals.Black,
		true
	)
	addSeam(camp, shard.CFrame * CFrame.new(1.3, -0.5, 1.3), 7, 0.14)

	return camp
end

-- VoidVisuals.Highlight() - outline a model as touched by the Void
-- @model: the model
-- @name: the name of the Highlight, so it can be found and removed
-- @fill: the fill transparency, from 0 (solid black) to 1 (no fill)
--
-- Walls hide the outline, so it gives no position away across the map.
--
-- Return: the Highlight.
function VoidVisuals.Highlight(model: Instance, name: string, fill: number): Highlight
	local highlight = Instance.new("Highlight")
	highlight.Name = name
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = VoidVisuals.Black
	highlight.FillTransparency = fill
	highlight.OutlineColor = VoidVisuals.Violet
	highlight.Parent = model
	return highlight
end

return VoidVisuals
