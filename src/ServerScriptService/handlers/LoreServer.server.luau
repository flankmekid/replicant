-- SPDX-License-Identifier: MIT
--
-- The lore codex in the world. For each entry in LoreConfig, this builds an object on the
-- ground at its Position (a carved tablet, a book on a lectern, or a violet echo of the
-- Void) with a prompt. Reading one records it in the save, pays a few Void Shards the
-- first time, tells quests about it (QuestManager.Signal "Lore:<id>"), and opens the
-- page on the client. Reading every entry grants the codex title.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local LoreConfig = require(ReplicatedStorage.modules.LoreConfig)
local DataManager = require(ServerScriptService.modules.dataManager)
local IchorDrops = require(ServerScriptService.modules.IchorDrops)
local QuestManager = require(ServerScriptService.modules.QuestServer)
local TitleManager = require(ServerScriptService.modules.TitleManager)

local loreFolder = ReplicatedStorage:FindFirstChild("Lore")
if not loreFolder then
	loreFolder = Instance.new("Folder")
	loreFolder.Name = "Lore"
	loreFolder.Parent = ReplicatedStorage
end
local readRemote = loreFolder:FindFirstChild("Read")
if not readRemote then
	readRemote = Instance.new("RemoteEvent")
	readRemote.Name = "Read"
	readRemote.Parent = loreFolder
end

local objectsFolder = Instance.new("Folder")
objectsFolder.Name = "LoreObjects"
objectsFolder.Parent = Workspace

local gold = Color3.fromRGB(200, 180, 120)
local violet = Color3.fromRGB(138, 86, 214)
local stone = Color3.fromRGB(70, 68, 64)
local wood = Color3.fromRGB(74, 54, 38)

local entryCount = 0
for _ in pairs(LoreConfig.Entries) do
	entryCount += 1
end

-- Finds the ground under a point. Invisible volumes (spawn pads, zone parts) do not
-- collide, so they are skipped.
local function groundAt(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore = { objectsFolder }
	for _, name in ipairs({ "Spawners", "Locations", "plrManager" }) do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	params.FilterDescendantsInstances = ignore
	local result =
		Workspace:Raycast(position + Vector3.new(0, 20, 0), Vector3.new(0, -80, 0), params)
	if not result then
		warn(`[LoreServer] No ground under {position}.`)
		return position
	end
	return result.Position
end

local function makePart(model: Model, props): BasePart
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = props.CanCollide == true
	part.CanQuery = props.CanCollide == true
	part.CastShadow = props.CastShadow ~= false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Name = props.Name or "Part"
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Transparency = props.Transparency or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.Parent = model
	return part
end

local function addLight(part: BasePart, color: Color3, brightness: number, range: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = part
end

-- A carved stone with three lines of gold inscription.
local function buildTablet(model: Model, base: CFrame): BasePart
	makePart(model, {
		Name = "Base",
		Size = Vector3.new(4.4, 0.8, 1.8),
		CFrame = base * CFrame.new(0, 0.4, 0),
		Color = Color3.fromRGB(56, 54, 50),
		Material = Enum.Material.Slate,
		CanCollide = true,
	})
	local slab = makePart(model, {
		Name = "Slab",
		Size = Vector3.new(3.6, 5, 0.7),
		CFrame = base * CFrame.new(0, 3.3, 0) * CFrame.Angles(math.rad(-6), 0, 0),
		Color = stone,
		Material = Enum.Material.Slate,
		CanCollide = true,
	})
	for i, width in ipairs({ 2.6, 2.2, 2.6 }) do
		makePart(model, {
			Name = "Inscription",
			Size = Vector3.new(width, 0.12, 0.05),
			CFrame = slab.CFrame * CFrame.new(0, 1.3 - i * 0.65, -0.37),
			Color = gold,
			Material = Enum.Material.Neon,
			Transparency = 0.35,
			CastShadow = false,
		})
	end
	addLight(slab, gold, 0.5, 8)
	return slab
end

-- A lectern with an open book and a candle.
local function buildJournal(model: Model, base: CFrame): BasePart
	makePart(model, {
		Name = "Foot",
		Size = Vector3.new(2, 0.3, 1.6),
		CFrame = base * CFrame.new(0, 0.15, 0),
		Color = wood,
		Material = Enum.Material.Wood,
		CanCollide = true,
	})
	makePart(model, {
		Name = "Post",
		Size = Vector3.new(0.6, 3, 0.6),
		CFrame = base * CFrame.new(0, 1.8, 0),
		Color = wood,
		Material = Enum.Material.Wood,
		CanCollide = true,
	})
	local desk = makePart(model, {
		Name = "Desk",
		Size = Vector3.new(2.4, 0.25, 1.8),
		CFrame = base * CFrame.new(0, 3.35, 0) * CFrame.Angles(math.rad(20), 0, 0),
		Color = wood,
		Material = Enum.Material.Wood,
		CanCollide = true,
	})
	makePart(model, {
		Name = "Cover",
		Size = Vector3.new(2.2, 0.08, 1.45),
		CFrame = desk.CFrame * CFrame.new(0, 0.16, 0),
		Color = Color3.fromRGB(92, 32, 30),
		Material = Enum.Material.Fabric,
	})
	for _, side in ipairs({ -1, 1 }) do
		makePart(model, {
			Name = "Page",
			Size = Vector3.new(1.02, 0.06, 1.3),
			CFrame = desk.CFrame
				* CFrame.new(side * 0.53, 0.24, 0)
				* CFrame.Angles(0, 0, math.rad(side * -4)),
			Color = Color3.fromRGB(226, 214, 186),
			Material = Enum.Material.Fabric,
		})
	end
	local candle = makePart(model, {
		Name = "Candle",
		Size = Vector3.new(0.2, 0.4, 0.2),
		CFrame = desk.CFrame * CFrame.new(1.05, 0.4, 0.65),
		Color = Color3.fromRGB(255, 205, 130),
		Material = Enum.Material.Neon,
		CastShadow = false,
	})
	addLight(candle, Color3.fromRGB(255, 190, 120), 0.9, 10)
	return desk
end

-- A violet mote of the Void over a dark mark on the ground. VoidAnimator bobs it on the
-- client.
local function buildEcho(model: Model, base: CFrame): BasePart
	makePart(model, {
		Name = "Mark",
		Size = Vector3.new(0.1, 3.4, 3.4),
		CFrame = base * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(20, 14, 28),
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		CastShadow = false,
	})
	local orbCFrame = base * CFrame.new(0, 3.2, 0)
	local orb = makePart(model, {
		Name = "Orb",
		Size = Vector3.new(1.3, 1.3, 1.3),
		CFrame = orbCFrame,
		Color = violet,
		Material = Enum.Material.Neon,
		Transparency = 0.3,
		Shape = Enum.PartType.Ball,
		CastShadow = false,
	})
	local aura = makePart(model, {
		Name = "Aura",
		Size = Vector3.new(2.6, 2.6, 2.6),
		CFrame = orbCFrame,
		Color = violet,
		Material = Enum.Material.ForceField,
		Transparency = 0.2,
		Shape = Enum.PartType.Ball,
		CastShadow = false,
	})
	aura.Parent = orb

	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(violet)
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.18),
		NumberSequenceKeypoint.new(1, 0),
	})
	motes.Transparency = NumberSequence.new(0.2)
	motes.Lifetime = NumberRange.new(1.5, 2.5)
	motes.Rate = 6
	motes.Speed = NumberRange.new(0.4, 0.9)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Parent = orb
	addLight(orb, violet, 1, 10)

	orb:SetAttribute("BaseCFrame", orbCFrame)
	orb:SetAttribute("BobHeight", 0.4)
	orb:SetAttribute("BobSpeed", 1.4)
	orb:SetAttribute("SpinSpeed", 0.6)
	orb:SetAttribute("Phase", math.random() * math.pi * 2)
	CollectionService:AddTag(orb, "VoidFloat")
	return orb
end

local builders = {
	Tablet = buildTablet,
	Journal = buildJournal,
	Echo = buildEcho,
}

local function onRead(player: Player, loreId: string, position: Vector3)
	local isNew = DataManager.MarkLoreFound(player, loreId)
	if isNew and LoreConfig.ShardsPerEntry > 0 then
		IchorDrops.Give(player, LoreConfig.ShardsPerEntry, position)
	end
	readRemote:FireClient(player, loreId, isNew)

	QuestManager.Signal(player, "Lore:" .. loreId)

	if isNew and #DataManager.GetLoreFound(player) >= entryCount then
		TitleManager.Grant(player, LoreConfig.CompletionTitle)
	end
end

for loreId, entry in pairs(LoreConfig.Entries) do
	local builder = builders[entry.Kind]
	if not builder then
		warn(`[LoreServer] Lore entry {loreId} has an unknown Kind {entry.Kind}.`)
		continue
	end

	local ground = groundAt(entry.Position)
	-- A fixed turn per entry, so the objects do not all face the same way.
	local yaw = (string.len(loreId) * 47) % 360
	local base = CFrame.new(ground) * CFrame.Angles(0, math.rad(yaw), 0)

	local model = Instance.new("Model")
	model.Name = loreId
	model:SetAttribute("LoreId", loreId)
	local anchor = builder(model, base)
	model.PrimaryPart = anchor
	model.Parent = objectsFolder

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LorePrompt"
	prompt.ActionText = if entry.Kind == "Echo" then "Listen" else "Read"
	prompt.ObjectText = entry.Title
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	prompt.Triggered:Connect(function(player)
		onRead(player, loreId, anchor.Position)
	end)
end
