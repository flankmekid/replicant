--!strict
-- SPDX-License-Identifier: MIT
--
-- The Void Shard counter between the book button and the Liturgy row, and the shards that fly into the
-- player when they get some. The icon is a cluster of dark splinters with a purple
-- edge, drawn from frames, so it needs no image asset. The server sends ShardGain with
-- where the shards came from (see IchorDrops.Give). Shards from too far away, or with no
-- source, only tick the counter.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local VoidShardConfig = require(ReplicatedStorage.modules.VoidShardConfig)
local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local shardGainRemote = ReplicatedStorage:WaitForChild("VoidShop"):WaitForChild("ShardGain")

local hudFont = Font.new("rbxasset://fonts/families/AccanthisADFStd.json")
local textColor = Color3.fromRGB(255, 255, 255)
local glintColor = Color3.fromRGB(235, 210, 255)
local shardColor = VoidShardConfig.Color
local coreColor = VoidShardConfig.CoreColor

-- The flight: a burst away from the source, then a pull into the player.
local maxFlightDistance = 300
local burstTime = 0.25
local pullTime = 0.5
local minBits, maxBits = 3, 12

-- The counter can be laid out in Studio: a ScreenGui named VoidShardHud in StarterGui,
-- with a frame Shards holding the frame Icon (its splinters drawn from frames, each
-- with a UIStroke edge and a frame named Glint) and the TextLabel Amount. Without one,
-- the same layout is built here.
local function build(): ScreenGui
	local built = Instance.new("ScreenGui")
	built.Name = "VoidShardHud"
	built.ResetOnSpawn = false

	-- The middle row of the bottom-left stack: the book button above, the Liturgy row of
	-- LiturgyDisplay below, in the same icon column and at the same row height.
	local row = Instance.new("Frame")
	row.Name = "Shards"
	row.AnchorPoint = Vector2.new(0, 1)
	row.Position = UDim2.fromScale(0.0065, 0.9566)
	row.Size = UDim2.fromScale(0.09, 0.0292)
	row.BackgroundTransparency = 1
	row.Parent = built

	local glyph = Instance.new("Frame")
	glyph.Name = "Icon"
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.09, 0.5)
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.SizeConstraint = Enum.SizeConstraint.RelativeYY
	glyph.BackgroundTransparency = 1
	glyph.Parent = row

	-- One splinter: a dark diamond with a purple edge and a pale glint near its top.
	local function makeSplinter(position: UDim2, size: number, rotation: number)
		local splinter = Instance.new("Frame")
		splinter.Name = "Splinter"
		splinter.AnchorPoint = Vector2.new(0.5, 0.5)
		splinter.Position = position
		splinter.Size = UDim2.fromScale(size, size)
		splinter.Rotation = rotation
		splinter.BackgroundColor3 = coreColor
		splinter.BorderSizePixel = 0
		splinter.Parent = glyph

		local edge = Instance.new("UIStroke")
		edge.Color = shardColor
		edge.Thickness = 1.5
		edge.Parent = splinter

		local glint = Instance.new("Frame")
		glint.Name = "Glint"
		glint.AnchorPoint = Vector2.new(0.5, 0.5)
		glint.Position = UDim2.fromScale(0.3, 0.3)
		glint.Size = UDim2.fromScale(0.28, 0.28)
		glint.BackgroundColor3 = glintColor
		glint.BackgroundTransparency = 0.35
		glint.BorderSizePixel = 0
		glint.Parent = splinter
	end

	makeSplinter(UDim2.fromScale(0.5, 0.55), 0.58, 45)
	makeSplinter(UDim2.fromScale(0.16, 0.74), 0.3, 32)
	makeSplinter(UDim2.fromScale(0.86, 0.3), 0.32, 58)

	-- The same type as the Liturgy amount below it.
	local amount = Instance.new("TextLabel")
	amount.Name = "Amount"
	amount.Position = UDim2.fromScale(0.22, 0.05)
	amount.Size = UDim2.fromScale(0.78, 0.9)
	amount.BackgroundTransparency = 1
	amount.FontFace = hudFont
	amount.TextScaled = true
	amount.TextXAlignment = Enum.TextXAlignment.Left
	amount.TextColor3 = textColor
	amount.TextStrokeTransparency = 0.5
	amount.Text = "0"
	amount.Parent = row

	built.Parent = playerGui
	return built
end

local gui = playerGui:WaitForChild("VoidShardHud", 10) or build()
local frame = gui:WaitForChild("Shards") :: Frame
local icon = frame:WaitForChild("Icon") :: Frame
local amountLabel = frame:WaitForChild("Amount") :: TextLabel

local iconScale = icon:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
iconScale.Parent = icon

local edges: { UIStroke } = {}
local glints: { Frame } = {}
for _, descendant in ipairs(icon:GetDescendants()) do
	if descendant:IsA("UIStroke") then
		table.insert(edges, descendant)
	elseif descendant:IsA("Frame") and descendant.Name == "Glint" then
		table.insert(glints, descendant)
	end
end

-- A slow shimmer, so the residue looks alive.
for i, glint in ipairs(glints) do
	TweenService:Create(
		glint,
		TweenInfo.new(1.6 + i * 0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ BackgroundTransparency = 0.85 }
	):Play()
end

local function pulse()
	iconScale.Scale = 1.4
	TweenService:Create(iconScale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	for _, edge in ipairs(edges) do
		edge.Color = glintColor
		TweenService:Create(edge, TweenInfo.new(0.5), { Color = shardColor }):Play()
	end
end

local function showGain(amount: number)
	local popup = Instance.new("TextLabel")
	popup.Name = "Gain"
	popup.Position = UDim2.fromScale(0.22, -0.9)
	popup.Size = UDim2.fromScale(1.6, 0.8)
	popup.BackgroundTransparency = 1
	popup.FontFace = hudFont
	popup.TextScaled = true
	popup.TextXAlignment = Enum.TextXAlignment.Left
	popup.TextColor3 = shardColor
	popup.Text = `+{amount} {VoidShardConfig.DisplayName}`
	popup.Parent = frame

	local rise = TweenService:Create(
		popup,
		TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.fromScale(0.22, -2), TextTransparency = 1 }
	)
	rise:Play()
	rise.Completed:Once(function()
		popup:Destroy()
	end)
end

type Bit = {
	part: BasePart,
	start: Vector3,
	burst: Vector3,
	startedAt: number,
	spin: CFrame,
	last: boolean,
}

local bits: { Bit } = {}

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function spawnBurst(amount: number, from: Vector3)
	local root = getRoot()
	if not root or (root.Position - from).Magnitude > maxFlightDistance then
		return
	end
	local count = math.clamp(amount * 2, minBits, maxBits)
	local now = os.clock()
	for i = 1, count do
		local part = Instance.new("Part")
		part.Name = "ShardBit"
		part.Size = Vector3.new(0.25, 0.6, 0.25)
		part.Material = Enum.Material.Neon
		part.Color = shardColor
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		local start = from + Vector3.new(0, 1.5, 0)
		part.CFrame = CFrame.new(start)
		part.Parent = Workspace.CurrentCamera

		local direction =
			Vector3.new(math.random() - 0.5, math.random() * 0.6 + 0.4, math.random() - 0.5).Unit
		table.insert(bits, {
			part = part,
			start = start,
			burst = start + direction * (3 + math.random() * 3),
			-- A small stagger, so the bits arrive as a stream.
			startedAt = now + i * 0.03,
			spin = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			last = i == count,
		})
	end
end

RunService.RenderStepped:Connect(function()
	if #bits == 0 then
		return
	end
	local root = getRoot()
	local now = os.clock()
	for i = #bits, 1, -1 do
		local bit = bits[i]
		local t = now - bit.startedAt
		if t < 0 then
			continue
		end
		local position
		if t < burstTime then
			local u = t / burstTime
			position = bit.start:Lerp(bit.burst, 1 - (1 - u) * (1 - u))
		else
			local u = math.min(1, (t - burstTime) / pullTime)
			local target = if root then root.Position else bit.burst
			position = bit.burst:Lerp(target, u * u)
			if u >= 1 then
				bit.part:Destroy()
				table.remove(bits, i)
				if bit.last then
					pulse()
				end
				continue
			end
		end
		bit.part.CFrame = CFrame.new(position) * bit.spin * CFrame.Angles(0, t * 12, 0)
	end
end)

shardGainRemote.OnClientEvent:Connect(function(amount: unknown, from: unknown)
	if type(amount) == "number" and typeof(from) == "Vector3" then
		spawnBurst(amount, from :: Vector3)
	end
end)

-- The counter sits with the Liturgy HUD, which the main menu hides.
task.spawn(function()
	local liturgyDisplay = playerGui:WaitForChild("LiturgyDisplay") :: ScreenGui
	-- The Options menu can hide the counters too.
	local function refresh()
		frame.Visible = liturgyDisplay.Enabled and Settings.HudVisible("Currency")
	end
	refresh()
	liturgyDisplay:GetPropertyChangedSignal("Enabled"):Connect(refresh)
	Settings.OnHudChanged("Currency", refresh)
end)

task.spawn(function()
	local playerStats = player:WaitForChild("PlayerStats")
	local shardValue = playerStats:WaitForChild("Ichor") :: IntValue
	local last = shardValue.Value
	amountLabel.Text = tostring(last)
	shardValue.Changed:Connect(function(value)
		amountLabel.Text = tostring(value)
		if value > last then
			showGain(value - last)
			pulse()
		end
		last = value
	end)
end)
