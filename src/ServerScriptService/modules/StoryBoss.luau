-- SPDX-License-Identifier: MIT
--
-- Quest bosses that rise for the players who need them. A story boss is a MobConfig boss
-- with its own name, more health, and Void or Order trappings. It rises at its arena
-- when a player at the boss step of its quest comes near, gives up when no such player
-- stays near, and on death signals its event to every such player close by, so a whole
-- group gets the credit.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local BossAI = require(ServerScriptService.ai.BossAI)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local QuestManager = require(ServerScriptService.modules.QuestServer)

local StoryBoss = {}

export type Config = {
	-- The quest and the progress at its boss step.
	QuestId: string,
	Step: number,
	-- The QuestManager.Signal event for everyone who fought it.
	Event: string,
	Mob: string,
	Name: string,
	HealthMult: number,
	Arena: Vector3,
	Color: Color3,
	RiseTitle: string,
	RiseBody: string,
	FallTitle: string,
	FallBody: string,
	-- "Void" puts the banner on the ink backing.
	BannerStyle: string?,
	-- Called with the model after it spawns, for the boss's trappings.
	Dress: ((Model) -> ())?,
}

-- Studs from the arena: a player at the boss step this close wakes it, it gives up when
-- no such player is within leashRadius for leashTime seconds, and creditRadius is how
-- close a player must be when it falls.
local triggerRadius = 110
local leashRadius = 280
local leashTime = 45
local creditRadius = 240
-- Seconds before it can rise again after it falls or gives up.
local riseDelay = 20

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root :: BasePart
	end
	return nil
end

-- StoryBoss.Ground() - find the ground under a point, skipping invisible volumes
-- @position: the point
--
-- Return: the ground point, or the point itself when there is none.
function StoryBoss.Ground(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore = {}
	for _, name in ipairs({ "Spawners", "Locations", "plrManager", "StoryMarkers" }) do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	params.FilterDescendantsInstances = ignore
	local result =
		Workspace:Raycast(position + Vector3.new(0, 25, 0), Vector3.new(0, -90, 0), params)
	return if result then result.Position else position
end

-- StoryBoss.Register() - start watching for the players a story boss rises for
-- @config: the boss
--
-- Return: nothing.
function StoryBoss.Register(config: Config)
	local arena = StoryBoss.Ground(config.Arena)
	local boss = nil
	local riseAllowedAt = 0
	local lastSeenAt = 0

	local function challengersWithin(radius: number): { Player }
		local found = {}
		for _, player in ipairs(Players:GetPlayers()) do
			local root = rootOf(player)
			if
				root
				and (root.Position - arena).Magnitude <= radius
				and QuestManager.GetStep(player, config.QuestId) == config.Step
			then
				table.insert(found, player)
			end
		end
		return found
	end

	local function rise(challengers: { Player })
		local spawned = BossAI.Spawn(config.Mob, CFrame.new(arena + Vector3.new(0, 3, 0)))
		if not spawned then
			warn(`[StoryBoss] Could not spawn {config.Mob} as {config.Name}.`)
			riseAllowedAt = os.clock() + riseDelay
			return
		end
		spawned.Respawn = nil
		local model = spawned.Model
		model:SetAttribute("LiturgyWorth", 0)
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		humanoid.DisplayName = config.Name
		humanoid.MaxHealth *= config.HealthMult
		humanoid.Health = humanoid.MaxHealth
		if config.Dress then
			config.Dress(model)
		end

		boss = spawned
		lastSeenAt = os.clock()
		WorldEvents.Announce(
			config.RiseTitle,
			config.RiseBody,
			config.Color,
			challengers,
			config.BannerStyle
		)

		humanoid.Died:Once(function()
			local winners = challengersWithin(creditRadius)
			for _, player in ipairs(winners) do
				QuestManager.Signal(player, config.Event)
			end
			WorldEvents.Announce(
				config.FallTitle,
				config.FallBody,
				config.Color,
				winners,
				config.BannerStyle
			)
			boss = nil
			riseAllowedAt = os.clock() + riseDelay
		end)
	end

	-- A story boss is in no MobServer slot, so its AI runs here, every frame it lives.
	RunService.Heartbeat:Connect(function()
		if boss and not boss.Dead then
			BossAI.Update(boss)
		end
	end)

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
end

return StoryBoss
