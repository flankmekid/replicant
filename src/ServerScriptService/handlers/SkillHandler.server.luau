-- SPDX-License-Identifier: MIT
--
-- Checks and runs every skill cast: state, ownership, server cooldown, and mana and HP
-- cost. Then it activates buffs, gives offensive casts hyper armor, and runs the skill
-- in SkillFunctions or RacialSkills. The design is in docs/combat-design.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local DataManager = require(ServerScriptService.modules.dataManager)
local RaceConfig = require(ReplicatedStorage.modules.RaceConfig)
local SkillConfig = require(ReplicatedStorage.modules.SkillConfig)

local SkillFunctions = require(ServerScriptService.modules.SkillFunctions)
local BuffService = require(ServerScriptService.modules.BuffService)
local RacialSkills = require(ServerScriptService.modules.RacialSkills)

local CastSkillRemote = ReplicatedStorage.remotes.CastSkill
local serverCooldowns = {}

local function playHyperArmorIndicator(char)
	if not char or not char:FindFirstChild("HumanoidRootPart") then
		return
	end
	local dangerFX = ReplicatedStorage:FindFirstChild("assets")
		and ReplicatedStorage.assets:FindFirstChild("FX")
		and ReplicatedStorage.assets.FX:FindFirstChild("danger")
	if not dangerFX then
		return
	end

	local NewShield = dangerFX:Clone()
	game.Debris:AddItem(NewShield, 1)
	local WeldCon = Instance.new("WeldConstraint")
	WeldCon.Parent = NewShield
	NewShield.Parent = char
	local soundPart = char:FindFirstChild("Torso") or char.HumanoidRootPart
	local parrysfx = Instance.new("Sound")
	parrysfx.Parent = soundPart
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
end

-- The client arms its cooldown only when this reply says "Accepted", so a rejected
-- cast never puts the skill on cooldown.
local function reply(player, skillName, decision, cooldown)
	CastSkillRemote:FireClient(player, {
		Func = "CastResponse",
		Skill = skillName,
		Decision = decision,
		Cooldown = cooldown, -- Only on Accepted.
	})
end

CastSkillRemote.OnServerEvent:Connect(function(player, skillName, mouseHit)
	-- The reply uses the same remote, so ignore a table echoed back by the client.
	if type(skillName) ~= "string" then
		return
	end
	-- The racial skills aim with mouseHit.Position, so anything but a CFrame is dropped.
	if typeof(mouseHit) ~= "CFrame" then
		mouseHit = nil
	end

	local char = player.Character
	if not char or not char:FindFirstChild("Humanoid") or char.Humanoid.Health <= 0 then
		reply(player, skillName, "Declined")
		return
	end

	if
		char:GetAttribute("Stunned")
		or char:GetAttribute("CantAnything")
		or char:GetAttribute("Downed")
	then
		reply(player, skillName, "Declined")
		return
	end

	local skillInfo = SkillConfig.Skills[skillName]
	if not skillInfo then
		reply(player, skillName, "Declined")
		return
	end

	-- The player owns the skill if it is their racial skill, their unlocked awakened racial
	-- skill, or an unlocked spell.
	local isVerified = false

	local playerRace = player:FindFirstChild("PlayerStats")
		and player.PlayerStats:FindFirstChild("Race")
		and player.PlayerStats.Race.Value
	local isPrimaryRaceSkill = playerRace and SkillConfig.RaceSkills[playerRace] == skillName
	local isSecondRaceSkill = playerRace
		and SkillConfig.RaceSkillsSecond
		and SkillConfig.RaceSkillsSecond[playerRace] == skillName

	if isPrimaryRaceSkill then
		isVerified = true
	elseif isSecondRaceSkill then
		if DataManager.HasLineage(player, playerRace) then
			isVerified = true
		end
	else
		if DataManager.HasSpell(player, skillName) then
			isVerified = true
		end
	end

	if not isVerified then
		warn(`[SkillHandler] {player.Name} tried to cast unowned skill {skillName}.`)
		reply(player, skillName, "Declined")
		return
	end

	-- Find the handler before charging. The function name is the skill name without
	-- spaces: "Solar Flare" is SolarFlare. The racial function runs only for the player's
	-- own racial skill, never as a fallback for a spell without a function.
	local funcName = string.gsub(skillName, "%s+", "")
	local handler
	if SkillFunctions[funcName] then
		handler = function()
			SkillFunctions[funcName](player)
		end
	elseif isSecondRaceSkill and RacialSkills[funcName] then
		handler = function()
			RacialSkills[funcName](player, char, mouseHit)
		end
	elseif isPrimaryRaceSkill and RacialSkills[playerRace] then
		handler = function()
			RacialSkills[playerRace](player, char, mouseHit)
		end
	end
	if not handler then
		warn(`[SkillHandler] No function for {skillName}, cast by {player.Name}.`)
		reply(player, skillName, "Declined")
		return
	end

	if not serverCooldowns[player] then
		serverCooldowns[player] = {}
	end
	local lastUse = serverCooldowns[player][skillName] or 0
	if os.time() < lastUse then
		reply(player, skillName, "Declined")
		return
	end

	local manaCost = skillInfo.Mana or 0
	local hpCost = skillInfo.HPCost or 0

	local stats = player:FindFirstChild("PlayerStats")
	local mana = stats and stats:FindFirstChild("Mana")

	if not mana or mana.Value < manaCost then
		reply(player, skillName, "Declined")
		return
	end
	if char.Humanoid.Health <= hpCost then
		reply(player, skillName, "Declined")
		return
	end

	mana.Value -= manaCost
	char.Humanoid.Health -= hpCost

	local cooldown = skillInfo.Cooldown or 1
	serverCooldowns[player][skillName] = os.time() + cooldown

	-- Replicate the ultimate (slot 3 / C) or racial cooldown on the character so an
	-- awakened Seer can read it through SeerESP.
	local _, slotIdx = SkillConfig.FindSkillSlot(skillName)
	if slotIdx == 3 or isPrimaryRaceSkill or isSecondRaceSkill then
		char:SetAttribute("UltCooldownEnd", workspace:GetServerTimeNow() + cooldown)
		char:SetAttribute("UltSkillName", skillName)
	end

	reply(player, skillName, "Accepted", cooldown)

	-- BuffService knows only the weapon buffs. Other buff names do nothing there.
	if skillInfo.Type == "Buff" then
		BuffService.Activate(player, skillName)
	end

	-- Offensive casts get hyper armor for their cast window. SkillConfig can turn it off
	-- with HyperArmor = false or set the window with HyperArmorDuration.
	local armorSkill = (skillInfo.Type ~= "Buff") and (skillInfo.HyperArmor ~= false)
	if armorSkill then
		char:SetAttribute("HyperArmor", true)
		playHyperArmorIndicator(char)
		local armorWindow = skillInfo.HyperArmorDuration or 1.0
		task.delay(armorWindow, function()
			if char then
				char:SetAttribute("HyperArmor", nil)
			end
		end)
	end

	task.spawn(handler)
end)
