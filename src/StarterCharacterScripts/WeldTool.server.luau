-- SPDX-License-Identifier: MIT
--
-- Shows the unequipped weapon on the character's back. The back model comes from
-- ReplicatedStorage.WeldTools, by tool name, and is removed when the tool is equipped.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BackTools = ReplicatedStorage:WaitForChild("WeldTools")

local Character = script.Parent
local Player = game.Players:GetPlayerFromCharacter(Character)
local Torso = Character:WaitForChild("Torso", 5)

local weaponModel = nil

local function Weld(weldMe, toThis)
	local weld = Instance.new("Weld")
	weld.Part0 = weldMe
	weld.Part1 = toThis
	weld.C0 = weldMe.CFrame:ToObjectSpace(toThis.CFrame)
	-- Parent the weld to weldMe so destroying weaponModel cleans up the weld too.
	weld.Parent = weldMe
end

local function destroyWeaponModel()
	if weaponModel then
		weaponModel:Destroy()
		weaponModel = nil
	end
end

Character.ChildAdded:Connect(function(child)
	if child:IsA("Tool") and BackTools:FindFirstChild(child.Name) then
		destroyWeaponModel()
	end
end)

Character.ChildRemoved:Connect(function(child)
	if not child:IsA("Tool") then
		return
	end
	local Model = BackTools:FindFirstChild(child.Name)
	if not Model or not Torso then
		return
	end
	destroyWeaponModel()
	weaponModel = Model:Clone()
	weaponModel:SetPrimaryPartCFrame(Torso.CFrame)
	weaponModel.Parent = Character
	Weld(weaponModel.PrimaryPart, Torso)
end)

if Player and Player:FindFirstChild("StarterGear") and Torso then
	for _, weap in pairs(Player.StarterGear:GetChildren()) do
		if BackTools:FindFirstChild(weap.Name) then
			destroyWeaponModel()
			local Model = BackTools:FindFirstChild(weap.Name)
			weaponModel = Model:Clone()
			weaponModel:SetPrimaryPartCFrame(Torso.CFrame)
			weaponModel.Parent = Character
			Weld(weaponModel.PrimaryPart, Torso)
			break
		end
	end
end

Character.Destroying:Connect(destroyWeaponModel)
