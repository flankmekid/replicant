-- SPDX-License-Identifier: MIT
--
-- The world side of the Void storyline (QuestConfig VoidStory2 to VoidStory4): the
-- quest marker parts, the abandoned Voidwalker camp east of Redmore, and the last
-- fight. Hierophant Caelis rises at the Spire of the Azim when a player on the last
-- chapter comes near, and everyone on that chapter who fought her gets the credit.
-- The other story steps are reported by VoidRiftServer (RiftCleared), VoidShopServer
-- (MerchantTalk), and LoreServer (Lore:vw_orders).

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local BossAI = require(ServerScriptService.ai.BossAI)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local VoidVisuals = require(ServerScriptService.modules.VoidVisuals)
local VoidRiftConfig = require(ServerScriptService.modules.VoidRiftConfig)
local QuestManager = require(ServerScriptService.modules.QuestServer)

local questId = "VoidStory4"
local bossMob = "MasterKnight"
local bossName = "Hierophant Caelis"
local bossHealthMult = 3.2
-- Studs from the arena: a player on the chapter this close wakes her, she gives up when
-- no such player is within leashRadius for leashTime seconds, and creditRadius is how
-- close a player must be when she falls.
local triggerRadius = 110
local leashRadius = 280
local leashTime = 45
local creditRadius = 240
-- Seconds before she can rise again after she falls or gives up.
local riseDelay = 20

local campCenter = Vector3.new(2798, 147, -3262)
local arenaPoint = Vector3.new(1240, 143, -6478)

local violet = VoidRiftConfig.Color
local gold = Color3.fromRGB(200, 180, 120)

local function groundAt(position: Vector3, ignore: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local list = table.clone(ignore)
	for _, name in ipairs({ "Spawners", "Locations", "plrManager" }) do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(list, folder)
		end
	end
	params.FilterDescendantsInstances = list
	local result =
		Workspace:Raycast(position + Vector3.new(0, 25, 0), Vector3.new(0, -90, 0), params)
	return if result then result.Position else position
end

---------------------------------------------------------------------------------------
-- Quest markers.
---------------------------------------------------------------------------------------

local markers = Instance.new("Folder")
markers.Name = "StoryMarkers"
markers.Parent = Workspace

local function marker(name: string, position: Vector3)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.Position = position
	part.Parent = markers
end

local sidurguPrompt =
	Workspace:WaitForChild("DialoguePrompts"):WaitForChild("Sidurgu"):WaitForChild("PromptPart")
marker("SidurguMarker", sidurguPrompt.Position)
marker("VoidwalkerCampMarker", campCenter + Vector3.new(0, 3, 0))
local arenaGround = groundAt(arenaPoint, { markers })
marker("HollowCrownMarker", arenaGround + Vector3.new(0, 3, 0))

---------------------------------------------------------------------------------------
-- The abandoned Voidwalker camp. LoreServer puts the three journals around it.
---------------------------------------------------------------------------------------

local function campPart(parent: Instance, props): BasePart
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = props.CanCollide == true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Transparency = props.Transparency or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.Name = props.Name or "Part"
	part.Parent = parent
	return part
end

local function buildCamp()
	local camp = Instance.new("Model")
	camp.Name = "VoidwalkerCamp"
	local ground = groundAt(campCenter, { markers })
	local base = CFrame.new(ground)

	-- A cold fire: a ring of stones and charred logs.
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		campPart(camp, {
			Name = "FireStone",
			Size = Vector3.new(1.1, 0.7, 0.9),
			CFrame = base
				* CFrame.new(math.cos(angle) * 2, 0.35, math.sin(angle) * 2)
				* CFrame.Angles(0, -angle, 0),
			Color = Color3.fromRGB(64, 62, 58),
			Material = Enum.Material.Slate,
			CanCollide = true,
		})
	end
	for i, angle in ipairs({ 0.4, 1.6, 2.9 }) do
		campPart(camp, {
			Name = "Ash",
			Size = Vector3.new(2.6, 0.35, 0.35),
			CFrame = base * CFrame.new(0, 0.2 + i * 0.05, 0) * CFrame.Angles(0, angle, 0),
			Color = Color3.fromRGB(28, 24, 22),
			Material = Enum.Material.Wood,
		})
	end

	-- Bedrolls left where they lay.
	for _, spot in ipairs({ { 6, 3, 0.3 }, { -5.5, 4, -0.4 }, { 1, -6.5, 1.4 } }) do
		campPart(camp, {
			Name = "Bedroll",
			Size = Vector3.new(2.2, 0.35, 5),
			CFrame = base * CFrame.new(spot[1], 0.18, spot[2]) * CFrame.Angles(0, spot[3], 0),
			Color = Color3.fromRGB(88, 86, 84),
			Material = Enum.Material.Fabric,
		})
	end

	-- A banner in Voidwalker grey with a violet sigil, torn at the bottom.
	local pole = campPart(camp, {
		Name = "BannerPole",
		Size = Vector3.new(0.4, 10, 0.4),
		CFrame = base * CFrame.new(-7, 5, -6),
		Color = Color3.fromRGB(46, 40, 36),
		Material = Enum.Material.Wood,
		CanCollide = true,
	})
	local cloth = campPart(camp, {
		Name = "Banner",
		Size = Vector3.new(2.6, 4, 0.08),
		CFrame = pole.CFrame * CFrame.new(1.5, 2.6, 0),
		Color = Color3.fromRGB(96, 94, 92),
		Material = Enum.Material.Fabric,
	})
	campPart(camp, {
		Name = "Sigil",
		Size = Vector3.new(0.9, 0.9, 0.1),
		CFrame = cloth.CFrame * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(45)),
		Color = violet,
		Material = Enum.Material.Neon,
	})

	-- A spent shard, dark now, half sunk in the ground.
	local shard = VoidVisuals.MakeShard(1.6, true)
	shard.CFrame = base * CFrame.new(3, 0.4, -3) * CFrame.Angles(0.4, 0.8, 0.3)
	shard.Color = Color3.fromRGB(40, 30, 52)
	shard.Material = Enum.Material.Glass
	for _, child in ipairs(shard:GetChildren()) do
		child:Destroy()
	end
	shard.Parent = camp

	camp.Parent = Workspace
end

buildCamp()

---------------------------------------------------------------------------------------
-- Hierophant Caelis.
---------------------------------------------------------------------------------------

local boss = nil
local riseAllowedAt = 0
local lastSeenAt = 0

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root :: BasePart
	end
	return nil
end

-- The players on the last chapter's fight step within a radius of the arena.
local function challengersWithin(radius: number): { Player }
	local found = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local root = rootOf(player)
		if
			root
			and (root.Position - arenaGround).Magnitude <= radius
			and QuestManager.GetStep(player, questId) == 0
		then
			table.insert(found, player)
		end
	end
	return found
end

-- A ring of violet shards floating over her head: the hollow crown.
local function crown(model: Model)
	local head = model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	for i = 0, 5 do
		local angle = i / 6 * math.pi * 2
		local spike = Instance.new("Part")
		spike.Name = "CrownShard"
		spike.Size = Vector3.new(0.25, 0.9, 0.25)
		spike.Color = violet
		spike.Material = Enum.Material.Neon
		spike.CanCollide = false
		spike.CanQuery = false
		spike.CanTouch = false
		spike.Massless = true
		spike.CFrame = head.CFrame
			* CFrame.new(math.cos(angle) * 0.9, 1.3, math.sin(angle) * 0.9)
			* CFrame.Angles(0, -angle, math.rad(12))
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = spike
		weld.Parent = spike
		spike.Parent = model
	end
	local light = Instance.new("PointLight")
	light.Color = violet
	light.Brightness = 2
	light.Range = 14
	light.Parent = head
end

local function rise(challengers: { Player })
	local spawned = BossAI.Spawn(bossMob, CFrame.new(arenaGround + Vector3.new(0, 3, 0)))
	if not spawned then
		warn(`[VoidStoryServer] Could not spawn {bossMob} as {bossName}.`)
		riseAllowedAt = os.clock() + riseDelay
		return
	end
	spawned.Respawn = nil
	local model = spawned.Model
	model:SetAttribute("LiturgyWorth", 0)
	model:SetAttribute("Voidtouched", true)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayName = bossName
	humanoid.MaxHealth *= bossHealthMult
	humanoid.Health = humanoid.MaxHealth
	VoidVisuals.Highlight(model, "Voidtouched", 0.55)
	crown(model)

	boss = spawned
	lastSeenAt = os.clock()
	WorldEvents.Announce(
		"The Hollow Crown",
		"Hierophant Caelis has broken the seal.",
		violet,
		challengers,
		"Void"
	)

	humanoid.Died:Once(function()
		local winners = challengersWithin(creditRadius)
		for _, player in ipairs(winners) do
			QuestManager.Signal(player, "HollowCrown")
		end
		WorldEvents.Announce(
			"Caelis Falls",
			"The seal holds. Return to Sidurgu.",
			gold,
			winners,
			"Void"
		)
		boss = nil
		riseAllowedAt = os.clock() + riseDelay
	end)
end

task.spawn(function()
	while true do
		task.wait(2)
		if boss then
			if boss.Dead then
				continue
			end
			if #challengersWithin(leashRadius) > 0 then
				lastSeenAt = os.clock()
			elseif os.clock() - lastSeenAt > leashTime then
				BossAI.Despawn(boss)
				boss = nil
				riseAllowedAt = os.clock() + riseDelay
			end
		elseif os.clock() >= riseAllowedAt then
			local challengers = challengersWithin(triggerRadius)
			if #challengers > 0 then
				rise(challengers)
			end
		end
	end
end)
