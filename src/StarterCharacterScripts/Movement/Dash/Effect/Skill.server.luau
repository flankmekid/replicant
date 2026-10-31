-- SPDX-License-Identifier: MIT
--
-- Shows the dash effect on the character for a ground dash.

-- Each character has its own copy of this script, so a copy serves only the player of
-- its own character. An honest client fires this at most once per 0.3 s, so faster
-- requests are spam that would flood the server with effects.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local StateHandler = require(ReplicatedStorage.modules.stateHandler)

local ownerChar = script:FindFirstAncestorOfClass("Model")
local minInterval = 0.25
local lastEffect = 0

local currentCloakToken = 0
local savedCloakTransparencies = {}

local hum = ownerChar and ownerChar:FindFirstChildOfClass("Humanoid")
if hum then
	hum.Died:Connect(function()
		ownerChar:SetAttribute("Cloaked", nil)
		table.clear(savedCloakTransparencies)
	end)
end

-- Temporarily cloaks a character's visible body parts, accessories, face decal, and equipped
-- weapon for duration seconds (used by Ancestor's Bat Blink and Seer's Phantom Dash).
-- Robust against rapid dash spam, combat interactions, and race condition desyncs.
local function cloakCharacter(char, duration)
	currentCloakToken += 1
	local thisToken = currentCloakToken
	char:SetAttribute("Cloaked", true)

	-- Only capture true baseline transparencies if not already cloaked
	local isAlreadyCloaked = (thisToken > 1 and next(savedCloakTransparencies) ~= nil)
	if not isAlreadyCloaked then
		table.clear(savedCloakTransparencies)
		for _, desc in ipairs(char:GetDescendants()) do
			if (desc:IsA("BasePart") or desc:IsA("Decal")) and desc.Name ~= "HumanoidRootPart" then
				if desc.Transparency < 0.7 then
					savedCloakTransparencies[desc] = desc.Transparency
				end
			end
		end
	end

	-- Apply full cloak to all visual parts & decals
	for _, desc in ipairs(char:GetDescendants()) do
		if (desc:IsA("BasePart") or desc:IsA("Decal")) and desc.Name ~= "HumanoidRootPart" then
			desc.Transparency = 1
		end
	end

	task.delay(duration, function()
		if not char or not char.Parent then
			return
		end
		-- If a newer dash has occurred during this duration, let that newer dash handle uncloaking
		if currentCloakToken ~= thisToken then
			return
		end

		char:SetAttribute("Cloaked", nil)

		local player = game:GetService("Players"):GetPlayerFromCharacter(char)
		local stats = player and player:FindFirstChild("PlayerStats")
		local raceVal = stats and stats:FindFirstChild("Race") and stats.Race.Value

		for inst, oldTrans in pairs(savedCloakTransparencies) do
			if inst and inst.Parent then
				-- Respect Maw's limb-cripple transparency if a limb was bitten during the dash.
				if
					(inst.Name == "Left Arm" and char:GetAttribute("CrippledArm"))
					or (inst.Name == "Left Leg" and char:GetAttribute("CrippledLeg"))
				then
					inst.Transparency = 1
					continue
				end

				-- Respect race-specific invisibilities
				if inst.Name == "Head" and (raceVal == "Seer" or raceVal == "Maw") then
					inst.Transparency = 1
					continue
				end
				if
					inst:IsA("Decal")
					and inst.Name == "Face"
					and (raceVal == "Seer" or raceVal == "Maw")
				then
					inst.Transparency = 1
					continue
				end
				if inst.Name == "Right Arm" and raceVal == "Cruor" then
					inst.Transparency = 1
					continue
				end

				-- If oldTrans was corrupted (>= 0.7), restore to 0
				if oldTrans >= 0.7 then
					inst.Transparency = 0
				else
					inst.Transparency = oldTrans
				end
			end
		end

		-- Fallback safety pass on standard character limbs to ensure the player is never left invisible
		for _, child in ipairs(char:GetChildren()) do
			if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" then
				local shouldBeInvisible = (
					child.Name == "Head" and (raceVal == "Seer" or raceVal == "Maw")
				)
					or (child.Name == "Right Arm" and raceVal == "Cruor")
					or (child.Name == "Left Arm" and char:GetAttribute("CrippledArm"))
					or (child.Name == "Left Leg" and char:GetAttribute("CrippledLeg"))

				if shouldBeInvisible then
					child.Transparency = 1
				elseif child.Transparency > 0.05 then
					child.Transparency = 0
				end
			end
		end

		table.clear(savedCloakTransparencies)
	end)
end

script.Parent.OnServerEvent:Connect(function(plr)
	local char = plr.Character
	if char ~= ownerChar or not char:FindFirstChild("HumanoidRootPart") then
		return
	end
	local now = os.clock()
	if now - lastEffect < minInterval then
		return
	end
	lastEffect = now

	local hrp = char.HumanoidRootPart
	local stats = plr:FindFirstChild("PlayerStats")
	local raceVal = stats and stats:FindFirstChild("Race") and stats.Race.Value
	local lineageUnlocked = char:GetAttribute("LineageUnlocked") == true

	if lineageUnlocked and raceVal == "Ancestor" then
		-- Ancestor Bat Blink: 0.30s of true i-frames, cloak for 0.42s and burst into a swarm of crimson/black bats.
		char:SetAttribute("Invulnerable", true)
		StateHandler.SetState(char, "Dodging", true, 0.30)
		task.delay(0.30, function()
			if char and char.Parent then
				char:SetAttribute("Invulnerable", nil)
			end
		end)

		cloakCharacter(char, 0.42)
		local gunHandle = ReplicatedStorage.assets:FindFirstChild("gunHandle")
		local batSource = gunHandle
			and gunHandle:FindFirstChild("Laser2")
			and gunHandle.Laser2:FindFirstChild("butterfly")
		if batSource then
			local att = Instance.new("Attachment")
			att.Name = "BatBlinkAtt"
			att.Parent = hrp
			local bats = batSource:Clone()
			bats.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(20, 0, 5)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 15, 30)),
			})
			bats.Rate = 45
			bats.Enabled = true
			bats.Parent = att
			bats:Emit(18)
			local partic = batSource.Parent:FindFirstChild("ParticleEmitter"):Clone()
			partic.Enabled = true
			partic.Parent = att
			task.delay(0.42, function()
				if bats and bats.Parent then
					bats.Enabled = false
				end
				if partic and partic.Parent then
					partic.Enabled = false
				end
			end)
			Debris:AddItem(att, 1.2)
		end
		local blood = ReplicatedStorage.assets.FX:FindFirstChild("BloodHitEff")
		if blood and blood:FindFirstChild("Attachment") then
			local bClone = blood.Attachment:Clone()
			bClone.Parent = hrp
			for _, p in ipairs(bClone:GetChildren()) do
				if p:IsA("ParticleEmitter") then
					p:Emit(4)
				end
			end
			Debris:AddItem(bClone, 0.5)
		end
		return
	elseif lineageUnlocked and raceVal == "Seer" then
		-- Seer Phantom Step: cloak for the 0.30s dash with a brief purple void glint.
		cloakCharacter(char, 0.30)
		local pGlow = ReplicatedStorage.Magic:FindFirstChild("PurpleGlow")
		if pGlow and pGlow:FindFirstChild("Glow") then
			local g = pGlow.Glow:Clone()
			g.Parent = hrp
			Debris:AddItem(g, 0.30)
		end
	end

	local Effect = ReplicatedStorage.effects.DashEffect:Clone()
	Debris:AddItem(Effect, 2)
	local Weld = Instance.new("Weld")
	Weld.Part0 = hrp
	Effect.Parent = hrp
	Weld.Parent = hrp.DashEffect
	Weld.Part1 = hrp.DashEffect
	task.wait(0.5)
	if Effect and Effect:FindFirstChild("Attachment") then
		Effect.Attachment.ParticleEmitter.Enabled = false
	end
	Weld:Destroy()
end)

local lastDelete = 0

script.Parent.Parent.EffectDelete.OnServerEvent:Connect(function(plr)
	local char = plr.Character
	if char ~= ownerChar or not char:FindFirstChild("HumanoidRootPart") then
		return
	end
	local now = os.clock()
	if now - lastDelete < minInterval then
		return
	end
	lastDelete = now
	if char.HumanoidRootPart:FindFirstChild("DashEffect") then
		char.HumanoidRootPart:FindFirstChild("DashEffect").Attachment.ParticleEmitter.Enabled =
			false
	end
end)
