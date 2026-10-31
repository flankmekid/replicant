--!strict
-- SPDX-License-Identifier: MIT
--
-- Applies graphics and performance settings on the client. Manages global shadows,
-- terrain grass decoration, post-processing filters, particle emitters/trails/beams,
-- and Potato Mode (flat SmoothPlastic materials and disabled cast shadows).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))

local player = Players.LocalPlayer

---------------------------------------------------------------------------------------
-- Shadows and Foliage
---------------------------------------------------------------------------------------

local function applyShadows()
	local enabled = Settings.Get("GlobalShadows") and not Settings.Get("PotatoMode")
	Lighting.GlobalShadows = enabled
end

local function applyGrass()
	local enabled = Settings.Get("TerrainGrass") and not Settings.Get("PotatoMode")
	pcall(function()
		(Workspace.Terrain :: any).Decoration = enabled
	end)
end

---------------------------------------------------------------------------------------
-- Post-Processing Effects
---------------------------------------------------------------------------------------

local POST_EFFECT_CLASSES: { [string]: boolean } = {
	BloomEffect = true,
	DepthOfFieldEffect = true,
	SunRaysEffect = true,
	BlurEffect = true,
}

local originalPostEffects: { [Instance]: boolean } = {}

local function applyPostProcessing()
	local enabled = Settings.Get("PostProcessing") and not Settings.Get("PotatoMode")

	for _, desc in ipairs(Lighting:GetDescendants()) do
		if POST_EFFECT_CLASSES[desc.ClassName] then
			local effect = desc :: PostEffect
			if originalPostEffects[effect] == nil then
				originalPostEffects[effect] = effect.Enabled
			end
			effect.Enabled = if enabled then (originalPostEffects[effect] ~= false) else false
		end
	end
end

Lighting.DescendantAdded:Connect(function(desc)
	if POST_EFFECT_CLASSES[desc.ClassName] then
		local effect = desc :: PostEffect
		if originalPostEffects[effect] == nil then
			originalPostEffects[effect] = effect.Enabled
		end
		local enabled = Settings.Get("PostProcessing") and not Settings.Get("PotatoMode")
		if not enabled then
			effect.Enabled = false
		end
	end
end)

---------------------------------------------------------------------------------------
-- Particle Effects (ParticleEmitters, Trails, Beams)
---------------------------------------------------------------------------------------

local originalVisuals: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function shouldShowParticles(): boolean
	return Settings.Get("ParticleEffects") and not Settings.Get("PotatoMode")
end

local function applyVisual(desc: Instance, show: boolean)
	if desc:IsA("ParticleEmitter") or desc:IsA("Trail") or desc:IsA("Beam") then
		local visual = desc :: any
		if originalVisuals[visual] == nil then
			originalVisuals[visual] = visual.Enabled
		end
		visual.Enabled = if show then (originalVisuals[visual] ~= false) else false
	end
end

local function applyParticles()
	local show = shouldShowParticles()
	for _, desc in ipairs(Workspace:GetDescendants()) do
		applyVisual(desc, show)
	end
end

Workspace.DescendantAdded:Connect(function(desc)
	if not shouldShowParticles() then
		applyVisual(desc, false)
	end
end)

---------------------------------------------------------------------------------------
-- Potato Mode (Flat SmoothPlastic materials and disabled cast shadows)
---------------------------------------------------------------------------------------

type PartBackup = {
	Material: Enum.Material,
	CastShadow: boolean,
}

local originalParts: { [BasePart]: PartBackup } = setmetatable({}, { __mode = "k" }) :: any
local isPotatoModeActive = false
local potatoBatchRunning = false

local function isCharacterDescendant(part: BasePart): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			return true
		end
		if Players:GetPlayerFromCharacter(model) then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

local function applyPartPotato(part: BasePart)
	if isCharacterDescendant(part) or part:IsA("Terrain") then
		return
	end
	if originalParts[part] == nil then
		originalParts[part] = {
			Material = part.Material,
			CastShadow = part.CastShadow,
		}
	end
	part.Material = Enum.Material.SmoothPlastic
	part.CastShadow = false
end

local function restorePart(part: BasePart, backup: PartBackup)
	if part and part.Parent then
		part.Material = backup.Material
		part.CastShadow = backup.CastShadow
	end
end

local function applyPotatoMode()
	local potato = Settings.Get("PotatoMode") == true
	if potato == isPotatoModeActive then
		return
	end
	isPotatoModeActive = potato

	-- Update shadows, foliage, post-processing, and particles to reflect potato mode
	applyShadows()
	applyGrass()
	applyPostProcessing()
	applyParticles()

	if potatoBatchRunning then
		return
	end
	potatoBatchRunning = true

	task.spawn(function()
		if isPotatoModeActive then
			local count = 0
			for _, desc in ipairs(Workspace:GetDescendants()) do
				if not isPotatoModeActive then
					break
				end
				if desc:IsA("BasePart") then
					applyPartPotato(desc)
					count += 1
					if count % 350 == 0 then
						task.wait()
					end
				end
			end
		else
			local count = 0
			for part, backup in pairs(originalParts) do
				if isPotatoModeActive then
					break
				end
				restorePart(part, backup)
				count += 1
				if count % 350 == 0 then
					task.wait()
				end
			end
			table.clear(originalParts)
		end
		potatoBatchRunning = false
	end)
end

Workspace.DescendantAdded:Connect(function(desc)
	if isPotatoModeActive and desc:IsA("BasePart") then
		applyPartPotato(desc)
	end
end)

---------------------------------------------------------------------------------------
-- Listeners and Initialization
---------------------------------------------------------------------------------------

local function onSettingChanged()
	applyShadows()
	applyGrass()
	applyPostProcessing()
	applyParticles()
	applyPotatoMode()
end

Settings.Changed("GlobalShadows", applyShadows)
Settings.Changed("TerrainGrass", applyGrass)
Settings.Changed("PostProcessing", applyPostProcessing)
Settings.Changed("ParticleEffects", applyParticles)
Settings.Changed("PotatoMode", onSettingChanged)

-- Initial run
applyShadows()
applyGrass()
applyPostProcessing()
applyParticles()
if Settings.Get("PotatoMode") then
	applyPotatoMode()
end
