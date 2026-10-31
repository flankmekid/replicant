-- SPDX-License-Identifier: MIT
--
-- Shows the Void-stone shard, with its pickup prompt, only to a player whose
-- SidurguErrand quest is active at step 0.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local QuestUpdate = ReplicatedStorage.QuestSystem:WaitForChild("QuestUpdate")
local QuestStateRequest = ReplicatedStorage.QuestSystem:WaitForChild("QuestStateRequest")
local PickupRemote = ReplicatedStorage:WaitForChild("remotes"):WaitForChild("ShardPickup")

local questId = "SidurguErrand"
local shardPartName = "VoidStoneShard"

local shouldBeVisible = false
local currentPrompt: ProximityPrompt? = nil
local currentPromptConn: RBXScriptConnection? = nil

local function getShardPart(): BasePart?
	local p = Workspace:FindFirstChild(shardPartName, true)
	if p and p:IsA("BasePart") then
		return p
	end
	return nil
end

local function applyVisibilityToPart(shardPart: BasePart)
	if shouldBeVisible then
		shardPart.Transparency = 0
		local df = shardPart:FindFirstChild("DarkFlame")
		if df and df:IsA("ParticleEmitter") then
			df.Enabled = true
		end
		local dark = shardPart:FindFirstChild("Dark")
		if dark and dark:IsA("ParticleEmitter") then
			dark.Enabled = true
		end
		if currentPrompt then
			currentPrompt.Enabled = true
		end
	else
		shardPart.Transparency = 1
		local df = shardPart:FindFirstChild("DarkFlame")
		if df and df:IsA("ParticleEmitter") then
			df.Enabled = false
		end
		local dark = shardPart:FindFirstChild("Dark")
		if dark and dark:IsA("ParticleEmitter") then
			dark.Enabled = false
		end
		if currentPrompt then
			currentPrompt.Enabled = false
		end
	end
end

local function setupShard(shardPart: BasePart)
	local prompt = shardPart:FindFirstChildWhichIsA("ProximityPrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = "Void-stone Shard"
		prompt.ActionText = "Take"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 6
		prompt.RequiresLineOfSight = false
		prompt.Parent = shardPart
	end

	currentPrompt = prompt

	if currentPromptConn then
		currentPromptConn:Disconnect()
		currentPromptConn = nil
	end

	currentPromptConn = prompt.Triggered:Connect(function()
		shouldBeVisible = false
		applyVisibilityToPart(shardPart)
		PickupRemote:FireServer(questId)
	end)

	applyVisibilityToPart(shardPart)
end

local function setVisible(visible: boolean)
	shouldBeVisible = visible
	local part = getShardPart()
	if part then
		applyVisibilityToPart(part)
	end
end

local function checkState()
	local success, state = pcall(function()
		return QuestStateRequest:InvokeServer(questId)
	end)
	if not success or not state then
		return
	end
	setVisible(state.active and state.progress == 0)
end

-- Check if shard is already loaded or streams in later
local initPart = getShardPart()
if initPart then
	setupShard(initPart)
end

Workspace.DescendantAdded:Connect(function(desc)
	if desc.Name == shardPartName and desc:IsA("BasePart") then
		setupShard(desc)
	end
end)

QuestUpdate.OnClientEvent:Connect(function(action, payload)
	if action == "New" and payload and payload.Id == questId then
		checkState()
	elseif action == "Update" and payload and payload.Id == questId then
		checkState()
	elseif action == "Complete" and payload and payload.Id == questId then
		setVisible(false)
	elseif action == "ListUpdate" then
		checkState()
	end
end)

setVisible(false)
task.spawn(function()
	player:WaitForChild("PlayerStats", 15)
	task.wait(0.5)
	checkState()
end)
