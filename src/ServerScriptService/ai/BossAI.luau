-- SPDX-License-Identifier: MIT
--
-- The boss AI: aggro by threat, a player-like moveset (M1 chain, crit, E strike,
-- dash, block, parry, and the Shackles kit), reactions to the player's attacks, and AOE
-- attacks. MobServer spawns bosses and calls Update.
--
-- A boss's Aggression (1 to 10, in MobConfig) sets its temperament. A low one stands its
-- ground and waits for the swing, times its parries to it, trades parries back, evades,
-- and leans on its special attacks. A high one swings in long chains and seldom
-- defends.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MobConfig = require(script.Parent.MobConfig)
local stateManager = require(ReplicatedStorage.modules.stateHandler)
local HitbloxClass = require(ReplicatedStorage.modules.hitboxClass)
local dmgModule = require(ServerScriptService.modules.damageCalculator)
local DownedManager = require(ServerScriptService.modules.DownedManager)
local ParryService = require(ServerScriptService.modules.parryService)
local IchorDrops = require(ServerScriptService.modules.IchorDrops)
local GuardBarService = require(ServerScriptService.modules.GuardBarService)
local BossClaims = require(ServerScriptService.modules.BossClaims)
local PartyService = require(ServerScriptService.modules.PartyService)
local FallTracker = require(ServerScriptService.modules.FallTracker)
local ChronoService = require(ServerScriptService.modules.ChronoService)
local CombatCore = require(ServerScriptService.root.serverFramework.Combat._Shared.CombatCore)
local animationHandler = require(ReplicatedStorage.modules.animationHandler)

local BossAI = {}

local updateRate = 0.1
local moveUpdateRate = 0.3
local aggroLeashTime = 10
local aoeWindup = 1.5
-- Studs from a kill within which party members share its quest credit.
local partyCreditRadius = 150
-- Each fighter past the first adds this share of the boss's base health.
local healthPerFighter = 0.75
-- A boss that stays in water, or this many studs below its home, for strandGrace
-- seconds blinks back home. It cannot swim back up a bank, such as the cliff of
-- Caelis's arena.
local strandGrace = 1.5
local strandDrop = 40
-- Studs from the center of a boss's melee swing to a player's root that it reaches.
local meleeReach = 8
-- Seconds a boss's melee swing can connect.
local meleeActive = 0.15
-- The share of a boss's parry window that opens before the target's hitbox does.
local parryLead = 0.35
-- Seconds after a hold before a patient boss holds its ground again.
local holdCooldown = 3

-- What a boss's Aggression sets. Each field runs from its value at Aggression 1 to its
-- value at 10. A boss that sets a field in MobConfig keeps its own value.
local temperament = {
	ParryChance = { 0.75, 0.1 },
	ParryCooldownTime = { 1.6, 6 },
	-- The chance that a parry the boss lost becomes a trade: it recovers in TradeStun
	-- and parries the next swing at once.
	ParryTradeChance = { 0.85, 0.15 },
	TradeStun = { 0.3, 0.5 },
	-- Seconds a timed parry may open early or late.
	ParryError = { 0.03, 0.15 },
	DashChance = { 0.6, 0.2 },
	DashCooldownTime = { 2, 4 },
	BlockChance = { 0.5, 0.15 },
	-- The chance to stand its ground before attacking, and answer the target's swing.
	Patience = { 0.55, 0 },
	-- The chance to dash back out after a finished M1 chain.
	BackOffChance = { 0.4, 0 },
	-- The chance to open with a crit or an E strike instead of an M1 chain.
	OpenerChance = { 0.35, 0.05 },
	-- The chance to follow a finished M1 chain with a crit or an E strike.
	FinisherChance = { 0.75, 0.3 },
	AOEChance = { 0.7, 0.25 },
	StrafeChance = { 0.75, 0.15 },
	PunishChance = { 0.4, 0.9 },
}
-- How often special attacks come: their cooldowns divide by it, their chances multiply.
local specialRate = { 1.6, 0.7 }
local specialCooldowns = {
	"CritCooldownTime",
	"ECooldownTime",
	"AOECooldown",
	"GohadokenCooldown",
	"GlideCooldown",
	"MessatsuCooldown",
}
local specialChances = { "MessatsuChance" }
-- Hits added to both ends of the M1 chain.
local chainBonus = { -1, 2 }
-- Scales the pause between the hits of an M1 chain.
local hitGapScale = { 1.15, 0.8 }

local function lean(range, t: number): number
	return range[1] + (range[2] - range[1]) * t
end

-- A boss's working config: its MobConfig entry, with phase overrides, and every field
-- that its Aggression sets filled in.
local function temper(profile)
	local cfg = table.clone(profile)
	local t = math.clamp(((profile.Aggression or 5) - 1) / 9, 0, 1)
	for key, range in pairs(temperament) do
		if cfg[key] == nil then
			cfg[key] = lean(range, t)
		end
	end
	cfg.CritCooldownTime = cfg.CritCooldownTime or 6
	cfg.ECooldownTime = cfg.ECooldownTime or 5
	cfg.AOECooldown = cfg.AOECooldown or 8
	local rate = lean(specialRate, t)
	for _, key in ipairs(specialCooldowns) do
		if cfg[key] then
			cfg[key] /= rate
		end
	end
	for _, key in ipairs(specialChances) do
		if cfg[key] then
			cfg[key] = math.min(cfg[key] * rate, 0.95)
		end
	end
	local bonus = math.round(lean(chainBonus, t))
	cfg.M1ChainMin = math.max(1, (profile.M1ChainMin or 2) + bonus)
	cfg.M1ChainMax = math.max(cfg.M1ChainMin, (profile.M1ChainMax or 4) + bonus)
	cfg.M1HitGap = (profile.M1HitGap or 0.45) * lean(hitGapScale, t)
	return cfg
end

local BossAtks = ReplicatedStorage.assets.BossAtks
local parryHighlightTemplate = ReplicatedStorage.assets.FX:WaitForChild("parryHighlight")
local blockVFXTemplate =
	ReplicatedStorage.assets.FX:WaitForChild("blockVFXPart"):WaitForChild("blockVFXAttach")
local AurasFolder = ReplicatedStorage.assets.auras.title

local function getAliveFolder()
	local pm = workspace:FindFirstChild("plrManager")
	return pm and pm:FindFirstChild("alive") or workspace
end

local function isAlive(model)
	return model
		and model.PrimaryPart
		and model:FindFirstChild("Humanoid")
		and model.Humanoid.Health > 0
end

local function isPlayerTargetable(char)
	local af = getAliveFolder()
	return isAlive(char) and af and char:IsDescendantOf(af)
end

local function faceTarget(boss, targetPos)
	local root = boss.Model.PrimaryPart
	if not root then
		return
	end
	local gyro = root:FindFirstChild("MobGyro")
	if not gyro then
		return
	end
	local dir = (targetPos - root.Position) * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.1 then
		return
	end
	gyro.CFrame = CFrame.new(root.Position, root.Position + dir)
end

local function playSound(boss, soundName)
	local arm = boss.Model:FindFirstChild("Right Arm")
	if not arm then
		return
	end
	local sound = arm:FindFirstChild(soundName)
	if not sound then
		return
	end
	local clone = sound:Clone()
	clone.Parent = arm
	clone:Play()
	game.Debris:AddItem(clone, clone.TimeLength + 0.5)
end

local function playBlast(boss)
	local arm = boss.Model:FindFirstChild("Right Arm")
	if not arm then
		return
	end
	local blastName = math.random() < 0.5 and "Blast" or "Blast2"
	local sound = arm:FindFirstChild(blastName)
	if not sound then
		return
	end
	local clone = sound:Clone()
	clone.Parent = arm
	clone:Play()
	game.Debris:AddItem(clone, clone.TimeLength + 0.5)
end

local function loadAnimations(animator, animData)
	local result = {}
	for key, value in pairs(animData) do
		if type(value) == "table" then
			result[key] = {}
			for subKey, id in pairs(value) do
				local anim = Instance.new("Animation")
				anim.AnimationId = id
				result[key][subKey] = animator:LoadAnimation(anim)
				anim:Destroy()
			end
		else
			local anim = Instance.new("Animation")
			anim.AnimationId = value
			result[key] = animator:LoadAnimation(anim)
			anim:Destroy()
		end
	end
	return result
end

-- Starts one of the boss's animations and stops every other one it is playing, so a new
-- move never plays over the last. The others fade out as this one fades in. Takes the
-- arguments of AnimationTrack:Play().
local function playAnim(boss, track, fadeTime, weight, speed)
	if not track then
		return
	end
	local fade = fadeTime or 0.1
	for _, other in ipairs(boss.Animator:GetPlayingAnimationTracks()) do
		if other ~= track then
			other:Stop(fade)
		end
	end
	-- The AnimationPlayed handler in Spawn skips the track started here.
	boss.LastAnim = track
	track:Play(fade, weight or 1, speed or 1)
end

local function recordThreat(boss, player, amount)
	if not boss.ThreatTable then
		boss.ThreatTable = {}
	end
	local name = player.Name
	if not boss.ThreatTable[name] then
		boss.ThreatTable[name] = { Threat = 0, Player = player }
	end
	boss.ThreatTable[name].Threat += amount
end

local function rollAggro(boss, cfg)
	if not boss.ThreatTable then
		return nil
	end
	local candidates = {}
	for _, data in pairs(boss.ThreatTable) do
		local player = data.Player
		if
			player
			and player.Character
			and isPlayerTargetable(player.Character)
			and BossClaims.Allows(boss.Model, player)
		then
			local dist = (player.Character.PrimaryPart.Position - boss.Model.PrimaryPart.Position).Magnitude
			if dist <= cfg.SeekRange then
				table.insert(candidates, { player = player, threat = data.Threat })
			end
		end
	end
	if #candidates == 0 then
		return nil
	end

	local totalWeight = 0
	for _, c in ipairs(candidates) do
		c.weight = c.threat + 100
		totalWeight += c.weight
	end

	local roll = math.random() * totalWeight
	local accumulated = 0
	for _, c in ipairs(candidates) do
		accumulated += c.weight
		if roll <= accumulated then
			return c.player.Character
		end
	end
	return candidates[1].player.Character
end

local function getClosestPlayer(position, seekRange, model)
	local best, bestDist = nil, math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		if char and isPlayerTargetable(char) and BossClaims.Allows(model, player) then
			local dist = (char.PrimaryPart.Position - position).Magnitude
			if dist <= seekRange and dist < bestDist then
				best = char
				bestDist = dist
			end
		end
	end
	return best
end

local function pulseIndicator(indicator, windupTime)
	local elapsed = 0
	while elapsed < windupTime do
		local dt = task.wait(0.1)
		elapsed += dt
		if not indicator.Parent then
			return
		end
		local progress = elapsed / windupTime
		indicator.Transparency = 0.3
			+ 0.5 * math.abs(math.sin(progress * math.pi * (2 + progress * 6)))
	end
end

local function getFloorY(root)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { root.Parent }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local result = workspace:Raycast(root.Position, Vector3.new(0, -20, 0), params)
	if result then
		return result.Position.Y
	end
	return root.Position.Y - root.Size.Y / 2
end

local function flatCFrame(position, forward)
	local f = Vector3.new(forward.X, 0, forward.Z).Unit
	if f.Magnitude < 0.01 then
		f = Vector3.new(0, 0, 1)
	end
	local r = Vector3.new(f.Z, 0, -f.X)
	return CFrame.fromMatrix(position, r, Vector3.new(0, 1, 0), -f)
end

local function xzDist(a, b)
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function aoeCircle(boss, aoeDef, cfg)
	if boss.Animations.AOE and boss.Animations.AOE.Circle then
		playAnim(boss, boss.Animations.AOE.Circle)
	end
	playSound(boss, "Charge")

	local root = boss.Model.PrimaryPart
	local radius = aoeDef.Radius or 20
	local floorY = getFloorY(root)

	local indicator = BossAtks.CircleAttack:Clone()
	indicator.Anchored = true
	indicator.CanCollide = false
	indicator.CanTouch = false
	local src = BossAtks.CircleAttack
	local rot =
		CFrame.fromMatrix(Vector3.zero, src.CFrame.XVector, src.CFrame.YVector, src.CFrame.ZVector)
	indicator.CFrame = CFrame.new(root.Position.X, floorY + 0.1, root.Position.Z) * rot
	indicator.Parent = workspace

	pulseIndicator(indicator, aoeWindup)
	if indicator.Parent then
		indicator:Destroy()
	end
	if not isAlive(boss.Model) then
		return
	end
	playBlast(boss)

	local bossPos = root.Position
	for _, player in ipairs(Players:GetPlayers()) do
		if not BossClaims.Allows(boss.Model, player) then
			continue
		end
		local char = player.Character
		if not isPlayerTargetable(char) then
			continue
		end
		if stateManager.GetState(char, "Dodging") then
			continue
		end
		-- Only the horizontal distance counts, so jumping does not dodge it.
		if xzDist(char.PrimaryPart.Position, bossPos) <= radius then
			dmgModule.CalculateDamage(boss.Model, char, aoeDef.Damage or cfg.Damage, 0)
		end
	end
end

local function aoeLine(boss, aoeDef, target, cfg)
	if boss.Animations.AOE and boss.Animations.AOE.Line then
		playAnim(boss, boss.Animations.AOE.Line)
	end
	playSound(boss, "Charge")

	local root = boss.Model.PrimaryPart
	local targetPos = target.PrimaryPart.Position
	local dir = (targetPos - root.Position) * Vector3.new(1, 0, 1)
	local forward = dir.Magnitude > 0.1 and dir.Unit or root.CFrame.LookVector

	local length = aoeDef.Length or 20
	local width = aoeDef.Width or 6
	local floorY = getFloorY(root)

	local midPoint = Vector3.new(
		root.Position.X + forward.X * (length / 2),
		floorY + 0.1,
		root.Position.Z + forward.Z * (length / 2)
	)

	local indicator = BossAtks.LineAttack:Clone()
	indicator.Anchored = true
	indicator.CanCollide = false
	indicator.CanTouch = false
	indicator.CFrame = flatCFrame(midPoint, forward) * CFrame.Angles(0, math.rad(90), 0)
	indicator.Parent = workspace

	pulseIndicator(indicator, aoeWindup)
	if indicator.Parent then
		indicator:Destroy()
	end
	if not isAlive(boss.Model) then
		return
	end
	playBlast(boss)

	local bossPos = root.Position
	local fwd = Vector3.new(forward.X, 0, forward.Z)
	local right = Vector3.new(forward.Z, 0, -forward.X)

	for _, player in ipairs(Players:GetPlayers()) do
		if not BossClaims.Allows(boss.Model, player) then
			continue
		end
		local char = player.Character
		if not isPlayerTargetable(char) then
			continue
		end
		if stateManager.GetState(char, "Dodging") then
			continue
		end
		-- Only the horizontal distance counts, so jumping does not dodge it.
		local toPlayer = char.PrimaryPart.Position - bossPos
		local toPlayerXZ = Vector3.new(toPlayer.X, 0, toPlayer.Z)
		local along = fwd:Dot(toPlayerXZ)
		local side = math.abs(right:Dot(toPlayerXZ))
		if along >= 0 and along <= length and side <= width / 2 then
			dmgModule.CalculateDamage(boss.Model, char, aoeDef.Damage or cfg.Damage, 0)
		end
	end
end

local function aoeDonut(boss, aoeDef, cfg)
	if boss.Animations.AOE and boss.Animations.AOE.Donut then
		playAnim(boss, boss.Animations.AOE.Donut)
	end
	playSound(boss, "Charge")

	local root = boss.Model.PrimaryPart
	local outerR = 50
	local innerR = 25
	local floorY = getFloorY(root)

	local src = BossAtks.DonutAttack
	local rot =
		CFrame.fromMatrix(Vector3.zero, src.CFrame.XVector, src.CFrame.YVector, src.CFrame.ZVector)

	local indicator = src:Clone()
	indicator.Anchored = true
	indicator.CanCollide = false
	indicator.CanTouch = false
	indicator.CFrame = CFrame.new(root.Position.X, floorY + 0.1, root.Position.Z) * rot
	indicator.Parent = workspace

	pulseIndicator(indicator, aoeWindup)
	if indicator.Parent then
		indicator:Destroy()
	end
	if not isAlive(boss.Model) then
		return
	end
	playBlast(boss)

	local bossPos = root.Position
	for _, player in ipairs(Players:GetPlayers()) do
		if not BossClaims.Allows(boss.Model, player) then
			continue
		end
		local char = player.Character
		if not isPlayerTargetable(char) then
			continue
		end
		if stateManager.GetState(char, "Dodging") then
			continue
		end
		local dist = xzDist(char.PrimaryPart.Position, bossPos)
		if dist > innerR and dist <= outerR then
			dmgModule.CalculateDamage(boss.Model, char, aoeDef.Damage or cfg.Damage, 0)
		end
	end
end

local function aoeCone(boss, aoeDef, target, cfg)
	if boss.Animations.AOE and boss.Animations.AOE.Cone then
		playAnim(boss, boss.Animations.AOE.Cone)
	end
	playSound(boss, "Charge")

	local root = boss.Model.PrimaryPart
	local targetPos = target.PrimaryPart.Position
	local dir = (targetPos - root.Position) * Vector3.new(1, 0, 1)
	local forward = dir.Magnitude > 0.1 and dir.Unit or root.CFrame.LookVector

	local length = aoeDef.Length or 22
	local halfAngle = aoeDef.HalfAngle or 45
	local floorY = getFloorY(root)
	local coneWidth = math.tan(math.rad(halfAngle)) * length * 2
	local midPoint = Vector3.new(
		root.Position.X + forward.X * (length / 2),
		floorY,
		root.Position.Z + forward.Z * (length / 2)
	)

	local indicator = Instance.new("Part")
	indicator.Anchored = true
	indicator.CanCollide = false
	indicator.CanTouch = false
	indicator.Material = Enum.Material.Neon
	indicator.Color = aoeDef.IndicatorColor or Color3.fromRGB(255, 165, 0)
	indicator.Transparency = 0.4
	indicator.CastShadow = false
	indicator.Shape = Enum.PartType.Block
	indicator.Size = Vector3.new(coneWidth, 0.5, length)
	indicator.CFrame = flatCFrame(midPoint, forward)
	indicator.Parent = workspace

	pulseIndicator(indicator, aoeWindup)
	if indicator.Parent then
		indicator:Destroy()
	end
	if not isAlive(boss.Model) then
		return
	end
	playBlast(boss)

	local bossPos = root.Position
	local fwd = Vector3.new(forward.X, 0, forward.Z)

	for _, player in ipairs(Players:GetPlayers()) do
		if not BossClaims.Allows(boss.Model, player) then
			continue
		end
		local char = player.Character
		if not isPlayerTargetable(char) then
			continue
		end
		if stateManager.GetState(char, "Dodging") then
			continue
		end
		local toPlayer = char.PrimaryPart.Position - bossPos
		local toPlayerXZ = Vector3.new(toPlayer.X, 0, toPlayer.Z)
		local dist = toPlayerXZ.Magnitude
		if dist > length then
			continue
		end
		if dist < 0.01 then
			continue
		end
		local dot = fwd:Dot(toPlayerXZ.Unit)
		if dot >= math.cos(math.rad(halfAngle)) then
			dmgModule.CalculateDamage(boss.Model, char, aoeDef.Damage or cfg.Damage, 0)
		end
	end
end

local aoeTypes = { "Circle", "Line", "Donut" }

local function fireAOE(boss, target, cfg)
	boss.AOEIndex = ((boss.AOEIndex or 0) % #aoeTypes) + 1
	local aoeType = aoeTypes[boss.AOEIndex]

	local aoeDef = {}
	if cfg.AOEAttacks then
		for _, def in ipairs(cfg.AOEAttacks) do
			if def.Type == aoeType then
				aoeDef = def
				break
			end
		end
	end
	aoeDef.Type = aoeType

	local ok, err = pcall(function()
		if aoeType == "Circle" then
			aoeCircle(boss, aoeDef, cfg)
		elseif aoeType == "Line" then
			aoeLine(boss, aoeDef, target, cfg)
		elseif aoeType == "Donut" then
			aoeDonut(boss, aoeDef, cfg)
		elseif aoeType == "Cone" then
			aoeCone(boss, aoeDef, target, cfg)
		end
	end)
	if not ok then
		warn(`[BossAI] AOE {aoeType} failed: {err}.`)
	end
end

local function playerIsAttacking(targetChar)
	return stateManager.GetState(targetChar, "M1") or stateManager.GetState(targetChar, "M2")
end

local function playerIsBlocking(targetChar)
	return stateManager.GetState(targetChar, "Blocking") == true
end

local function playerCommittedSwing(targetChar)
	return stateManager.GetState(targetChar, "CantAnything")
		and not stateManager.GetState(targetChar, "Stunned")
		and not stateManager.GetState(targetChar, "Dodging")
end

local function bossLocked(boss)
	return stateManager.GetState(boss.Model, "Stunned")
		or stateManager.GetState(boss.Model, "Parried")
end

local function lungeForward(boss, speed, life)
	local root = boss.Model.PrimaryPart
	local bv = Instance.new("BodyVelocity")
	bv.MaxForce = Vector3.new(25000, 0, 25000)
	bv.Velocity = root.CFrame.LookVector * speed
	bv.Parent = root
	game.Debris:AddItem(bv, life or 0.3)
end

local function resolveHit(boss, targetChar, damage, knockback, breaksGuard)
	if not isAlive(targetChar) then
		return
	end
	local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
	local attackerHRP = boss.Model:FindFirstChild("HumanoidRootPart")
	if not targetHRP or not attackerHRP then
		return
	end

	local player = Players:GetPlayerFromCharacter(targetChar)
	-- A claimed boss leaves everyone outside its group alone.
	if not BossClaims.Allows(boss.Model, player) then
		return
	end

	if stateManager.GetState(targetChar, "Dodging") then
		local sound = ReplicatedStorage.assets.sounds.Dodged:Clone()
		sound.Parent = targetHRP
		sound:Play()
		game.Debris:AddItem(sound, 2)
		return
	end

	if stateManager.GetState(targetChar, "Parrying") then
		local cfg = boss.Cfg
		local trade = math.random() < cfg.ParryTradeChance
		local stun = if trade then cfg.TradeStun else 2
		stateManager.SetStun(boss.Model, true, stun, 2)
		stateManager.SetState(boss.Model, "Parried", true, stun)
		if trade then
			-- A parry trade: the boss parries the next M1 at once. Only a skill or a guard
			-- break gets through.
			boss.TradeUntil = os.clock() + stun + 1.2
		end
		boss.Model.Humanoid.WalkSpeed = 0
		do
			local stunAnimId = boss.Model.Humanoid.RigType == Enum.HumanoidRigType.R6
					and "rbxassetid://10700696839"
				or "rbxassetid://71380271624004"
			local a = Instance.new("Animation")
			a.AnimationId = stunAnimId
			local t = boss.Model.Humanoid:LoadAnimation(a)
			a:Destroy()
			t.Priority = Enum.AnimationPriority.Action4
			playAnim(boss, t)
		end
		pcall(function()
			boss.Model["Right Arm"].parry:Play()
		end)
		local fxFolder = ReplicatedStorage.assets.FX["parry/blocked"]
		local parryFX = fxFolder.parry:Clone()
		local clashFX = fxFolder.Clash:Clone()
		parryFX.Parent = boss.Model:WaitForChild("Torso")
		clashFX.Parent = boss.Model:WaitForChild("Right Arm")
		parryFX.Enabled = true
		clashFX:Emit(30)
		game.Debris:AddItem(parryFX, 0.7)
		game.Debris:AddItem(clashFX, 0.7)
		if player then
			ParryService.ResetParry(player)
			require(ServerScriptService.modules.BlockResolver).OnParrySuccess(targetChar)
			ReplicatedStorage.remotes.replicate:FireClient(player, {
				Type = "Combat",
				Action = "M1",
				Func = "Parry",
				FolderName = (
					targetChar:FindFirstChildOfClass("Tool")
					and targetChar:FindFirstChildOfClass("Tool").Name
				) or "Katana",
			}, boss.Model, targetChar)
		end
		return "parried"
	end

	if stateManager.GetState(targetChar, "Blocking") then
		local BlockResolver = require(ServerScriptService.modules.BlockResolver)
		local verdict = BlockResolver.Resolve({
			attacker = boss.Model,
			target = targetChar,
			attackerHRP = attackerHRP,
			targetHRP = targetHRP,
			guardbreak = breaksGuard,
			attackClass = "M1",
			dmg = damage,
		})

		if verdict.outcome == "GuardBreak" then
			if verdict.broke then
				dmgModule.CalculateDamage(boss.Model, targetChar, verdict.chipDamage, 0)
			else
				dmgModule.CalculateDamage(boss.Model, targetChar, damage, 0)
			end
			boss.BlockPressure = 0
			if player then
				recordThreat(boss, player, damage)
			end
			local h1 = ReplicatedStorage.assets.FX.h1:Clone()
			h1.Parent = targetChar
			game.Debris:AddItem(h1, 0.1)
			return "guardbroken"
		elseif verdict.outcome == "Bypass" then
			dmgModule.CalculateDamage(boss.Model, targetChar, damage, 0)
			boss.BlockPressure = 0
			return "guardbroken"
		else
			-- Successful front block: chip damage, count block pressure.
			dmgModule.CalculateDamage(boss.Model, targetChar, verdict.chipDamage, 0)
			boss.BlockPressure = (boss.BlockPressure or 0) + 1
			local parryE = boss.Model.ToolFolder.Effects.parry:Clone()
			parryE.Parent = targetChar:WaitForChild("Torso")
			parryE.Enabled = true
			game.Debris:AddItem(parryE, 0.7)
			pcall(function()
				boss.Model["Right Arm"].ParryDraw:Play()
			end)
			return "blocked"
		end
	end

	local direction = (targetHRP.Position - attackerHRP.Position).Unit
	local Helper = nil
	pcall(function()
		Helper = require(ServerScriptService.modules.helperModule)
	end)
	if Helper and Helper.ApplyKnockback then
		Helper.ApplyKnockback(targetChar, direction, knockback or 5, 0.2)
	end
	stateManager.SetStun(targetChar, true, 0.5, 2)
	dmgModule.CalculateDamage(boss.Model, targetChar, damage, 0)
	boss.LastSuccessfulHitTime = os.clock()
	local killTag = boss.Model.Humanoid:FindFirstChild("KillTag")
	if killTag and player then
		killTag.Value = player.Name
	end
	if player then
		recordThreat(boss, player, damage)
	end

	local highlight = game.ReplicatedStorage.assets.FX.h1:Clone()
	highlight.Parent = targetChar
	game.Debris:AddItem(highlight, 0.1)

	local s = ReplicatedStorage.assets.sounds.katana.katanaHit:Clone()
	s.Parent = targetChar.Torso
	s:Play()

	local hitFX = ReplicatedStorage.assets.FX.HitFX.Attachment:Clone()
	hitFX.Parent = targetChar:FindFirstChild("Torso")
	game.Debris:AddItem(hitFX, 0.5)

	local hitEff = ReplicatedStorage.assets.FX.BloodHitEff.Attachment:Clone()
	hitEff.Parent = targetChar:FindFirstChild("Torso")
	game.Debris:AddItem(hitEff, 1)
	return "hit"
end

local function defending(targetChar): boolean
	return stateManager.GetState(targetChar, "Parrying")
		or stateManager.GetState(targetChar, "Dodging")
		or stateManager.GetState(targetChar, "Blocking")
end

-- Resolves a hit once the target's parry, dodge, or block has had time to arrive. The
-- target pressed it on a screen one ping behind the server, so it reaches the server
-- after a swing that it beat there.
local function resolveWithGrace(boss, targetChar, damage, knockback, breaksGuard)
	local player = Players:GetPlayerFromCharacter(targetChar)
	if player then
		local deadline = os.clock() + ChronoService.Grace(player)
		while os.clock() < deadline and not defending(targetChar) do
			RunService.Heartbeat:Wait()
		end
	end
	if not isAlive(boss.Model) then
		return nil
	end
	return resolveHit(boss, targetChar, damage, knockback, breaksGuard)
end

-- A melee swing. Each player counts where their own client last put them, which is
-- where they saw themselves step out of reach.
--
-- Return: the first hit's result, once every hit has resolved.
local function meleeWindow(boss, damage, knockback, breaksGuard, weldOffset)
	local root = boss.Model.PrimaryPart
	local offset = weldOffset or CFrame.new(0, -1, -3)
	local struck = {}
	local pending = 0
	local result = nil
	local deadline = os.clock() + meleeActive
	repeat
		if not isAlive(boss.Model) then
			break
		end
		local center = (root.CFrame * offset).Position
		for _, player in ipairs(Players:GetPlayers()) do
			local char = player.Character
			if not char or struck[char] or not isPlayerTargetable(char) then
				continue
			end
			local seen = ChronoService.LatestRoot(char)
			if seen and (seen.Position - center).Magnitude <= meleeReach then
				struck[char] = true
				pending += 1
				task.spawn(function()
					local ok, r =
						pcall(resolveWithGrace, boss, char, damage, knockback, breaksGuard)
					if ok then
						result = result or r
					else
						warn(`[BossAI] A hit on {char.Name} failed: {r}.`)
					end
					pending -= 1
				end)
			end
		end
		RunService.Heartbeat:Wait()
	until os.clock() >= deadline
	while pending > 0 do
		RunService.Heartbeat:Wait()
	end
	return result
end

local function bossCrit(boss, target, cfg)
	if not isAlive(boss.Model) or bossLocked(boss) then
		return
	end
	boss.CritCooldown = os.clock() + cfg.CritCooldownTime

	faceTarget(boss, target.PrimaryPart.Position)
	stateManager.SetState(boss.Model, "CantAnything", true, (cfg.CritWindup or 1.0) + 0.4)

	if boss.Animations.Crit then
		playAnim(boss, boss.Animations.Crit, 0.1)
	end

	-- The same red danger telegraph as the boss heavy attack.
	local dangerFX = ReplicatedStorage.assets.FX.danger:Clone()
	local weld = Instance.new("WeldConstraint", dangerFX)
	dangerFX.Parent = boss.Model
	dangerFX.CFrame = boss.Model.HumanoidRootPart.CFrame * CFrame.new(0, 5, 0)
	weld.Part0 = boss.Model.HumanoidRootPart
	weld.Part1 = dangerFX
	TweenService:Create(
		dangerFX,
		TweenInfo.new(0.5, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
		{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
	):Play()
	game.Debris:AddItem(dangerFX, 1)
	local dangerSound = ReplicatedStorage.assets.sounds:FindFirstChild("DANGER")
	if dangerSound then
		local s = dangerSound:Clone()
		s.Parent = boss.Model.PrimaryPart
		s:Play()
		game.Debris:AddItem(s, 2)
	end

	-- Small forward lunge on startup, like the player M2 (35 studs).
	task.delay(0.3, function()
		if isAlive(boss.Model) and not bossLocked(boss) then
			lungeForward(boss, cfg.CritLungeSpeed or 35, 0.3)
		end
	end)

	task.wait(cfg.CritWindup or 1.0)
	if not isAlive(boss.Model) or bossLocked(boss) then
		return
	end

	-- A crit always breaks the guard.
	meleeWindow(boss, cfg.CritDamage or 16, 8, true)
end

local function bossEStrike(boss, target, cfg)
	if not isAlive(boss.Model) or bossLocked(boss) then
		return
	end
	boss.ECooldown = os.clock() + cfg.ECooldownTime

	faceTarget(boss, target.PrimaryPart.Position)
	stateManager.SetState(boss.Model, "CantAnything", true, (cfg.EWindup or 0.4) + 0.5)

	if boss.Animations.EStrike then
		playAnim(boss, boss.Animations.EStrike, 0.1)
	end
	local sw = boss.Model["Right Arm"]:FindFirstChild("SwordLunge")
	if sw then
		sw:Play()
	end

	task.wait(cfg.EWindup or 0.4)
	if not isAlive(boss.Model) or bossLocked(boss) then
		return
	end

	lungeForward(boss, cfg.ELungeSpeed or 50, 0.3)
	task.wait(0.1)
	meleeWindow(boss, cfg.EDamage or 9, 8, false)
end

-- A dash with i-frames, to one side of the target, or straight away from it when back
-- is true.
local function bossDash(boss, target, cfg, back: boolean?)
	if not isAlive(boss.Model) or bossLocked(boss) then
		return false
	end
	if os.clock() < (boss.DashCooldown or 0) then
		return false
	end

	boss.DashCooldown = os.clock() + cfg.DashCooldownTime
	boss.IsDashing = true

	stateManager.SetState(boss.Model, "Dodging", true, cfg.DashIframeTime or 0.35)

	local root = boss.Model.PrimaryPart
	local toPlayer = (target.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)
	-- 1 is the boss's right, as it faces the target.
	local side = (math.random() < 0.5) and 1 or -1
	local dashDir = if back
		then -toPlayer
		else Vector3.new(-toPlayer.Z * side, 0, toPlayer.X * side)

	local anims = boss.Animations
	local roll = if back
		then anims.DashBack
		elseif side == 1 then anims.DashRight
		else anims.DashLeft
	playAnim(boss, roll or anims.Dash, 0.1)
	if dashDir.Magnitude < 0.1 then
		dashDir = -root.CFrame.LookVector
	end
	dashDir = dashDir.Unit

	local bv = Instance.new("BodyVelocity")
	bv.MaxForce = Vector3.new(25000, 0, 25000)
	bv.Velocity = dashDir * (cfg.DashSpeed or 55)
	bv.Parent = root
	game.Debris:AddItem(bv, cfg.DashIframeTime or 0.35)

	task.delay(cfg.DashIframeTime or 0.35, function()
		boss.IsDashing = false
	end)
	return true
end

local function playAt(part, sound)
	if not sound or not part then
		return
	end
	local clone = sound:Clone()
	clone.Parent = part
	clone:Play()
	game.Debris:AddItem(clone, clone.TimeLength + 0.5)
end

-- Keeps the boss facing and stepping after its target for a while, the way a player can
-- walk through an M1 chain.
local function trackTarget(boss, target, seconds, speed)
	local hum = boss.Model.Humanoid
	local root = boss.Model.PrimaryPart
	hum.WalkSpeed = speed
	local deadline = os.clock() + seconds
	while os.clock() < deadline do
		if not isAlive(boss.Model) or not isAlive(target) or bossLocked(boss) then
			break
		end
		faceTarget(boss, target.PrimaryPart.Position)
		local gap = (target.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)
		if gap.Magnitude > 4 then
			hum:MoveTo(target.PrimaryPart.Position - gap.Unit * 3.5)
		else
			hum:MoveTo(root.Position)
		end
		task.wait(0.05)
	end
end

local function bossM1Chain(boss, target, cfg, hitCount)
	local hits = hitCount or math.random(cfg.M1ChainMin, cfg.M1ChainMax)
	local m1Anims = boss.Animations.M1Chain
	local root = boss.Model.PrimaryPart
	local hum = boss.Model.Humanoid
	-- Past this the target has walked out of the chain, so the boss drops it.
	local dropRange = cfg.AttackRange * 1.5
	local finished = true

	for i = 1, hits do
		if not isAlive(boss.Model) or bossLocked(boss) or not isAlive(target) then
			finished = false
			break
		end
		local dist = (target.PrimaryPart.Position - root.Position).Magnitude
		if dist > dropRange then
			finished = false
			break
		end

		local windup = cfg.M1Windup or 0.41
		faceTarget(boss, target.PrimaryPart.Position)
		stateManager.SetState(boss.Model, "CantAnything", true, windup + 0.1)
		if m1Anims and #m1Anims > 0 then
			local track = m1Anims[((i - 1) % #m1Anims) + 1]
			if track then
				playAnim(boss, track, 0.1)
			end
		end
		local sw = boss.Model["Right Arm"]:FindFirstChild("SwordLunge")
		if sw then
			sw:Play()
		end
		-- A short step in, so the swing still reaches a target that backs off.
		if dist > cfg.AttackRange * 0.6 then
			lungeForward(boss, cfg.M1StepSpeed or 22, 0.15)
		end
		trackTarget(boss, target, windup, cfg.M1WalkSpeed or 10)
		if not isAlive(boss.Model) or bossLocked(boss) then
			finished = false
			break
		end

		-- Last hit of a max chain launches, like player combo 5.
		local knock = if i == hits then 12 else 5
		local res = meleeWindow(boss, cfg.M1Damage or 7, knock, false)
		-- A parry leaves the boss exposed, so drop the chain.
		if res == "parried" then
			finished = false
			break
		end

		trackTarget(boss, target, cfg.M1HitGap, cfg.M1WalkSpeed or 10)
	end

	if isAlive(boss.Model) and not bossLocked(boss) then
		hum.WalkSpeed = cfg.WalkSpeed
	end
	return finished
end

-- Whether the target is off the ground and above the boss, open to an air attack.
local function targetAirborne(boss, target)
	local hum = target:FindFirstChildOfClass("Humanoid")
	if not hum or hum.FloorMaterial ~= Enum.Material.Air then
		return false
	end
	return target.PrimaryPart.Position.Y - boss.Model.PrimaryPart.Position.Y > 2.5
end

local function bossAirStrike(boss, target, cfg)
	boss.AirCooldown = os.clock() + (cfg.AirCooldownTime or 4)
	local hum = boss.Model.Humanoid
	faceTarget(boss, target.PrimaryPart.Position)
	stateManager.SetState(boss.Model, "CantAnything", true, 0.7)
	hum.Jump = true
	task.wait(0.15)
	if not isAlive(boss.Model) or bossLocked(boss) or not isAlive(target) then
		return
	end
	if boss.Animations.Air then
		playAnim(boss, boss.Animations.Air, 0.05)
	end
	local sw = boss.Model["Right Arm"]:FindFirstChild("SwordLunge")
	if sw then
		sw:Play()
	end
	faceTarget(boss, target.PrimaryPart.Position)
	lungeForward(boss, 30, 0.2)
	task.wait(0.2)
	if isAlive(boss.Model) and not bossLocked(boss) then
		meleeWindow(boss, cfg.AirDamage or cfg.M1Damage or 7, 10, false, CFrame.new(0, 1.5, -3))
	end
end

-- An outline flash on the boss: the player's parry tell, and a dull one when the parry
-- is spent.
local function outlineFlash(boss, color, hold, fade)
	local highlight = parryHighlightTemplate:Clone()
	highlight.Adornee = boss.Model
	highlight.OutlineColor = color
	highlight.OutlineTransparency = 0
	highlight.Parent = boss.Model
	task.delay(hold, function()
		if highlight.Parent then
			TweenService:Create(highlight, TweenInfo.new(fade), {
				OutlineTransparency = 1,
				FillTransparency = 1,
			}):Play()
			game.Debris:AddItem(highlight, fade)
		end
	end)
end

local function bossParry(boss, target, cfg, forced)
	if not isAlive(boss.Model) or bossLocked(boss) then
		return false
	end
	if not forced and os.clock() < (boss.ParryCooldown or 0) then
		return false
	end
	boss.ParryCooldown = os.clock() + cfg.ParryCooldownTime
	local window = cfg.ParryWindow or 0.4

	-- Time the window to the target's hitbox, as well as this boss can read it.
	local swing = CombatCore.GetAttack(target)
	if swing and swing.liveAt then
		local opensAt = swing.liveAt - window * parryLead + (math.random() * 2 - 1) * cfg.ParryError
		local early = opensAt - os.clock()
		if early > 0 then
			task.wait(early)
			if not isAlive(boss.Model) or bossLocked(boss) then
				return false
			end
		end
	end

	stateManager.SetState(boss.Model, "Parrying", true, window)
	if boss.Animations.Parry then
		playAnim(boss, boss.Animations.Parry, 0.05)
	end
	playAt(boss.Model.PrimaryPart, ReplicatedStorage.assets.sounds:FindFirstChild("BlockStart"))
	outlineFlash(boss, parryHighlightTemplate.OutlineColor, window, 0.1)
	task.wait(window)
	stateManager.RemoveStates(boss.Model, "Parrying")
	-- The spent tell: the parry is on cooldown, so this is the time to commit.
	outlineFlash(boss, Color3.fromRGB(90, 90, 90), 0.05, 0.4)

	-- A landed parry leaves the attacker stunned. Counter at once, which the player can
	-- parry back.
	if isAlive(target) and not bossLocked(boss) and stateManager.GetState(target, "Stunned") then
		local dist = (target.PrimaryPart.Position - boss.Model.PrimaryPart.Position).Magnitude
		if dist <= cfg.AttackRange + 2 then
			bossM1Chain(boss, target, cfg, math.random(1, 2))
		end
	end
	return true
end

-- A real block: held while the target keeps swinging, with the player's block FX, and
-- dropped to counter. It fills the guard bar like a player's block.
local function bossBlock(boss, target, cfg)
	local model = boss.Model
	if not isAlive(model) or bossLocked(boss) or GuardBarService.IsGuardBroken(model) then
		return
	end
	local hum = model.Humanoid
	stateManager.SetState(model, "Blocking", true, 99)
	local track = boss.Animations.Block
	if track then
		track.Looped = true
		playAnim(boss, track, 0.05)
	end
	local vfx = blockVFXTemplate:Clone()
	vfx.Name = "blockVFXAttach"
	vfx.Parent = model.PrimaryPart
	for _, emitter in ipairs(vfx:GetChildren()) do
		if emitter:IsA("ParticleEmitter") then
			emitter.Enabled = true
		end
	end
	hum.WalkSpeed = 4

	local started = os.clock()
	local minHold = cfg.BlockMin or 0.6
	local maxHold = cfg.BlockMax or 1.8
	while true do
		task.wait(0.1)
		if
			not isAlive(model)
			or not stateManager.GetState(model, "Blocking")
			or stateManager.GetState(model, "Stunned")
			or GuardBarService.IsGuardBroken(model)
		then
			break
		end
		local held = os.clock() - started
		if held >= maxHold then
			break
		end
		if held >= minHold and not (isAlive(target) and playerIsAttacking(target)) then
			break
		end
		if isAlive(target) then
			faceTarget(boss, target.PrimaryPart.Position)
		end
	end

	stateManager.RemoveStates(model, "Blocking")
	if track then
		track:Stop(0.1)
	end
	vfx:Destroy()
	if not isAlive(model) or bossLocked(boss) or not isAlive(target) then
		return
	end
	hum.WalkSpeed = cfg.WalkSpeed
	local dist = (target.PrimaryPart.Position - model.PrimaryPart.Position).Magnitude
	if dist <= cfg.AttackRange + 2 and math.random() < (cfg.BlockCounterChance or 0.6) then
		bossM1Chain(boss, target, cfg, 2)
	end
end

-- The boss's answer to a committed player swing in reach, after a human reaction time.
-- In a parry trade it answers at once.
local function react(boss, target, cfg)
	local trading = os.clock() < (boss.TradeUntil or 0)
	if not trading then
		local low, high = cfg.ReactMin or 0.15, cfg.ReactMax or 0.3
		task.wait(low + math.random() * (high - low))
		if not isAlive(boss.Model) or bossLocked(boss) or not isAlive(target) then
			return
		end
		if not playerIsAttacking(target) and not playerCommittedSwing(target) then
			return
		end
	end

	-- A guard break (player M2) is never blocked or parried, only dodged, so it always
	-- connects when the boss stands its ground. It is also how a player ends a trade.
	local swing = CombatCore.GetAttack(target)
	if (swing and swing.action == "M2") or stateManager.GetState(target, "M2") then
		if math.random() < cfg.DashChance then
			bossDash(boss, target, cfg)
		end
		return
	end
	if trading then
		boss.TradeUntil = 0
		bossParry(boss, target, cfg, true)
		return
	end
	if math.random() < cfg.ParryChance and bossParry(boss, target, cfg) then
		return
	end
	if math.random() < cfg.DashChance and bossDash(boss, target, cfg) then
		return
	end
	if math.random() < cfg.BlockChance then
		bossBlock(boss, target, cfg)
	end
end

-- A patient boss stands its ground in reach for a moment, circling slowly, and answers
-- the first swing the target commits to.
--
-- Return: true when the target swung.
local function holdGround(boss, target, cfg): boolean
	local hum = boss.Model.Humanoid
	local root = boss.Model.PrimaryPart
	local side = if math.random() < 0.5 then 1 else -1
	local deadline = os.clock() + 0.5 + math.random() * 0.7
	hum.WalkSpeed = cfg.WalkSpeed * 0.3
	playAnim(boss, boss.Animations.Walk)
	local answered = false
	while os.clock() < deadline do
		if not isAlive(boss.Model) or bossLocked(boss) or not isAlive(target) then
			break
		end
		local away = (root.Position - target.PrimaryPart.Position) * Vector3.new(1, 0, 1)
		if away.Magnitude > cfg.AttackRange + 3 then
			break
		end
		if playerCommittedSwing(target) then
			answered = true
			hum:MoveTo(root.Position)
			hum.WalkSpeed = cfg.WalkSpeed
			react(boss, target, cfg)
			break
		end
		faceTarget(boss, target.PrimaryPart.Position)
		if away.Magnitude > 0.1 then
			local around = CFrame.Angles(0, math.rad(30) * side, 0):VectorToWorldSpace(away.Unit)
			hum:MoveTo(target.PrimaryPart.Position + around * away.Magnitude)
		end
		task.wait(0.05)
	end
	if isAlive(boss.Model) and not bossLocked(boss) then
		hum.WalkSpeed = cfg.WalkSpeed
	end
	return answered
end

-- A swing that misses from outside the boss's reach is an opening: close in and punish.
local function punishWhiff(boss, target, cfg)
	task.wait(cfg.ReactMin or 0.15)
	if not isAlive(boss.Model) or bossLocked(boss) or not isAlive(target) then
		return
	end
	faceTarget(boss, target.PrimaryPart.Position)
	if boss.Animations.Dash then
		playAnim(boss, boss.Animations.Dash, 0.05)
	end
	lungeForward(boss, cfg.PunishLungeSpeed or 55, 0.25)
	task.wait(0.25)
	bossM1Chain(boss, target, cfg)
end

-- A point on a circle around the target, a little to one side of the boss, while the
-- boss is strafing; nil when it walks straight in.
local function strafePoint(boss, target, cfg, dist)
	local now = os.clock()
	if now >= (boss.StrafeUntil or 0) then
		if now < (boss.NextStrafeRoll or 0) then
			return nil
		end
		boss.NextStrafeRoll = now + 1.5
		if math.random() > cfg.StrafeChance then
			return nil
		end
		boss.StrafeUntil = now + 0.8 + math.random() * 0.8
		boss.StrafeDir = if math.random() < 0.5 then 1 else -1
	end
	local center = target.PrimaryPart.Position
	local away = (boss.Model.PrimaryPart.Position - center) * Vector3.new(1, 0, 1)
	if away.Magnitude < 0.1 then
		return nil
	end
	local radius = math.max(cfg.AttackRange + 2, dist - 1.5)
	local turned = CFrame.Angles(0, math.rad(40) * boss.StrafeDir, 0):VectorToWorldSpace(away.Unit)
	return center + turned * radius
end

-- A boss's guard bar drains back down once it stops blocking hits, like a player's.
local function regenGuard(boss)
	local model = boss.Model
	local bar = model:GetAttribute("GuardBar") or 0
	if bar <= 0 or GuardBarService.IsGuardBroken(model) then
		return
	end
	if os.clock() - (boss.LastGuardFill or 0) < 3 then
		return
	end
	model:SetAttribute("GuardBar", math.max(0, bar - 8 * updateRate))
end

-- Moves the boss into its next phase when its health falls far enough: new numbers, an
-- aura, and a roar that throws back everyone close.
local function checkPhase(boss)
	local phases = MobConfig.Mobs[boss.Name].Phases
	if not phases then
		return
	end
	local hum = boss.Model.Humanoid
	local nextPhase = phases[(boss.PhaseIndex or 0) + 1]
	if not nextPhase or hum.Health / hum.MaxHealth > nextPhase.At then
		return
	end
	boss.PhaseIndex = (boss.PhaseIndex or 0) + 1
	local merged = table.clone(boss.Profile)
	for key, value in pairs(nextPhase.Overrides) do
		merged[key] = value
	end
	boss.Profile = merged
	boss.Cfg = temper(merged)
	hum.WalkSpeed = merged.WalkSpeed

	local aura = nextPhase.Aura and AurasFolder:FindFirstChild(nextPhase.Aura)
	if aura then
		for _, partFolder in ipairs(aura:GetChildren()) do
			local part = boss.Model:FindFirstChild(partFolder.Name)
			if part then
				for _, effect in ipairs(partFolder:GetChildren()) do
					effect:Clone().Parent = part
				end
			end
		end
	end
	stateManager.SetState(boss.Model, "CantAnything", true, 1)
	playAt(boss.Model.PrimaryPart, ReplicatedStorage.assets.sounds:FindFirstChild("DANGER"))
	local root = boss.Model.PrimaryPart
	for _, player in ipairs(Players:GetPlayers()) do
		if not BossClaims.Allows(boss.Model, player) then
			continue
		end
		local char = player.Character
		local charRoot = char and char:FindFirstChild("HumanoidRootPart")
		if charRoot and (charRoot.Position - root.Position).Magnitude <= 14 then
			local away = (charRoot.Position - root.Position) * Vector3.new(1, 0, 1)
			if away.Magnitude > 0.1 then
				require(ServerScriptService.modules.helperModule).ApplyKnockback(
					char,
					away.Unit,
					40,
					0.25
				)
			end
		end
	end
	if boss.OnPhase then
		task.spawn(boss.OnPhase, nextPhase)
	end
end

-- The Shackles kit, for a boss with Kit = "Shackles": the Oni's own Gohadoken, Asura
-- Glide, and Messatsu, cast the way SkillFunctions casts them for a player.

local function kitSound(boss, sound)
	local root = boss.Model.PrimaryPart
	if not sound or not root then
		return
	end
	local clone = sound:Clone()
	clone.Parent = root
	clone:Play()
	game.Debris:AddItem(clone, clone.TimeLength + 0.5)
end

local function kitGlow(boss, armName)
	local arm = boss.Model:FindFirstChild(armName)
	local gripName = if armName == "Left Arm" then "LeftGripAttachment" else "RightGripAttachment"
	local attachment = arm and arm:FindFirstChild(gripName)
	local glow = ReplicatedStorage.Magic.PurpleGlow.Glow:Clone()
	glow.Parent = arm
	if attachment then
		glow.Position = attachment.Position
	end
	return glow
end

local function launchFireball(boss, target, cfg)
	local root = boss.Model.PrimaryPart
	faceTarget(boss, target.PrimaryPart.Position)
	local aim = (target.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)
	if aim.Magnitude < 0.1 then
		aim = root.CFrame.LookVector
	end
	aim = aim.Unit

	local fireball = ReplicatedStorage.Magic.Fireball:Clone()
	fireball.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
		* CFrame.Angles(0, math.rad(90), 0)
	fireball.Parent = workspace
	fireball.BodyVelocity.Velocity = aim * (cfg.GohadokenSpeed or 75)
	game.Debris:AddItem(fireball, 3)

	local hitbox, success = HitbloxClass.new({
		SizeOrPart = 8,
		SpatialOption = "InRadius",
		DebounceTime = 1,
		Debug = false,
		Blacklist = { boss.Model },
	})
	if not success or not hitbox then
		return
	end
	hitbox:WeldTo(fireball)
	local spent = false
	hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, hit in pairs(hitCharsTable) do
			if spent or not isAlive(hit) or not Players:GetPlayerFromCharacter(hit) then
				continue
			end
			spent = true
			task.spawn(function()
				local result = resolveWithGrace(boss, hit, cfg.GohadokenDamage or 14, 25, false)
				if result == "hit" then
					kitSound(boss, ReplicatedStorage.assets.sounds.magic.Explosion)
				end
			end)
			hitbox:Destroy()
			fireball:Destroy()
			return
		end
	end)
	hitbox:Start()
	task.delay(3, function()
		if not spent then
			hitbox:Destroy()
		end
	end)
end

local function bossGohadoken(boss, target, cfg)
	boss.GohadokenCooldown = os.clock() + (cfg.GohadokenCooldown or 6)
	faceTarget(boss, target.PrimaryPart.Position)
	stateManager.SetState(boss.Model, "CantAnything", true, 0.85)
	if boss.Animations.Gohadoken then
		playAnim(boss, boss.Animations.Gohadoken, 0.1)
	end
	kitSound(boss, ReplicatedStorage.assets.sounds.magic.Fire)
	local glow = kitGlow(boss, "Right Arm")

	task.wait(0.75)
	glow:Destroy()
	for shot = 1, cfg.GohadokenVolley or 1 do
		if shot > 1 then
			stateManager.SetState(boss.Model, "CantAnything", true, 0.45)
			if boss.Animations.Gohadoken then
				playAnim(boss, boss.Animations.Gohadoken, 0.05, 1, 2)
			end
			task.wait(0.35)
		end
		if not isAlive(boss.Model) or bossLocked(boss) or not isAlive(target) then
			return
		end
		launchFireball(boss, target, cfg)
	end
end

local function bossAsuraGlide(boss, target, cfg)
	boss.GlideCooldown = os.clock() + (cfg.GlideCooldown or 2.5)
	local root = boss.Model.PrimaryPart
	faceTarget(boss, target.PrimaryPart.Position)
	stateManager.SetState(boss.Model, "Dodging", true, 0.3)
	stateManager.SetState(boss.Model, "CantAnything", true, 0.4)
	kitSound(boss, ReplicatedStorage.assets.sounds.OniDash)
	if boss.Animations.Dash then
		playAnim(boss, boss.Animations.Dash, 0.05)
	end
	local toward = (target.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)
	local direction = if toward.Magnitude > 0.1 then toward.Unit else root.CFrame.LookVector
	local bv = Instance.new("BodyVelocity")
	bv.MaxForce = Vector3.new(80000, 0, 80000)
	bv.Velocity = direction * (cfg.GlideSpeed or 60)
	bv.Parent = root
	game.Debris:AddItem(bv, 0.4)
	task.wait(0.4)
end

-- The grab: two seconds of blows on a held victim, then a throw. Only a dodge escapes it.
local function messatsuGrab(boss, victim, cfg)
	local root = boss.Model.PrimaryPart
	local victimRoot = victim:FindFirstChild("HumanoidRootPart")
	local victimHum = victim:FindFirstChildOfClass("Humanoid")
	if not victimRoot or not victimHum then
		return
	end

	for _, mover in ipairs(root:GetChildren()) do
		if mover:IsA("BodyVelocity") then
			mover:Destroy()
		end
	end
	local shield = Instance.new("ForceField")
	shield.Visible = false
	shield.Parent = boss.Model
	game.Debris:AddItem(shield, 2)

	victimHum.AutoRotate = false
	for _, part in ipairs(victim:GetChildren()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	FallTracker.Reset(victim)
	victimRoot.CFrame = root.CFrame
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = victimRoot
	weld.Parent = boss.Model

	stateManager.SetStun(victim, true, 2)
	stateManager.SetState(victim, "CantAnything", true, 2)
	if boss.Animations.MessatsuGrab then
		playAnim(boss, boss.Animations.MessatsuGrab, 0.05)
	end
	animationHandler.LoadAnim(victim, "UltHitDefender", "rbxassetid://73915210544765", nil, false)
	local glow = kitGlow(boss, "Left Arm")
	game.Debris:AddItem(glow, 2.15)
	kitSound(boss, ReplicatedStorage.assets.sounds.PunchHit)

	task.wait(2)
	weld:Destroy()
	for _, part in ipairs(victim:GetChildren()) do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.CanCollide = true
		end
	end
	victimHum.AutoRotate = true
	if not isAlive(victim) then
		return
	end
	local damage = cfg.MessatsuDamage or 40
	dmgModule.CalculateDamage(boss.Model, victim, damage, 0, true, "Skill")
	kitSound(boss, ReplicatedStorage.assets.sounds.DeadSound)
	local player = Players:GetPlayerFromCharacter(victim)
	if player then
		recordThreat(boss, player, damage)
	end
	require(ServerScriptService.modules.ragdollManager).Ragdoll(victim, 1.5)
	local throw = Instance.new("BodyVelocity")
	throw.MaxForce = Vector3.new(25000, 0, 25000)
	throw.Velocity = root.CFrame.LookVector * 60
	throw.Parent = victimRoot
	game.Debris:AddItem(throw, 0.3)
end

local function bossMessatsu(boss, target, cfg)
	boss.MessatsuCooldown = os.clock() + (cfg.MessatsuCooldown or 20)
	local root = boss.Model.PrimaryPart
	local windup = cfg.MessatsuWindup or 1.5
	faceTarget(boss, target.PrimaryPart.Position)
	stateManager.SetState(boss.Model, "CantAnything", true, windup + 0.7)
	if boss.Animations.MessatsuWindup then
		playAnim(boss, boss.Animations.MessatsuWindup, 0.1)
	end

	local dangerFX = ReplicatedStorage.assets.FX.danger:Clone()
	local dangerWeld = Instance.new("WeldConstraint")
	dangerWeld.Parent = dangerFX
	dangerFX.Parent = boss.Model
	dangerFX.CFrame = root.CFrame * CFrame.new(0, 5, 0)
	dangerWeld.Part0 = root
	dangerWeld.Part1 = dangerFX
	TweenService:Create(
		dangerFX,
		TweenInfo.new(0.5, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
		{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
	):Play()
	game.Debris:AddItem(dangerFX, 1.5)
	kitSound(boss, ReplicatedStorage.assets.sounds:FindFirstChild("DANGER"))

	task.wait(windup)
	if not isAlive(boss.Model) or bossLocked(boss) or not isAlive(target) then
		return
	end
	faceTarget(boss, target.PrimaryPart.Position)
	kitSound(boss, ReplicatedStorage.assets.sounds.OniDash)
	if boss.Animations.MessatsuDash then
		playAnim(boss, boss.Animations.MessatsuDash, 0.05)
	end
	lungeForward(boss, 45, 0.4)

	local hitbox, success = HitbloxClass.new({
		SizeOrPart = Vector3.new(6, 6, 6),
		SpatialOption = "InBox",
		DebounceTime = 0.5,
		Blacklist = { boss.Model },
	})
	if not success or not hitbox then
		return
	end
	hitbox:WeldTo(root, CFrame.new(1, -1, -4))
	local victim = nil
	local dodged = {}
	hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, hit in pairs(hitCharsTable) do
			if victim or dodged[hit] then
				continue
			end
			local hitPlayer = Players:GetPlayerFromCharacter(hit)
			if
				not isAlive(hit)
				or not hitPlayer
				or not BossClaims.Allows(boss.Model, hitPlayer)
			then
				continue
			end
			if stateManager.GetState(hit, "Dodging") then
				dodged[hit] = true
				kitSound(boss, ReplicatedStorage.assets.sounds.Dodged)
				continue
			end
			victim = hit
		end
	end)
	hitbox:Start()
	task.wait(0.45)
	hitbox:Destroy()
	if victim and isAlive(boss.Model) and not bossLocked(boss) then
		stateManager.SetState(boss.Model, "CantAnything", true, 2.4)
		messatsuGrab(boss, victim, cfg)
	end
end

-- Casts one Shackles move if the moment calls for one, and says whether it did.
local function shacklesTurn(boss, target, cfg, dist)
	local now = os.clock()
	if dist > cfg.AttackRange + 2 then
		if
			dist >= 14
			and dist <= (cfg.GohadokenRange or 60)
			and now >= (boss.GohadokenCooldown or 0)
		then
			bossGohadoken(boss, target, cfg)
			return true
		end
		if dist <= (cfg.GlideRange or 32) and now >= (boss.GlideCooldown or 0) then
			bossAsuraGlide(boss, target, cfg)
			return true
		end
		return false
	end
	if now >= (boss.MessatsuCooldown or 0) and math.random() < (cfg.MessatsuChance or 0.3) then
		bossMessatsu(boss, target, cfg)
		return true
	end
	return false
end

-- Whether a player-like boss out of melee reach has a ranged move ready. Without one it
-- walks in.
local function rangedReady(boss, cfg, dist)
	local now = os.clock()
	if dist <= (cfg.ERange or 28) and now >= (boss.ECooldown or 0) then
		return true
	end
	if cfg.Kit ~= "Shackles" then
		return false
	end
	local fireball = dist >= 14
		and dist <= (cfg.GohadokenRange or 60)
		and now >= (boss.GohadokenCooldown or 0)
	local glide = dist <= (cfg.GlideRange or 32) and now >= (boss.GlideCooldown or 0)
	return fireball or glide
end

-- A crit or an E strike, whichever is ready, or either at random when both are.
--
-- Return: whether the boss used one.
local function special(boss, target, cfg): boolean
	local now = os.clock()
	local crit = now >= (boss.CritCooldown or 0)
	local strike = now >= (boss.ECooldown or 0)
	if crit and (not strike or math.random() < 0.5) then
		bossCrit(boss, target, cfg)
	elseif strike then
		bossEStrike(boss, target, cfg)
	else
		return false
	end
	return true
end

local function handlePlayerLikeAttack(boss, target, cfg)
	boss.IsAttacking = true
	boss.AttackCycle = (boss.AttackCycle or 0) + 1

	local root = boss.Model.PrimaryPart
	local dist = (target.PrimaryPart.Position - root.Position).Magnitude

	if
		cfg.Animations.Air
		and os.clock() >= (boss.AirCooldown or 0)
		and targetAirborne(boss, target)
		and dist <= cfg.AttackRange + 3
	then
		bossAirStrike(boss, target, cfg)
		boss.IsAttacking = false
		return
	end

	if cfg.Kit == "Shackles" and shacklesTurn(boss, target, cfg, dist) then
		boss.IsAttacking = false
		return
	end

	if
		(boss.BlockPressure or 0) >= (cfg.BlockPressureMax or 3)
		and os.clock() >= (boss.CritCooldown or 0)
		and dist <= (cfg.AttackRange + 4)
	then
		bossCrit(boss, target, cfg)
		boss.IsAttacking = false
		return
	end

	if dist > cfg.AttackRange + 2 then
		if dist <= (cfg.ERange or 28) and os.clock() >= (boss.ECooldown or 0) then
			bossEStrike(boss, target, cfg)
		end
		-- Otherwise the movement in Update walks the boss in this tick.
		boss.IsAttacking = false
		return
	end

	if
		cfg.AOEAttacks
		and os.clock() >= (boss.NextAOETime or 0)
		and math.random() < cfg.AOEChance
	then
		boss.NextAOETime = os.clock() + cfg.AOECooldown
		fireAOE(boss, target, cfg)
		task.wait(0.3)
		boss.IsAttacking = false
		return
	end

	-- After a hold the next tick decides again, whether the target swung or not.
	if math.random() < cfg.Patience and os.clock() >= (boss.NextHold or 0) then
		boss.NextHold = os.clock() + holdCooldown
		holdGround(boss, target, cfg)
		boss.IsAttacking = false
		return
	end

	if math.random() < cfg.OpenerChance and special(boss, target, cfg) then
		boss.IsAttacking = false
		return
	end

	local completed = bossM1Chain(boss, target, cfg)
	if completed and isAlive(boss.Model) and not bossLocked(boss) then
		local d2 = (target.PrimaryPart.Position - root.Position).Magnitude
		if d2 <= cfg.AttackRange + 3 and math.random() < cfg.FinisherChance then
			special(boss, target, cfg)
		end
		if isAlive(boss.Model) and not bossLocked(boss) and math.random() < cfg.BackOffChance then
			bossDash(boss, target, cfg, true)
		end
	end

	local threshold = math.random(cfg.AggroRotationMin or 2, cfg.AggroRotationMax or 3)
	if boss.AttackCycle >= threshold then
		boss.AttackCycle = 0
		local newTarget = rollAggro(boss, cfg)
		if newTarget then
			boss.CurrentTarget = newTarget
		end
	end

	boss.IsAttacking = false
end

local function fireHitbox(boss, damage, isHeavy)
	local cfg = MobConfig.Mobs[boss.Name]
	local dmgAmount = isHeavy and (cfg.HeavyDamage or damage * 2) or damage

	local hitbox, success = HitbloxClass.new({
		SizeOrPart = 8,
		Debug = false,
		DebounceTime = 0.5,
		Blacklist = { boss.Model },
	})

	hitbox:WeldTo(boss.Model.PrimaryPart, CFrame.new(0, -1, -3))

	if not success or not hitbox then
		return
	end

	hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, hit in pairs(hitCharsTable) do
			if not isAlive(boss.Model) then
				break
			end

			local hyperarmor = boss.Model:FindFirstChild("Values")
				and boss.Model.Values:FindFirstChild("Hyperarmor")
				and boss.Model.Values.Hyperarmor.Value

			if stateManager.GetState(boss.Model, "Stunned") and not isHeavy and not hyperarmor then
				hitbox:Destroy()
				return
			end

			if not hit or not isAlive(hit) then
				continue
			end
			if hit.Humanoid == boss.Model.Humanoid then
				continue
			end

			local isParrying = stateManager.GetState(hit, "Parrying")
			local isBlocking = stateManager.GetState(hit, "Blocking")
			local isDodging = stateManager.GetState(hit, "Dodging")
			local player = Players:GetPlayerFromCharacter(hit)

			if isParrying then
				stateManager.SetStun(boss.Model, true, 2, 2)
				stateManager.SetState(boss.Model, "Parried", true, 2)

				local stunAnimId = boss.Model.Humanoid.RigType == Enum.HumanoidRigType.R6
						and "rbxassetid://10700696839"
					or "rbxassetid://71380271624004"
				local stunAnim = Instance.new("Animation")
				stunAnim.AnimationId = stunAnimId
				local track = boss.Model.Humanoid:LoadAnimation(stunAnim)
				track.Priority = Enum.AnimationPriority.Action4
				playAnim(boss, track)

				boss.Model["Right Arm"].parry:Play()

				local fxFolder = ReplicatedStorage.assets.FX["parry/blocked"]
				local parryFX = fxFolder.parry:Clone()
				local clashFX = fxFolder.Clash:Clone()
				parryFX.Parent = boss.Model:WaitForChild("Torso")
				clashFX.Parent = boss.Model:WaitForChild("Right Arm")
				parryFX.Enabled = true
				clashFX:Emit(30)
				game.Debris:AddItem(parryFX, 0.7)
				game.Debris:AddItem(clashFX, 0.7)

				boss.Model.Humanoid.WalkSpeed = 0
				if player then
					ParryService.ResetParry(player)
					ReplicatedStorage.remotes.replicate:FireClient(player, {
						Type = "Combat",
						Action = "M1",
						Func = "Parry",
						FolderName = (
							hit:FindFirstChildOfClass("Tool")
							and hit:FindFirstChildOfClass("Tool").Name
						) or "Katana",
					}, boss.Model, hit)
				end
				hitbox:Destroy()
				return
			elseif isBlocking then
				if isHeavy then
					boss.LastSuccessfulHitTime = os.clock()
					if player then
						recordThreat(boss, player, dmgAmount)
					end
					dmgModule.CalculateDamage(boss.Model, hit, dmgAmount, 0)
				else
					dmgModule.CalculateDamage(boss.Model, hit, dmgAmount / 2, 0)
				end
				local parryE = boss.Model.ToolFolder.Effects.parry:Clone()
				parryE.Parent = hit:WaitForChild("Torso")
				parryE.Enabled = true
				game.Debris:AddItem(parryE, 0.7)
				boss.Model["Right Arm"].ParryDraw:Play()
			elseif isDodging then
				local sound = boss.Model.ToolFolder.Dodged:Clone()
				sound.Parent = hit.HumanoidRootPart
				sound:Play()
				game.Debris:AddItem(sound, 1)
			else
				boss.LastSuccessfulHitTime = os.clock()
				local killTag = boss.Model.Humanoid:FindFirstChild("KillTag")
				if killTag and player then
					killTag.Value = player.Name
				end
				if player then
					recordThreat(boss, player, dmgAmount)
				end
				dmgModule.CalculateDamage(boss.Model, hit, dmgAmount, 0)
				stateManager.SetStun(hit, true, 0.5, 2)
				local hitAnimId = "rbxassetid://96311777205911"
				local reactionAnim = Instance.new("Animation")
				reactionAnim.AnimationId = hitAnimId
				local track = hit.Humanoid:LoadAnimation(reactionAnim)
				track.Priority = Enum.AnimationPriority.Action4
				track:Play()
				task.delay(0.4, function()
					track:Stop(0.1)
				end)
			end
		end
	end)

	hitbox:Start()
	task.wait(0.15)
	hitbox:Destroy()
end

local function handleBossAttack(boss, target, cfg)
	boss.IsAttacking = true
	boss.AttackCycle = (boss.AttackCycle or 0) + 1

	faceTarget(boss, target.PrimaryPart.Position)

	local useAOE = cfg.AOEAttacks ~= nil and boss.AttackCycle % 3 == 0

	if useAOE then
		fireAOE(boss, target, cfg)
		task.wait(0.3)
	else
		local attackAnims = boss.Animations.Attack
		local idx
		if cfg.AttackSequence == "LIST" then
			boss.AttackIndex = (boss.AttackIndex or 0) % #attackAnims + 1
			idx = boss.AttackIndex
		else
			idx = math.random(1, #attackAnims)
		end

		local attackAnim = attackAnims[idx]
		if attackAnim then
			playAnim(boss, attackAnim)
		end

		local attackSound = boss.Model["Right Arm"]:FindFirstChild("SwordLunge")
		if attackSound then
			attackSound:Play()
		end

		task.wait(cfg.WindupTime)
		if not isAlive(boss.Model) then
			boss.IsAttacking = false
			return
		end

		local isHeavy = math.random() < (cfg.HeavyAttackChance or 0)

		if isHeavy then
			local dangerFX = ReplicatedStorage.assets.FX.danger:Clone()
			local weld = Instance.new("WeldConstraint", dangerFX)
			dangerFX.Parent = boss.Model
			dangerFX.CFrame = boss.Model.HumanoidRootPart.CFrame * CFrame.new(0, 5, 0)
			weld.Part0 = boss.Model.HumanoidRootPart
			weld.Part1 = dangerFX
			TweenService:Create(
				dangerFX,
				TweenInfo.new(0.5, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
				{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
			):Play()
			game.Debris:AddItem(dangerFX, 1)

			local dangerSound = ReplicatedStorage.assets.sounds:FindFirstChild("DANGER")
			if dangerSound then
				local s = dangerSound:Clone()
				s.Parent = boss.Model.PrimaryPart
				s:Play()
				game.Debris:AddItem(s, 2)
			end

			task.wait(cfg.HeavyWindupTime)
			if not isAlive(boss.Model) then
				boss.IsAttacking = false
				return
			end
			fireHitbox(boss, cfg.Damage, true)
		else
			fireHitbox(boss, cfg.Damage, false)
		end
	end

	local threshold = math.random(cfg.AggroRotationMin or 2, cfg.AggroRotationMax or 3)
	if boss.AttackCycle >= threshold then
		boss.AttackCycle = 0
		local newTarget = rollAggro(boss, cfg)
		if newTarget then
			boss.CurrentTarget = newTarget
		end
	end

	boss.IsAttacking = false
end

local function dispatchAttack(boss, target, cfg)
	if cfg.PlayerLike then
		handlePlayerLikeAttack(boss, target, cfg)
	else
		handleBossAttack(boss, target, cfg)
	end
end

local function onBossDeath(boss, cfg)
	for _, track in ipairs(boss.Model.Humanoid:GetPlayingAnimationTracks()) do
		track:Stop()
	end

	local bv = Instance.new("BodyVelocity", boss.Model.PrimaryPart)
	bv.MaxForce = Vector3.new(25000, 0, 25000)
	bv.Velocity = boss.Model.PrimaryPart.CFrame.LookVector * -15
	game.Debris:AddItem(bv, 0.1)

	local ragdollManager = require(ServerScriptService.modules.ragdollManager)
	ragdollManager.Ragdoll(boss.Model, 15)

	local topName, topDmg = nil, 0
	if boss.ThreatTable then
		for name, data in pairs(boss.ThreatTable) do
			if data.Threat > topDmg then
				topName = name
				topDmg = data.Threat
			end
		end
	end

	if topName and boss.ThreatTable[topName] then
		local topPlayer = boss.ThreatTable[topName].Player
		if topPlayer and topPlayer.Character then
			local hum = topPlayer.Character:FindFirstChild("Humanoid")
			if hum then
				hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * 0.3)
			end
			local dm = _G.DataManager
			if dm and cfg.XPWeapon and cfg.XPAmount then
				dm.AddWeaponXP(topPlayer, cfg.XPWeapon, cfg.XPAmount)
			end
			local qm = _G.QuestManager
			if qm and cfg.QuestId then
				qm.IncrementProgress(topPlayer, cfg.QuestId, 1)
			end
			-- Kill steps of quests, such as heartwood from Wood Golems (StepEvents "Kill:<mob>").
			if qm then
				qm.Signal(topPlayer, "Kill:" .. boss.Name)
				-- Party members close by get the quest credit too.
				local deathAt = boss.Model.PrimaryPart.Position
				for _, ally in
					ipairs(PartyService.MembersNear(topPlayer, deathAt, partyCreditRadius))
				do
					if cfg.QuestId then
						qm.IncrementProgress(ally, cfg.QuestId, 1)
					end
					qm.Signal(ally, "Kill:" .. boss.Name)
				end
			end
			if cfg.ItemDrop and math.random() <= (cfg.ItemDropChance or 0) then
				local irm = _G.ItemRewardManager
				if irm then
					irm.GiveReward(topPlayer, cfg.ItemDrop)
				end
			end
			IchorDrops.Grant(
				topPlayer,
				cfg,
				boss.Model.PrimaryPart and boss.Model.PrimaryPart.Position
			)
		end
	end

	boss.Dead = true

	task.wait(8)
	if boss.Model and boss.Model.Parent then
		boss.Model:Destroy()
	end

	task.wait(math.max(0, cfg.RespawnTime - 8))
	if boss.Respawn then
		boss:Respawn()
	end
end

-- BossAI.IsEngaged() - check if a boss has a target
-- @boss: the boss object from Spawn
--
-- Return: true while the boss has a target or attacks.
function BossAI.IsEngaged(boss): boolean
	return boss.CurrentTarget ~= nil or boss.IsAttacking == true
end

-- BossAI.Despawn() - remove a living boss without a death
-- @boss: the boss object from Spawn
--
-- Gives no rewards and never calls Respawn. MobServer uses it to swap the mobs of a
-- spawner when the period changes.
--
-- Return: nothing.
function BossAI.Despawn(boss)
	if boss.Dead then
		return
	end
	boss.Dead = true
	local model = boss.Model
	if model and model.Parent then
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Anchored = true
			end
		end
		task.delay(0.5, function()
			if model.Parent then
				model:Destroy()
			end
		end)
	end
end

-- BossAI.FitHealth() - size a boss's health for the group that fights it
-- @boss: the boss object from Spawn
-- @fighters: how many players fight it. The count only grows, so a fighter who falls
--            or leaves takes no health away.
--
-- Each fighter past the first adds healthPerFighter of boss.BaseHealth. The boss keeps
-- its share of health, so a fight under way stays as far along.
--
-- Return: nothing.
function BossAI.FitHealth(boss, fighters: number)
	boss.Fighters = math.max(boss.Fighters, fighters)
	local hum = boss.Model:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local share = hum.Health / hum.MaxHealth
	hum.MaxHealth = boss.BaseHealth * (1 + healthPerFighter * (boss.Fighters - 1))
	hum.Health = hum.MaxHealth * share
end

-- Whether the terrain cell at a point holds water.
local function inWater(position: Vector3): boolean
	local cell = Vector3.new(
		math.floor(position.X / 4) * 4,
		math.floor(position.Y / 4) * 4,
		math.floor(position.Z / 4) * 4
	)
	local materials, occupancies =
		workspace.Terrain:ReadVoxels(Region3.new(cell, cell + Vector3.new(4, 4, 4)), 4)
	return materials[1][1][1] == Enum.Material.Water and occupancies[1][1][1] > 0
end

local function stranded(boss): boolean
	local root = boss.Model.PrimaryPart
	return boss.Model.Humanoid:GetState() == Enum.HumanoidStateType.Swimming
		or inWater(root.Position - Vector3.new(0, 1.5, 0))
		or root.Position.Y < boss.SpawnCFrame.Position.Y - strandDrop
end

-- The spawn puff, from a still part, so it stays where the boss left.
local function puff(position: Vector3)
	local template = ReplicatedStorage.assets.FX:FindFirstChild("NPCSpawnParticle")
	if not template then
		return
	end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(1, 1, 1)
	holder.CFrame = CFrame.new(position)
	holder.Parent = workspace
	local emitter = template.Main.partic:Clone()
	emitter.Parent = holder
	emitter:Emit(20)
	game.Debris:AddItem(holder, 4)
end

-- Sends a stranded boss back to where it spawned, facing its target.
local function blinkHome(boss)
	local model = boss.Model
	local root = model.PrimaryPart
	local home = boss.SpawnCFrame.Position
	local target = boss.CurrentTarget and boss.CurrentTarget.PrimaryPart
	local look = if target then target.Position - home else boss.SpawnCFrame.LookVector
	look *= Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		look = Vector3.new(0, 0, -1)
	end

	puff(root.Position)
	FallTracker.Reset(model)
	model.Humanoid:MoveTo(home)
	model:PivotTo(CFrame.lookAt(home, home + look))
	root.AssemblyLinearVelocity = Vector3.zero
	faceTarget(boss, home + look)
	puff(home)
	kitSound(boss, ReplicatedStorage.assets.sounds.OniDash)
end

-- BossAI.Update() - run one AI tick for a boss
-- @boss: the boss object from Spawn
--
-- MobServer calls this every frame. The boss acts at most every updateRate seconds.
--
-- Return: nothing.
function BossAI.Update(boss)
	if not isAlive(boss.Model) then
		return
	end
	if boss.Dead then
		return
	end
	if os.clock() - (boss.LastUpdate or 0) < updateRate then
		return
	end
	boss.LastUpdate = os.clock()

	checkPhase(boss)
	regenGuard(boss)
	local cfg = boss.Cfg
	local root = boss.Model.PrimaryPart

	if stateManager.GetState(boss.Model, "Stunned") then
		boss.Model.Humanoid:MoveTo(root.Position)
		if boss.Animations.Walk.IsPlaying then
			boss.Animations.Walk:Stop()
		end
		return
	end

	if stranded(boss) then
		boss.StrandedSince = boss.StrandedSince or os.clock()
		if os.clock() - boss.StrandedSince >= strandGrace then
			boss.StrandedSince = nil
			blinkHome(boss)
		end
	else
		boss.StrandedSince = nil
	end

	if boss.IsDashing then
		return
	end
	if boss.IsAttacking then
		return
	end
	if boss.State == "EXECUTING" then
		return
	end

	if not boss.CurrentTarget then
		local closest = getClosestPlayer(root.Position, cfg.SeekRange, boss.Model)
		if closest then
			boss.CurrentTarget = closest
			local player = Players:GetPlayerFromCharacter(closest)
			if player then
				recordThreat(boss, player, 1)
			end
		end
		return
	end

	local target = boss.CurrentTarget

	if not isAlive(target) then
		boss.CurrentTarget = nil
		return
	end

	local dist = (target.PrimaryPart.Position - root.Position).Magnitude

	if dist > cfg.SeekRange or not isPlayerTargetable(target) then
		if not boss.AggroLostTime then
			boss.AggroLostTime = os.clock()
		elseif os.clock() - boss.AggroLostTime > aggroLeashTime then
			boss.CurrentTarget = nil
			boss.AggroLostTime = nil
			boss.ThreatTable = {}
		end
		return
	end

	boss.AggroLostTime = nil
	faceTarget(boss, target.PrimaryPart.Position)

	-- A committed player swing: in reach the boss defends, just out of reach it punishes
	-- the whiff.
	if
		cfg.PlayerLike
		and not boss.IsDashing
		and not bossLocked(boss)
		and playerCommittedSwing(target)
		and os.clock() - (boss.LastReactCommit or 0) > 0.5
	then
		if dist <= cfg.AttackRange + 1.5 then
			boss.LastReactCommit = os.clock()
			boss.IsAttacking = true
			task.spawn(function()
				react(boss, target, cfg)
				boss.IsAttacking = false
			end)
			return
		elseif
			dist <= (cfg.PunishRange or 18)
			and not stateManager.GetState(target, "Stunned")
			and math.random() < cfg.PunishChance
		then
			boss.LastReactCommit = os.clock()
			boss.IsAttacking = true
			task.spawn(function()
				punishWhiff(boss, target, cfg)
				boss.IsAttacking = false
			end)
			return
		end
	end

	local isDowned = target:GetAttribute("Downed") == true
	local isCarried = target:GetAttribute("Carried") == true

	if isDowned and not isCarried then
		if dist <= cfg.AttackRange then
			if boss.State ~= "EXECUTING" then
				boss.State = "EXECUTING"
				boss.Model.Humanoid:MoveTo(root.Position)
				DownedManager.NPCExecute(boss.Model, target)
				task.delay(3, function()
					if boss.State == "EXECUTING" then
						boss.State = "CHASE"
						boss.Model.Humanoid.WalkSpeed = cfg.WalkSpeed
					end
				end)
			end
		else
			if os.clock() - (boss.LastMoveUpdate or 0) >= moveUpdateRate then
				boss.LastMoveUpdate = os.clock()
				boss.Model.Humanoid:MoveTo(target.PrimaryPart.Position)
			end
			if not boss.Animations.Walk.IsPlaying then
				playAnim(boss, boss.Animations.Walk)
			end
		end
		return
	end

	if dist <= cfg.AttackRange then
		boss.Model.Humanoid:MoveTo(root.Position)
		if not boss.Animations.Idle.IsPlaying then
			playAnim(boss, boss.Animations.Idle)
		end
		if not boss.IsAttacking then
			boss.IsAttacking = true
			task.spawn(dispatchAttack, boss, target, cfg)
		end
	elseif cfg.PlayerLike and rangedReady(boss, cfg, dist) and not boss.IsAttacking then
		boss.IsAttacking = true
		task.spawn(dispatchAttack, boss, target, cfg)
	else
		local hum = boss.Model.Humanoid
		if os.clock() - (boss.LastMoveUpdate or 0) >= moveUpdateRate then
			boss.LastMoveUpdate = os.clock()
			hum.WalkSpeed = cfg.WalkSpeed
			local strafe = cfg.PlayerLike
				and dist <= (cfg.StrafeRange or 20)
				and strafePoint(boss, target, cfg, dist)
			hum:MoveTo(strafe or target.PrimaryPart.Position)
		end
		-- Jump after a target on a ledge or in the air, like a player would.
		local rise = target.PrimaryPart.Position.Y - root.Position.Y
		local flat = ((target.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude
		if cfg.PlayerLike and rise > 5 and flat < 20 and os.clock() >= (boss.JumpCooldown or 0) then
			boss.JumpCooldown = os.clock() + 1.2
			hum.Jump = true
		end
		if not boss.Animations.Walk.IsPlaying then
			playAnim(boss, boss.Animations.Walk)
		end
	end
end

-- BossAI.Spawn() - spawn a boss from MobConfig
-- @bossName: the key in MobConfig.Mobs and the model name in ServerStorage.Mobs
-- @spawnCFrame: where to spawn
--
-- Return: the boss object, or nil when the config, model, or Humanoid is missing.
function BossAI.Spawn(bossName, spawnCFrame)
	local cfg = MobConfig.Mobs[bossName]
	if not cfg then
		warn(`[BossAI] No MobConfig entry for {bossName}.`)
		return
	end

	local storage = game:GetService("ServerStorage")
	local template = storage:FindFirstChild("Mobs") and storage.Mobs:FindFirstChild(bossName)
	if not template then
		warn(`[BossAI] No model in ServerStorage.Mobs for {bossName}.`)
		return
	end

	local model = template:Clone()
	model:SetPrimaryPartCFrame(spawnCFrame)
	model.Parent = getAliveFolder()

	local hum = model:FindFirstChild("Humanoid")
	if not hum then
		warn(`[BossAI] Model {bossName} has no Humanoid.`)
		model:Destroy()
		return
	end

	hum.MaxHealth = cfg.Health
	hum.Health = cfg.Health
	hum.WalkSpeed = cfg.WalkSpeed
	hum.JumpPower = cfg.JumpPower

	local gyro = Instance.new("BodyGyro")
	gyro.Name = "MobGyro"
	gyro.MaxTorque = Vector3.new(0, 4e5, 0)
	gyro.D = 200
	gyro.P = 3000
	gyro.CFrame = spawnCFrame
	gyro.Parent = model.PrimaryPart

	model:SetAttribute("LiturgyWorth", cfg.LiturgyWorth or 0)

	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CastShadow = cfg.CastShadow
		end
	end

	if not model:FindFirstChild("Values") then
		local v = Instance.new("Folder", model)
		v.Name = "Values"
		local h = Instance.new("BoolValue", v)
		h.Name = "Hyperarmor"
		h.Value = false
	end

	local animator = hum:FindFirstChild("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end

	local anims = loadAnimations(animator, cfg.Animations)

	local killTag = Instance.new("StringValue")
	killTag.Name = "KillTag"
	killTag.Parent = hum

	GuardBarService.Init(model)
	-- Clients draw a guard bar beside every model with this attribute.
	model:SetAttribute("Boss", true)
	ChronoService.Track(model)

	local boss = {
		Name = bossName,
		-- The MobConfig entry with any phase overrides. Cfg adds what Aggression sets.
		Profile = cfg,
		Cfg = temper(cfg),
		Model = model,
		Animator = animator,
		Animations = anims,
		SpawnCFrame = spawnCFrame,
		-- The health of a fight against one player. FitHealth grows it for a group.
		BaseHealth = cfg.Health,
		Fighters = 1,
		-- The players who have hurt it, as keys.
		Hitters = {},
		State = "CHASE",
		LastUpdate = 0,
		LastMoveUpdate = 0,
		AttackIndex = 0,
		AttackCycle = 0,
		AOEIndex = 0,
		IsAttacking = false,
		Dead = false,
		CurrentTarget = nil,
		ThreatTable = {},
		AggroLostTime = nil,
		LastSuccessfulHitTime = 0,

		DashCooldown = 0,
		CritCooldown = 0,
		ECooldown = 0,
		ParryCooldown = 0,
		BlockPressure = 0,
		IsDashing = false,
		NextAOETime = 0,
	}

	-- An animation that another system starts on the boss, such as a skill's hit reaction
	-- or a guard break, stops the others too. The handler runs deferred, so a track that
	-- playAnim started, or one already stopped by a newer one, is left alone.
	animator.AnimationPlayed:Connect(function(track)
		if track == boss.LastAnim or not track.IsPlaying then
			return
		end
		boss.LastAnim = track
		for _, other in ipairs(animator:GetPlayingAnimationTracks()) do
			if other ~= track then
				other:Stop(0.1)
			end
		end
	end)
	playAnim(boss, anims.Idle)

	local lastGuard = 0
	model:GetAttributeChangedSignal("GuardBar"):Connect(function()
		local bar = model:GetAttribute("GuardBar") or 0
		if bar > lastGuard then
			boss.LastGuardFill = os.clock()
		end
		lastGuard = bar
	end)

	hum.HealthChanged:Connect(function(newHealth)
		local delta = hum.MaxHealth - newHealth
		if delta <= 0 then
			return
		end
		local killer = Players:FindFirstChild(killTag.Value)
		if killer then
			recordThreat(boss, killer, delta)
			-- A world boss grows with each new player who hurts it. A story boss is sized
			-- for its whole group when it rises.
			if not boss.Hitters[killer] then
				boss.Hitters[killer] = true
				local hitters = 0
				for _ in pairs(boss.Hitters) do
					hitters += 1
				end
				if hitters > boss.Fighters then
					BossAI.FitHealth(boss, hitters)
				end
			end
		end
	end)

	local deathConn
	deathConn = hum.Died:Connect(function()
		deathConn:Disconnect()
		task.spawn(onBossDeath, boss, cfg)
	end)

	return boss
end

return BossAI
