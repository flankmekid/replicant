-- SPDX-License-Identifier: MIT
--
-- The server side of Chrono. Requiring this module starts Chrono, which registers each
-- player's character by itself. NPCs join through Track. The module answers where a
-- body was a moment ago, which hit checks need. While a body is ragdolled, carried, or
-- welded to another, Chrono stops moving it on clients, and Roblox moves it as before:
-- Chrono moves only the root, which would tear the root away from the limbs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chrono = require(ReplicatedStorage.Packages.chrono)
local ChronoConfig = require(ReplicatedStorage.modules.ChronoConfig)

local Entity = Chrono.Entity
local Holder = Chrono.Holder

local ChronoService = {}

-- The most a hit check looks into the past. A slower connection gets no more.
local maxRewind = 0.3
-- The most a hit waits for the parry or dodge of a defender.
local maxGrace = 0.15
-- Studs that a player's own report of their root may stray from the server's copy of
-- the body. Past this the report is stale, as after a teleport, or false.
local maxDrift = 10
-- Studs that a body's past position may lie from its present one. Past this the
-- history is from before a teleport.
local maxRewindTravel = 40
-- Seconds between checks of which bodies Chrono may move on clients.
local syncInterval = 0.1

Chrono.Start(ReplicatedStorage.modules.ChronoConfig)

local npcs: { [Model]: any } = {}
-- The interpolation mode last set on each entity. Nil is the config's mode, CFRAME.
local modes = setmetatable({}, { __mode = "k" })

local function entityOf(model: Model)
	local npc = npcs[model]
	if npc then
		return npc
	end
	local player = Players:GetPlayerFromCharacter(model)
	local entity = player and Holder.GetEntityFromPlayer(player)
	if entity and entity.model == model then
		return entity
	end
	return nil
end

-- ChronoService.Track() - replicate an NPC through Chrono
-- @model: the NPC, with a HumanoidRootPart
--
-- The server owns the NPC's physics from now on. The NPC leaves Chrono when the model
-- is destroyed.
--
-- Return: nothing.
function ChronoService.Track(model: Model)
	if npcs[model] then
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root then
		warn(`[ChronoService] {model:GetFullName()} has no HumanoidRootPart.`)
		return
	end
	-- Some rigs keep the Head as PrimaryPart. Chrono moves and records the part named here.
	if model.PrimaryPart ~= root then
		Chrono.Config.SetModelPrimaryForChrono(model, "HumanoidRootPart")
	end
	npcs[model] = Entity.new("NPC", model)
	model.Destroying:Once(function()
		local entity = npcs[model]
		npcs[model] = nil
		if entity then
			Entity.Destroy(entity)
		end
	end)
end

-- ChronoService.ReturnOwnership() - give an NPC's physics back after a hold
-- @model: the NPC
--
-- A tracked NPC goes back to the server, any other to Roblox's automatic choice.
--
-- Return: nothing.
function ChronoService.ReturnOwnership(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:CanSetNetworkOwnership() then
		return
	end
	local entity = npcs[model]
	if entity then
		Entity.SyncOwnerShip(entity)
	else
		root:SetNetworkOwnershipAuto()
	end
end

-- ChronoService.RootAt() - get where a body's root was at a moment
-- @model: the body
-- @at: the moment, in the server's os.clock()
--
-- Return: the root's CFrame from Chrono's history, or its CFrame now when the body has
-- no usable history. Nil without a HumanoidRootPart.
function ChronoService.RootAt(model: Model, at: number): CFrame?
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local entity = entityOf(model)
	local past = entity and Entity.GetAt(entity, at)
	if past and (past.Position - root.Position).Magnitude <= maxRewindTravel then
		return past
	end
	return root.CFrame
end

-- ChronoService.LatestRoot() - get where a body's root is now as its owner sees it
-- @model: the body
--
-- A player's own latest report is ahead of the server's copy of the body.
--
-- Return: the root's CFrame, or nil without a HumanoidRootPart.
function ChronoService.LatestRoot(model: Model): CFrame?
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local entity = entityOf(model)
	local latest = entity and entity.networkOwner and entity.latestCFrame
	if latest and (latest.Position - root.Position).Magnitude <= maxDrift then
		return latest
	end
	return root.CFrame
end

-- ChronoService.ViewDelay() - get how far behind the server a player sees others
-- @player: the player
--
-- The ping, plus the interpolation delay of the other bodies on the player's client.
-- NPCs use ChronoConfig.NpcBuffer, and the delay of other players starts near it.
--
-- Return: seconds, at most maxRewind.
function ChronoService.ViewDelay(player: Player): number
	return math.clamp(player:GetNetworkPing() + ChronoConfig.NpcBuffer, 0, maxRewind)
end

-- ChronoService.Grace() - get how long a hit on a player waits for their defense
-- @player: the defender
--
-- A parry or dodge reaches the server one ping after the defender saw the swing land
-- on their screen.
--
-- Return: seconds, at most maxGrace.
function ChronoService.Grace(player: Player): number
	return math.clamp(player:GetNetworkPing(), 0, maxGrace)
end

-- Whether Roblox must move the body on clients, because its limbs or its whole body
-- move with something Chrono does not replicate.
local function heldLoose(model: Model, root: BasePart): boolean
	if
		model:GetAttribute("Ragdolled")
		or model:GetAttribute("Carried")
		or model:GetAttribute("Downed")
	then
		return true
	end
	local assemblyRoot = root.AssemblyRootPart
	return assemblyRoot ~= nil and not assemblyRoot:IsDescendantOf(model)
end

local function sync(entity, isNpc: boolean)
	local model = entity.model
	local root = model and model.Parent and model:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local loose = heldLoose(model, root)
	local mode = if loose then "NONE" else "CFRAME"
	if (modes[entity] or "CFRAME") ~= mode then
		modes[entity] = mode
		Entity.SetInterpolationMode(entity, mode)
	end
	-- A weld or a new part can hand an NPC to a nearby client. Take it back once free.
	if isNpc and not loose and root:CanSetNetworkOwnership() and root:GetNetworkOwner() then
		Entity.SyncOwnerShip(entity)
	end
end

task.spawn(function()
	while true do
		task.wait(syncInterval)
		for _, entity in pairs(npcs) do
			sync(entity, true)
		end
		for _, player in ipairs(Players:GetPlayers()) do
			local entity = Holder.GetEntityFromPlayer(player)
			if entity then
				sync(entity, false)
			end
		end
	end
end)

return ChronoService
