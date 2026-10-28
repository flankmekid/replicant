-- SPDX-License-Identifier: MIT
--
-- Shows the dash effect on the character for a ground dash.

-- Each character has its own copy of this script, so a copy serves only the player of
-- its own character. An honest client fires this at most once per 0.3 s, so faster
-- requests are spam that would flood the server with effects.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local ownerChar = script:FindFirstAncestorOfClass("Model")
local minInterval = 0.25
local lastEffect = 0

-- Temporarily cloaks a character's visible body parts, accessories, face decal, and equipped
-- weapon for duration seconds (used by Ancestor's Bat Blink and Seer's Phantom Dash).
local function cloakCharacter(char, duration)
	local saved = {}
	for _, desc in ipairs(char:GetDescendants()) do
		if (desc:IsA("BasePart") or desc:IsA("Decal")) and desc.Name ~= "HumanoidRootPart" then
			if desc.Transparency < 1 then
				saved[desc] = desc.Transparency
				desc.Transparency = 1
			end
		end
	end
	task.delay(duration, function()
		for inst, oldTrans in pairs(saved) do
			if inst and inst.Parent then
				-- Respect Maw's limb-cripple transparency if a limb was bitten during the dash.
				if
					(inst.Name == "Left Arm" and char:GetAttribute("CrippledArm"))
					or (inst.Name == "Left Leg" and char:GetAttribute("CrippledLeg"))
				then
					continue
				end
				inst.Transparency = oldTrans
			end
		end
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
		-- Ancestor Bat Blink: cloak for 0.42s and burst into a swarm of crimson/black bats.
		cloakCharacter(char, 0.42)
		local gunHandle = ReplicatedStorage.assets:FindFirstChild("gunHandle")
		local batSource = gunHandle
			and gunHandle:FindFirstChild("Laser2")
			and gunHandle.Laser2:FindFirstChild("Attachment")
			and gunHandle.Laser2.Attachment:FindFirstChild("butterfly")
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
			task.delay(0.42, function()
				if bats and bats.Parent then
					bats.Enabled = false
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
					p:Emit(10)
				end
			end
			Debris:AddItem(bClone, 1.0)
		end
		return
	elseif lineageUnlocked and raceVal == "Seer" then
		-- Seer Phantom Step: cloak for the 0.30s dash with a brief purple void glint.
		cloakCharacter(char, 0.30)
		local pGlow = ReplicatedStorage.Magic:FindFirstChild("PurpleGlow")
		if pGlow and pGlow:FindFirstChild("Glow") then
			local g = pGlow.Glow:Clone()
			g.Parent = hrp
			Debris:AddItem(g, 0.45)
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
