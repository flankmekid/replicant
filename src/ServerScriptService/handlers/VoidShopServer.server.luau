-- SPDX-License-Identifier: MIT
--
-- Sells what Void Shards buy (VoidShardConfig) and runs the consumables. Two shops sell
-- them: the Void tab of the rest menu at any spire, and the Void Merchant, who stands
-- at one of the spots in workspace.VoidMerchantSpots from nightfall to dawn, a different
-- one each night. Every spot has a camp all the time, so players learn where to look. The server checks the place, the
-- price, and the item for every buy, because the client can send anything.
--
-- The consumables are stackable tools in ServerStorage.Equipment, made here at start
-- if the place has none. The merchant is the model at ServerStorage.RiftAssets, named
-- "Void Merchant", or a plain hooded figure when the place has none.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local DataManager = require(ServerScriptService.modules.dataManager)
local InventoryManager = require(ServerScriptService.modules.inventoryManager)
local WorldEvents = require(ServerScriptService.modules.WorldEvents)
local VoidShardConfig = require(ReplicatedStorage.modules.VoidShardConfig)
local SkillConfig = require(ReplicatedStorage.modules.SkillConfig)
local VoidVisuals = require(ServerScriptService.modules.VoidVisuals)
local QuestManager = require(ServerScriptService.modules.QuestServer)

local shopFolder = ReplicatedStorage:WaitForChild("VoidShop")
local shopRemote = shopFolder:WaitForChild("Shop") :: RemoteFunction
local openShopRemote = shopFolder:WaitForChild("OpenShop") :: RemoteEvent

local consumableTag = "VoidConsumable"
local merchantMarkerId = "VoidMerchant"
local maxStack = 20
local merchantRange = 25
local maxWeaponLevel = 25
-- The Mastery Tome passes this to AddWeaponXP, which gives ten XP per point.
local tomeXP = 100

local draughtHealShare = 0.35
local draughtDuration = 6
local draughtTicks = 12
local draughtCooldown = 60
local veilDuration = 120

local color = VoidShardConfig.Color
local draughtReadyAt: { [Player]: number } = {}

local merchant: Model? = nil
local lastSpot: BasePart? = nil
local campLights: { PointLight } = {}

-- The purchase sound of every shop in the game, from the buyer.
local function playPurchaseSound(player: Player)
	local torso = player.Character and player.Character:FindFirstChild("Torso")
	if not torso then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxassetid://10066947742"
	sound.Parent = torso
	sound:Play()
	game:GetService("Debris"):AddItem(sound, 2)
end

local function tell(player: Player, title: string, body: string?)
	WorldEvents.Announce(title, body, color, { player }, "Void")
end

-- Consumables.

local function makeConsumableTool(itemId: string, toolName: string): Tool
	local tool = Instance.new("Tool")
	tool.Name = toolName
	tool.CanBeDropped = false
	tool:SetAttribute("IsStackable", true)
	tool:SetAttribute("MaxStack", maxStack)
	tool:SetAttribute("ItemId", itemId)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.5, 1.1, 0.5)
	handle.Material = Enum.Material.Neon
	handle.Color = color
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	CollectionService:AddTag(tool, consumableTag)
	return tool
end

local function ensureConsumableTools()
	local equipment = ServerStorage:FindFirstChild("Equipment")
	if not equipment then
		warn("[VoidShopServer] ServerStorage.Equipment is missing, so no consumables.")
		return
	end
	for itemId, toolName in pairs(VoidShardConfig.ConsumableTools) do
		local existing = equipment:FindFirstChild(toolName)
		if existing then
			existing:SetAttribute("ItemId", itemId)
			CollectionService:AddTag(existing, consumableTag)
		else
			makeConsumableTool(itemId, toolName).Parent = equipment
		end
	end
end

-- Takes one from the player's stack of a tool, in the hotbar or the grid. An empty
-- stack also takes the physical tool away.
local function consumeOne(player: Player, toolName: string): boolean
	local inventory = InventoryManager.GetInventory(player)
	if not inventory then
		return false
	end

	local found, emptied = nil, false
	for i = 1, 9 do
		for _, key in ipairs({ i, tostring(i) }) do
			local item = inventory.Hotbar[key]
			if not found and item and item.Name == toolName then
				found = item
				item.Amount -= 1
				if item.Amount <= 0 then
					inventory.Hotbar[key] = nil
					emptied = true
				end
			end
		end
	end
	if not found then
		for i, item in ipairs(inventory.Inventory) do
			if item.Name == toolName then
				found = item
				item.Amount -= 1
				if item.Amount <= 0 then
					table.remove(inventory.Inventory, i)
					emptied = true
				end
				break
			end
		end
	end
	if not found then
		return false
	end

	if emptied then
		for _, holder in ipairs({
			player.Character,
			player:FindFirstChild("Backpack"),
			player:FindFirstChild("StarterGear"),
		}) do
			local tool = holder and holder:FindFirstChild(toolName)
			if tool then
				tool:Destroy()
			end
		end
	end
	inventory:SaveState()
	return true
end

local function useDraught(player: Player, character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or character:GetAttribute("Downed") then
		return false
	end
	local readyAt = draughtReadyAt[player]
	if readyAt and os.clock() < readyAt then
		tell(player, "Not Yet", `The Draught settles in {math.ceil(readyAt - os.clock())} s.`)
		return false
	end
	draughtReadyAt[player] = os.clock() + draughtCooldown

	local torso = character:FindFirstChild("Torso") or character:FindFirstChild("HumanoidRootPart")
	if torso then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 10
		light.Brightness = 2
		light.Parent = torso
		task.delay(draughtDuration, function()
			light:Destroy()
		end)
	end

	local perTick = humanoid.MaxHealth * draughtHealShare / draughtTicks
	task.spawn(function()
		for _ = 1, draughtTicks do
			task.wait(draughtDuration / draughtTicks)
			if humanoid.Health <= 0 or character:GetAttribute("Downed") then
				return
			end
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + perTick)
		end
	end)
	return true
end

local function useVeil(player: Player, character: Model): boolean
	character:SetAttribute("VeiledUntil", os.time() + veilDuration)
	tell(player, "Veiled", "No map can find you for 2 minutes.")
	return true
end

local function useLure(player: Player, character: Model): boolean
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local riftServer = ServerScriptService:FindFirstChild("handlers")
	riftServer = riftServer and riftServer:FindFirstChild("VoidRiftServer")
	local requestRift = riftServer and riftServer:FindFirstChild("RequestRift") :: BindableFunction?
	if not root or not requestRift then
		return false
	end
	local ok, reason = requestRift:Invoke(root.Position)
	if not ok then
		tell(player, "The Lure Stays Dark", reason)
	end
	return ok
end

local consumableEffects: { [string]: (Player, Model) -> boolean } = {
	VoidDraught = useDraught,
	VeilShard = useVeil,
	RiftLure = useLure,
}

local function hookConsumable(tool: Instance)
	if not tool:IsA("Tool") then
		return
	end
	tool.Activated:Connect(function()
		local character = tool.Parent
		local player = character and Players:GetPlayerFromCharacter(character)
		local itemId = tool:GetAttribute("ItemId")
		local effect = itemId and consumableEffects[itemId]
		if not player or not effect then
			return
		end
		if effect(player, character :: Model) then
			consumeOne(player, tool.Name)
		end
	end)
end

-- Buying.

local function isAtShop(player: Player, shop: string): boolean
	local character = player.Character
	if not character then
		return false
	end
	if shop == "Spire" then
		return character:GetAttribute("Resting") == true
	end
	local root = (
		character.PrimaryPart
		or character:FindFirstChild("HumanoidRootPart")
		or character:FindFirstChild("Torso")
	) :: BasePart?
	local merchantRoot = merchant
		and (
			merchant.PrimaryPart
			or merchant:FindFirstChild("HumanoidRootPart")
			or merchant:FindFirstChild("Torso")
		) :: BasePart?
	return root ~= nil
		and merchantRoot ~= nil
		and (root.Position - merchantRoot.Position).Magnitude <= merchantRange
end

-- The families a weapon gives XP to.
local function familiesOf(weaponName: string): { string }
	if SkillConfig.IsHybrid(weaponName) then
		return SkillConfig.HybridParents[weaponName]
	end
	local family = SkillConfig.GetXPFamily(weaponName)
	return if family then { family } else {}
end

-- Checks that an item can be given, before any shards are taken. Returns the reason
-- it cannot, or nil.
local function whyNot(player: Player, item: VoidShardConfig.Item): string?
	if item.Kind == "Armor" then
		if DataManager.OwnsArmor(player, item.Armor) then
			return "You already own it."
		end
	elseif item.Id == "MasteryTome" then
		local weapon = DataManager.GetCurrentWeapon(player)
		local families = if weapon and weapon ~= "" then familiesOf(weapon) else {}
		if #families == 0 then
			return "Hold a weapon first."
		end
		local anyToLearn = false
		for _, family in ipairs(families) do
			if DataManager.GetWeaponLevel(player, family) < maxWeaponLevel then
				anyToLearn = true
			end
		end
		if not anyToLearn then
			return "That weapon is already mastered."
		end
	end
	return nil
end

local function give(player: Player, item: VoidShardConfig.Item): boolean
	if item.Kind == "Armor" then
		DataManager.AddArmor(player, item.Armor)
		return true
	elseif item.Kind == "Consumable" then
		local inventory = InventoryManager.GetInventory(player)
		local toolName = VoidShardConfig.ConsumableTools[item.Id]
		return inventory ~= nil and toolName ~= nil and inventory:AddItem(toolName, 1)
	elseif item.Id == "FateSpin" then
		DataManager.UpdateSpins(player, 1)
		return true
	elseif item.Id == "MasteryTome" then
		DataManager.AddWeaponXP(player, DataManager.GetCurrentWeapon(player), tomeXP)
		return true
	end
	return false
end

local function snapshot(player: Player, ok: boolean, reason: string?)
	local owned = {}
	for _, item in ipairs(VoidShardConfig.Items) do
		if item.Kind == "Armor" and DataManager.OwnsArmor(player, item.Armor) then
			owned[item.Id] = true
		end
	end
	return { ok = ok, reason = reason, shards = DataManager.GetIchor(player), owned = owned }
end

shopRemote.OnServerInvoke = function(
	player: Player,
	action: unknown,
	itemId: unknown,
	shop: unknown
)
	if action == "Query" then
		return snapshot(player, true, nil)
	end
	if action ~= "Buy" or type(itemId) ~= "string" or type(shop) ~= "string" then
		return snapshot(player, false, "Bad request.")
	end
	local item = VoidShardConfig.GetItem(itemId)
	if not item or item.Shop ~= shop then
		return snapshot(player, false, "That is not sold here.")
	end
	if not isAtShop(player, shop) then
		return snapshot(player, false, "You are too far away.")
	end
	local reason = whyNot(player, item)
	if reason then
		return snapshot(player, false, reason)
	end
	if not DataManager.RemoveIchor(player, item.Cost) then
		return snapshot(player, false, "Not enough Void Shards.")
	end
	if not give(player, item) then
		DataManager.AddIchor(player, item.Cost)
		warn(`[VoidShopServer] Could not give {item.Id} to {player.Name}. Refunded.`)
		return snapshot(player, false, "Something went wrong. Your shards are back.")
	end
	playPurchaseSound(player)
	return snapshot(player, true, nil)
end

-- The merchant.

local function buildPlaceholderMerchant(): Model
	local description = Instance.new("HumanoidDescription")
	local dark = Color3.fromRGB(28, 22, 34)
	description.HeadColor = dark
	description.TorsoColor = dark
	description.LeftArmColor = dark
	description.RightArmColor = dark
	description.LeftLegColor = dark
	description.RightLegColor = dark
	local model = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R6)

	VoidVisuals.Highlight(model, "VoidOutline", 0.85)
	return model
end

local function spawnMerchant()
	if merchant then
		return
	end
	local spotsFolder = Workspace:FindFirstChild("VoidMerchantSpots")
	local spots = {}
	for _, child in ipairs(spotsFolder and spotsFolder:GetChildren() or {}) do
		if child:IsA("BasePart") and child ~= lastSpot then
			table.insert(spots, child)
		end
	end
	if #spots == 0 and lastSpot then
		table.insert(spots, lastSpot)
	end
	if #spots == 0 then
		local singleSpot = Workspace:FindFirstChild("VoidMerchantSpot")
		if singleSpot and singleSpot:IsA("BasePart") then
			table.insert(spots, singleSpot)
		end
	end
	if #spots == 0 then
		warn("[VoidShopServer] workspace.VoidMerchantSpots has no spots, so no Void Merchant.")
		return
	end
	local spot = spots[math.random(1, #spots)] :: BasePart
	lastSpot = spot

	local assets = ServerStorage:FindFirstChild("RiftAssets")
	local template = assets and assets:FindFirstChild("Void Merchant")
	local model = if template and template:IsA("Model")
		then template:Clone()
		else buildPlaceholderMerchant()
	model.Name = "Void Merchant"

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = "Void Merchant"
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		warn("[VoidShopServer] The Void Merchant model has no HumanoidRootPart.")
		model:Destroy()
		return
	end
	root.Anchored = true
	-- Stand the feet on the ground under the spot, whatever the model's proportions.
	model:PivotTo(spot.CFrame)
	local groundY = spot.Position.Y - spot.Size.Y / 2
	local lowest = math.huge
	for _, legName in ipairs({ "Left Leg", "Right Leg" }) do
		local leg = model:FindFirstChild(legName)
		if leg and leg:IsA("BasePart") then
			lowest = math.min(lowest, leg.Position.Y - leg.Size.Y / 2)
		end
	end
	if lowest == math.huge then
		local boxCFrame, boxSize = model:GetBoundingBox()
		lowest = boxCFrame.Position.Y - boxSize.Y / 2
	end
	model:PivotTo(model:GetPivot() + Vector3.new(0, groundY - lowest, 0))

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Talk"
	prompt.ObjectText = "Void Merchant"
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(player)
		-- The Void storyline sends the player here to ask about the shards. The step
		-- advances here, on the server, and the client's dialogue
		-- (VoidMerchantDialogue) shows her answer or her usual greeting.
		local askedAboutShards = QuestManager.Signal(player, "MerchantTalk")
		openShopRemote:FireClient(player, "MerchantTalk", askedAboutShards)
	end)
	prompt.Parent = root

	-- Workspace, not plrManager.alive, so nothing can fight the merchant.
	model.Parent = Workspace
	merchant = model
	WorldEvents.SetMarker(merchantMarkerId, {
		Title = "Void Merchant",
		Position = root.Position,
		Color = color,
		Kind = "Merchant",
	})
end

local function despawnMerchant()
	if merchant then
		merchant:Destroy()
		merchant = nil
	end
	WorldEvents.RemoveMarker(merchantMarkerId)
	openShopRemote:FireAllClients("Close", "Merchant")
end

-- Builds a camp at every spot once. The lanterns burn only at night.
local function buildCamps()
	local spotsFolder = Workspace:FindFirstChild("VoidMerchantSpots")
	local spotList: { BasePart } = {}
	if spotsFolder then
		for _, spot in ipairs(spotsFolder:GetChildren()) do
			if spot:IsA("BasePart") then
				table.insert(spotList, spot)
			end
		end
	end
	local singleSpot = Workspace:FindFirstChild("VoidMerchantSpot")
	if singleSpot and singleSpot:IsA("BasePart") and not table.find(spotList, singleSpot) then
		table.insert(spotList, singleSpot)
	end
	if #spotList == 0 then
		return
	end
	local camps = Instance.new("Folder")
	camps.Name = "VoidCamps"
	for _, spot in ipairs(spotList) do
		local camp = VoidVisuals.BuildCamp(spot.CFrame)
		camp.Name = "VoidCamp_" .. spot.Name
		local light = camp:FindFirstChild("CampLight", true)
		if light and light:IsA("PointLight") then
			table.insert(campLights, light)
		end
		camp.Parent = camps
	end
	camps.Parent = Workspace
end

local function setCampLights(lit: boolean)
	for _, light in ipairs(campLights) do
		light.Enabled = lit
	end
end

buildCamps()
ensureConsumableTools()
for _, tool in ipairs(CollectionService:GetTagged(consumableTag)) do
	hookConsumable(tool)
end
CollectionService:GetInstanceAddedSignal(consumableTag):Connect(hookConsumable)

WorldEvents.OnPeriodChanged(function()
	setCampLights(WorldEvents.IsNight())
	if WorldEvents.IsNight() then
		spawnMerchant()
	else
		despawnMerchant()
	end
end)
setCampLights(WorldEvents.IsNight())
if WorldEvents.IsNight() then
	spawnMerchant()
end

Players.PlayerRemoving:Connect(function(player)
	draughtReadyAt[player] = nil
end)
