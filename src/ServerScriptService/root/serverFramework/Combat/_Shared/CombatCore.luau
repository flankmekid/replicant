-- SPDX-License-Identifier: MIT
--
-- Runs the server side of the M1, M2, and E attacks and resolves their hits. Weapon
-- modules call RunM1, RunM2, or RunE with their WeaponConfig entry. Every hit goes
-- through resolveHit, which handles dodge, clash, parry, block, guard break, and damage.
-- The design reasons for the timing values are in docs/combat-design.md.

local module = {}

local RP = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicateRemote = RP.remotes.replicate

local Helper = require(SSS.modules.helperModule)
local SpeedService = require(SSS.modules.SpeedService)
local StateHandler = require(RP.modules.stateHandler)
local ParryService = require(SSS.modules.parryService)
local AnimationHandler = require(RP.modules.animationHandler)
local HitboxClass = require(RP.modules.hitboxClass)
local ragdollManager = require(SSS.modules.ragdollManager)
local DataManager = require(SSS.modules.dataManager)
local damageCalculator = require(SSS.modules.damageCalculator)
local BuffService = require(SSS.modules.BuffService)
local LungeService = require(SSS.modules.LungeService)
local BlockResolver = require(SSS.modules.BlockResolver)
local WeaponConfig = require(RP.modules.WeaponConfig)
local DashConfig = require(RP.modules.DashConfig)

-- A landed M2 has a short recovery, so the player can cancel into M1, E, a skill, or a
-- dash. A whiff has a long recovery, so M2 is not free to spam. The M2 cooldown
-- (cfg.postCooldown) is separate, so M2 still cannot chain into another M2.
local m2EndlagHit = 0.1
local m2EndlagWhiff = 0.65

-- An extra lock after an M1 or E that hit nothing, so a missed swing can be punished.
-- A landed swing skips it, so combos keep their timing.
local m1eWhiffRecovery = 0.2

-- Hitstun decides what combos into what. A combo is true when the victim's hitstun
-- outlasts the attacker's recovery. It is a read (parryable) when the victim recovers
-- around the time the next hitbox is live. All values are in seconds.
--
-- M1 hitstun is the weapon's M1 cooldown plus m1Advantage, so light and medium weapons
-- all link the same way at different speeds. At 0.20, a landed M1 string can only be
-- escaped with a parry, which is allowed during stun. M2 and E use flat values, so
-- landing one reliably leads into M1.
local m1Advantage = 0.20
-- A floor so fast weapons still stun.
local m1MinHitstun = 0.45
-- Greatsword-family M1s stun for less than their recovery, so a second M1 is a read.
local greatswordM1Hitstun = 1.0
local m2Hitstun = 1.10
local eHitstun = 1.00
-- WalkSpeed during weapon hitstun. It is low so that walking backward cannot escape.
local hitstunStunspeed = 1

-- Returns the hitstun in seconds for a landed hit of the given action.
local function computeHitstun(action, weaponName)
	if action == "M2" then
		return m2Hitstun
	elseif action == "E" then
		return eHitstun
	end
	local wc = weaponName and WeaponConfig[weaponName]
	if wc and wc.family == "Greatsword" then
		return greatswordM1Hitstun
	end
	local recovery = (wc and wc.client and wc.client.m1 and wc.client.m1.cooldown) or 0.5
	return math.max(recovery + m1Advantage, m1MinHitstun)
end

-- An M2 that lands while an M1 combo is open is a combo ender. It drives the victim
-- back along the ground, harder than a plain M2, and stuns longer. No M2 lifts the
-- victim: only the uppercut does. Combo is 1-indexed, so 2 means at least two M1s.
local m2FinisherMinCombo = 2
local m2FinisherPush = 40
local m2FinisherPushTime = 0.3
local m2FinisherStun = 1.2

-- The uppercut (slide + M1) lifts the attacker and the victim into a hang, so the
-- attacker can follow up in the air. Both get the Launched attribute for the hang, and
-- RunM1 then uses the ground combo instead of the aerial attack. The victim is stunned
-- and not ragdolled, because a ragdoll falls out of hitboxes.
local UC = WeaponConfig.Uppercut

local comboResetTime = 5
local comboResetTasks = {}
local playerM2Debounces = {}
-- The attack in flight for each character. The clash check reads the other fighter's
-- token from here.
local activeAttacks = setmetatable({}, { __mode = "k" })

local function getEquippedTool(plr)
	local currentCharacter = plr.Character
	if not currentCharacter then
		return nil
	end
	local tool = currentCharacter:FindFirstChildOfClass("Tool")
	if tool and tool.Parent == currentCharacter then
		return tool.Name
	end
	return nil
end

-- Holds an HRP at targetPos until the juggle ends. AlignPosition replicates to the
-- owner's client and moves the character there, so this works without network
-- ownership. yOnly holds the height and leaves the character free to move sideways.
local function makeHold(hrp, targetPos, yOnly)
	local att = Instance.new("Attachment")
	att.Name = "JuggleHold"
	att.Parent = hrp
	local ap = Instance.new("AlignPosition")
	ap.Name = "JuggleHold"
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.Position = targetPos
	if yOnly then
		ap.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		ap.MaxAxesForce = Vector3.new(0, 1e7, 0)
	else
		ap.MaxForce = math.huge
	end
	ap.Responsiveness = UC.Responsiveness
	ap.RigidityEnabled = false
	ap.ApplyAtCenterOfMass = true
	ap.Parent = hrp
	return att, ap
end

-- The victim hangs UC.Offset studs in front of the attacker, at the shared apex height,
-- so the follow-up M1 string reaches them.
local function victimApex(attackerHRP, apexY)
	local look = attackerHRP.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = (flat.Magnitude > 0.001) and flat.Unit or Vector3.zero
	local p = attackerHRP.Position + flat * UC.Offset
	return Vector3.new(p.X, apexY, p.Z)
end

-- The juggle in progress for each attacker, and the attacker juggling each victim. The
-- server owns the whole hang: the holds, the Launched attribute, and the timer. Each
-- swing in the juggle holds it for its own windup, each landed hit on the victim holds
-- it for UC.HangWindow more, and a whiff, an interrupt, a burst, or the timer ends it.
local juggles = setmetatable({}, { __mode = "k" })
local juggledBy = setmetatable({}, { __mode = "k" })

local function endJuggle(attacker)
	local j = juggles[attacker]
	if not j then
		return
	end
	juggles[attacker] = nil
	if juggledBy[j.victim] == attacker then
		juggledBy[j.victim] = nil
	end

	-- The timer thread calls this itself, so never cancel the running thread.
	local t = j.timer
	j.timer = nil
	if t and t ~= coroutine.running() then
		pcall(task.cancel, t)
	end
	for _, c in ipairs(j.conns) do
		c:Disconnect()
	end
	j.stopWatch()
	for _, inst in ipairs(j.holds) do
		inst:Destroy()
	end
	attacker:SetAttribute("Launched", nil)
	j.victim:SetAttribute("Launched", nil)
end

-- Keeps the juggle alive for at least duration more seconds, and the victim stunned for
-- as long.
local function holdJuggle(attacker, duration)
	local j = juggles[attacker]
	if not j then
		return
	end
	local endsAt = os.clock() + duration
	if endsAt <= j.endsAt then
		return
	end
	j.endsAt = endsAt
	if j.timer then
		pcall(task.cancel, j.timer)
	end
	j.timer = task.delay(duration, function()
		if juggles[attacker] == j then
			endJuggle(attacker)
		end
	end)
	StateHandler.SetStun(j.victim, true, duration + 0.05, hitstunStunspeed)
end

local function startJuggle(attacker, victim, attackerHRP, victimHRP, baseY)
	endJuggle(attacker)
	if juggledBy[victim] then
		endJuggle(juggledBy[victim])
	end

	local apexY = baseY + UC.RiseHeight
	local aAtt, aHold = makeHold(
		attackerHRP,
		Vector3.new(attackerHRP.Position.X, apexY, attackerHRP.Position.Z),
		true
	)
	local vAtt, vHold = makeHold(victimHRP, victimApex(attackerHRP, apexY), false)

	local j = {
		victim = victim,
		apexY = apexY,
		victimHold = vHold,
		holds = { aHold, aAtt, vHold, vAtt },
		conns = {},
		endsAt = 0,
		stopWatch = function() end,
	}
	juggles[attacker] = j
	juggledBy[victim] = attacker
	attacker:SetAttribute("Launched", true)
	victim:SetAttribute("Launched", true)

	-- The air string always starts a fresh count, so it is a full chain into the spike.
	StateHandler.SetState(attacker, "Combo", 0)

	holdJuggle(attacker, UC.HangWindow)

	local function stop()
		endJuggle(attacker)
	end
	-- The attacker is parried, hit, or downed.
	j.stopWatch = StateHandler.WatchInterrupt(attacker, nil, stop)
	-- The victim bursts out, is downed, or either fighter is ragdolled, dies, or leaves.
	table.insert(
		j.conns,
		victim:GetAttributeChangedSignal("Stunned"):Connect(function()
			if not victim:GetAttribute("Stunned") then
				stop()
			end
		end)
	)
	table.insert(
		j.conns,
		victim:GetAttributeChangedSignal("Downed"):Connect(function()
			if victim:GetAttribute("Downed") then
				stop()
			end
		end)
	)
	for _, c in ipairs({ attacker, victim }) do
		table.insert(
			j.conns,
			c:GetAttributeChangedSignal("Ragdolled"):Connect(function()
				if c:GetAttribute("Ragdolled") then
					stop()
				end
			end)
		)
		table.insert(
			j.conns,
			c.AncestryChanged:Connect(function()
				if not c.Parent then
					stop()
				end
			end)
		)
		local hum = c:FindFirstChildOfClass("Humanoid")
		if hum then
			table.insert(j.conns, hum.Died:Connect(stop))
		end
	end
end

-- A landed air hit on the victim keeps the hang going and moves the victim back in
-- front of the attacker, who may have turned or drifted.
local function refreshJuggle(attacker, attackerHRP)
	local j = juggles[attacker]
	if not j then
		return
	end
	j.victimHold.Position = victimApex(attackerHRP, j.apexY)
	holdJuggle(attacker, UC.HangWindow)
end

-- The air combo ender and the air M2 slam the victim down and end the juggle. The
-- attacker falls normally.
local function spikeVictim(attacker, victim)
	endJuggle(attacker)
	local hrp = victim:FindFirstChild("HumanoidRootPart")
	if hrp then
		local BV = Instance.new("BodyVelocity")
		BV.Name = "JuggleSpike"
		BV.MaxForce = Vector3.new(1e5, 1e5, 1e5)
		BV.P = 10000
		BV.Velocity = Vector3.new(0, -UC.SpikeSpeed, 0)
		BV.Parent = hrp
		game.Debris:AddItem(BV, UC.SpikeLife)
	end
	StateHandler.SetStun(victim, true, UC.SpikeStun, hitstunStunspeed)
end

-- Hitstop freezes the animations of both fighters on every client and locks the
-- victim's movement on the server for the freeze. The animation freeze is cosmetic.
local hitstopDefault = 0.12
-- The jump and rotation values of each victim in hitstop, restored when it ends.
local hitstopLocks = setmetatable({}, { __mode = "k" })

local function applyHitstop(plr, attackerChar, targetChar, action, duration)
	duration = duration or hitstopDefault

	ReplicateRemote:FireAllClients({
		Type = "Combat",
		Action = action,
		Func = "Hitstop",
		FolderName = getEquippedTool(plr),
	}, attackerChar, targetChar)

	-- A Stunned or Downed victim already has a hit reaction that owns their movement.
	-- Hitstop must not shorten it.
	local humanoid = targetChar:FindFirstChild("Humanoid")
	if not humanoid then
		return
	end
	if StateHandler.GetState(targetChar, "Stunned") then
		return
	end
	if StateHandler.GetState(targetChar, "Downed") then
		return
	end
	if hitstopLocks[targetChar] then
		return
	end

	hitstopLocks[targetChar] = {
		jumpP = humanoid.JumpPower,
		jumpH = humanoid.JumpHeight,
		autoRotate = humanoid.AutoRotate,
	}
	-- Hitstop uses the STUN priority so that a real stun starting during the freeze is not
	-- outranked. Jump and AutoRotate are not part of SpeedService, so they are saved here.
	SpeedService.Push(targetChar, "Hitstop", 0, SpeedService.Priority.STUN)
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false

	task.delay(duration, function()
		local saved = hitstopLocks[targetChar]
		hitstopLocks[targetChar] = nil
		if not saved then
			return
		end
		local h = targetChar:FindFirstChild("Humanoid")
		if not h then
			-- Pop the modifier anyway, so it cannot stay on a reused rig.
			SpeedService.Pop(targetChar, "Hitstop")
			return
		end
		-- A stun that started during the freeze has its own modifier, so popping this one is
		-- safe. Jump and AutoRotate belong to that stun until it ends.
		SpeedService.Pop(targetChar, "Hitstop")
		if StateHandler.GetState(targetChar, "Stunned") then
			return
		end
		h.JumpPower = saved.jumpP
		h.JumpHeight = saved.jumpH
		h.AutoRotate = saved.autoRotate
	end)
end

-- TODO: slash FX are disabled. Callers still pass their FX data, so the function stays.
local function emitSlash(char, folderPath, slashChild, partName) end

-- In comboMap, R plays SlashFXLeft, L plays SlashFXRight, and U plays SlashFXUp.
local function genericSwing(char, combo, cfg)
	local fx = cfg.swingFX
	if not fx then
		return
	end
	local m = cfg.comboMap and cfg.comboMap[combo]
	if not m then
		return
	end
	if m:find("R") then
		emitSlash(char, fx.folder, "SlashFXLeft", fx.rightPart)
	end
	if m:find("L") then
		emitSlash(char, fx.folder, "SlashFXRight", fx.rightPart)
	end
	if m:find("U") then
		emitSlash(char, fx.folder, "SlashFXUp", fx.upPart)
	end
end

local function setTrail(char, trailBlade, on)
	if not trailBlade then
		return
	end
	local model = char:FindFirstChild(trailBlade.model)
	local blade = model and model:FindFirstChild(trailBlade.part)
	if not blade then
		return
	end
	local t1 = blade:FindFirstChild("MeleeTrail")
	if t1 then
		t1.Enabled = on
	end
	local t2 = blade:FindFirstChild("MeleeTrail2")
	if t2 then
		t2.Enabled = on
	end
end

-- Leaves a fading black afterimage of the character for the M2 dash.
local function dashEff(char)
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
			game.Debris:AddItem(part, 0.5)
		end
	end
end

-- A combo-ender M2 drives the victim back harder and stuns longer. RunM2 decides this
-- once per swing, and the closure keeps the decision fixed for the whole swing. Both
-- pushes stay on the ground.
local function makeM2Knockback(isFinisher)
	return function(char, targetChar, targetHRP, attackerHRP, direction, knockbackDistance)
		if isFinisher then
			local lookVec = attackerHRP.CFrame.LookVector
			Helper.ApplyFlatKnockback(targetChar, lookVec, m2FinisherPush, m2FinisherPushTime)
			StateHandler.SetStun(targetChar, true, m2FinisherStun, hitstunStunspeed)
		else
			Helper.ApplyFlatKnockback(targetChar, direction, knockbackDistance, 0.2)
			StateHandler.SetStun(targetChar, true, m2Hitstun, hitstunStunspeed)
		end
	end
end

local function eKnockback(char, targetChar, targetHRP, attackerHRP, direction, knockbackDistance)
	Helper.ApplyKnockback(targetChar, direction, knockbackDistance * 2, 0.2)
	StateHandler.SetStun(targetChar, true, eHitstun, hitstunStunspeed)
end

-- CombatCore.CancelAttacks() - cancel any active attack in flight for a character
-- @char: the character
--
-- Cancels attack tokens, removes dash / lunge body movers, cleans up active attack state,
-- and cancels any live or subsequent hitboxes.
--
-- Return: nothing.
function module.CancelAttacks(char)
	if not char then
		return
	end
	local token = activeAttacks[char]
	if token then
		token.cancelled = true
		activeAttacks[char] = nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp then
		for _, mover in ipairs(hrp:GetChildren()) do
			if
				mover:IsA("BodyVelocity")
				or mover:IsA("LinearVelocity")
				or mover:IsA("BodyGyro")
			then
				if mover.Name ~= "JuggleHold" and mover.Name ~= "JuggleAlign" then
					mover:Destroy()
				end
			end
		end
	end
	StateHandler.RemoveStates(char, "Windup")
	StateHandler.RemoveStates(char, "Active")
	StateHandler.RemoveStates(char, "M1")
	StateHandler.RemoveStates(char, "M2")
	StateHandler.RemoveStates(char, "E")
	HitboxClass.CancelForCharacter(char)
end

function module.PlayHyperArmorIndicator(char)
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	local dangerFX = RP:FindFirstChild("assets")
		and RP.assets:FindFirstChild("FX")
		and RP.assets.FX:FindFirstChild("danger")
	if not dangerFX then
		return nil
	end

	local NewShield = dangerFX:Clone()
	game.Debris:AddItem(NewShield, 1)
	local WeldCon = Instance.new("WeldConstraint")
	WeldCon.Parent = NewShield
	NewShield.Parent = char
	local parrysfx = Instance.new("Sound")
	parrysfx.Parent = char:FindFirstChild("Torso") or char.HumanoidRootPart
	parrysfx.SoundId = "rbxassetid://7100154577"
	parrysfx.Volume = 0.5
	parrysfx.RollOffMaxDistance = 60
	parrysfx.RollOffMinDistance = 10
	parrysfx.RollOffMode = Enum.RollOffMode.Inverse
	NewShield.CFrame = char.HumanoidRootPart.CFrame * CFrame.new(0, 5, 0)
	WeldCon.Part0 = char.HumanoidRootPart
	WeldCon.Part1 = NewShield
	TweenService:Create(
		NewShield,
		TweenInfo.new(0.1, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),
		{ Transparency = 1, Color = Color3.fromRGB(255, 0, 0) }
	):Play()
	parrysfx:Play()
	game.Debris:AddItem(parrysfx, 3)
	return NewShield
end

-- The action argument is the replication tag: "M1", "M2", or "E". The ctx table holds
-- dmg, guardbreak, onDamage, xpMultiplier, xpName, applyKnockback, hitstopDuration,
-- and token.
local function resolveHit(plr, char, Hitbox, action, ctx)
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

			local isPlayer = Players:GetPlayerFromCharacter(targetChar)

			if humanoid and (not isPlayer or isPlayer ~= plr) and not alreadyHit[targetChar] then
				local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
				local attackerHRP = char:FindFirstChild("HumanoidRootPart")
				if not attackerHRP then
					return
				end
				-- A target without a root part is skipped, not the rest of the batch.
				if not targetHRP then
					continue
				end

				if StateHandler.GetState(char, "Stunned") then
					continue
				end

				if StateHandler.GetState(targetChar, "Dodging") then
					local _tp = game.Players:GetPlayerFromCharacter(targetChar)
					local targetPlrData = _tp and _tp.PlayerStats
					if targetPlrData then
						targetPlrData.Mana.Value =
							math.min(targetPlrData.Mana.Value + 8, targetPlrData.MaxMana.Value)
					end
					local sound = RP.assets.sounds.Dodged:Clone()
					sound.Parent = targetHRP
					sound:Play()
					local effect = RP.assets.FX.Dodged:Clone()
					effect.Parent = targetHRP
					effect.Enabled = true
					game.Debris:AddItem(sound, 3)
					game.Debris:AddItem(effect, 0.3)
					StateHandler.PlayDodgeGhost(targetChar)
					continue
				end

				local function doAttack(extraDmg, knockbackDistance)
					-- Non-hyperarmored moves (including multi-hit attacks) are interrupted when taking a hit.
					if not targetChar:GetAttribute("HyperArmor") then
						module.CancelAttacks(targetChar)
					end

					local direction = (targetHRP.Position - attackerHRP.Position).Unit
					-- Knockback runs before damage, so a hit that downs the target never stuns or
					-- juggles the downed body. The knockback closure is the only source of weapon
					-- hitstun. damageCalculator skips its own stun for the "Weapon" damage type.
					ctx.applyKnockback(
						char,
						targetChar,
						targetHRP,
						attackerHRP,
						direction,
						knockbackDistance
					)

					if ctx.onDamage then
						ctx.onDamage(plr, char, targetChar, ctx.dmg, extraDmg)
					else
						BuffService.ApplyDamage(plr, char, targetChar, ctx.dmg, extraDmg, "Weapon")
					end
					local xpName = ctx.xpName or getEquippedTool(plr)
					-- No XP for hitting a Downed body. It takes no damage and cannot fight back, so
					-- the XP would be free to farm.
					if
						targetChar.Humanoid.Health > 0
						and targetChar.Humanoid.MaxHealth < 10000
						and not StateHandler.GetState(targetChar, "Downed")
					then
						DataManager.AddWeaponXP(
							game.Players:GetPlayerFromCharacter(char),
							xpName,
							(ctx.dmg + extraDmg) * (ctx.xpMultiplier or 1)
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
					alreadyHit[targetChar] = true

					-- The endlag and the whiff recovery depend on whether the swing connected.
					if ctx.token then
						ctx.token.didHit = true
					end

					-- On-hit mana for the attacker: 2% of MaxMana on M1, 4% on M2 and E. It is here
					-- and not in BuffService, so the amount is the same with or without a buff. The
					-- action comes from the token, because the E path uses "M1" as its tag.
					if plr and plr:FindFirstChild("PlayerStats") then
						local stats = plr.PlayerStats
						local manaVal = stats:FindFirstChild("Mana")
						local maxManaVal = stats:FindFirstChild("MaxMana")
						if manaVal and maxManaVal and maxManaVal.Value > 0 then
							local tokenAction = ctx.token and ctx.token.action
							local pct = (tokenAction == "M1") and 0.02 or 0.04
							local restore = maxManaVal.Value * pct
							manaVal.Value = math.min(manaVal.Value + restore, maxManaVal.Value)
						end
					end
				end

				-- When the target is mid-attack, the fighter whose hitbox started first wins.
				local targetToken = activeAttacks[targetChar]
				if targetToken then
					local iAmArmored = (ctx.token and ctx.token.hyperArmored)
						or char:GetAttribute("HyperArmor")
					local targetArmored = targetToken.hyperArmored
						or targetChar:GetAttribute("HyperArmor")
					if
						targetToken.hitboxStart
						and ctx.token
						and ctx.token.hitboxStart
						and targetToken.hitboxStart < ctx.token.hitboxStart
					then
						-- The target started first. An armored move trades instead: it takes
						-- the hit and keeps swinging.
						if not iAmArmored then
							ctx.token.cancelled = true
							module.CancelAttacks(char)
							AnimationHandler.StopAnim(char, "ALL")
							Hitbox:Destroy()
							return
						end
					elseif not targetArmored then
						-- We started first, it is a tie, or the target is still in windup.
						-- An armored target is not cancelled.
						module.CancelAttacks(targetChar)
						AnimationHandler.StopAnim(targetChar, "ALL")
					end
				end
				if StateHandler.GetState(targetChar, "Parrying") then
					-- Immediately cancel the attacker's multi-hit attack and destroy any subsequent hitboxes
					Hitbox:Destroy()
					char:SetAttribute("HyperArmor", nil)
					if ctx.token then
						ctx.token.cancelled = true
					end
					module.CancelAttacks(char)

					-- Grant 0.3s of auto-parry frames to the parrying character
					targetChar:SetAttribute("AutoParryUntil", workspace:GetServerTimeNow() + 0.3)
					StateHandler.SetState(targetChar, "Parrying", true, 0.3)

					ReplicateRemote:FireAllClients({
						Type = "Combat",
						Action = action,
						Func = "Parry",
						FolderName = getEquippedTool(plr),
					}, char, targetChar)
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
					h1.Parent = char
					game.Debris:AddItem(h1, 0.1)
					parryE.Parent = char:WaitForChild("Torso")
					effect2.Parent = char:WaitForChild("Torso")
					clash.Parent = char:WaitForChild("Right Arm")
					parryE.Enabled = true
					effect2.Enabled = true
					clash:Emit(30)
					game.Debris:AddItem(clash, 0.7)
					game.Debris:AddItem(parryE, 0.7)
					game.Debris:AddItem(effect2, 0.7)
					StateHandler.SetStun(char, true, 0.85, 0.01)
					StateHandler.SetState(char, "CantAnything", true, 0.85)
					ParryService.ResetParry(game.Players:GetPlayerFromCharacter(targetChar))
					-- A landed parry relieves the parrier's guard bar.
					BlockResolver.OnParrySuccess(targetChar)
					local _tp = game.Players:GetPlayerFromCharacter(targetChar)
					local targetPlrData = _tp and _tp.PlayerStats
					if targetPlrData then
						targetPlrData.Mana.Value =
							math.min(targetPlrData.Mana.Value + 8, targetPlrData.MaxMana.Value)
					end
					AnimationHandler.StopAnim(char, "ALL")
					AnimationHandler.LoadAnim(
						char,
						"Parried",
						"rbxassetid://74891530644094",
						nil,
						false
					)
				elseif StateHandler.GetState(targetChar, "Blocking") then
					-- BlockResolver applies the guard bar and state effects and returns a verdict.
					-- Damage and FX vary per weapon, so they stay here.
					local class = (ctx.token and ctx.token.action) or action
					local verdict = BlockResolver.Resolve({
						attacker = char,
						target = targetChar,
						attackerHRP = attackerHRP,
						targetHRP = targetHRP,
						guardbreak = ctx.guardbreak,
						attackClass = class,
						dmg = ctx.dmg,
					})

					-- Because doAttack adds extraDmg to ctx.dmg, this makes the total chipDamage.
					local extra = verdict.chipDamage - ctx.dmg

					if verdict.outcome == "GuardBreak" then
						AnimationHandler.StopAnim(targetChar, "", "rbxassetid://96311777205911")
						if verdict.broke then
							-- The guard bar broke. GuardBarService already set the stun and
							-- the break animation.
							doAttack(extra, verdict.knockback)
						else
							-- The attack itself is a guard break, for example an M2, so it deals
							-- full damage.
							damageCalculator.CalculateDamage(
								char,
								targetChar,
								ctx.dmg,
								verdict.knockback,
								false,
								"Weapon"
							)
						end
						ReplicateRemote:FireAllClients({
							Type = "Combat",
							Action = action,
							Func = "GB",
							FolderName = getEquippedTool(plr),
						}, char, targetChar)
						ReplicateRemote:FireAllClients({
							Type = "Combat",
							Action = "Block",
							Func = "GB",
							FolderName = getEquippedTool(plr),
						}, char, targetChar)
					elseif verdict.outcome == "Bypass" then
						AnimationHandler.StopAnim(targetChar, "", "rbxassetid://96311777205911")
						doAttack(extra, verdict.knockback)
						ReplicateRemote:FireAllClients({
							Type = "Combat",
							Action = action,
							Func = "Blocked",
							FolderName = getEquippedTool(plr),
						}, char, targetChar)
					else
						-- A blocked hit deals only chip damage and a short stagger. It skips
						-- doAttack, because a block must not land the full weapon hitstun or give
						-- the attacker mana and XP. A nil damage type is true damage, because
						-- chipDamage is already final.
						local blockStun = 0.18
						-- The blocker can still move a little, unlike in a real hitstun.
						local blockStunSpeed = 8
						BlockResolver.OnAttackerLandedHit(char)
						local direction = (targetHRP.Position - attackerHRP.Position).Unit
						Helper.ApplyKnockback(targetChar, direction, verdict.knockback, 0.2)
						if verdict.chipDamage > 0 then
							damageCalculator.CalculateDamage(
								char,
								targetChar,
								verdict.chipDamage,
								0,
								false,
								nil,
								blockStun,
								blockStunSpeed
							)
						else
							StateHandler.SetStun(targetChar, true, blockStun, blockStunSpeed)
						end
						ReplicateRemote:FireAllClients({
							Type = "Combat",
							Action = action,
							Func = "Blocked",
							FolderName = getEquippedTool(plr),
						}, char, targetChar)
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
					ReplicateRemote:FireAllClients({
						Type = "Combat",
						Action = action,
						Func = "Hit",
						FolderName = getEquippedTool(plr),
					}, char, targetChar)
					doAttack(0, 5)
					applyHitstop(plr, char, targetChar, action, ctx.hitstopDuration)
				end
			end
		end
	end)
end

-- CombatCore.RunM1() - run one M1 swing on the server and resolve its hit
-- @plr: the attacking player
-- @cfg: the server.m1 entry of the weapon in WeaponConfig
-- @opts: optional hooks and values:
--        swingDispatch(char, combo) plays custom swing FX,
--        onWindupStart(char, combo) runs when the windup starts,
--        onDamage(plr, char, target, dmg, extraDmg) replaces the damage step,
--        xpMultiplier scales the weapon XP,
--        subType is the client movement state ("Lunge", "AirLunge", "Uppercut", or nil)
--
-- Yields for the windup.
--
-- Return: nothing.
function module.RunM1(plr, cfg, opts)
	opts = opts or {}
	local char = plr.Character
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return
	end

	local dmg = cfg.dmg
	local guardbreak = cfg.guardbreak
	local windupDelay = cfg.windup
	local maxCombo = cfg.maxCombo

	local Combo = StateHandler.GetState(char, "Combo")

	-- Only one attack per character can be in flight.
	if activeAttacks[char] then
		ReplicateRemote:FireClient(plr, {
			Type = "Combat",
			Action = "M1",
			Func = "ServerResponse",
			FolderName = getEquippedTool(plr),
		}, plr, "Declined")
		return
	end

	-- liveAt is when the hitbox opens. Boss AI times its parries to it.
	local token =
		{ cancelled = false, hitboxStart = nil, action = "M1", liveAt = os.clock() + windupDelay }
	activeAttacks[char] = token

	-- A swing in the juggle holds the hang through its own windup. If it misses the
	-- victim, the juggle ends when its hitbox closes.
	token.juggleSwing = juggles[char] ~= nil
	if token.juggleSwing then
		holdJuggle(char, windupDelay + 0.3)
	end
	-- The uppercut hangs both fighters relative to the attacker's footing at the start of
	-- the swing, before the attacker's own hop reaches the server.
	local swingBaseY = char.HumanoidRootPart.Position.Y

	-- An M1 has armor only when WeaponConfig flags it. The clash check always reads
	-- token.hyperArmored.
	local hyperArmored = (cfg.guardbreak or cfg.hyperArmor) and true or false
	token.hyperArmored = hyperArmored
	if hyperArmored then
		char:SetAttribute("HyperArmor", true)
		token.shield = module.PlayHyperArmorIndicator(char)
	end

	-- A stun or a down during the swing cancels it.
	local stopWatch = StateHandler.WatchInterrupt(char, windupDelay + 0.6, function()
		if hyperArmored then
			return
		end
		token.cancelled = true
		AnimationHandler.StopAnim(char, "ALL")
	end)
	local function finish()
		stopWatch()
		if hyperArmored then
			char:SetAttribute("HyperArmor", nil)
		end
		if token.shield then
			token.shield = nil
		end
		if activeAttacks[char] == token then
			activeAttacks[char] = nil
		end
	end
	local function abort()
		StateHandler.RemoveStates(char, "Windup")
		StateHandler.RemoveStates(char, "Active")
		if token.shield then
			token.shield:Destroy()
			token.shield = nil
		end
		-- The M1 slow lasts through the recovery. An interrupted swing must reset it here,
		-- or the attacker stays slow. ResetSpeed does nothing when no slow is stored.
		if cfg.setSpeed then
			Helper.ResetSpeed(char)
		end
		AnimationHandler.StopAnim(char, "ALL")
		if token.juggleSwing then
			endJuggle(char)
		end
		finish()
	end

	StateHandler.SetState(char, "CantAnything", true, windupDelay + 0.05)
	StateHandler.SetState(char, "Windup", true, windupDelay + 0.2)

	setTrail(char, cfg.trailBlade, true)

	-- Running and Sliding are client-set attributes and do not replicate, so the movement
	-- state comes from opts.subType. The server does not second-guess an airborne swing
	-- from Freefall: around a juggle the client and the server see Launched at different
	-- times, and a Freefall check turned the client's combo M1 into an air attack. A
	-- Launched player gets the ground combo, the same as on the client.
	local subType = opts.subType
	local launched = char:GetAttribute("Launched")
	local extraAtk = 0
	if launched then
		extraAtk = 0
	elseif subType == "Lunge" then
		extraAtk = 6
	elseif subType == "AirLunge" then
		extraAtk = 7
	elseif subType == "Uppercut" then
		extraAtk = 8
	else
		extraAtk = 0
	end

	local nextCombo
	if type(Combo) ~= "number" then
		nextCombo = 1
	else
		nextCombo = (Combo % maxCombo) + 1
	end
	StateHandler.SetState(char, "Combo", nextCombo)

	if comboResetTasks[plr] then
		task.cancel(comboResetTasks[plr])
	end
	comboResetTasks[plr] = task.delay(comboResetTime, function()
		StateHandler.RemoveStates(char, "Combo")
		comboResetTasks[plr] = nil
	end)

	-- The running attack (extraAtk 6) skips the setSpeed slow. With the slow, a sprinting
	-- target walks back out of range before the hitbox, and the lunge gains nothing.
	if extraAtk ~= 6 then
		if cfg.setSpeed then
			Helper.SetSpeed(char, cfg.setSpeed[1], cfg.setSpeed[2])
		end
	end

	-- The boost always fires. Against a target who runs away, the lunge also steers
	-- toward them during the windup. Steering is rate-limited, so a sharp cut, a dodge,
	-- or a parry still beats it. The token stops the lunge on a parry or a stun.
	if extraAtk == 6 then
		-- A nil speed means the lunge is off for this weapon.
		local lungeSpeed = DashConfig.Get("M1Lunge", getEquippedTool(plr))
		if lungeSpeed then
			local chaseUntil = windupDelay + (cfg.lungeWait or 0.4)
			LungeService.Start(char, lungeSpeed, chaseUntil, token)
		end
	end

	task.delay(0.2, function()
		if token.cancelled then
			return
		end
		ReplicateRemote:FireAllClients({
			Type = "Combat",
			Action = "M1",
			Func = "Swing",
			FolderName = getEquippedTool(plr),
		}, char)
	end)

	if opts.onWindupStart then
		local movePattern = (extraAtk ~= 0) and extraAtk or nextCombo
		opts.onWindupStart(char, movePattern)
	end

	task.wait(windupDelay - 0.1)

	if token.cancelled then
		abort()
		return
	end

	local oldCombo = nextCombo
	local newCombo = 0
	if extraAtk ~= 0 then
		newCombo = extraAtk
	end
	if newCombo ~= 0 then
		nextCombo = newCombo
		oldCombo = oldCombo - 1
	end

	if opts.swingDispatch then
		opts.swingDispatch(char, nextCombo)
	else
		genericSwing(char, nextCombo, cfg)
	end

	nextCombo = oldCombo

	task.wait(0.1)

	if token.cancelled then
		abort()
		return
	end

	-- The clash check compares hitbox start times.
	StateHandler.RemoveStates(char, "Windup")
	StateHandler.SetState(char, "Active", true, 0.25)
	token.hitboxStart = os.clock()

	local humrp = char.HumanoidRootPart
	local hitboxParams = {
		SizeOrPart = cfg.hitboxSize,
		SpatialOption = cfg.hitboxShape,
		Debug = false,
		DebounceTime = 0.5,
	}
	local Hitbox = HitboxClass.new(hitboxParams)
	Hitbox:WeldTo(humrp, cfg.hitboxOffset)
	Hitbox:Start()

	StateHandler.SetState(char, "M1", true, 0.2)

	-- Decided once and captured by the knockback closure, so it is fixed for the swing.
	local isUppercut = (extraAtk == 8)

	-- The juggle starts only when the uppercut connects, in m1Knockback. A whiffed
	-- uppercut is a normal M1 that can be punished: the attacker's client hop is small and
	-- lands at once.

	-- Only plain M1 hits use this. The uppercut and the combo-5 finisher have their own
	-- stuns.
	local m1Hitstun = computeHitstun("M1", getEquippedTool(plr))

	local function m1Knockback(
		kchar,
		ktargetChar,
		ktargetHRP,
		kattackerHRP,
		direction,
		knockbackDistance
	)
		local j = juggles[kchar]
		if isUppercut and not j then
			startJuggle(kchar, ktargetChar, kattackerHRP, ktargetHRP, swingBaseY)
		elseif j and j.victim == ktargetChar then
			-- No knockback in the air: its BodyVelocity fights the hold and drops the victim.
			token.hitJuggleVictim = true
			if StateHandler.GetState(kchar, "Combo") == maxCombo then
				spikeVictim(kchar, ktargetChar)
			else
				refreshJuggle(kchar, kattackerHRP)
			end
		elseif StateHandler.GetState(kchar, "Combo") == maxCombo then
			Helper.ApplyKnockback(ktargetChar, direction, knockbackDistance * 2, 0.2)
			StateHandler.SetStun(ktargetChar, true, 0.5, hitstunStunspeed)
		else
			Helper.ApplyKnockback(ktargetChar, direction, knockbackDistance, 0.2)
			StateHandler.SetStun(ktargetChar, true, m1Hitstun, hitstunStunspeed)
		end
	end

	resolveHit(plr, char, Hitbox, "M1", {
		dmg = dmg,
		guardbreak = guardbreak,
		onDamage = opts.onDamage,
		xpMultiplier = opts.xpMultiplier,
		xpName = cfg.xpName,
		applyKnockback = m1Knockback,
		hitstopDuration = cfg.hitstopDuration,
		token = token,
	})

	task.delay(0.1, function()
		Hitbox:Destroy()
		setTrail(char, cfg.trailBlade, false)
		StateHandler.RemoveStates(char, "Active")
		StateHandler.SetState(char, "Recovery", true, 0.25)
		if not token.didHit then
			StateHandler.SetState(char, "CantAnything", true, m1eWhiffRecovery)
		end
		-- A juggle swing that missed the victim drops both fighters.
		if token.juggleSwing and not token.hitJuggleVictim then
			endJuggle(char)
		end
		-- Release the slow 0.2 seconds after the 0.25-second recovery. Running attacks never
		-- took the slow.
		if cfg.setSpeed and extraAtk ~= 6 then
			task.delay(0.45, function()
				if char and char.Parent then
					Helper.ResetSpeed(char)
				end
			end)
		end
		finish()
	end)
end

-- CombatCore.RunM2() - run one M2 swing on the server and resolve its hit
-- @plr: the attacking player
-- @cfg: the server.m2 entry of the weapon in WeaponConfig
-- @opts: optional hooks and values:
--        swingM2(char) plays a custom swing,
--        onDamage(plr, char, target, dmg, extraDmg) replaces the damage step,
--        xpMultiplier scales the weapon XP
--
-- Yields for the windup.
--
-- Return: nothing.
function module.RunM2(plr, cfg, opts)
	opts = opts or {}
	local char = plr.Character
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return
	end

	local WINDUP_DELAY = cfg.windup
	local hitboxDuration = cfg.hitboxDuration or 0.2
	local postCooldown = cfg.postCooldown or 3

	local isBusy = false
	if activeAttacks[char] then
		isBusy = true
	elseif playerM2Debounces[plr] then
		isBusy = true
	elseif StateHandler.GetState(char, "M1") then
		isBusy = true
	elseif StateHandler.GetState(char, "M2") then
		isBusy = true
	elseif StateHandler.GetState(char, "CantAnything") then
		isBusy = true
	elseif StateHandler.GetState(char, "Blocking") then
		isBusy = true
	elseif StateHandler.GetState(char, "Stunned") then
		isBusy = true
	elseif StateHandler.GetState(char, "Dodging") then
		isBusy = true
	end
	if isBusy then
		ReplicateRemote:FireClient(plr, {
			Type = "Combat",
			Action = "M2",
			Func = "ServerResponse",
			FolderName = getEquippedTool(plr),
		}, plr, "Declined")
		return
	end

	-- Decide once, before the swing starts, whether this M2 is a combo ender.
	local comboNow = StateHandler.GetState(char, "Combo")
	local isFinisher = (type(comboNow) == "number" and comboNow >= m2FinisherMinCombo)
	local groundKnockback = makeM2Knockback(isFinisher)

	local token =
		{ cancelled = false, hitboxStart = nil, action = "M2", liveAt = os.clock() + WINDUP_DELAY }
	activeAttacks[char] = token
	playerM2Debounces[plr] = true

	-- An M2 in the juggle spikes the victim down. It holds the hang through its windup,
	-- and a miss drops both fighters, the same as an M1.
	token.juggleSwing = juggles[char] ~= nil
	if token.juggleSwing then
		holdJuggle(char, WINDUP_DELAY + hitboxDuration + 0.1)
	end
	local function m2Knockback(kchar, ktargetChar, ...)
		local j = juggles[kchar]
		if token.juggleSwing and j and j.victim == ktargetChar then
			token.hitJuggleVictim = true
			spikeVictim(kchar, ktargetChar)
		else
			groundKnockback(kchar, ktargetChar, ...)
		end
	end

	-- Every M2 is a guard break and has armor. With the HyperArmor attribute, SetStun
	-- does nothing on this character, so a hit still deals damage but does not stop the
	-- swing. The clash check reads token.hyperArmored.
	local hyperArmored = (cfg.guardbreak or cfg.hyperArmor) and true or false
	token.hyperArmored = hyperArmored
	if hyperArmored then
		char:SetAttribute("HyperArmor", true)
	end

	StateHandler.SetState(char, "CantAnything", true, WINDUP_DELAY + hitboxDuration + 0.5)
	StateHandler.SetState(char, "Windup", true, WINDUP_DELAY + 0.2)

	local stopWatch = StateHandler.WatchInterrupt(char, 3, function()
		if hyperArmored then
			return
		end
		token.cancelled = true
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp then
			for _, mover in ipairs(hrp:GetChildren()) do
				if mover:IsA("BodyVelocity") or mover:IsA("LinearVelocity") then
					mover:Destroy()
				end
			end
		end
		AnimationHandler.StopAnim(char, "ALL")
	end)
	local function finish()
		stopWatch()
		if hyperArmored then
			char:SetAttribute("HyperArmor", nil)
		end
		if activeAttacks[char] == token then
			activeAttacks[char] = nil
		end
	end

	local NewShield = module.PlayHyperArmorIndicator(char)

	-- Read the weapon now. A weapon swap during the delay must not change the dash of a
	-- swing that the old weapon started.
	local m2Weapon = getEquippedTool(plr)
	task.delay(0.3, function()
		if token.cancelled then
			return
		end
		-- No dash in the juggle: the victim is already in reach, and the dash overshoots.
		local m2Speed, m2Life = DashConfig.Get("M2", m2Weapon)
		if m2Speed and not token.juggleSwing then
			local BV = Instance.new("BodyVelocity", char.HumanoidRootPart)
			BV.MaxForce = Vector3.new(25000, 0, 25000)
			BV.Velocity = char.HumanoidRootPart.CFrame.lookVector * m2Speed
			game.Debris:AddItem(BV, m2Life)
		end
		dashEff(char)
	end)

	if cfg.setSpeed then
		Helper.SetSpeed(char, cfg.setSpeed[1], cfg.setSpeed[2])
	end
	task.delay(WINDUP_DELAY, function()
		if cfg.setSpeed then
			Helper.ResetSpeed(char)
		end
	end)

	task.delay(0.25, function()
		if token.cancelled then
			return
		end
		ReplicateRemote:FireAllClients({
			Type = "Combat",
			Action = "M2",
			Func = "Swing",
			FolderName = getEquippedTool(plr),
		}, char)
	end)

	task.wait(WINDUP_DELAY)

	if token.cancelled then
		StateHandler.RemoveStates(char, "Windup")
		if cfg.setSpeed then
			Helper.ResetSpeed(char)
		end
		if NewShield then
			NewShield:Destroy()
		end
		AnimationHandler.StopAnim(char, "ALL")
		if token.juggleSwing then
			endJuggle(char)
		end
		finish()
		task.delay(postCooldown, function()
			playerM2Debounces[plr] = nil
		end)
		return
	end

	StateHandler.RemoveStates(char, "Windup")
	StateHandler.SetState(char, "Active", true, hitboxDuration + 0.1)
	token.hitboxStart = os.clock()

	if opts.swingM2 then
		opts.swingM2(char)
	else
		local fx = cfg.swingFX
		if fx then
			emitSlash(char, fx.folder, fx.slash, fx.part)
		end
	end

	local humrp = char.HumanoidRootPart
	local hitboxParams = {
		SizeOrPart = cfg.hitboxSize,
		SpatialOption = cfg.hitboxShape,
		Debug = false,
		DebounceTime = 0.5,
	}
	local Hitbox = HitboxClass.new(hitboxParams)
	Hitbox:WeldTo(humrp, cfg.hitboxOffset)
	Hitbox:Start()

	StateHandler.SetState(char, "M2", true, hitboxDuration)

	resolveHit(plr, char, Hitbox, "M2", {
		dmg = cfg.dmg,
		guardbreak = cfg.guardbreak,
		onDamage = opts.onDamage,
		xpMultiplier = opts.xpMultiplier,
		xpName = cfg.xpName,
		applyKnockback = m2Knockback,
		hitstopDuration = cfg.hitstopDuration,
		token = token,
	})

	-- Replace the long lock from the start of the swing with the endlag for a hit or a
	-- whiff.
	task.delay(hitboxDuration, function()
		Hitbox:Destroy()
		StateHandler.RemoveStates(char, "Active")

		local endlag = token.didHit and m2EndlagHit or m2EndlagWhiff

		-- RemoveStates cancels the original timer, so the old lock cannot expire on top of
		-- this one.
		StateHandler.RemoveStates(char, "CantAnything")
		if endlag > 0 then
			StateHandler.SetState(char, "CantAnything", true, endlag)
		end
		StateHandler.SetState(char, "Recovery", true, endlag + 0.1)

		if token.juggleSwing and not token.hitJuggleVictim then
			endJuggle(char)
		end

		finish()
	end)

	task.delay(postCooldown, function()
		playerM2Debounces[plr] = nil
	end)
end

-- CombatCore.RunE() - run one E swing on the server and resolve its hit
-- @plr: the attacking player
-- @cfg: the server.e entry of the weapon in WeaponConfig
-- @opts: optional hooks and values:
--        onWindupStart(char) runs when the windup starts,
--        swingE(char) plays a custom swing,
--        onDamage(plr, char, target, dmg, extraDmg) replaces the damage step,
--        xpMultiplier scales the weapon XP
--
-- Yields for the windup.
--
-- Return: nothing.
function module.RunE(plr, cfg, opts)
	opts = opts or {}
	local char = plr.Character
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return
	end

	-- E is not a juggle option. Only M1 and M2 work in the air hang.
	if activeAttacks[char] or juggles[char] then
		ReplicateRemote:FireClient(plr, {
			Type = "Combat",
			Action = "E",
			Func = "ServerResponse",
			FolderName = getEquippedTool(plr),
		}, plr, "Declined")
		return
	end

	local windupDelay = cfg.windup
	local token =
		{ cancelled = false, hitboxStart = nil, action = "E", liveAt = os.clock() + windupDelay }
	activeAttacks[char] = token

	-- An E has armor only when WeaponConfig flags it.
	local hyperArmored = (cfg.guardbreak or cfg.hyperArmor) and true or false
	token.hyperArmored = hyperArmored
	if hyperArmored then
		char:SetAttribute("HyperArmor", true)
		token.shield = module.PlayHyperArmorIndicator(char)
	end

	local stopWatch = StateHandler.WatchInterrupt(char, windupDelay + 0.6, function()
		if hyperArmored then
			return
		end
		token.cancelled = true
		AnimationHandler.StopAnim(char, "ALL")
	end)
	local function finish()
		stopWatch()
		if hyperArmored then
			char:SetAttribute("HyperArmor", nil)
		end
		if token.shield then
			token.shield = nil
		end
		if activeAttacks[char] == token then
			activeAttacks[char] = nil
		end
	end
	local function abort()
		StateHandler.RemoveStates(char, "Windup")
		if token.shield then
			token.shield:Destroy()
			token.shield = nil
		end
		setTrail(char, cfg.trailBlade, false)
		AnimationHandler.StopAnim(char, "ALL")
		finish()
	end

	-- E starts combos, so the lock ends with the windup, the same as in RunM1.
	StateHandler.SetState(char, "CantAnything", true, windupDelay + 0.05)
	StateHandler.SetState(char, "Windup", true, windupDelay + 0.2)
	setTrail(char, cfg.trailBlade, true)

	if cfg.setSpeed then
		Helper.SetSpeed(char, cfg.setSpeed[1], cfg.setSpeed[2])
	end

	if opts.onWindupStart then
		opts.onWindupStart(char)
	end

	task.delay(0.4, function()
		if token.cancelled then
			return
		end
		ReplicateRemote:FireAllClients({
			Type = "Combat",
			Action = "M1",
			Func = "Swing",
			FolderName = getEquippedTool(plr),
		}, char)
	end)

	task.wait(windupDelay - 0.1)

	if token.cancelled then
		abort()
		return
	end

	if opts.swingE then
		opts.swingE(char)
	else
		local fx = cfg.swingFX
		if fx then
			emitSlash(char, fx.folder, fx.slash, fx.part)
		end
	end

	task.wait(0.1)
	if cfg.setSpeed then
		Helper.ResetSpeed(char)
	end

	if token.cancelled then
		abort()
		return
	end

	StateHandler.RemoveStates(char, "Windup")
	StateHandler.SetState(char, "Active", true, 0.25)
	token.hitboxStart = os.clock()

	local humrp = char.HumanoidRootPart
	local hitboxParams = {
		SizeOrPart = cfg.hitboxSize,
		SpatialOption = cfg.hitboxShape,
		Debug = false,
		DebounceTime = 0.5,
	}
	local Hitbox = HitboxClass.new(hitboxParams)
	Hitbox:WeldTo(humrp, cfg.hitboxOffset)
	Hitbox:Start()

	StateHandler.SetState(char, "M1", true, 0.2)

	resolveHit(plr, char, Hitbox, "M1", {
		dmg = cfg.dmg,
		guardbreak = cfg.guardbreak,
		onDamage = opts.onDamage,
		xpMultiplier = opts.xpMultiplier,
		xpName = cfg.xpName,
		applyKnockback = eKnockback,
		hitstopDuration = cfg.hitstopDuration,
		token = token,
	})

	-- RunM1 declines input until finish() releases activeAttacks, so this delay must match
	-- the lock above. Heavy weapons set a longer eRecovery in WeaponConfig.
	local eRecovery = cfg.eRecovery or 0.1

	task.delay(eRecovery, function()
		Hitbox:Destroy()
		setTrail(char, cfg.trailBlade, false)
		StateHandler.RemoveStates(char, "Active")
		StateHandler.SetState(char, "Recovery", true, 0.25)
		if not token.didHit then
			StateHandler.SetState(char, "CantAnything", true, m1eWhiffRecovery)
		end
		finish()
	end)
end

Players.PlayerRemoving:Connect(function(plr)
	if plr.Character then
		endJuggle(plr.Character)
	end
	playerM2Debounces[plr] = nil
	if comboResetTasks[plr] then
		task.cancel(comboResetTasks[plr])
		comboResetTasks[plr] = nil
	end
end)

-- CombatCore.BeginAttack() - register an attack in flight for clash checks
-- @char: the attacking character, a player or a mob
--
-- Players and mob AI share the registry.
--
-- Return: the attack token. Pass it to MarkHitbox and FinishAttack.
function module.BeginAttack(char)
	local token = { cancelled = false, hitboxStart = nil }
	activeAttacks[char] = token
	return token
end
-- CombatCore.GetAttack() - get the attack in flight of a character
-- @char: the character
--
-- Return: the attack token, or nil.
function module.GetAttack(char)
	return activeAttacks[char]
end
-- CombatCore.MarkHitbox() - record that the hitbox of an attack is live
-- @token: the attack token from BeginAttack, or nil
--
-- Return: nothing.
function module.MarkHitbox(token)
	if token then
		token.hitboxStart = os.clock()
	end
end
-- CombatCore.FinishAttack() - remove an attack from the registry
-- @char: the attacking character
-- @token: the attack token from BeginAttack
--
-- Does nothing if a newer attack replaced the token.
--
-- Return: nothing.
function module.FinishAttack(char, token)
	if activeAttacks[char] == token then
		activeAttacks[char] = nil
	end
end
-- CombatCore.ResolveClash() - decide a clash when an attack hits a fighter
-- @attackerToken: the token of the attack that hit
-- @targetChar: the character that was hit
--
-- Return: "lose" when the target's hitbox started first, "win" and the target's token
-- otherwise, or nil when the target is not attacking.
function module.ResolveClash(attackerToken, targetChar)
	local targetToken = activeAttacks[targetChar]
	if not targetToken then
		return nil
	end
	if
		targetToken.hitboxStart
		and attackerToken
		and attackerToken.hitboxStart
		and targetToken.hitboxStart < attackerToken.hitboxStart
	then
		return "lose"
	end
	return "win", targetToken
end

-- CombatCore.EmitSlash() - play a slash FX on a character
-- @char: the character
-- @folderPath: the FX folder path under ReplicatedStorage.assets.FX
-- @slashChild: the name of the slash template
-- @partName: the part to attach to when the character has no HumanoidRootPart
--
-- Slash FX are disabled, so this does nothing.
--
-- Return: nothing.
module.EmitSlash = emitSlash

return module
