-- SPDX-License-Identifier: MIT
--
-- The server side of the weapon skills, keyed by skill name, and the universal Burst.
-- processHit resolves the hits of most skills.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local StateHandler = require(ReplicatedStorage.modules.stateHandler)
local animationHandler = require(ReplicatedStorage.modules.animationHandler)
local hitboxClass = require(ReplicatedStorage.modules.hitboxClass)
local hitboxTypes = require(ReplicatedStorage.modules.hitboxClass.Types)
local helperModule = require(ServerScriptService.modules.helperModule)
local ragdollManager = require(ServerScriptService.modules.ragdollManager)
local dataManager = require(ServerScriptService.modules.dataManager)
local dmgCalculator = require(ServerScriptService.modules.damageCalculator)
local ParryService = require(ServerScriptService.modules.parryService)
local SpeedService = require(ServerScriptService.modules.SpeedService)
local FallTracker = require(ServerScriptService.modules.FallTracker)

local module = {}

local function playSound(char, soundIdOrObj)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root then
		warn(`[SkillFunctions] {char.Name} has no HumanoidRootPart for a sound.`)
		return
	end

	local s
	if typeof(soundIdOrObj) == "string" then
		s = Instance.new("Sound")
		s.SoundId = soundIdOrObj
	elseif typeof(soundIdOrObj) == "Instance" and soundIdOrObj:IsA("Sound") then
		s = soundIdOrObj:Clone()
	else
		return
	end

	s.Parent = root
	s:Play()
	Debris:AddItem(s, s.TimeLength + 1)
end

local function applyDashEffect(char)
	for _, v in pairs(char:GetChildren()) do
		if v:IsA("BasePart") and v.Transparency ~= 1 then
			local part = Instance.new("Part")
			part.Anchored = true
			part.Transparency = 0.1
			part.CanCollide = false
			part.Parent = workspace
			part.BrickColor = BrickColor.new("Really black")
			part.Material = Enum.Material.Neon
			part.Size = v.Size
			part.CFrame = v.CFrame
			if v:FindFirstChildOfClass("SpecialMesh") then
				v:FindFirstChildOfClass("SpecialMesh"):Clone().Parent = part
			end
			TweenService:Create(part, TweenInfo.new(0.6), { Transparency = 1 }):Play()
			Debris:AddItem(part, 0.5)
		end
	end
end

local function createAfterImage(character)
	for _, part in ipairs(character:GetChildren()) do
		if part:IsA("BasePart") and part.Transparency ~= 1 then
			local clone = Instance.new("Part")
			clone.Anchored = true
			clone.CanCollide = false
			clone.Transparency = 0.1
			clone.BrickColor = BrickColor.Black()
			clone.Material = Enum.Material.Neon
			clone.Size = part.Size
			clone.CFrame = part.CFrame
			clone.Parent = workspace
			clone.Name = "AfterImageFX"

			local mesh = part:FindFirstChildOfClass("SpecialMesh")
			if mesh then
				mesh:Clone().Parent = clone
			end

			TweenService:Create(clone, TweenInfo.new(0.6), { Transparency = 1 }):Play()
			Debris:AddItem(clone, 0.6)
		end
	end
end

-- Resolves a skill hit on each target: dodge, then block, parry, or a clean hit, with
-- damage, stun, and weapon XP.
local function processHit(
	player,
	attackerChar,
	hitCharsTable,
	alreadyHit,
	damage,
	weaponType,
	knockbackDist,
	stunTime,
	ragdollTime,
	originPart,
	extraVar
)
	local attackerHRP = attackerChar:FindFirstChild("HumanoidRootPart")
	-- A projectile passes originPart. Otherwise the attacker's HumanoidRootPart is the
	-- origin.
	local originPosition = originPart and originPart.Position
		or (attackerHRP and attackerHRP.Position)

	local var = nil
	if extraVar then
		var = tostring(extraVar)
	end

	if not attackerHRP or not originPosition then
		return
	end
	if StateHandler.IsInterrupted(attackerChar) then
		return
	end

	for _, hit in pairs(hitCharsTable) do
		local humanoid = hit:FindFirstChild("Humanoid")
		local targetChar = humanoid and humanoid.Parent
		if
			not targetChar
			or (targetChar:IsA("Model") and not targetChar:FindFirstChild("Humanoid"))
		then
			continue
		end

		local isPlayer = game.Players:GetPlayerFromCharacter(targetChar)

		if humanoid and (not isPlayer or isPlayer ~= player) and not alreadyHit[targetChar] then
			local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
			if not targetHRP then
				return
			end

			if StateHandler.GetState(targetChar, "Dodging") then
				local sound = ReplicatedStorage.assets.sounds.Dodged:Clone()
				sound.Parent = targetHRP
				sound:Play()
				local effect = ReplicatedStorage.assets.FX.Dodged:Clone()
				effect.Parent = targetHRP
				effect.Enabled = true
				game.Debris:AddItem(sound, 3)
				game.Debris:AddItem(effect, 0.3)

				if
					targetChar:FindFirstChild("Torso") or targetChar:FindFirstChild("UpperTorso")
				then
					for _, part in pairs(targetChar:GetChildren()) do
						if
							part:IsA("BasePart")
							and part ~= targetHRP
							and part.Name ~= "Head"
							and part.Name ~= "Left Arm"
						then
							local oldTrans = part.Transparency
							part.Transparency = 0.7
							task.delay(0.3, function()
								part.Transparency = oldTrans
							end)
						end
					end
				end
				return
			end

			local function doAttack(extraDmg, finalKnockback)
				local direction = (targetHRP.Position - originPosition).Unit

				local animID = (math.random(1, 100) < 50) and "rbxassetid://96311777205911"
					or "rbxassetid://111089735892609"
				animationHandler.LoadAnim(targetChar, "Hit", animID, nil, false)

				helperModule.ApplyKnockback(targetChar, direction, finalKnockback, 0.2)
				StateHandler.SetStun(targetChar, true, stunTime or 0.5, 2)
				if ragdollTime and ragdollTime > 0 then
					ragdollManager.Ragdoll(targetChar, ragdollTime)
				end

				dmgCalculator.CalculateDamage(
					attackerChar,
					targetChar,
					damage,
					extraDmg,
					false,
					"Skill"
				)

				if var and var == "LifeRegen" then
					attackerChar.Humanoid.Health += damage
				end

				if targetChar.Humanoid.Health > 0 then
					dataManager.AddWeaponXP(player, weaponType, damage + extraDmg)
				end

				local s = ReplicatedStorage.assets.sounds.PunchHit:Clone()
				s.Parent = targetHRP
				s:Play()
				game.Debris:AddItem(s, s.TimeLength + 1)

				local highlight = game.ReplicatedStorage.assets.FX.h1:Clone()
				highlight.Parent = targetChar
				highlight.Enabled = true
				game.Debris:AddItem(highlight, 0.2)

				local hitEff = game:GetService("ReplicatedStorage").assets.FX.BloodHitEff.Attachment
					:Clone()
				local torso = targetChar:FindFirstChild("Torso")
					or targetChar:FindFirstChild("UpperTorso")
				if torso then
					hitEff.Parent = torso
					for _, v in pairs(hitEff:GetChildren()) do
						if v:IsA("ParticleEmitter") then
							v.Enabled = true
						end
					end
					game:GetService("Debris"):AddItem(hitEff, 1)
					task.delay(0.5, function()
						for _, v in pairs(hitEff:GetChildren()) do
							if v:IsA("ParticleEmitter") then
								v.Enabled = false
							end
						end
					end)
				end

				alreadyHit[targetChar] = true
			end

			if StateHandler.GetState(targetChar, "Blocking") then
				-- Skills do not guard-break by default. They fill the guard bar and can break the
				-- block.
				local BlockResolver = require(game.ServerScriptService.modules.BlockResolver)
				local verdict = BlockResolver.Resolve({
					attacker = attackerChar,
					target = targetChar,
					attackerPos = originPosition,
					targetHRP = targetHRP,
					guardbreak = false,
					attackClass = "Skill",
					dmg = damage,
				})
				local extra = verdict.chipDamage - damage

				if verdict.outcome == "Bypass" then
					animationHandler.StopAnim(targetChar, "", "rbxassetid://96311777205911")
					doAttack(extra, knockbackDist)
				elseif verdict.outcome == "GuardBreak" then
					-- The guard bar broke. GuardBarService already set the stun and the animation.
					animationHandler.StopAnim(targetChar, "", "rbxassetid://96311777205911")
					doAttack(extra, verdict.knockback)
				else
					BlockResolver.OnAttackerLandedHit(attackerChar)
					local parryE = ReplicatedStorage.assets.FX["parry/blocked"].parry:Clone()
					local torso = targetChar:FindFirstChild("Torso")
						or targetChar:FindFirstChild("UpperTorso")
					if torso then
						parryE.Parent = torso
						parryE.Enabled = true
						game.Debris:AddItem(parryE, 0.7)
					end
					doAttack(extra, verdict.knockback)
				end
			elseif StateHandler.GetState(targetChar, "Parrying") then
				local parryE = game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].parry
					:Clone()
				local effect2 = game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].hit
					:Clone()
				local clash = game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].Clash
					:Clone()
				local h1 = game.ReplicatedStorage.assets.FX.h1:Clone()
				h1.Parent = attackerChar
				game.Debris:AddItem(h1, 0.1)
				parryE.Parent = attackerChar:WaitForChild("Torso")
				effect2.Parent = attackerChar:WaitForChild("Torso")
				clash.Parent = attackerChar:WaitForChild("Right Arm")

				local clash2 = game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].Clash
					:Clone()
				clash2.Parent = targetChar:WaitForChild("Right Arm")
				clash2:Emit(30)
				game.Debris:AddItem(clash2, 0.7)

				local s = game:GetService("ReplicatedStorage").assets.sounds.ParrySound:Clone()
				s.Parent = targetHRP
				s:Play()
				game.Debris:AddItem(s, s.TimeLength + 1)

				parryE.Enabled = true
				effect2.Enabled = true
				clash:Emit(30)
				game.Debris:AddItem(clash, 0.7)
				game.Debris:AddItem(parryE, 0.7)
				game.Debris:AddItem(effect2, 0.7)

				-- A parry beats hyper armor: clear it so the punish stun lands.
				attackerChar:SetAttribute("HyperArmor", nil)
				StateHandler.SetStun(attackerChar, true, 0.5, 2)
				StateHandler.SetState(attackerChar, "CantAnything", true, 0.5)
				ParryService.ResetParry(game.Players:GetPlayerFromCharacter(targetChar))
				require(game.ServerScriptService.modules.BlockResolver).OnParrySuccess(targetChar)
				if game.Players:GetPlayerFromCharacter(targetChar) then
					ReplicatedStorage.remotes.replicate:FireClient(
						game.Players:GetPlayerFromCharacter(targetChar),
						{
							Type = "Combat",
							Action = "M1",
							Func = "Parry",
							FolderName = (
								targetChar:FindFirstChildOfClass("Tool")
								and targetChar:FindFirstChildOfClass("Tool").Name
							) or "Katana",
						},
						attackerChar,
						targetChar
					)
				end

				animationHandler.StopAnim(attackerChar, "ALL")
				animationHandler.LoadAnim(
					attackerChar,
					"Parried",
					"rbxassetid://116383775729821",
					nil,
					false
				)
				return
			else
				doAttack(0, knockbackDist)
			end
		end
	end
end

-- SkillFunctions.AbyssalScream() - cast Abyssal Scream, a Dragon Slayer skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.AbyssalScream(player)
	local character = player.Character
	local hum = character.Humanoid
	local root = character.HumanoidRootPart

	StateHandler.SetState(character, "CantAnything", true, 1)

	animationHandler.LoadAnim(character, "JudgementCut", "rbxassetid://81314710758281", nil, false)

	local NewShield2 = ReplicatedStorage.assets.FX.danger:Clone()
	NewShield2.Parent = character
	NewShield2.CFrame = root.CFrame * CFrame.new(0, 5, 0)
	local WeldCon = Instance.new("WeldConstraint", NewShield2)
	WeldCon.Part0 = root
	WeldCon.Part1 = NewShield2
	WeldCon.Parent = NewShield2

	local InfoTween = TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut)
	TweenService
		:Create(NewShield2, InfoTween, { Transparency = 1, Color = Color3.fromRGB(255, 0, 0) })
		:Play()

	playSound(character, "rbxassetid://7100154577")
	Debris:AddItem(NewShield2, 2)

	task.wait(0.7)

	local gsAura = ReplicatedStorage.assets.FX.dragonSlayer.gsAuraPart

	local function applyAura(targetPart, duration)
		if not targetPart then
			return
		end

		for _, item in pairs(gsAura:GetChildren()) do
			if item:IsA("ParticleEmitter") then
				local clone = item:Clone()
				clone.Parent = targetPart
				game.Debris:AddItem(clone, duration)
			end
		end
	end

	local emitAttach = ReplicatedStorage.assets.FX.skills.AbyssalScreamEmits:Clone()
	emitAttach.Parent = root
	for _, eff in pairs(emitAttach:GetChildren()) do
		if eff:IsA("ParticleEmitter") and eff:GetAttribute("EmitCount") then
			eff:Emit(eff:GetAttribute("EmitCount"))
		end
	end

	applyAura(character:FindFirstChild("Left Leg"), 10)
	applyAura(character:FindFirstChild("Right Leg"), 10)

	playSound(character, ReplicatedStorage.assets.sounds.greatsword.Scream1)
	playSound(character, ReplicatedStorage.assets.sounds.greatsword.Scream2)

	local hitboxParams = { SizeOrPart = 7, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(root, CFrame.new(0, 2, 0))
	Hitbox:Start()

	StateHandler.SetState(character, "M1", true, 0.3)
	StateHandler.SetState(character, "MoveSpeedBuff", true, 10)
	StateHandler.SetState(character, "DefenseBuff", true, 10)

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(player, character, hitCharsTable, alreadyHit, 20, "Greatsword", 15, 0.5, 1, root)
	end)

	task.delay(0.2, function()
		Hitbox:Destroy()
	end)
end

-- How long the burst gives i-frames and its hitbox is live.
local burstActive = 0.15
-- The CantAnything lock. It outlasts the i-frames, so a whiffed burst can be punished.
local burstWhiffRecovery = 1.0
-- How long the user is rooted after a burst that catches a target.
local burstRootHit = 0.5
-- How long the user is rooted after a whiff.
local burstRootWhiff = 1.0
-- The knockback radius around the user, in studs.
local burstRadius = 8
local burstKnockback = 30
-- How long enemies stay ragdolled, in seconds.
local burstRagdoll = 1.0

-- SkillFunctions.Burst() - break out of a combo with i-frames and knockback
-- @player: the player who pressed T
--
-- BurstHandler checks the mana and the cooldown. The design is in
-- docs/combat-design.md.
--
-- Return: nothing.
function module.Burst(player)
	local character = player.Character
	if not character then
		return
	end
	local hum = character:FindFirstChild("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health <= 0 then
		return
	end

	-- Clear the stun first, so a player caught in a combo can burst out.
	StateHandler.SetStun(character, false)

	StateHandler.SetState(character, "Dodging", true, burstActive)
	StateHandler.SetState(character, "CantAnything", true, burstWhiffRecovery)

	-- Root the user. A whiff keeps the long root. The first target hit reschedules the
	-- release to the short root, and the token makes the old timer do nothing. The hitbox
	-- closes long before either release, so the result is known in time.
	helperModule.SetSpeed(character, 0)
	local rootToken = 0
	local function scheduleUnroot(after)
		rootToken += 1
		local myToken = rootToken
		task.delay(after, function()
			if myToken ~= rootToken then
				return
			end
			helperModule.ResetSpeed(character)
		end)
	end
	scheduleUnroot(burstRootWhiff)

	animationHandler.LoadAnim(character, "Burst", "rbxassetid://71570879146947", nil, false)

	-- TODO: Replace the reused Abyssal Scream telegraph with a Burst VFX.
	local shield = ReplicatedStorage.assets.FX.danger:Clone()
	shield.Parent = character
	shield.CFrame = root.CFrame * CFrame.new(0, 3, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = shield
	weld.Parent = shield
	TweenService:Create(shield, TweenInfo.new(0.15, Enum.EasingStyle.Cubic), { Transparency = 1 })
		:Play()
	Debris:AddItem(shield, 1)

	playSound(character, "rbxassetid://133937210261198")

	local emitAttach = ReplicatedStorage.assets.FX.skills.AbyssalScreamEmits:Clone()
	emitAttach.Parent = root
	for _, eff in pairs(emitAttach:GetChildren()) do
		if eff:IsA("ParticleEmitter") and eff:GetAttribute("EmitCount") then
			eff:Emit(eff:GetAttribute("EmitCount"))
		end
	end

	-- No damage: each enemy hit gets knockback and a short ragdoll.
	local Hitbox =
		hitboxClass.new({ SizeOrPart = burstRadius, SpatialOption = "InRadius", DebounceTime = 1 })
	Hitbox:WeldTo(root, CFrame.new(0, 0, 0))
	Hitbox:Start()

	local alreadyHit = {}
	local rootShortened = false
	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, hit in pairs(hitCharsTable) do
			local targetHum = hit:FindFirstChild("Humanoid")
			local targetChar = targetHum and targetHum.Parent
			if not targetChar then
				continue
			end
			local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
			if not targetHRP or alreadyHit[targetChar] then
				continue
			end

			-- Never hit the caster.
			local hitPlr = game.Players:GetPlayerFromCharacter(targetChar)
			if targetChar == character or (hitPlr and hitPlr == player) then
				continue
			end

			alreadyHit[targetChar] = true

			-- The first target shortens the root. Later targets do not reschedule it.
			if not rootShortened then
				rootShortened = true
				scheduleUnroot(burstRootHit)
			end

			local direction = (targetHRP.Position - root.Position).Unit
			helperModule.ApplyKnockback(targetChar, direction, burstKnockback, 0.2)
			if burstRagdoll > 0 then
				ragdollManager.Ragdoll(targetChar, burstRagdoll)
			end
		end
	end)

	task.delay(burstActive, function()
		Hitbox:Destroy()
	end)
end

-- SkillFunctions.Whirlwind() - cast Whirlwind, a greatsword-family skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.Whirlwind(player)
	local character = player.Character
	local root = character.HumanoidRootPart

	StateHandler.SetState(character, "CantAnything", true, 2)
	StateHandler.SetState(character, "Sliding", true, 2)

	animationHandler.LoadAnim(character, "JudgementCut", "rbxassetid://129202616365258", nil, false)
	playSound(character, ReplicatedStorage.assets.sounds.greatsword.woosh)

	-- The only hit is the slam at the end, as the blade swings down.
	local alreadyHit = {}

	task.delay(0.5, function()
		if not character or not root then
			return
		end
		local airborneVelocity = Instance.new("BodyVelocity")
		airborneVelocity.Parent = root
		airborneVelocity.MaxForce = Vector3.new(100000, 100000, 100000)
		airborneVelocity.Velocity = (root.CFrame.LookVector * 60) + Vector3.new(0, 50, 0)
		Debris:AddItem(airborneVelocity, 0.4)

		applyDashEffect(character)
		task.delay(0.5, function()
			applyDashEffect(character)
		end)
	end)

	task.wait(1.6)
	playSound(character, ReplicatedStorage.assets.sounds.greatsword.GroundImpact)

	-- The slam effect comes off the blade of whatever greatsword-family weapon is held.
	-- Every one (Greatsword, Dragon Slayer, Deathbringer) has a Greatsword part with a Top
	-- attachment point; a missing blade only skips the effect, never the hit.
	local tool = character:FindFirstChildOfClass("Tool")
	local blade = tool and tool:FindFirstChild("Greatsword")
	local top = blade and blade:FindFirstChild("Top")
	if blade and top then
		local groundSlam = game.ReplicatedStorage.assets.FX.groundSlam.Attachment:Clone()
		groundSlam.Parent = blade
		groundSlam.Position = top.Position
		groundSlam.Orientation = Vector3.new(0, 0, 50)
		for _, eff in pairs(groundSlam:GetChildren()) do
			if eff:IsA("ParticleEmitter") then
				eff:Emit(eff:GetAttribute("EmitCount"))
			end
		end
	end

	local hitboxParams = { SizeOrPart = 8, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(root, CFrame.new(0, 0, -4))
	Hitbox:Start()

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(player, character, hitCharsTable, alreadyHit, 15, "Greatsword", 15, 0.5, 0, root)
	end)

	task.delay(0.3, function()
		Hitbox:Destroy()
		helperModule.ResetSpeed(character)
	end)
end

-- SkillFunctions.BerserkerArmor() - cast Berserker Armor, a greatsword-family buff skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.BerserkerArmor(player)
	local char = player.Character
	local hum = char.Humanoid

	local RaceConfig = require(ReplicatedStorage.modules.RaceConfig)
	local raceValue = player:FindFirstChild("PlayerStats"):FindFirstChild("Race")

	local raceData = RaceConfig.Races[raceValue.Value]
	local visuals = raceData.Visuals

	local ArmorShirtTemplate = "http://www.roblox.com/asset/?id=1182924324"
	local ArmorPantsTemplate = "http://www.roblox.com/asset/?id=1182925117"

	animationHandler.LoadAnim(char, "Activate", "rbxassetid://81970199114583", nil, false)

	hum.Health += hum.MaxHealth / 4

	local oldShirtObj = char:FindFirstChildOfClass("Shirt")
	local oldPantsObj = char:FindFirstChildOfClass("Pants")

	local oldShirt = oldShirtObj and oldShirtObj.ShirtTemplate or ""
	local oldPants = oldPantsObj and oldPantsObj.PantsTemplate or ""

	char.HumanoidRootPart.Anchored = true

	task.wait(1)

	local gsAura = game.ReplicatedStorage.assets.FX.dragonSlayer.gsAuraPart

	local function applyAura(targetPart, duration)
		if not targetPart then
			return
		end

		for _, item in pairs(gsAura:GetChildren()) do
			if item:IsA("ParticleEmitter") then
				local clone = item:Clone()
				clone.Parent = targetPart
				game.Debris:AddItem(clone, duration)
			end
		end
	end

	applyAura(char:FindFirstChild("Torso"), 30)
	applyAura(char:FindFirstChild("Head"), 30)

	for i, v in pairs(char:GetChildren()) do
		if v:IsA("Accessory") then
			local handle = v:FindFirstChild("Handle")
			if handle then
				handle.Transparency = 1
			end
		end
	end

	local oldHeadColor = char.Head.Color
	char.Head.Color = Color3.fromRGB(0, 0, 0)

	char.HumanoidRootPart.Anchored = false

	playSound(char, ReplicatedStorage.assets.sounds.greatsword.Scream1)
	playSound(char, ReplicatedStorage.assets.sounds.greatsword.Scream2)

	local helmet = game.ReplicatedStorage.assets.FX.dragonSlayer.MainHelmet:Clone()
	helmet.Parent = char
	helmet.Head.Part0 = helmet
	helmet.Head.Part1 = char.Head

	local cape = game.ReplicatedStorage.assets.FX.dragonSlayer.Cape2:Clone()
	cape.Parent = char
	cape.Torso.Part0 = cape
	cape.Torso.Part1 = char.Torso

	local Shirt = char:FindFirstChildOfClass("Shirt") or Instance.new("Shirt", char)
	local Pants = char:FindFirstChildOfClass("Pants") or Instance.new("Pants", char)

	Shirt.ShirtTemplate = ArmorShirtTemplate
	Pants.PantsTemplate = ArmorPantsTemplate

	task.spawn(function()
		for i = 1, 6 do
			if not char or hum.Health <= 10 then
				break
			end
			hum:TakeDamage(10)
			task.wait(5)
		end
		if char and char:FindFirstChild("Head") then
			char.Head.Color = oldHeadColor
		end

		if char then
			if visuals.InvisibleHair then
				for i, v in pairs(char:GetChildren()) do
					if v:IsA("Accessory") and v.AccessoryType ~= Enum.AccessoryType.Hair then
						local handle = v:FindFirstChild("Handle")
						if handle then
							handle.Transparency = 0
						end
					end
				end
			else
				for i, v in pairs(char:GetChildren()) do
					if v:IsA("Accessory") then
						local handle = v:FindFirstChild("Handle")
						if handle then
							handle.Transparency = 0
						end
					end
				end
			end
		end

		if helmet then
			helmet:Destroy()
		end
		if cape then
			cape:Destroy()
		end

		if Shirt and Shirt.Parent then
			if oldShirt ~= "" then
				Shirt.ShirtTemplate = oldShirt
			else
				Shirt:Destroy()
			end
		end
		if Pants and Pants.Parent then
			if oldPants ~= "" then
				Pants.PantsTemplate = oldPants
			else
				Pants:Destroy()
			end
		end
	end)
end

-- SkillFunctions.AirWave() - cast Air Wave, an Excalibur skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.AirWave(player)
	local character = player.Character
	local root = character.HumanoidRootPart

	helperModule.SetSpeed(character, 0, 16)

	StateHandler.SetState(character, "CantAnything", true, 1.5)
	animationHandler.LoadAnim(character, "JudgementCut", "rbxassetid://128012851889140", nil, false)
	playSound(character, ReplicatedStorage.assets.sounds.katana.katanaSheath)

	local position = root.CFrame * CFrame.new(0, -2, -8)

	local hover = ReplicatedStorage.assets.FX.skills.magicHover:Clone()
	hover.Parent = workspace.plrManager.projectiles
	hover.CFrame = position
	game.Debris:AddItem(hover, 1)

	task.wait(0.6)
	playSound(character, ReplicatedStorage.assets.sounds.magic.Fire)

	local explosion = ReplicatedStorage.assets.FX.skills.ExcSkill2:Clone()
	explosion.CFrame = position
	explosion.Parent = workspace
	for _, v in pairs(explosion.Explosion:GetChildren()) do
		v:Emit(v:GetAttribute("EmitCount"))
	end

	local hitboxParams = { SizeOrPart = 10, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(explosion)
	Hitbox:Start()

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(player, character, hitCharsTable, alreadyHit, 12, "Sword", 15, 0.5, 1, explosion)
	end)

	task.delay(0.2, function()
		Hitbox:Destroy()
		helperModule.ResetSpeed(character)
	end)
	Debris:AddItem(explosion, 1)
end

-- SkillFunctions.ElfinDance() - cast Elfin Dance, an Excalibur skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.ElfinDance(player)
	local character = player.Character

	StateHandler.SetState(character, "Dodging", true, 0.3)
	StateHandler.SetState(character, "CantAnything", true, 1.3)
	animationHandler.LoadAnim(character, "JudgementCut", "rbxassetid://113290197729979", nil, false)

	applyDashEffect(character)

	local BV = Instance.new("BodyVelocity", character.HumanoidRootPart)
	BV.MaxForce = Vector3.new(25000, 0, 25000)
	BV.Velocity = character.HumanoidRootPart.CFrame.lookVector * -40
	Debris:AddItem(BV, 0.3)

	task.wait(0.5)

	applyDashEffect(character)
	local BV2 = Instance.new("BodyVelocity", character.HumanoidRootPart)
	BV2.MaxForce = Vector3.new(25000, 0, 25000)
	BV2.Velocity = character.HumanoidRootPart.CFrame.lookVector * 40
	Debris:AddItem(BV2, 0.5)

	playSound(character, ReplicatedStorage.assets.sounds.katana.katanaLunge)
	task.wait(0.5)

	local hitboxParams = { SizeOrPart = 5, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(character.HumanoidRootPart, CFrame.new(0, 0, -4))
	Hitbox:Start()

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(
			player,
			character,
			hitCharsTable,
			alreadyHit,
			10,
			"Sword",
			5,
			0.5,
			0,
			character.HumanoidRootPart
		)
	end)

	task.delay(0.2, function()
		Hitbox:Destroy()
	end)
end

-- SkillFunctions.Morgan() - cast Morgan, the Excalibur ultimate
-- @player: the casting player
--
-- Return: nothing.
function module.Morgan(player)
	local character = player.Character
	local tool = character:FindFirstChild("Excalibur")
	StateHandler.SetState(character, "CantAnything", true, 5)

	local soundFolder = ReplicatedStorage.assets.sounds.magic.excUlt
	playSound(character, soundFolder.UltStart)

	local ExcaliburAnim =
		character.Humanoid.Animator:LoadAnimation(ReplicatedStorage.assets.animations.Ult)
	ExcaliburAnim:Play()

	local hitboxParams =
		{ SizeOrPart = Vector3.new(25, 10, 100), SpatialOption = "InBox", DebounceTime = 10 }
	local Hitbox = hitboxClass.new(hitboxParams)

	ExcaliburAnim.KeyframeReached:Connect(function(kf)
		if kf == "StartGlowing" then
			playSound(character, soundFolder.Swing)

			playSound(character, soundFolder.Rise)

			playSound(character, soundFolder.Shining)

			tool.Uchigatana.Bottom.Fire.Enabled = true
			tool.Uchigatana.Bottom.Flare.Enabled = true
			tool.Uchigatana.Bottom.Glow.Enabled = true
		elseif kf == "EnableUpDraftParticle" then
			helperModule.SetSpeed(character, 0, 16)

			local UpDraftEffect =
				game.ReplicatedStorage.assets.FX.skills.EffectsExc.UpDraftParticle:Clone()
			UpDraftEffect.Parent = workspace.plrManager.projectiles
			UpDraftEffect.CFrame = character.HumanoidRootPart.CFrame
			game.Debris:AddItem(UpDraftEffect, 9)

			local upBeam = tool.Uchigatana.Bottom.Beam55
			upBeam.Enabled = true

			game:GetService("TweenService")
				:Create(UpDraftEffect.PointLight, TweenInfo.new(1), { Brightness = 1 })
				:Play()

			for i, v in pairs(UpDraftEffect.Attachment:GetChildren()) do
				v.Enabled = true
				task.delay(4, function()
					v.Enabled = false
				end)
			end

			for i, v in pairs(UpDraftEffect.Attachment2:GetChildren()) do
				v.Enabled = true
				task.delay(4.5, function()
					v.Enabled = false
				end)
			end

			task.delay(4, function()
				upBeam.Enabled = false
				game:GetService("TweenService")
					:Create(UpDraftEffect.PointLight, TweenInfo.new(1), { Brightness = 0 })
					:Play()
				task.wait(1)
				UpDraftEffect.PointLight.Enabled = false
			end)
		elseif kf == "Hit" then
			tool.Uchigatana.Bottom.Fire.Enabled = false
			tool.Uchigatana.Bottom.Flare.Enabled = false
			tool.Uchigatana.Bottom.Glow.Enabled = false

			playSound(character, soundFolder.Explosion)

			local FloorSlash = game.ReplicatedStorage.assets.FX.skills.EffectsExc.FloorSlash:Clone()
			FloorSlash.Parent = workspace.plrManager.projectiles
			FloorSlash.CFrame = character.HumanoidRootPart.CFrame
			FloorSlash.Position = FloorSlash.Position + Vector3.new(0.5, -3, 0)
			task.delay(0.5, function()
				for _, v in pairs(FloorSlash:GetDescendants()) do
					if v:IsA("ParticleEmitter") then
						v:Emit(v:GetAttribute("EmitCount"))
					end
				end
			end)
			game.Debris:AddItem(FloorSlash, 5)

			game:GetService("TweenService")
				:Create(FloorSlash, TweenInfo.new(0.5), { Size = Vector3.new(38, 0.001, 100) })
				:Play()
			game:GetService("TweenService")
				:Create(
					FloorSlash,
					TweenInfo.new(0.5),
					{ CFrame = FloorSlash.CFrame * CFrame.new(0, 0, -50) }
				)
				:Play()
			task.delay(1, function()
				game:GetService("TweenService")
					:Create(FloorSlash.Decal, TweenInfo.new(1), { Transparency = 1 })
					:Play()
			end)

			local function createSliceVFX(positionOffset, EndPos)
				local sliceVFX = game.ReplicatedStorage.assets.FX.skills.EffectsExc.Slice:Clone()
				sliceVFX.Parent = workspace.plrManager.projectiles
				sliceVFX.CFrame = character.HumanoidRootPart.CFrame
				sliceVFX.Position = sliceVFX.Position - positionOffset
				game.Debris:AddItem(sliceVFX, 3)

				game:GetService("TweenService")
					:Create(sliceVFX, TweenInfo.new(0.5), { Size = Vector3.new(10, 15, 100) })
					:Play()
				game:GetService("TweenService")
					:Create(
						sliceVFX,
						TweenInfo.new(0.5),
						{ CFrame = character.HumanoidRootPart.CFrame * EndPos }
					)
					:Play()
				task.delay(2, function()
					game:GetService("TweenService")
						:Create(sliceVFX, TweenInfo.new(0.5), { Transparency = 1 })
						:Play()
				end)
			end

			createSliceVFX(Vector3.new(-10, 3, 0), CFrame.new(10, 5, -50))
			createSliceVFX(Vector3.new(10, 3, 0), CFrame.new(-10, 5, -50))
			Hitbox:WeldTo(character.HumanoidRootPart, CFrame.new(0, 3, -50))
			Hitbox:Start()
			task.delay(0.3, function()
				Hitbox:Stop()
				helperModule.ResetSpeed(character)
			end)
		end
	end)

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(
			player,
			character,
			hitCharsTable,
			alreadyHit,
			35,
			"Sword",
			0,
			0.5,
			2,
			character.HumanoidRootPart
		)
	end)

	task.delay(5.3, function()
		Hitbox:Destroy()
	end)
end

-- SkillFunctions.MantraPalm() - cast Mantra Palm, a Caestus skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.MantraPalm(player)
	StateHandler.SetState(player.Character, "CantAnything", true, 0.75)

	animationHandler.LoadAnim(player.Character, "Shoot", "rbxassetid://101837266978570", nil, false)

	local hitboxParams = {
		SizeOrPart = 3,
		SpatialOption = "InRadius",
		DebounceTime = 1,
		VelocityPrediction = false,
		Debug = false,
	} :: hitboxTypes.HitboxParams

	local Hitbox, connected = hitboxClass.new(hitboxParams)
	local HRP = player.Character.HumanoidRootPart
	local Glow1 = game.ReplicatedStorage.Magic.MonkGlow.Glow:Clone()

	Glow1.Parent = player.Character["Right Arm"]
	Glow1.Position = player.Character["Right Arm"].RightGripAttachment.Position

	HRP.Parent.Humanoid.JumpHeight = 0
	SpeedService.Push(HRP.Parent, "SkillSlow", 0, SpeedService.Priority.SKILL)

	animationHandler.LoadAnim(player.Character, "rbxassetid://101837266978570", nil, false)

	task.wait(0.75)

	local fireball = game:GetService("ReplicatedStorage").Magic.FireballMonk

	local fireballClone = fireball:Clone()
	fireballClone.Parent = game.Workspace
	fireballClone.Position = player.Character.HumanoidRootPart.Position
	fireballClone.Rotation = player.Character.HumanoidRootPart.Rotation
	Hitbox:WeldTo(fireballClone)
	Hitbox:Start()

	Glow1:Destroy()
	fireballClone.BodyVelocity.Velocity = (
		player.Character.HumanoidRootPart.CFrame.LookVector * 125
	)

	local hitsomeone = false

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, hit in pairs(hitCharsTable) do
			local humanoid = hit:WaitForChild("Humanoid")

			local isParrying = StateHandler:GetState(humanoid.Parent, "Parrying")
			local isDodging = StateHandler:GetState(humanoid.Parent, "Dodging")
			local isBlocking = StateHandler:GetState(humanoid.Parent, "Blocking")

			if humanoid then
				if StateHandler.GetState(player.Character, "Stunned") then
					return
				end

				if
					humanoid.Parent.Name ~= player.Name
					and isParrying
					and not isDodging
					and not isBlocking
				then
					local parryE =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].parry
							:Clone()
					local effect2 =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].hit:Clone()
					local clash =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].Clash
							:Clone()
					local clash2 =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].Clash
							:Clone()
					clash2.Parent = humanoid.Parent:WaitForChild("Right Arm")
					clash2:Emit(30)
					game.Debris:AddItem(clash2, 0.7)
					local h1 = game.ReplicatedStorage.assets.FX.h1:Clone()
					h1.Parent = player.Character
					game.Debris:AddItem(h1, 0.1)
					parryE.Parent = player.Character:WaitForChild("Torso")
					effect2.Parent = player.Character:WaitForChild("Torso")
					clash.Parent = player.Character:WaitForChild("Right Arm")
					parryE.Enabled = true
					effect2.Enabled = true
					clash:Emit(30)
					game.Debris:AddItem(clash, 0.7)
					game.Debris:AddItem(parryE, 0.7)
					game.Debris:AddItem(effect2, 0.7)

					-- A parry beats hyper armor: clear it so the punish stun lands.
					player.Character:SetAttribute("HyperArmor", nil)
					StateHandler.SetStun(player.Character, true, 0.5, 2)
					StateHandler.SetState(player.Character, "CantAnything", true, 0.5)
					ParryService.ResetParry(game.Players:GetPlayerFromCharacter(humanoid.Parent))
					require(game.ServerScriptService.modules.BlockResolver).OnParrySuccess(
						humanoid.Parent
					)
					if game.Players:GetPlayerFromCharacter(humanoid.Parent) then
						ReplicatedStorage.remotes.replicate:FireClient(
							game.Players:GetPlayerFromCharacter(humanoid.Parent),
							{
								Type = "Combat",
								Action = "M1",
								Func = "Parry",
								FolderName = (
									humanoid.Parent:FindFirstChildOfClass("Tool")
									and humanoid.Parent:FindFirstChildOfClass("Tool").Name
								) or "Katana",
							},
							player.Character,
							humanoid.Parent
						)
					end

					animationHandler.StopAnim(player.Character, "ALL")
					animationHandler.LoadAnim(
						player.Character,
						"Parried",
						"rbxassetid://74891530644094",
						nil,
						false
					)
				elseif
					humanoid.Parent.Name ~= player.Name
					and not isDodging
					and not isParrying
					and isBlocking
				then
					dmgCalculator.CalculateDamage(
						player.Character,
						humanoid.Parent,
						5,
						0,
						false,
						"Skill"
					)
					hitsomeone = true

					if humanoid.Parent.Humanoid.Health > 0 then
						require(game.ServerScriptService.modules.dataManager).AddWeaponXP(
							game.Players:GetPlayerFromCharacter(player.Character),
							"Fists",
							5
						)
					end

					local sound = ReplicatedStorage.assets.sounds.BlockingHit2:Clone()
					sound.Parent = humanoid.Parent
					sound:Play()
					game.Debris:AddItem(sound, 1)

					local parryE =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].parry
							:Clone()
					local effect2 =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].hit:Clone()
					local h1 = game.ReplicatedStorage.assets.FX.h1:Clone()
					h1.Parent = humanoid.Parent
					game.Debris:AddItem(h1, 0.1)
					parryE.Parent = humanoid.Parent:WaitForChild("Torso")
					effect2.Parent = humanoid.Parent:WaitForChild("Torso")
					parryE.Enabled = true
					effect2.Enabled = true
					game.Debris:AddItem(parryE, 0.7)
					game.Debris:AddItem(effect2, 0.7)
				elseif
					humanoid.Parent.Name ~= player.Name
					and not isDodging
					and not isParrying
					and not isBlocking
				then
					playSound(humanoid.Parent, ReplicatedStorage.assets.sounds.magic.Explosion)
					dmgCalculator.CalculateDamage(
						player.Character,
						humanoid.Parent,
						10,
						0,
						false,
						"Skill"
					)
					hitsomeone = true

					if humanoid.Parent.Humanoid.Health > 0 then
						require(game.ServerScriptService.modules.dataManager).AddWeaponXP(
							game.Players:GetPlayerFromCharacter(player.Character),
							"Fists",
							10
						)
					end

					local kb = Instance.new("BodyVelocity")
					local ballClone = game:GetService("ReplicatedStorage").Magic.Ball:Clone()
					local swirlClone = game:GetService("ReplicatedStorage").Magic.SwirlShockwaveFire
						:Clone()
					local groundClone = game:GetService("ReplicatedStorage").Magic.DestroyedGround
						:Clone()

					kb.P = math.huge
					kb.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
					kb.Velocity = fireballClone.CFrame.LookVector * 25
					kb.Parent = humanoid.Parent.Torso

					groundClone.Parent = workspace
					ballClone.Parent = workspace
					swirlClone.Parent = workspace
					game.Debris:AddItem(ballClone, 5)
					game.Debris:AddItem(swirlClone, 5)
					ballClone.Position = humanoid.Parent.Torso.Position
					swirlClone.Position = humanoid.Parent.Torso.Position
					groundClone.Position = Vector3.new(
						humanoid.Parent.Torso.Position.X,
						humanoid.Parent.Torso.Position.Y - 5.5,
						humanoid.Parent.Torso.Position.Z
					)

					local destination1 = Vector3.new(
						humanoid.Parent.Torso.Position.X,
						humanoid.Parent.Torso.Position.Y - 3.5,
						humanoid.Parent.Torso.Position.Z
					)
					local destination2 = Vector3.new(
						humanoid.Parent.Torso.Position.X,
						humanoid.Parent.Torso.Position.Y - 6.5,
						humanoid.Parent.Torso.Position.Z
					)

					local Settings1 = { Position = destination1 }

					local TweenService = game:GetService("TweenService")
					local tweenInfo1 = TweenInfo.new(
						0.5,
						Enum.EasingStyle.Back,
						Enum.EasingDirection.InOut,
						0,
						false,
						0
					)
					local tweenInfo2 = TweenInfo.new(
						2,
						Enum.EasingStyle.Back,
						Enum.EasingDirection.InOut,
						0,
						false,
						0
					)

					local Tween1 = TweenService:Create(groundClone, tweenInfo1, Settings1)

					local Settings2 = { Position = destination2 }
					local Tween2 = TweenService:Create(groundClone, tweenInfo2, Settings2)

					game.Debris:AddItem(fireballClone)
					game.Debris:AddItem(kb, 0.5)
					game.Debris:AddItem(groundClone, 5)

					Tween1:Play()

					task.wait(5)

					Tween2:Play()
				elseif
					humanoid.Parent.Name ~= player.Name
					and isDodging
					and not isParrying
					and not isBlocking
				then
					local sound = ReplicatedStorage.assets.sounds.Dodged:Clone()
					sound.Parent = humanoid.Parent
					sound:Play()
					local effect = ReplicatedStorage.assets.FX.Dodged:Clone()
					effect.Parent = humanoid.Parent
					effect.Enabled = true
					game.Debris:AddItem(sound, 3)
					game.Debris:AddItem(effect, 0.3)

					if humanoid.Parent.Torso then
						for _, part in pairs(humanoid.Parent:GetChildren()) do
							if
								part:IsA("BasePart")
								and part ~= humanoid.Parent.HumanoidRootPart
							then
								local oldTrans = part.Transparency
								part.Transparency = 0.7
								task.delay(0.3, function()
									part.Transparency = oldTrans
								end)
							end
						end
					end
				end
			end
		end
	end)

	task.delay(2, function()
		game.Debris:AddItem(fireballClone)
		Hitbox:Destroy()
	end)

	HRP.Parent.Humanoid.JumpHeight = 7.2
	SpeedService.Pop(HRP.Parent, "SkillSlow")
end

-- SkillFunctions.MonasticStance() - cast Monastic Stance, the Caestus buff skill
-- @player: the casting player
--
-- Return: nothing.
function module.MonasticStance(player)
	local char = player.Character

	animationHandler.LoadAnim(char, "Activate", "rbxassetid://97964685841149", nil, false)
end

-- SkillFunctions.RisingDragon() - cast Rising Dragon, a Caestus skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.RisingDragon(player)
	local character = player.Character
	local root = character.HumanoidRootPart

	helperModule.SetSpeed(character, 0, 16)
	StateHandler.SetState(character, "CantAnything", true, 2)

	animationHandler.LoadAnim(character, "M1", "rbxassetid://122781628053647", nil, false)

	local Glow1 = game.ReplicatedStorage.Magic.MonkGlow.Glow:Clone()
	local rLeg = character:FindFirstChild("Right Leg")

	if rLeg then
		Glow1.Parent = rLeg
		if rLeg:FindFirstChild("RightFootAttachment") then
			Glow1.Position = rLeg.RightFootAttachment.Position
		end
		Debris:AddItem(Glow1, 2)
	else
		Glow1:Destroy()
	end

	local InfoTween = TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut)

	local NewShield2 = game.ReplicatedStorage.assets.FX.danger:Clone()
	local WeldCon = Instance.new("WeldConstraint", NewShield2)
	NewShield2.Parent = character
	NewShield2.CFrame = character.HumanoidRootPart.CFrame * CFrame.new(0, 5, 0)
	WeldCon.Part0 = character.HumanoidRootPart
	WeldCon.Part1 = NewShield2
	game.TweenService
		:Create(NewShield2, InfoTween, { Transparency = 1, Color = Color3.fromRGB(255, 0, 0) })
		:Play()
	game.TweenService
		:Create(NewShield2, InfoTween, { Transparency = 1, Color = Color3.fromRGB(255, 0, 0) })
		:Play()
	game.Debris:AddItem(NewShield2, 2)

	playSound(character, ReplicatedStorage.assets.sounds.DANGER)

	task.wait(0.85)

	local hitboxParams =
		{ SizeOrPart = 6, SpatialOption = "InRadius", Debug = false, DebounceTime = 0.4 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(root, CFrame.new(0, 0, -5))
	Hitbox:Start()

	local thirdhit = false

	StateHandler.SetState(character, "M1", true, 0.9)

	task.spawn(function()
		for i = 1, 3 do
			if not character or not root then
				break
			end
			local curVel = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(curVel.X, 60, curVel.Z)

			local s = ReplicatedStorage.assets.sounds.PunchSound:Clone()
			s.Parent = root
			s:Play()
			Debris:AddItem(s, 1)

			createAfterImage(character)

			if i == 3 then
				thirdhit = true
			end
			task.wait(0.4)
		end
	end)

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, hit in pairs(hitCharsTable) do
			local humanoid = hit:FindFirstChild("Humanoid")
			local targetChar = humanoid and humanoid.Parent
			if
				not targetChar
				or targetChar:IsA("Model") and not targetChar:FindFirstChild("Humanoid")
			then
				continue
			end

			local isPlayer = game.Players:GetPlayerFromCharacter(targetChar)

			if humanoid and (not isPlayer or isPlayer ~= player) then
				local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
				local attackerHRP = character:FindFirstChild("HumanoidRootPart")
				if not targetHRP or not attackerHRP then
					return
				end

				local isDodging = StateHandler:GetState(targetChar, "Dodging")

				if StateHandler:GetState(character, "Stunned") then
					return
				end

				if isDodging then
					local sound = game.ReplicatedStorage.assets.sounds.Dodged:Clone()
					sound.Parent = targetChar.HumanoidRootPart
					sound:Play()
					local effect = game.ReplicatedStorage.assets.FX.Dodged:Clone()
					effect.Parent = targetChar.HumanoidRootPart
					effect.Enabled = true
					game.Debris:AddItem(sound, 3)
					game.Debris:AddItem(effect, 0.3)
					return
				end

				StateHandler.SetStun(targetChar, true, 1, 0)
				dmgCalculator.CalculateDamage(character, targetChar, 7, 0, false, "Skill")

				if targetChar.Humanoid.Health > 0 then
					require(game.ServerScriptService.modules.dataManager).AddWeaponXP(
						game.Players:GetPlayerFromCharacter(player.Character),
						"Fists",
						7
					)
				end

				local sound = game.ReplicatedStorage.assets.sounds.PunchHit:Clone()
				sound.Parent = targetHRP
				sound:Play()
				game.Debris:AddItem(sound, 2)

				local highlight = game.ReplicatedStorage.assets.FX.h1:Clone()
				highlight.Parent = humanoid.Parent
				game.Debris:AddItem(highlight, 0.1)

				local hitEff = game:GetService("ReplicatedStorage").assets.FX.BloodHitEff.Attachment
					:Clone()
				hitEff.Parent = targetChar:FindFirstChild("Torso")
				game:GetService("Debris"):AddItem(hitEff, 1)
				task.delay(0.5, function()
					for _, v in pairs(hitEff:GetChildren()) do
						if v:IsA("ParticleEmitter") then
							v.Enabled = false
						end
					end
				end)

				task.spawn(function()
					local currentTargetVel = targetHRP.AssemblyLinearVelocity

					targetHRP.AssemblyLinearVelocity =
						Vector3.new(currentTargetVel.X, 60, currentTargetVel.Z)

					task.wait(0.4)
				end)

				if thirdhit then
					ragdollManager.Ragdoll(targetChar, 2)

					local BV = Instance.new("BodyVelocity", targetChar.HumanoidRootPart)
					BV.MaxForce = Vector3.new(25000, 0, 25000)
					BV.Velocity = targetChar.HumanoidRootPart.CFrame.lookVector * -60
					game.Debris:AddItem(BV, 0.3)
				end
			end
		end
	end)

	task.delay(1, function()
		helperModule.ResetSpeed(character)
		if Hitbox then
			Hitbox:Destroy()
		end
	end)
end

-- SkillFunctions.Gohadoken() - cast Gohadoken, a Shackles fireball
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.Gohadoken(player)
	StateHandler.SetState(player.Character, "CantAnything", true, 0.75)

	local hitboxParams = {
		SizeOrPart = 8,
		SpatialOption = "InRadius",
		DebounceTime = 1,
		VelocityPrediction = false,
		Debug = false,
	} :: hitboxTypes.HitboxParams

	local Hitbox, connected = hitboxClass.new(hitboxParams)
	local HRP = player.Character.HumanoidRootPart
	local Glow1 = game.ReplicatedStorage.Magic.PurpleGlow.Glow:Clone()

	Glow1.Parent = player.Character["Right Arm"]
	Glow1.Position = player.Character["Right Arm"].RightGripAttachment.Position

	HRP.Parent.Humanoid.JumpHeight = 0
	SpeedService.Push(HRP.Parent, "SkillSlow", 0, SpeedService.Priority.SKILL)

	playSound(player.Character, game:GetService("ReplicatedStorage").assets.sounds.magic.Fire)

	animationHandler.LoadAnim(player.Character, "Shoot", "rbxassetid://97583385902594", nil, false)

	task.wait(0.75)

	local fireballClone = game:GetService("ReplicatedStorage").Magic.Fireball:Clone()
	fireballClone.Parent = game.Workspace
	fireballClone.CFrame = player.Character.HumanoidRootPart.CFrame
		* CFrame.Angles(0, math.rad(90), 0)
	Hitbox:WeldTo(fireballClone)
	Hitbox:Start()

	Glow1:Destroy()
	fireballClone.BodyVelocity.Velocity = (player.Character.HumanoidRootPart.CFrame.LookVector * 75)

	game.Debris:AddItem(fireballClone, 3)
	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, hit in pairs(hitCharsTable) do
			local humanoid = hit:FindFirstChild("Humanoid")
			local targetChar = humanoid and humanoid.Parent
			if
				not targetChar
				or targetChar:IsA("Model") and not targetChar:FindFirstChild("Humanoid")
			then
				continue
			end

			local isPlayer = game.Players:GetPlayerFromCharacter(targetChar)

			if humanoid and (not isPlayer or isPlayer ~= player) and not alreadyHit[targetChar] then
				local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
				local attackerHRP = player.Character:FindFirstChild("HumanoidRootPart")
				if not targetHRP or not attackerHRP then
					return
				end

				if StateHandler.GetState(player.Character, "Stunned") then
					return
				end

				if StateHandler.GetState(targetChar, "Dodging") then
					local targetPlrData =
						game.Players:GetPlayerFromCharacter(targetChar).PlayerStats
					if targetPlrData.Mana.Value < targetPlrData.MaxMana.Value - 8 then
						targetPlrData.Mana.Value += 8
					end

					local sound = ReplicatedStorage.assets.sounds.Dodged:Clone()
					sound.Parent = targetHRP
					sound:Play()
					local effect = ReplicatedStorage.assets.FX.Dodged:Clone()
					effect.Parent = targetHRP
					effect.Enabled = true
					game.Debris:AddItem(sound, 3)
					game.Debris:AddItem(effect, 0.3)

					if targetChar.Torso then
						for _, part in pairs(targetChar:GetChildren()) do
							if
								part:IsA("BasePart")
								and part ~= targetHRP
								and part.Name ~= "Head"
								and part.Name ~= "Left Arm"
							then
								local oldTrans = part.Transparency
								part.Transparency = 0.7
								task.delay(0.3, function()
									part.Transparency = oldTrans
								end)
							end
						end
					end

					return
				end

				local function doAttack(extraDmg, knockbackDistance)
					local direction = (targetHRP.Position - attackerHRP.Position).Unit

					Hitbox:Destroy()
					game.Debris:AddItem(fireballClone, 0.2)

					local animID = (math.random(1, 100) < 50) and "rbxassetid://96311777205911"
						or "rbxassetid://111089735892609"
					animationHandler.LoadAnim(targetChar, "Hit", animID, nil, false)
					require(game.ServerScriptService.modules.helperModule).ApplyKnockback(
						targetChar,
						direction,
						knockbackDistance * 5,
						0.2
					)
					StateHandler.SetStun(targetChar, true, 1, 2)
					require(game.ServerScriptService.modules.ragdollManager).Ragdoll(targetChar, 1)

					dmgCalculator.CalculateDamage(
						player.Character,
						targetChar,
						12,
						extraDmg,
						false,
						"Skill"
					)

					playSound(targetChar, game.ReplicatedStorage.assets.sounds.magic.Explosion)

					if targetChar.Humanoid.Health > 0 then
						require(game.ServerScriptService.modules.dataManager).AddWeaponXP(
							game.Players:GetPlayerFromCharacter(player.Character),
							"Fists",
							25 + extraDmg
						)
					end

					local highlight = game.ReplicatedStorage.assets.FX.h1:Clone()
					highlight.Parent = humanoid.Parent
					game.Debris:AddItem(highlight, 0.1)

					local hitEff =
						game:GetService("ReplicatedStorage").assets.FX.BloodHitEff.Attachment
							:Clone()
					hitEff.Parent = targetChar:FindFirstChild("Torso")
					game:GetService("Debris"):AddItem(hitEff, 1)
					task.delay(0.5, function()
						for _, v in pairs(hitEff:GetChildren()) do
							if v:IsA("ParticleEmitter") then
								v.Enabled = false
							end
						end
					end)

					local ballClone = game:GetService("ReplicatedStorage").Magic.Ball:Clone()
					local swirlClone = game:GetService("ReplicatedStorage").Magic.SwirlShockwaveFire
						:Clone()
					local groundClone = game:GetService("ReplicatedStorage").Magic.DestroyedGround
						:Clone()

					groundClone.Parent = game.Workspace
					ballClone.Parent = game.Workspace
					swirlClone.Parent = game.Workspace
					ballClone.Position = humanoid.Parent.Torso.Position
					swirlClone.Position = humanoid.Parent.Torso.Position
					groundClone.Position = Vector3.new(
						humanoid.Parent.Torso.Position.X,
						humanoid.Parent.Torso.Position.Y - 5.5,
						humanoid.Parent.Torso.Position.Z
					)

					local destination1 = Vector3.new(
						humanoid.Parent.Torso.Position.X,
						humanoid.Parent.Torso.Position.Y - 3.5,
						humanoid.Parent.Torso.Position.Z
					)
					local destination2 = Vector3.new(
						humanoid.Parent.Torso.Position.X,
						humanoid.Parent.Torso.Position.Y - 6.5,
						humanoid.Parent.Torso.Position.Z
					)

					local TweenService = game:GetService("TweenService")
					local tweenInfo1 = TweenInfo.new(
						0.5,
						Enum.EasingStyle.Back,
						Enum.EasingDirection.InOut,
						0,
						false,
						0
					)
					local tweenInfo2 = TweenInfo.new(
						2,
						Enum.EasingStyle.Back,
						Enum.EasingDirection.InOut,
						0,
						false,
						0
					)

					local Settings1 = { Position = destination1 }
					local Tween1 = TweenService:Create(groundClone, tweenInfo1, Settings1)

					local Settings2 = { Position = destination2 }
					local Tween2 = TweenService:Create(groundClone, tweenInfo2, Settings2)

					Tween1:Play()
					wait(5)
					Tween2:Play()

					alreadyHit[targetChar] = true
					Debris:AddItem(groundClone, 7)
					Debris:AddItem(swirlClone, 7)
					Debris:AddItem(ballClone, 7)
				end

				if StateHandler.GetState(targetChar, "Parrying") then
					local parryE =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].parry
							:Clone()
					local effect2 =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].hit:Clone()
					local clash =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].Clash
							:Clone()
					local clash2 =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].Clash
							:Clone()
					clash2.Parent = targetChar:WaitForChild("Right Arm")
					clash2:Emit(30)
					game.Debris:AddItem(clash2, 0.7)
					local h1 = game.ReplicatedStorage.assets.FX.h1:Clone()
					h1.Parent = player.Character
					game.Debris:AddItem(h1, 0.1)
					parryE.Parent = player.Character:WaitForChild("Torso")
					effect2.Parent = player.Character:WaitForChild("Torso")
					clash.Parent = player.Character:WaitForChild("Right Arm")
					parryE.Enabled = true
					effect2.Enabled = true
					clash:Emit(30)
					game.Debris:AddItem(clash, 0.7)
					game.Debris:AddItem(parryE, 0.7)
					game.Debris:AddItem(effect2, 0.7)

					playSound(player.Character, ReplicatedStorage.assets.sounds.ParrySound)

					-- A parry beats hyper armor: clear it so the punish stun lands.
					player.Character:SetAttribute("HyperArmor", nil)
					StateHandler.SetStun(player.Character, true, 0.5, 2)
					StateHandler.SetState(player.Character, "CantAnything", true, 0.5)
					ParryService.ResetParry(game.Players:GetPlayerFromCharacter(targetChar))
					require(game.ServerScriptService.modules.BlockResolver).OnParrySuccess(
						targetChar
					)
					if game.Players:GetPlayerFromCharacter(targetChar) then
						ReplicatedStorage.remotes.replicate:FireClient(
							game.Players:GetPlayerFromCharacter(targetChar),
							{
								Type = "Combat",
								Action = "M1",
								Func = "Parry",
								FolderName = (
									targetChar:FindFirstChildOfClass("Tool")
									and targetChar:FindFirstChildOfClass("Tool").Name
								) or "Katana",
							},
							player.Character,
							targetChar
						)
					end

					animationHandler.StopAnim(player.Character, "ALL")
					animationHandler.LoadAnim(
						player.Character,
						"Parried",
						"rbxassetid://74891530644094",
						nil,
						false
					)

					Hitbox:Destroy()
					game.Debris:AddItem(fireballClone, 0.2)
				elseif
					StateHandler.GetState(targetChar, "M1")
					or StateHandler.GetState(targetChar, "M2")
				then
					Hitbox:Destroy()
					return
				elseif StateHandler.GetState(targetChar, "Blocking") then
					-- BlockResolver checks facing and fills the guard bar. This skill keeps its own
					-- fixed chip damage on a normal block.
					local BlockResolver = require(game.ServerScriptService.modules.BlockResolver)
					local verdict = BlockResolver.Resolve({
						attacker = player.Character,
						target = targetChar,
						attackerHRP = attackerHRP,
						targetHRP = targetHRP,
						guardbreak = false,
						attackClass = "Skill",
						dmg = 0,
					})

					if verdict.outcome == "Bypass" then
						animationHandler.StopAnim(targetChar, "", "rbxassetid://96311777205911")
						doAttack(0, 5)
					elseif verdict.outcome == "GuardBreak" then
						animationHandler.StopAnim(targetChar, "", "rbxassetid://96311777205911")
						doAttack(-4, 5)
					else
						BlockResolver.OnAttackerLandedHit(player.Character)
						doAttack(-4, 5)
						playSound(targetChar, ReplicatedStorage.assets.sounds.BlockingHit2)
						local parryE =
							game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].parry
								:Clone()
						local effect2 =
							game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].hit
								:Clone()
						local h1 = game.ReplicatedStorage.assets.FX.h1:Clone()
						h1.Parent = targetChar
						game.Debris:AddItem(h1, 0.1)
						parryE.Parent = targetChar:WaitForChild("Torso")
						effect2.Parent = targetChar:WaitForChild("Torso")
						parryE.Enabled = true
						effect2.Enabled = true
						game.Debris:AddItem(parryE, 0.7)
						game.Debris:AddItem(effect2, 0.7)
					end
				else
					doAttack(0, 5)
				end
			end
		end
	end)

	task.delay(3, function()
		Hitbox:Destroy()
	end)

	HRP.Parent.Humanoid.JumpHeight = 7.2
	SpeedService.Pop(HRP.Parent, "SkillSlow")
end

-- SkillFunctions.AsuraGlide() - cast Asura Glide, a Shackles skill
-- @player: the casting player
--
-- Return: nothing.
function module.AsuraGlide(player)
	local char = player.Character
	local root = char.HumanoidRootPart

	StateHandler.SetState(char, "Dodging", true, 0.3)
	StateHandler.SetState(char, "CantAnything", true, 0.3)

	playSound(char, ReplicatedStorage.assets.sounds.OniDash)

	animationHandler.LoadAnim(char, "Glide", "rbxassetid://84494630442432", nil, false)

	task.delay(0.4, function()
		animationHandler.StopAnim(char, "Glide", "rbxassetid://84494630442432")
	end)

	local bv = Instance.new("BodyVelocity")
	bv.MaxForce = Vector3.new(80000, 0, 80000)
	bv.Velocity = root.CFrame.lookVector * 35
	bv.Parent = root
	Debris:AddItem(bv, 0.415)

	applyDashEffect(char)
end

-- SkillFunctions.Messatsu() - cast Messatsu, the Shackles grab
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.Messatsu(player)
	local character = player.Character
	local root = character.HumanoidRootPart
	local dmg = 20

	helperModule.SetSpeed(character, 0, 16)

	StateHandler.SetState(character, "CantAnything", true, 4)
	StateHandler.SetState(character, "Dodging", true, 1.8)

	animationHandler.LoadAnim(character, "Windup", "rbxassetid://108425878268854", nil, false)

	playSound(character, ReplicatedStorage.assets.sounds.DANGER)
	local NewShield2 = ReplicatedStorage.assets.FX.danger:Clone()
	local WeldCon = Instance.new("WeldConstraint", NewShield2)
	NewShield2.Parent = character
	NewShield2.CFrame = character.HumanoidRootPart.CFrame * CFrame.new(0, 5, 0)
	WeldCon.Part0 = character.HumanoidRootPart
	WeldCon.Part1 = NewShield2
	TweenService:Create(
		NewShield2,
		TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
		{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
	):Play()
	TweenService:Create(
		NewShield2,
		TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
		{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
	):Play()
	game.Debris:AddItem(NewShield2, 1.5)

	task.wait(1.5)

	playSound(character, ReplicatedStorage.assets.sounds.OniDash)

	animationHandler.LoadAnim(character, "Dash", "rbxassetid://89337388294441", nil, false)
	local bv = Instance.new("BodyVelocity")
	bv.MaxForce = Vector3.new(80000, 0, 80000)
	bv.Velocity = root.CFrame.LookVector * 35
	bv.Parent = root
	Debris:AddItem(bv, 0.4)

	local hitboxParams =
		{ SizeOrPart = Vector3.new(6, 6, 6), SpatialOption = "InBox", DebounceTime = 0.5 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(root, CFrame.new(1, -1, -4))
	Hitbox:Start()

	local hitSomeone = false
	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, hit in pairs(hitCharsTable) do
			local humanoid = hit:FindFirstChild("Humanoid")
			local targetChar = humanoid and humanoid.Parent
			if
				not targetChar
				or targetChar:IsA("Model") and not targetChar:FindFirstChild("Humanoid")
			then
				continue
			end

			local isPlayer = game.Players:GetPlayerFromCharacter(targetChar)

			if humanoid and (not isPlayer or isPlayer ~= player) and not alreadyHit[targetChar] then
				local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
				local attackerHRP = character:FindFirstChild("HumanoidRootPart")
				if not targetHRP or not attackerHRP then
					return
				end

				if StateHandler.GetState(character, "Stunned") then
					return
				end

				if StateHandler.GetState(targetChar, "Dodging") then
					local targetPlrData =
						game.Players:GetPlayerFromCharacter(targetChar).PlayerStats
					if targetPlrData.Mana.Value < targetPlrData.MaxMana.Value - 8 then
						targetPlrData.Mana.Value += 8
					end

					local sound = ReplicatedStorage.assets.sounds.Dodged:Clone()
					sound.Parent = targetHRP
					sound:Play()
					local effect = ReplicatedStorage.assets.FX.Dodged:Clone()
					effect.Parent = targetHRP
					effect.Enabled = true
					game.Debris:AddItem(sound, 3)
					game.Debris:AddItem(effect, 0.3)

					if targetChar.Torso then
						for _, part in pairs(targetChar:GetChildren()) do
							if
								part:IsA("BasePart")
								and part ~= targetHRP
								and part.Name ~= "Head"
								and part.Name ~= "Left Arm"
							then
								local oldTrans = part.Transparency
								part.Transparency = 0.7
								task.delay(0.3, function()
									part.Transparency = oldTrans
								end)
							end
						end
					end

					return
				end

				hitSomeone = true

				Hitbox:Stop()

				animationHandler.StopAnim(character, "ALL")
				animationHandler.StopAnim(targetChar, "ALL")

				helperModule.SetSpeed(character, 0, 16)
				helperModule.SetSpeed(targetChar, 0, 16)

				local ff = Instance.new("ForceField")
				ff.Parent = character
				ff.Visible = false
				local ff2 = Instance.new("ForceField")
				ff2.Parent = targetChar
				ff2.Visible = false

				game.Debris:AddItem(ff, 2)
				game.Debris:AddItem(ff2, 1.8)

				humanoid.AutoRotate = false
				character.Humanoid.AutoRotate = false

				-- Remove velocity and rotation movers, so the grab holds the attacker still.
				for _, v in pairs(character.HumanoidRootPart:GetChildren()) do
					if
						v:IsA("BodyVelocity")
						or v:IsA("BodyGyro")
						or v:IsA("AlignOrientation")
						or v:IsA("BodyAngularVelocity")
					then
						v:Destroy()
					end
				end

				-- Snap above ground if dipping into the seabed/terrain
				local groundParams = RaycastParams.new()
				groundParams.FilterType = Enum.RaycastFilterType.Exclude
				groundParams.FilterDescendantsInstances = { character, targetChar }
				local groundCheck = workspace:Raycast(
					attackerHRP.Position + Vector3.new(0, 2, 0),
					Vector3.new(0, -15, 0),
					groundParams
				)
				if groundCheck then
					local safeY = groundCheck.Position.Y + 3
					if attackerHRP.Position.Y < safeY then
						attackerHRP.CFrame = CFrame.new(
							attackerHRP.Position.X,
							safeY,
							attackerHRP.Position.Z
						) * attackerHRP.CFrame.Rotation
					end
				end

				-- Anchor the attacker so neither character sinks into the ocean floor during the grab.
				attackerHRP.Anchored = true

				-- Remember each part's collision, so the throw gives back what the grab took. A
				-- boss's trappings, such as Caelis's crown shards, must stay without it.
				local collisions = {}
				for _, model in ipairs({ character, targetChar }) do
					for _, v in ipairs(model:GetChildren()) do
						if v:IsA("BasePart") then
							collisions[v] = v.CanCollide
							v.CanCollide = false
						end
					end
				end

				FallTracker.Reset(character)
				FallTracker.Reset(targetChar)
				targetHRP.CFrame = attackerHRP.CFrame * CFrame.new(0, 0, -2.5)

				local weld = Instance.new("WeldConstraint")
				weld.Part0 = character.HumanoidRootPart
				weld.Parent = character
				weld.Part1 = targetChar.HumanoidRootPart

				StateHandler.SetStun(targetChar, true, 2)
				StateHandler.SetState(targetChar, "CantAnything", true, 2)

				animationHandler.LoadAnim(
					character,
					"UltHitAttacker",
					"rbxassetid://101513335589823",
					nil,
					false
				)
				animationHandler.LoadAnim(
					targetChar,
					"UltHitDefender",
					"rbxassetid://73915210544765",
					nil,
					false
				)

				local Glow1 = game.ReplicatedStorage.Magic.PurpleGlow.Glow:Clone()

				Glow1.Parent = character["Left Arm"]
				Glow1.Position = character["Left Arm"].LeftGripAttachment.Position

				game.Debris:AddItem(Glow1, 2.15)

				playSound(character, ReplicatedStorage.assets.sounds.PunchHit)

				local voiceLinesFolder = ReplicatedStorage.assets.sounds.voiceLines
				local allSounds = voiceLinesFolder:GetChildren()

				if #allSounds > 0 then
					local randomSound = allSounds[math.random(1, #allSounds)]
					local soundClone = randomSound:Clone()
					soundClone.Parent = character.HumanoidRootPart
					soundClone:Play()
					game.Debris:AddItem(soundClone, soundClone.TimeLength)
				end

				task.wait(2)

				dmgCalculator.CalculateDamage(character, targetChar, 40, 0, true, "Skill")

				playSound(character, ReplicatedStorage.assets.sounds.DeadSound)

				if weld then
					weld:Destroy()
					weld = nil
				end
				attackerHRP.Anchored = false
				for part, canCollide in pairs(collisions) do
					part.CanCollide = canCollide
				end

				-- Snap target above floor before knockback so they don't clip through terrain
				local targetGround = workspace:Raycast(
					targetHRP.Position + Vector3.new(0, 4, 0),
					Vector3.new(0, -15, 0),
					groundParams
				)
				if targetGround then
					local safeY = targetGround.Position.Y + 3
					if targetHRP.Position.Y < safeY then
						targetHRP.CFrame = CFrame.new(
							targetHRP.Position.X,
							safeY,
							targetHRP.Position.Z
						) * targetHRP.CFrame.Rotation
					end
				end
				FallTracker.Reset(character)
				FallTracker.Reset(targetChar)

				humanoid.AutoRotate = true
				character.Humanoid.AutoRotate = true

				ragdollManager.Ragdoll(targetChar, 2)

				local knockDir = (targetHRP.CFrame.LookVector * Vector3.new(1, 0, 1))
				if knockDir.Magnitude > 0.05 then
					knockDir = knockDir.Unit
				else
					knockDir = attackerHRP.CFrame.LookVector
				end

				local BV = Instance.new("BodyVelocity", targetChar.HumanoidRootPart)
				BV.MaxForce = Vector3.new(25000, 10000, 25000)
				BV.Velocity = knockDir * 50 + Vector3.new(0, 5, 0)
				game.Debris:AddItem(BV, 0.3)

				local highlight = game.ReplicatedStorage.assets.FX.h1:Clone()
				highlight.Parent = humanoid.Parent
				game.Debris:AddItem(highlight, 0.1)

				if targetChar.Humanoid.Health > 0 then
					require(game.ServerScriptService.modules.dataManager).AddWeaponXP(
						game.Players:GetPlayerFromCharacter(player.Character),
						"Fists",
						40
					)
				end

				local hitEff = game:GetService("ReplicatedStorage").assets.FX.BloodHitEff.Attachment
					:Clone()
				hitEff.Parent = targetChar:FindFirstChild("Torso")
				game:GetService("Debris"):AddItem(hitEff, 1)
				task.delay(0.5, function()
					for _, v in pairs(hitEff:GetChildren()) do
						if v:IsA("ParticleEmitter") then
							v.Enabled = false
						end
					end
				end)

				helperModule.ResetSpeed(character)
				helperModule.ResetSpeed(targetChar)

				alreadyHit[targetChar] = true

				hitSomeone = false
			end
		end
	end)

	task.delay(0.4, function()
		Hitbox:Destroy()
		if not hitSomeone then
			helperModule.ResetSpeed(character)
		end
	end)
end

-- SkillFunctions.Zanshin() - cast Zanshin, a Vermillion skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.Zanshin(player)
	local character = player.Character
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	local hum = character:FindFirstChild("Humanoid")
	StateHandler.SetState(character, "CantAnything", true, 1)
	animationHandler.LoadAnim(character, "JudgementCut", "rbxassetid://98387922517299", nil, false)
	playSound(character, ReplicatedStorage.assets.sounds.vermillion.UltStart)

	task.wait(0.2)
	hum.AutoRotate = false
	rootPart.Anchored = true
	helperModule.SetSpeed(character, 2, 16)
	task.wait(0.4)

	playSound(character, ReplicatedStorage.assets.sounds.vermillion.UltSlash)

	local vfxPart = ReplicatedStorage.assets.FX.skills.judgementCutVFX:Clone()
	vfxPart.Parent = workspace
	vfxPart.CFrame = rootPart.CFrame * CFrame.new(0, 0, -9)
	vfxPart.Attachment.Slashes:Emit(15)
	game.Debris:AddItem(vfxPart, 10)

	local hitboxParams = { SizeOrPart = 8, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(rootPart, CFrame.new(0, 0, -9))
	Hitbox:Start()

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(
			player,
			character,
			hitCharsTable,
			alreadyHit,
			10,
			"Katana",
			5,
			0.5,
			1,
			character.HumanoidRootPart,
			"LifeRegen"
		)
	end)

	task.delay(0.2, function()
		Hitbox:Destroy()
		helperModule.ResetSpeed(character)
		hum.AutoRotate = true
		rootPart.Anchored = false
	end)
end

-- SkillFunctions.Kurai() - cast Kurai, the Vermillion teleport dash
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.Kurai(player)
	local char = player.Character
	local root = char.HumanoidRootPart

	StateHandler.SetState(char, "Dodging", true, 0.5)
	StateHandler.SetState(char, "CantAnything", true, 0.5)

	animationHandler.LoadAnim(char, "LeanBack", "rbxassetid://139345216330283", nil, false)

	local rayParams = RaycastParams.new()
	rayParams.FilterDescendantsInstances = { char }
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local isAirborne = (
		char.Humanoid:GetState() == Enum.HumanoidStateType.Jumping
		or char.Humanoid:GetState() == Enum.HumanoidStateType.Freefall
	)

	applyDashEffect(char)

	playSound(char, ReplicatedStorage.assets.sounds.vermillion.dash)

	local BV = Instance.new("BodyVelocity", root)
	BV.MaxForce = Vector3.new(25000, 0, 25000)
	BV.Velocity = root.CFrame.lookVector * -40
	Debris:AddItem(BV, 0.3)

	-- How far forward to teleport, and how high when starting on the ground.
	local teleportDistance = 20
	local airHeight = 10

	local forwardDir = root.CFrame.LookVector
	local targetPosition

	if not isAirborne then
		targetPosition = root.Position
			+ (forwardDir * teleportDistance)
			+ Vector3.new(0, airHeight, 0)
	else
		local airForwardPos = root.Position + (forwardDir * teleportDistance)

		local floorRay = workspace:Raycast(airForwardPos, Vector3.new(0, -100, 0), rayParams)

		if floorRay then
			targetPosition = floorRay.Position + Vector3.new(0, char.Humanoid.HipHeight + 1, 0)
		else
			targetPosition = airForwardPos
		end

		local eff = game.ReplicatedStorage.assets.dashEff2:Clone()
		for _, effect in pairs(eff:GetChildren()) do
			if effect:IsA("ParticleEmitter") then
				effect.Parent = char.Torso
				effect.EmissionDirection = Enum.NormalId.Front
				effect:Emit(9)
			elseif effect:IsA("Attachment") then
				effect.Parent = char.Torso
				effect:FindFirstChildWhichIsA("ParticleEmitter").EmissionDirection =
					Enum.NormalId.Front
				effect:FindFirstChildWhichIsA("ParticleEmitter"):Emit(9)
			end
		end
		game.Debris:AddItem(eff, 2)
	end

	task.wait(0.4)

	playSound(char, ReplicatedStorage.assets.sounds.katana.katanaLunge)

	FallTracker.Reset(char)
	root.CFrame = CFrame.new(targetPosition, targetPosition + forwardDir)

	applyDashEffect(char)

	local BV2 = Instance.new("BodyVelocity", root)
	BV2.MaxForce = Vector3.new(25000, 0, 25000)
	BV2.Velocity = root.CFrame.lookVector * 30
	Debris:AddItem(BV2, 0.3)

	animationHandler.LoadAnim(char, "LeanForward", "rbxassetid://77971444416399", nil, false)
end

-- SkillFunctions.Kirikizu() - cast Kirikizu, a Vermillion skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.Kirikizu(player)
	local character = player.Character
	local rootPart = character:FindFirstChild("HumanoidRootPart")

	rootPart.Anchored = true

	StateHandler.SetState(character, "CantAnything", true, 1)
	animationHandler.LoadAnim(character, "JudgementCut", "rbxassetid://89034380090419", nil, false)

	playSound(character, ReplicatedStorage.assets.sounds.DANGER)

	local NewShield2 = game.ReplicatedStorage.assets.FX.danger:Clone()
	local WeldCon = Instance.new("WeldConstraint", NewShield2)
	NewShield2.Parent = character
	NewShield2.CFrame = character.HumanoidRootPart.CFrame * CFrame.new(0, 5, 0)
	WeldCon.Part0 = character.HumanoidRootPart
	WeldCon.Part1 = NewShield2
	game.TweenService
		:Create(
			NewShield2,
			TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
			{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
		)
		:Play()
	game.TweenService
		:Create(
			NewShield2,
			TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
			{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
		)
		:Play()
	game.Debris:AddItem(NewShield2, 2)

	task.wait(1)

	playSound(character, ReplicatedStorage.assets.sounds.vermillion.UltSlash)

	local vfxPart = ReplicatedStorage.assets.FX.skills.judgementCutEndVFX:Clone()
	vfxPart.Parent = workspace
	vfxPart.CFrame = character.HumanoidRootPart.CFrame * CFrame.new(0, 2, 0)
	for _, v in pairs(vfxPart:GetDescendants()) do
		if v:IsA("ParticleEmitter") and v:GetAttribute("EmitCount") then
			v:Emit(v:GetAttribute("EmitCount"))
		end
	end

	game.Debris:AddItem(vfxPart, 10)

	local hitboxParams = { SizeOrPart = 12, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(character.HumanoidRootPart, CFrame.new(0, 2, 0))
	Hitbox:Start()

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(
			player,
			character,
			hitCharsTable,
			alreadyHit,
			15,
			"Katana",
			0,
			0.5,
			1,
			character.HumanoidRootPart,
			"LifeRegen"
		)
	end)

	task.delay(0.2, function()
		Hitbox:Destroy()
		rootPart.Anchored = false
	end)
end

-- SkillFunctions.HiddenDaggers() - cast Hidden Daggers, a Tanto throw of three daggers
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.HiddenDaggers(player)
	local char = player.Character
	local root = char.HumanoidRootPart

	local DAMAGE = 7
	local throwSpeed = 250
	local windupTime = 0.4

	StateHandler.SetState(char, "CantAnything", true, windupTime + 0.2)
	helperModule.SetSpeed(char, 2, 16)

	animationHandler.LoadAnim(char, "DaggerThrow", "rbxassetid://116490680994705", nil, false)

	task.wait(windupTime)

	StateHandler.SetState(char, "M1", true, 0.5)
	helperModule.ResetSpeed(char)

	playSound(char, ReplicatedStorage.assets.sounds.dagger.daggerLunge)

	-- Throw 3 daggers in a fan: -30, 0, and +30 degrees.
	local RunService = game:GetService("RunService")

	-- Spawn distance ahead of the torso. It is small, so point-blank targets still get hit.
	local spawnForward = 0.5
	-- Degrees between the center dagger and each side dagger.
	local fanAngle = 30
	-- The spherecast radius.
	local hitboxRadius = 2.0
	-- Seconds before a dagger despawns.
	local LIFETIME = 1.5
	-- Seconds a dagger stays stuck in a wall.
	local wallStick = 1

	for i = -1, 1 do
		local projectile = game.ServerStorage.Extras.ThrowDagger:Clone()

		projectile.Transparency = 0.5
		projectile.Color = Color3.new(0, 0, 0)
		-- A Heartbeat loop moves the dagger and a spherecast finds hits, so the dagger is
		-- anchored and does not use Touched.
		projectile.Anchored = true
		projectile.CanCollide = false
		projectile.CanTouch = false

		local originCF = root.CFrame
			* CFrame.new(0, 0, -spawnForward)
			* CFrame.Angles(0, math.rad(i * fanAngle), 0)
		projectile.CFrame = originCF
		projectile.Parent = workspace.plrManager.projectiles

		if projectile:FindFirstChild("TestTrail") then
			projectile.TestTrail.Color = ColorSequence.new(Color3.fromRGB(0, 0, 0))
			projectile.TestTrail.Enabled = true
		end

		local travelDir = originCF.LookVector
		local position = originCF.Position

		local hitDebounce = {}
		local alive = true
		local elapsed = 0

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = { char, workspace.plrManager.projectiles }
		rayParams.IgnoreWater = true

		local function stopInWall(hitPos)
			alive = false
			projectile.Position = hitPos
			projectile.Transparency = 1
			if projectile:FindFirstChild("TestTrail") then
				projectile.TestTrail.Enabled = false
			end
			if projectile:FindFirstChild("ShadowEmitter") then
				projectile.ShadowEmitter:Emit(100)
			end
			Debris:AddItem(projectile, wallStick)
		end

		-- Returns true if the hit consumes the dagger.
		local function onHitCharacter(enemyChar)
			if hitDebounce[enemyChar] then
				return false
			end
			hitDebounce[enemyChar] = true

			if StateHandler.GetState(enemyChar, "Dodging") then
				local sound = ReplicatedStorage.assets.sounds.Dodged:Clone()
				sound.Parent = enemyChar.HumanoidRootPart
				sound:Play()
				game.Debris:AddItem(sound, 3)
				-- A dodge lets the dagger fly on.
				return false
			end

			local function applyDamage(extraDmg)
				dmgCalculator.CalculateDamage(char, enemyChar, DAMAGE, extraDmg, false, "Skill")
				StateHandler.SetStun(enemyChar, true, 0.5, 8)

				local direction = (enemyChar.HumanoidRootPart.Position - root.Position).Unit
				helperModule.ApplyKnockback(enemyChar, direction, 10, 0.2)

				local animID = (math.random(1, 100) < 50) and "rbxassetid://96311777205911"
					or "rbxassetid://111089735892609"
				animationHandler.LoadAnim(enemyChar, "Hit", animID, nil, false)

				if enemyChar.Humanoid.Health > 0 then
					dataManager.AddWeaponXP(player, "Dagger", DAMAGE + extraDmg)
				end

				playSound(enemyChar, ReplicatedStorage.assets.sounds.PunchHit)

				local highlight = game.ReplicatedStorage.assets.FX.h1:Clone()
				highlight.Parent = enemyChar
				game.Debris:AddItem(highlight, 0.1)
			end

			if StateHandler.GetState(enemyChar, "Parrying") then
				local parryE = game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].parry
					:Clone()
				local effect2 = game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].hit
					:Clone()
				local clash = game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].Clash
					:Clone()
				local h1 = game.ReplicatedStorage.assets.FX.h1:Clone()
				h1.Parent = char
				game.Debris:AddItem(h1, 0.1)
				parryE.Parent = char:WaitForChild("Torso")
				effect2.Parent = char:WaitForChild("Torso")
				clash.Parent = char:WaitForChild("Right Arm")

				local clash2 = game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].Clash
					:Clone()
				clash2.Parent = enemyChar:WaitForChild("Right Arm")
				clash2:Emit(30)
				game.Debris:AddItem(clash2, 0.7)

				parryE.Enabled = true
				effect2.Enabled = true
				clash:Emit(30)
				game.Debris:AddItem(clash, 0.7)
				game.Debris:AddItem(parryE, 0.7)
				game.Debris:AddItem(effect2, 0.7)

				-- A parry beats hyper armor: clear it so the punish stun lands.
				char:SetAttribute("HyperArmor", nil)
				StateHandler.SetStun(char, true, 0.5, 2)
				StateHandler.SetState(char, "CantAnything", true, 0.5)
				ParryService.ResetParry(game.Players:GetPlayerFromCharacter(enemyChar))
				require(game.ServerScriptService.modules.BlockResolver).OnParrySuccess(enemyChar)
				if game.Players:GetPlayerFromCharacter(enemyChar) then
					ReplicatedStorage.remotes.replicate:FireClient(
						game.Players:GetPlayerFromCharacter(enemyChar),
						{
							Type = "Combat",
							Action = "M1",
							Func = "Parry",
							FolderName = (
								enemyChar:FindFirstChildOfClass("Tool")
								and enemyChar:FindFirstChildOfClass("Tool").Name
							) or "Katana",
						},
						char,
						enemyChar
					)
				end

				local targetPlrData = game.Players:GetPlayerFromCharacter(enemyChar).PlayerStats
				if targetPlrData.Mana.Value < targetPlrData.MaxMana.Value - 8 then
					targetPlrData.Mana.Value += 8
				end

				animationHandler.StopAnim(char, "ALL")
				animationHandler.LoadAnim(
					char,
					"Parried",
					"rbxassetid://116383775729821",
					nil,
					false
				)
				return true
			elseif StateHandler.GetState(enemyChar, "Blocking") then
				-- BlockResolver checks facing and fills the guard bar. The dagger keeps its own
				-- fixed chip damage.
				local BlockResolver = require(game.ServerScriptService.modules.BlockResolver)
				local verdict = BlockResolver.Resolve({
					attacker = char,
					target = enemyChar,
					attackerPos = root.Position,
					targetHRP = enemyChar.HumanoidRootPart,
					guardbreak = false,
					attackClass = "Skill",
					dmg = 0,
				})

				if verdict.outcome == "Bypass" then
					applyDamage(0)
					return true
				elseif verdict.outcome == "GuardBreak" then
					applyDamage(-3)
					return true
				else
					BlockResolver.OnAttackerLandedHit(char)
					local sound = ReplicatedStorage.assets.sounds.BlockingHit2:Clone()
					sound.Parent = enemyChar
					sound:Play()
					game.Debris:AddItem(sound, 1)

					local parryE =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].parry
							:Clone()
					local effect2 =
						game:GetService("ReplicatedStorage").assets.FX["parry/blocked"].hit:Clone()
					local h1 = game.ReplicatedStorage.assets.FX.h1:Clone()
					h1.Parent = enemyChar
					game.Debris:AddItem(h1, 0.1)
					parryE.Parent = enemyChar:FindFirstChild("Torso")
					effect2.Parent = enemyChar:FindFirstChild("Torso")
					parryE.Enabled = true
					effect2.Enabled = true
					game.Debris:AddItem(parryE, 0.7)
					game.Debris:AddItem(effect2, 0.7)

					applyDamage(-3)
					return true
				end
			else
				applyDamage(0)
				return true
			end
		end

		-- Move the dagger each frame and spherecast the segment it crosses, so it never
		-- passes through a target.
		local conn
		conn = RunService.Heartbeat:Connect(function(dt)
			if not alive or not projectile.Parent then
				if conn then
					conn:Disconnect()
				end
				return
			end

			elapsed += dt
			if elapsed >= LIFETIME then
				alive = false
				conn:Disconnect()
				projectile:Destroy()
				return
			end

			local step = throwSpeed * dt
			local result = workspace:Spherecast(position, hitboxRadius, travelDir * step, rayParams)

			if result then
				local hitPart = result.Instance
				local model = hitPart:FindFirstAncestorOfClass("Model")
				local enemyHum = model and model:FindFirstChildOfClass("Humanoid")

				if enemyHum and model ~= char then
					local consumed = onHitCharacter(model)
					if consumed then
						alive = false
						conn:Disconnect()
						task.delay(0.05, function()
							if projectile.Parent then
								projectile:Destroy()
							end
						end)
						return
					end
					-- A dodge does not consume the dagger, so it moves on from the hit point.
					position = result.Position
					projectile.CFrame = CFrame.lookAt(position, position + travelDir)
				else
					-- A wall hit: stick at the impact point.
					conn:Disconnect()
					stopInWall(result.Position)
				end
			else
				position = position + travelDir * step
				projectile.CFrame = CFrame.lookAt(position, position + travelDir)
			end
		end)
	end
end

-- SkillFunctions.YingYangSpiral() - cast Ying Yang Spiral, a Tanto skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.YingYangSpiral(player)
	local character = player.Character
	local root = character.HumanoidRootPart

	StateHandler.SetState(character, "Dodging", true, 0.5)
	StateHandler.SetState(character, "CantAnything", true, 0.5)

	animationHandler.LoadAnim(character, "SpecialAtk", "rbxassetid://115983114799315", nil, false)

	task.wait(0.1)

	SpeedService.Push(character, "SkillSlow", 2, SpeedService.Priority.SKILL)

	task.wait(0.4)

	SpeedService.Pop(character, "SkillSlow")

	local part = game:GetService("ReplicatedStorage").assets.FX.skills.tanto.ryougiDashPart:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.Parent = workspace
	part.CFrame = root.CFrame * CFrame.Angles(0, math.rad(90), 0)
	game.Debris:AddItem(part, 5)
	for _, v in pairs(part:GetChildren()) do
		if v:IsA("ParticleEmitter") and v:GetAttribute("EmitCount") then
			v:Emit(v:GetAttribute("EmitCount"))
		end
	end

	applyDashEffect(character)
	local BV2 = Instance.new("BodyVelocity", character.HumanoidRootPart)
	BV2.MaxForce = Vector3.new(25000, 0, 25000)
	BV2.Velocity = character.HumanoidRootPart.CFrame.lookVector * 60
	Debris:AddItem(BV2, 0.3)

	playSound(character, ReplicatedStorage.assets.sounds.katana.katanaLunge)

	local hitboxParams =
		{ SizeOrPart = 10, Debug = false, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(character.HumanoidRootPart, CFrame.new(0, 0, -4))
	Hitbox:Start()

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(
			player,
			character,
			hitCharsTable,
			alreadyHit,
			10,
			"Dagger",
			5,
			0.5,
			0,
			character.HumanoidRootPart
		)
	end)

	task.delay(0.3, function()
		Hitbox:Destroy()
	end)
end

-- SkillFunctions.MysticEyes() - cast Mystic Eyes, the Tanto buff skill
-- @player: the casting player
--
-- Return: nothing.
function module.MysticEyes(player)
	local character = player.Character
	if not character then
		return
	end
	-- Only the animation. BuffService owns the buff state and FX, so the buff works with
	-- every weapon of the class.
	animationHandler.LoadAnim(character, "Activate", "rbxassetid://97964685841149", nil, false)
end

-- SkillFunctions.DownwardCleave() - cast Downward Cleave, a Guandao skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.DownwardCleave(player)
	local character = player.Character
	local root = character.HumanoidRootPart

	animationHandler.LoadAnim(character, "Activate", "rbxassetid://124210375406879", nil, false)

	playSound(character, ReplicatedStorage.assets.sounds.DANGER)
	local NewShield2 = ReplicatedStorage.assets.FX.danger:Clone()
	local WeldCon = Instance.new("WeldConstraint", NewShield2)
	NewShield2.Parent = character
	NewShield2.CFrame = character.HumanoidRootPart.CFrame * CFrame.new(0, 5, 0)
	WeldCon.Part0 = character.HumanoidRootPart
	WeldCon.Part1 = NewShield2
	game.TweenService
		:Create(
			NewShield2,
			TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
			{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
		)
		:Play()
	game.TweenService
		:Create(
			NewShield2,
			TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
			{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
		)
		:Play()
	game.Debris:AddItem(NewShield2, 0.5)

	task.wait(0.1)

	SpeedService.Push(character, "SkillSlow", 2, SpeedService.Priority.SKILL)

	task.wait(0.6)

	SpeedService.Pop(character, "SkillSlow")

	applyDashEffect(character)
	local BV2 = Instance.new("BodyVelocity", character.HumanoidRootPart)
	BV2.MaxForce = Vector3.new(25000, 0, 25000)
	BV2.Velocity = character.HumanoidRootPart.CFrame.lookVector * 30
	Debris:AddItem(BV2, 0.3)

	playSound(character, ReplicatedStorage.assets.sounds.katana.katanaLunge)

	local hitboxParams =
		{ SizeOrPart = 7, Debug = false, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(character.HumanoidRootPart, CFrame.new(0, 0, -4))
	Hitbox:Start()

	playSound(character, game.ReplicatedStorage.assets.sounds.skills.GroundImpact)

	local startPos = root.Position + (root.CFrame.LookVector * 12)
	local direction = Vector3.new(0, -15, 0)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.FilterType = Enum.RaycastFilterType.Exclude

	local result = workspace:Raycast(startPos, direction, params)

	if result then
		local slamEff = ReplicatedStorage.assets.FX.guandao.guandaogroundSlam:Clone()
		slamEff.Parent = workspace
		slamEff.Position = result.Position + Vector3.new(0, 0.15, 0)
		for _, v in pairs(slamEff.floor:GetChildren()) do
			if v:IsA("ParticleEmitter") then
				v:Emit(5)
			end
		end
		Debris:AddItem(slamEff, 3)
	end

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(
			player,
			character,
			hitCharsTable,
			alreadyHit,
			20,
			"Sword",
			5,
			0.5,
			0,
			character.HumanoidRootPart
		)
	end)

	task.delay(0.2, function()
		Hitbox:Destroy()
	end)
end

-- SkillFunctions.Tianshi() - cast Tianshi, a Guandao skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.Tianshi(player)
	local character = player.Character
	local root = character.HumanoidRootPart

	StateHandler.SetState(character, "CantAnything", true, 2)
	StateHandler.SetState(character, "Sliding", true, 2)

	animationHandler.LoadAnim(character, "JudgementCut", "rbxassetid://100711039492817", nil, false)
	playSound(character, ReplicatedStorage.assets.sounds.greatsword.woosh)

	task.delay(0.7, function()
		if not character or not root then
			return
		end
		local airborneVelocity = Instance.new("BodyVelocity")
		airborneVelocity.Parent = root
		airborneVelocity.MaxForce = Vector3.new(100000, 100000, 100000)
		airborneVelocity.Velocity = (root.CFrame.LookVector * 60) + Vector3.new(0, 25, 0)
		Debris:AddItem(airborneVelocity, 0.4)

		applyDashEffect(character)
		task.delay(0.5, function()
			applyDashEffect(character)
		end)
	end)

	task.wait(1.5)
	playSound(character, ReplicatedStorage.assets.sounds.greatsword.GroundImpact)

	local hitboxParams = { SizeOrPart = 10, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(root, CFrame.new(0, 0, -4))
	Hitbox:Start()

	local startPos = root.Position + (root.CFrame.LookVector * 12)
	local direction = Vector3.new(0, -50, 0)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.FilterType = Enum.RaycastFilterType.Exclude

	local result = workspace:Raycast(startPos, direction, params)

	if result then
		local slamEff = ReplicatedStorage.assets.FX.guandao.GuandaoS2:Clone()
		slamEff.Parent = workspace
		slamEff.Position = result.Position + Vector3.new(0, 1, 0)
		task.delay(0.3, function()
			for _, v in pairs(slamEff.Main:GetChildren()) do
				v.Enabled = false
			end
		end)
		Debris:AddItem(slamEff, 1)
	end

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(player, character, hitCharsTable, alreadyHit, 25, "Sword", 15, 0.5, 0, root)
	end)

	task.delay(0.3, function()
		Hitbox:Destroy()
		helperModule.ResetSpeed(character)
	end)
end

-- SkillFunctions.Dao() - cast Dao, a Guandao skill
-- @player: the casting player
--
-- Return: nothing. Yields during the cast.
function module.Dao(player)
	local character = player.Character
	local root = character.HumanoidRootPart

	animationHandler.LoadAnim(character, "Activate", "rbxassetid://72337130586284", nil, false)

	playSound(character, ReplicatedStorage.assets.sounds.DANGER)
	local NewShield2 = ReplicatedStorage.assets.FX.danger:Clone()
	local WeldCon = Instance.new("WeldConstraint", NewShield2)
	NewShield2.Parent = character
	NewShield2.CFrame = character.HumanoidRootPart.CFrame * CFrame.new(0, 5, 0)
	WeldCon.Part0 = character.HumanoidRootPart
	WeldCon.Part1 = NewShield2
	game.TweenService
		:Create(
			NewShield2,
			TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
			{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
		)
		:Play()
	game.TweenService
		:Create(
			NewShield2,
			TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
			{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
		)
		:Play()
	game.Debris:AddItem(NewShield2, 0.5)

	task.wait(0.1)

	SpeedService.Push(character, "SkillSlow", 2, SpeedService.Priority.SKILL)

	task.wait(0.9)

	SpeedService.Pop(character, "SkillSlow")

	applyDashEffect(character)
	local BV2 = Instance.new("BodyVelocity", character.HumanoidRootPart)
	BV2.MaxForce = Vector3.new(25000, 0, 25000)
	BV2.Velocity = character.HumanoidRootPart.CFrame.lookVector * 30
	Debris:AddItem(BV2, 0.3)

	playSound(character, ReplicatedStorage.assets.sounds.katana.katanaLunge)

	local hitboxParams =
		{ SizeOrPart = 7, Debug = false, SpatialOption = "InRadius", DebounceTime = 1 }
	local Hitbox = hitboxClass.new(hitboxParams)
	Hitbox:WeldTo(character.HumanoidRootPart, CFrame.new(0, 0, -4))
	Hitbox:Start()

	playSound(character, game.ReplicatedStorage.assets.sounds.skills.GroundImpact)

	local part = ReplicatedStorage.assets.FX.guandao.GuandaoS3:Clone()
	part.Parent = workspace
	part.CFrame = root.CFrame
	for _, v in pairs(part.Explosion:GetChildren()) do
		if v:IsA("ParticleEmitter") and v:GetAttribute("EmitCount") then
			v:Emit(v:GetAttribute("EmitCount"))
		end
	end
	Debris:AddItem(part, 2)

	local alreadyHit = {}

	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		processHit(
			player,
			character,
			hitCharsTable,
			alreadyHit,
			30,
			"Sword",
			5,
			0.5,
			0,
			character.HumanoidRootPart
		)
	end)

	task.delay(0.2, function()
		Hitbox:Destroy()
	end)
end

-- Scythe skills. The animations are the scythe* KeyframeSequences in
-- Workspace.Scythe.AnimSaves. The waits below follow their named keyframes, so a
-- change to a keyframe time needs the same change here.
local scytheAnims = {
	WraithRise = "rbxassetid://114086745683250", -- scytheWraithRise.
	SoulHook = "rbxassetid://111330913878227", -- scytheSoulHook.
	LastHarvest = "rbxassetid://134609161275912", -- scytheLastHarvest.
}

local wraithColor = Color3.fromRGB(205, 225, 255)
local wraithParts = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }

-- The wraith copies the body of sourceChar. It starts 4 studs under the ground at
-- groundCFrame, rises in 0.2 s, and has faded out after life seconds.
local function spawnWraith(sourceChar, groundCFrame, life)
	local root = sourceChar and sourceChar:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local standCFrame = groundCFrame * CFrame.new(0, 3, 0)
	for _, name in ipairs(wraithParts) do
		local part = sourceChar:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local ghost = Instance.new("Part")
			ghost.Name = "WraithFX"
			ghost.Anchored = true
			ghost.CanCollide = false
			ghost.CanQuery = false
			ghost.CanTouch = false
			ghost.CastShadow = false
			ghost.Material = Enum.Material.Neon
			ghost.Color = wraithColor
			ghost.Transparency = 0.45
			ghost.Size = part.Size
			local offset = root.CFrame:ToObjectSpace(part.CFrame)
			local target = standCFrame * offset
			ghost.CFrame = target * CFrame.new(0, -4, 0)
			local mesh = part:FindFirstChildOfClass("SpecialMesh")
			if mesh then
				mesh:Clone().Parent = ghost
			end
			ghost.Parent = workspace
			TweenService
				:Create(
					ghost,
					TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{
						CFrame = target,
					}
				)
				:Play()
			TweenService:Create(
				ghost,
				TweenInfo.new(
					life * 0.5,
					Enum.EasingStyle.Linear,
					Enum.EasingDirection.In,
					0,
					false,
					life * 0.5
				),
				{
					Transparency = 1,
				}
			):Play()
			Debris:AddItem(ghost, life)
		end
	end
end

-- The point is at HumanoidRootPart height. Without ground under it, 3 studs down is about
-- where the feet are.
local function groundBelow(character, position)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.FilterType = Enum.RaycastFilterType.Exclude
	local result =
		workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -20, 0), params)
	local y = result and result.Position.Y or (position.Y - 3)
	return CFrame.new(position.X, y, position.Z)
end

-- Only a clean hit may launch, pull, or heal, so this returns the targets that were not
-- blocking, parrying, or dodging.
local function hitClean(
	player,
	character,
	hitCharsTable,
	alreadyHit,
	damage,
	knockbackDist,
	stunTime
)
	local guarded = {}
	for _, target in pairs(hitCharsTable) do
		if
			StateHandler.GetState(target, "Blocking")
			or StateHandler.GetState(target, "Parrying")
			or StateHandler.GetState(target, "Dodging")
		then
			guarded[target] = true
		end
	end
	local before = table.clone(alreadyHit)
	processHit(
		player,
		character,
		hitCharsTable,
		alreadyHit,
		damage,
		"Scythe",
		knockbackDist,
		stunTime,
		0,
		character.HumanoidRootPart
	)
	local clean = {}
	for _, target in pairs(hitCharsTable) do
		if alreadyHit[target] and not before[target] and not guarded[target] then
			table.insert(clean, target)
		end
	end
	return clean
end

-- An AlignPosition works through physics, so the hold does not fight the character's own
-- simulation. It is returned so that the caller can move the point.
local function holdAt(hrp, position, window, responsiveness)
	local att = Instance.new("Attachment")
	att.Name = "ScytheHold"
	att.Parent = hrp
	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.Position = position
	ap.MaxForce = math.huge
	ap.Responsiveness = responsiveness
	ap.RigidityEnabled = false
	ap.ApplyAtCenterOfMass = true
	ap.Parent = hrp
	Debris:AddItem(ap, window)
	Debris:AddItem(att, window)
	return ap
end

-- SkillFunctions.WraithRise() - cast Wraith Rise, the Scythe Z skill
-- @player: the casting player
--
-- A wraith rises 8 studs in front of the caster and throws a clean-hit target into the
-- air, held at the uppercut height for the uppercut hang window.
--
-- Return: nothing. Yields during the cast.
function module.WraithRise(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	StateHandler.SetState(character, "CantAnything", true, 1.38)
	SpeedService.Push(character, "SkillSlow", 2, SpeedService.Priority.SKILL)
	animationHandler.LoadAnim(character, "Activate", scytheAnims.WraithRise, nil, false)

	-- The slam starts at 0.50, so the swing sound leads it a little.
	task.wait(0.45)
	playSound(character, ReplicatedStorage.assets.sounds.skills.woosh)

	-- summon@0.62: the blade goes into the ground and the wraith rises.
	task.wait(0.17)
	local flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local spot = groundBelow(character, root.Position + flatLook * 8)
	local facing = CFrame.lookAt(spot.Position, spot.Position - flatLook)
	spawnWraith(character, facing, 0.8)
	playSound(character, ReplicatedStorage.assets.sounds.skills.GroundSlam)

	-- Hit@0.92: the blade rips upward and the wraith throws the target up.
	task.wait(0.3)
	local anchorPart = Instance.new("Part")
	anchorPart.Anchored = true
	anchorPart.CanCollide = false
	anchorPart.CanQuery = false
	anchorPart.Transparency = 1
	anchorPart.Size = Vector3.one
	anchorPart.CFrame = spot * CFrame.new(0, 3, 0)
	anchorPart.Parent = workspace
	Debris:AddItem(anchorPart, 0.5)

	local Hitbox = hitboxClass.new({ SizeOrPart = 6, SpatialOption = "InRadius", DebounceTime = 1 })
	Hitbox:WeldTo(anchorPart, CFrame.new())
	Hitbox:Start()

	local UC = require(ReplicatedStorage.modules.WeaponConfig).Uppercut
	local alreadyHit = {}
	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		for _, target in
			ipairs(hitClean(player, character, hitCharsTable, alreadyHit, 15, 0, UC.HangWindow))
		do
			local thrp = target:FindFirstChild("HumanoidRootPart")
			if thrp then
				holdAt(
					thrp,
					thrp.Position + Vector3.new(0, UC.RiseHeight, 0),
					UC.HangWindow,
					UC.Responsiveness
				)
				target:SetAttribute("Launched", true)
				task.delay(UC.HangWindow, function()
					if target then
						target:SetAttribute("Launched", nil)
					end
				end)
			end
		end
	end)

	task.delay(0.2, function()
		Hitbox:Destroy()
	end)
	task.wait(0.46)
	SpeedService.Pop(character, "SkillSlow")
end

-- SkillFunctions.SoulHook() - cast Soul Hook, the Scythe X skill
-- @player: the casting player
--
-- The blade hooks the first target up to 15 studs in front of the caster and drags it
-- to the caster's feet. A pulled target loses Launched, so Wraith Rise into Soul Hook
-- pulls the target out of the air.
--
-- Return: nothing. Yields during the cast.
function module.SoulHook(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	StateHandler.SetState(character, "CantAnything", true, 1.15)
	SpeedService.Push(character, "SkillSlow", 2, SpeedService.Priority.SKILL)
	animationHandler.LoadAnim(character, "Activate", scytheAnims.SoulHook, nil, false)

	-- Hit@0.47: the blade is thrown out to full reach.
	task.wait(0.38)
	playSound(character, ReplicatedStorage.assets.sounds.katana.katanaLunge)
	task.wait(0.09)

	local Hitbox = hitboxClass.new({
		SizeOrPart = Vector3.new(5, 7, 15),
		SpatialOption = "InBox",
		DebounceTime = 1,
	})
	Hitbox:WeldTo(root, CFrame.new(0, 0, -8))
	Hitbox:Start()

	local hooked = nil
	local alreadyHit = {}
	Hitbox.HitSomeone:Connect(function(hitCharsTable)
		if hooked then
			return
		end
		-- Hook only the closest target.
		local closest, best = nil, math.huge
		for _, target in pairs(hitCharsTable) do
			local thrp = target:FindFirstChild("HumanoidRootPart")
			if thrp and target ~= character then
				local d = (thrp.Position - root.Position).Magnitude
				if d < best then
					closest, best = target, d
				end
			end
		end
		if not closest then
			return
		end
		local clean = hitClean(player, character, { closest }, alreadyHit, 12, 0, 0.9)
		if clean[1] then
			hooked = clean[1]
		end
	end)

	task.delay(0.12, function()
		Hitbox:Destroy()
	end)

	-- yank@0.80: the blade bites, then drags the hooked target to the caster.
	task.wait(0.33)
	if hooked and hooked.Parent then
		local thrp = hooked:FindFirstChild("HumanoidRootPart")
		if thrp then
			hooked:SetAttribute("Launched", nil)
			local flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
			local dest = root.Position + flatLook * 3
			holdAt(thrp, Vector3.new(dest.X, root.Position.Y, dest.Z), 0.25, 80)
			StateHandler.SetStun(hooked, true, 0.9, 2)
			applyDashEffect(hooked)
			playSound(character, ReplicatedStorage.assets.sounds.skills.GrappleSound)
		end
	end

	task.wait(0.35)
	SpeedService.Pop(character, "SkillSlow")
end

-- SkillFunctions.LastHarvest() - cast Last Harvest, the Scythe C skill
-- @player: the casting player
--
-- Wraiths rise beside the caster and pin the first target in front, three slashes
-- follow, and the final reap heals the caster for half of the damage that landed
-- clean.
--
-- Return: nothing. Yields during the cast.
function module.LastHarvest(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	StateHandler.SetState(character, "CantAnything", true, 2.72)
	SpeedService.Push(character, "SkillSlow", 2, SpeedService.Priority.SKILL)
	animationHandler.LoadAnim(character, "Activate", scytheAnims.LastHarvest, nil, false)

	playSound(character, ReplicatedStorage.assets.sounds.DANGER)
	local danger = ReplicatedStorage.assets.FX.danger:Clone()
	local weld = Instance.new("WeldConstraint", danger)
	danger.Parent = character
	danger.CFrame = root.CFrame * CFrame.new(0, 5, 0)
	weld.Part0 = root
	weld.Part1 = danger
	TweenService
		:Create(danger, TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut), {
			Transparency = 1,
			Color = Color3.fromRGB(255, 0, 0),
		})
		:Play()
	Debris:AddItem(danger, 0.5)

	-- summon@0.22: the blade peaks overhead and two wraiths rise at the caster's sides.
	task.wait(0.22)
	local flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	local flatRight = Vector3.new(root.CFrame.RightVector.X, 0, root.CFrame.RightVector.Z).Unit
	for _, side in ipairs({ -1, 1 }) do
		local spot = groundBelow(character, root.Position + flatRight * 4 * side - flatLook * 1)
		spawnWraith(character, CFrame.lookAt(spot.Position, spot.Position + flatLook), 2.2)
	end

	-- The wraiths pin the first target in front until the reap.
	task.wait(0.23)
	local pinBox = hitboxClass.new({
		SizeOrPart = Vector3.new(7, 7, 9),
		SpatialOption = "InBox",
		DebounceTime = 2,
	})
	pinBox:WeldTo(root, CFrame.new(0, 0, -5))
	pinBox:Start()
	local pinned, pinHold = nil, nil
	pinBox.HitSomeone:Connect(function(hitCharsTable)
		if pinned then
			return
		end
		for _, target in pairs(hitCharsTable) do
			local thrp = target:FindFirstChild("HumanoidRootPart")
			if
				thrp
				and target ~= character
				and not StateHandler.GetState(target, "Dodging")
				and not StateHandler.GetState(target, "Parrying")
			then
				pinned = target
				local front = root.Position + flatLook * 4
				pinHold = holdAt(thrp, Vector3.new(front.X, thrp.Position.Y, front.Z), 1.8, 60)
				StateHandler.SetStun(target, true, 1.9, 2)
				spawnWraith(
					character,
					groundBelow(character, thrp.Position - flatLook * 2)
						* CFrame.lookAt(Vector3.zero, flatLook),
					1.8
				)
				break
			end
		end
	end)
	task.delay(0.1, function()
		pinBox:Destroy()
	end)

	local healPool = 0

	-- The caster steps about 3 studs into each slash. The pin point follows, so the target
	-- is driven back and stays 4 studs in front.
	local function advance()
		local bv = Instance.new("BodyVelocity")
		bv.MaxForce = Vector3.new(25000, 0, 25000)
		bv.Velocity = flatLook * 24
		bv.Parent = root
		Debris:AddItem(bv, 0.12)
		task.delay(0.12, function()
			if pinHold and pinHold.Parent and pinned and pinned.Parent then
				local thrp = pinned:FindFirstChild("HumanoidRootPart")
				local front = root.Position + flatLook * 4
				if thrp then
					pinHold.Position = Vector3.new(front.X, thrp.Position.Y, front.Z)
				end
			end
		end)
	end

	local function strike(damage, knockback, stun)
		local Hitbox =
			hitboxClass.new({ SizeOrPart = 7, SpatialOption = "InRadius", DebounceTime = 1 })
		Hitbox:WeldTo(root, CFrame.new(0, 0, -4))
		Hitbox:Start()
		local alreadyHit = {}
		Hitbox.HitSomeone:Connect(function(hitCharsTable)
			local clean =
				hitClean(player, character, hitCharsTable, alreadyHit, damage, knockback, stun)
			healPool += damage * #clean
		end)
		playSound(character, ReplicatedStorage.assets.sounds.katana.katanaSwing)
		task.delay(0.12, function()
			Hitbox:Destroy()
		end)
	end

	-- Hit@0.57, Hit@1.12, Hit@1.45: three slashes. The step starts 0.06 s before each
	-- one, so the body is moving into the cut when it lands.
	task.wait(0.06)
	advance()
	task.wait(0.06)
	strike(8, 0, 0.6)
	task.wait(0.49)
	advance()
	task.wait(0.06)
	strike(8, 0, 0.6)
	task.wait(0.27)
	advance()
	task.wait(0.06)
	strike(8, 0, 0.6)

	-- reap@2.17: release the pin so the knockback lands, then the reap knocks back and
	-- heals.
	task.wait(0.72)
	if pinHold and pinHold.Parent then
		pinHold:Destroy()
	end
	strike(20, 15, 0.8)
	playSound(character, ReplicatedStorage.assets.sounds.greatsword.GroundImpact)

	task.wait(0.15)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and healPool > 0 then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + healPool * 0.5)
		createAfterImage(character)
	end

	task.wait(0.4)
	SpeedService.Pop(character, "SkillSlow")
end

return module
