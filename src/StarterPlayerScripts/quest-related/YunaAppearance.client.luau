-- SPDX-License-Identifier: MIT
--
-- Moves Yuna into view, and hides the lantern blocker, for a player whose Lantern quest
-- is at step 0 or 1, and handles her prompt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local QuestUpdate = ReplicatedStorage.QuestSystem:WaitForChild("QuestUpdate")
local QuestStateRequest = ReplicatedStorage.QuestSystem:WaitForChild("QuestStateRequest")
local PickupRemote = ReplicatedStorage:WaitForChild("remotes"):WaitForChild("YunaInteraction", 10)

local quest_id = "Lantern"
local isTargetVisible = false
local promptConn: RBXScriptConnection? = nil

local function getYuna(): Model?
	local m = Workspace:FindFirstChild("Yuna", true)
	if m and m:IsA("Model") then
		return m
	end
	return nil
end

local function applyVisibility()
	local characterModel = getYuna()
	if characterModel then
		if isTargetVisible then
			characterModel:PivotTo(CFrame.new(2503.724, 121.087, -3260.104))
		else
			characterModel:PivotTo(CFrame.new(2503.724, 106.087, -3260.104))
		end

		local torso = characterModel:FindFirstChild("Torso")
		local prompt = torso and torso:FindFirstChildWhichIsA("ProximityPrompt")
		if prompt and not promptConn then
			promptConn = prompt.Triggered:Connect(function()
				if PickupRemote then
					PickupRemote:FireServer(quest_id)
				end
			end)
		end
	end

	local lanternModel = Workspace:FindFirstChild("lanternvis2", true)
	if lanternModel then
		for _, p in pairs(lanternModel:GetChildren()) do
			if p:IsA("BasePart") then
				p.Transparency = if isTargetVisible then 1 else 0
				p.CanCollide = not isTargetVisible
			end
		end
	end
end

local function setVisible(visible: boolean)
	isTargetVisible = visible
	applyVisibility()
end

local function checkState()
	local success, state = pcall(function()
		return QuestStateRequest:InvokeServer(quest_id)
	end)
	if not success or not state then
		return
	end
	setVisible(state.active and state.progress == 0 or state.progress == 1)
end

Workspace.DescendantAdded:Connect(function(desc)
	if desc.Name == "Yuna" or desc.Name == "lanternvis2" then
		applyVisibility()
	end
end)

QuestUpdate.OnClientEvent:Connect(function(action, payload)
	if action == "New" and payload and payload.Id == quest_id then
		checkState()
	elseif action == "Update" and payload and payload.Id == quest_id then
		checkState()
	elseif action == "Complete" and payload and payload.Id == quest_id then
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
