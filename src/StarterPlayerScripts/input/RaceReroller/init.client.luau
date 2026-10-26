-- SPDX-License-Identifier: MIT
--
-- The race roll screen in the main menu (MainMenu.MainFrame.Popups.Races), laid out as
-- an altar: the character stands in the middle, with a halo in the color of the race
-- rarity. The reel of race names under the character eases to a stop on the rolled
-- race. The index on the left lists every race by rarity, with the rarity odds, and
-- hides the races the player has never rolled. The right panel lists the race traits.
--
-- The footer has the pity bar, the roll button, the auto-roll with its target (a
-- minimum rarity, or one race picked in the index), and a toggle that skips the reel.
-- Rolling away an Epic or Legendary race asks first, and so does an auto-roll that hits
-- an Epic or Legendary race that is not its target.
--
-- The server rolls (RollRace). This script only shows the result. The layout is built
-- here: the old three columns are removed, but MainScript holds the Back button by its
-- path, so MiddleFrame and Back stay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RollRaceFunction = Remotes:WaitForChild("RollRace")
local RaceConfig = require(ReplicatedStorage.modules:WaitForChild("RaceConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local races = playerGui
	:WaitForChild("MainMenu")
	:WaitForChild("MainFrame")
	:WaitForChild("Popups")
	:WaitForChild("Races")
local middleFrame = races:WaitForChild("MiddleFrame")
local backFrame = middleFrame:WaitForChild("Back")

local playerStats = player:WaitForChild("PlayerStats")
local spinsValue = playerStats:WaitForChild("Spins")
local pityValue = playerStats:WaitForChild("Pity")
local raceValue = playerStats:WaitForChild("Race")

local rollSound = script:FindFirstChild("Roll")
local winSound = script:FindFirstChild("Win")
local tickSound = ReplicatedStorage:FindFirstChild("assets")
	and ReplicatedStorage.assets:FindFirstChild("sounds")
	and ReplicatedStorage.assets.sounds:FindFirstChild("UI")
	and ReplicatedStorage.assets.sounds.UI:FindFirstChild("uiTap")

local C = {
	panel = Color3.fromRGB(14, 12, 10),
	row = Color3.fromRGB(24, 21, 18),
	edge = Color3.fromRGB(70, 60, 50),
	gold = Color3.fromRGB(200, 180, 120),
	white = Color3.fromRGB(235, 225, 205),
	muted = Color3.fromRGB(140, 128, 108),
	dim = Color3.fromRGB(78, 70, 60),
	good = Color3.fromRGB(150, 200, 130),
	bad = Color3.fromRGB(215, 95, 85),
}

local titleFont = Enum.Font.Fondamento
local bodyFont = Enum.Font.Merriweather
local italicFont = Font.new(
	"rbxasset://fonts/families/Merriweather.json",
	Enum.FontWeight.Regular,
	Enum.FontStyle.Italic
)

-- Races of this rarity rank or higher are precious: rolling one away asks first.
local preciousRank = 4

---------------------------------------------------------------------------------------
-- Rarities and race data.
---------------------------------------------------------------------------------------

local rarityByName = {}
local totalWeight = 0
for rank, rarity in ipairs(RaceConfig.Rarities) do
	rarityByName[rarity.Name] = { Color = rarity.Color, Weight = rarity.Weight, Rank = rank }
	totalWeight += rarity.Weight
end

local function rarityOf(raceName)
	local data = RaceConfig.Races[raceName]
	return rarityByName[data and data.Rarity or ""] or rarityByName.Common
end

local function rarityName(raceName)
	local data = RaceConfig.Races[raceName]
	return data and data.Rarity or "Common"
end

-- Every race, rarest first, then by name.
local raceOrder = {}
for raceName in pairs(RaceConfig.Races) do
	table.insert(raceOrder, raceName)
end
table.sort(raceOrder, function(a, b)
	local rankA, rankB = rarityOf(a).Rank, rarityOf(b).Rank
	if rankA ~= rankB then
		return rankA > rankB
	end
	return a < b
end)

-- How each trait reads in the traits panel. Kind decides the value format: "flat" adds,
-- "mult" multiplies (a x1.00 row is left out), "seconds" replaces Base, and "passive" is
-- on or off.
local traitInfo = {
	HPBoost = { Name = "Health", Kind = "flat", Text = "Adds to your max health." },
	ManaBoost = { Name = "Mana", Kind = "mult", Text = "Multiplies your max mana." },
	DefenseBoost = {
		Name = "Defense",
		Kind = "mult",
		Text = "Multiplies your defense against all damage.",
	},
	RegenMultiplier = {
		Name = "Regeneration",
		Kind = "mult",
		Text = "Your health comes back faster.",
	},
	LiturgyMultiplier = {
		Name = "Liturgy Gain",
		Kind = "mult",
		Text = "More Liturgy from every source.",
	},
	JumpBoost = { Name = "Jump", Kind = "mult", Text = "You jump higher." },
	DashDuration = {
		Name = "Dash I-Frames",
		Kind = "seconds",
		Base = 0.2,
		Text = "How long your dash keeps you untouchable.",
	},
	SlideDuration = {
		Name = "Slide",
		Kind = "seconds",
		Base = 2,
		Text = "How long you can slide for.",
	},
	ESP = { Name = "Sight", Kind = "passive", Text = "See nearby players through walls." },
	Lifesteal = {
		Name = "Lifesteal",
		Kind = "passive",
		Text = "Every hit you land heals you for 2 health.",
	},
	ManaWhenHit = {
		Name = "Mana When Hit",
		Kind = "passive",
		Text = "Taking damage restores mana.",
	},
	Hyperarmor = {
		Name = "Hyperarmor",
		Kind = "passive",
		Text = "Hits do not interrupt your attacks.",
	},
}

-- Passives first, because they are what makes a race stand out.
local traitOrder = {
	"ESP",
	"Lifesteal",
	"ManaWhenHit",
	"Hyperarmor",
	"HPBoost",
	"ManaBoost",
	"DefenseBoost",
	"RegenMultiplier",
	"LiturgyMultiplier",
	"JumpBoost",
	"DashDuration",
	"SlideDuration",
}

---------------------------------------------------------------------------------------
-- Building blocks.
---------------------------------------------------------------------------------------

local function create(className, props)
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	instance.Parent = props.Parent
	return instance
end

local function corner(parent, radius)
	create("UICorner", { CornerRadius = radius or UDim.new(0, 4), Parent = parent })
end

local function edge(parent, color, transparency)
	return create("UIStroke", {
		Color = color or C.edge,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

local function maxText(parent, size)
	create("UITextSizeConstraint", { MaxTextSize = size, Parent = parent })
end

local function label(parent, props)
	local textLabel = create("TextLabel", {
		BackgroundTransparency = 1,
		Font = props.Font or bodyFont,
		TextColor3 = props.Color or C.white,
		TextScaled = true,
		TextXAlignment = props.AlignX or Enum.TextXAlignment.Center,
		TextYAlignment = props.AlignY or Enum.TextYAlignment.Center,
		Text = props.Text or "",
		AnchorPoint = props.Anchor or Vector2.zero,
		Position = props.Position or UDim2.new(),
		Size = props.Size or UDim2.fromScale(1, 1),
		ZIndex = props.ZIndex or 2,
		Parent = parent,
	})
	if props.FontFace then
		textLabel.FontFace = props.FontFace
	end
	if props.Max then
		maxText(textLabel, props.Max)
	end
	return textLabel
end

local function panel(parent, name, position, size)
	local frame = create("Frame", {
		Name = name,
		BackgroundColor3 = C.panel,
		BackgroundTransparency = 0.2,
		Position = position,
		Size = size,
		Parent = parent,
	})
	corner(frame)
	edge(frame)
	return frame
end

-- A thin gold rule that fades out at both ends.
local function rule(parent, position, size)
	local line = create("Frame", {
		BackgroundColor3 = C.gold,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = size,
		ZIndex = 2,
		Parent = parent,
	})
	create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = line,
	})
	return line
end

local function spaced(text)
	return (string.gsub(string.upper(text), "(.)", "%1 ")):sub(1, -2)
end

local function playTick()
	if tickSound then
		local sound = tickSound:Clone()
		sound.Volume = 0.18
		sound.PlaybackSpeed = 1.5
		sound.Parent = races
		sound:Play()
		game:GetService("Debris"):AddItem(sound, 1)
	end
end

---------------------------------------------------------------------------------------
-- The frame: remove the old columns and dress the popup.
---------------------------------------------------------------------------------------

for _, name in ipairs({ "UIGridLayout", "LeftFrame", "RightFrame" }) do
	local old = races:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end
for _, child in ipairs(middleFrame:GetChildren()) do
	if child ~= backFrame then
		child:Destroy()
	end
end

races.BackgroundColor3 = Color3.new(1, 1, 1)
races.BackgroundTransparency = 0.03
races.ClipsDescendants = true
local oldStroke = races:FindFirstChildOfClass("UIStroke")
if oldStroke then
	oldStroke.Enabled = false
end
create("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new(Color3.fromRGB(22, 19, 16), Color3.fromRGB(6, 5, 5)),
	Parent = races,
})

middleFrame.Position = UDim2.fromScale(0, 0)
middleFrame.Size = UDim2.fromScale(1, 1)
middleFrame.BackgroundTransparency = 1
middleFrame.ZIndex = 5

backFrame.AnchorPoint = Vector2.zero
backFrame.Position = UDim2.fromScale(0.025, 0.04)
backFrame.Size = UDim2.fromScale(0.075, 0.045)
backFrame.BackgroundColor3 = C.panel
backFrame.BackgroundTransparency = 0.2
if not backFrame:FindFirstChildOfClass("UIStroke") then
	edge(backFrame)
end
local backLabel = backFrame:FindFirstChild("TextLabel")
if backLabel and backLabel:IsA("TextLabel") then
	backLabel.Text = "BACK"
	backLabel.Font = titleFont
	backLabel.TextColor3 = C.gold
	backLabel.TextScaled = true
end

local altar = create("Frame", {
	Name = "Altar",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Parent = races,
})

label(altar, {
	Text = "RACE",
	Font = titleFont,
	Color = C.gold,
	Anchor = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.035),
	Size = UDim2.fromScale(0.3, 0.055),
	Max = 46,
})
rule(altar, UDim2.fromScale(0.5, 0.095), UDim2.new(0.22, 0, 0, 1))
local statusLabel = label(altar, {
	Font = bodyFont,
	FontFace = italicFont,
	Color = C.muted,
	Anchor = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.104),
	Size = UDim2.fromScale(0.4, 0.028),
	Max = 18,
})

local statusToken = 0
local function setStatus(text, color)
	statusToken += 1
	local token = statusToken
	statusLabel.Text = text
	statusLabel.TextColor3 = color or C.muted
	statusLabel.TextTransparency = 0
	task.delay(4, function()
		if statusToken == token then
			TweenService:Create(statusLabel, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
	end)
end

---------------------------------------------------------------------------------------
-- The altar: halo, plinth, and the character.
---------------------------------------------------------------------------------------

-- Stacked faint circles make a soft round glow without an image.
local halo = create("Frame", {
	Name = "Halo",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.4),
	Size = UDim2.fromScale(0.5, 0.66),
	Parent = altar,
})
create("UIAspectRatioConstraint", { AspectRatio = 1, Parent = halo })
local haloRings = {}
for i = 0, 6 do
	local ring = create("Frame", {
		BackgroundColor3 = C.gold,
		BackgroundTransparency = 0.965,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1 - i * 0.13, 1 - i * 0.13),
		Parent = halo,
	})
	corner(ring, UDim.new(1, 0))
	table.insert(haloRings, ring)
end

local viewport = create("ViewportFrame", {
	Name = "Viewport",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 0.68),
	Size = UDim2.fromScale(0.34, 0.58),
	Ambient = Color3.fromRGB(150, 140, 128),
	LightColor = Color3.fromRGB(255, 240, 220),
	LightDirection = Vector3.new(-0.6, -1, -0.8),
	ZIndex = 2,
	Parent = altar,
})
local worldModel = create("WorldModel", { Parent = viewport })
local viewportCam = create("Camera", { Parent = viewport })
viewport.CurrentCamera = viewportCam

local currentRotation = 180
local isDragging = false
local lastMouseX = 0

-- Shows a copy of the character with the visuals of the race. The server has already
-- dressed the character, but the skin and hair colors are set here as well, so the
-- copy is right even before the new appearance replicates.
local function updateViewport(raceName)
	local character = player.Character
	if not character then
		return
	end
	worldModel:ClearAllChildren()
	character.Archivable = true
	local clone = character:Clone()
	if not clone then
		return
	end

	for _, v in ipairs(clone:GetDescendants()) do
		if
			v:IsA("Script")
			or v:IsA("LocalScript")
			or v:IsA("ForceField")
			or v:IsA("BillboardGui")
			or v:IsA("BodyColors")
		then
			v:Destroy()
		end
	end

	local data = RaceConfig.Races[raceName]
	local visuals = data and data.Visuals
	if visuals then
		if visuals.SkinColor then
			for _, part in ipairs(clone:GetChildren()) do
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
					part.Color = visuals.SkinColor
				end
			end
		end
		if visuals.HairColor then
			for _, accessory in ipairs(clone:GetChildren()) do
				if
					accessory:IsA("Accessory")
					and accessory.AccessoryType == Enum.AccessoryType.Hair
				then
					local handle = accessory:FindFirstChild("Handle")
					if handle then
						handle.Color = visuals.HairColor
						if handle:IsA("MeshPart") then
							handle.TextureID = ""
						end
						local mesh = handle:FindFirstChildOfClass("SpecialMesh")
						if mesh then
							mesh.TextureId = ""
						end
					end
				end
			end
		end
	end

	local root = clone:FindFirstChild("HumanoidRootPart")
	if not root then
		clone:Destroy()
		return
	end
	root.Anchored = true
	root.CFrame = CFrame.Angles(0, math.rad(currentRotation), 0)
	clone.Parent = worldModel
	viewportCam.CFrame = CFrame.lookAt(Vector3.new(0, 0.6, 7.2), Vector3.new(0, 0.1, 0))

	RunService:UnbindFromRenderStep("RaceViewportRot")
	RunService:BindToRenderStep("RaceViewportRot", Enum.RenderPriority.Camera.Value, function()
		if clone.Parent then
			root.CFrame = CFrame.Angles(0, math.rad(currentRotation), 0)
		end
	end)
end

viewport.InputBegan:Connect(function(input)
	if
		input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		isDragging = true
		lastMouseX = input.Position.X
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if
		input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		isDragging = false
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if
		isDragging
		and (
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		)
	then
		currentRotation += input.Position.X - lastMouseX
		lastMouseX = input.Position.X
	end
end)

---------------------------------------------------------------------------------------
-- The reel, the rarity, and the description.
---------------------------------------------------------------------------------------

-- The window shows three rows. The rolled race stops in the middle one.
local reel = create("TextButton", {
	Name = "Reel",
	Text = "",
	AutoButtonColor = false,
	BackgroundTransparency = 1,
	ClipsDescendants = true,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.725),
	Size = UDim2.fromScale(0.34, 0.12),
	Parent = altar,
})
local reelHolder = create("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Parent = reel,
})
rule(altar, UDim2.fromScale(0.5, 0.725 - 0.02), UDim2.new(0.24, 0, 0, 1))
rule(altar, UDim2.fromScale(0.5, 0.725 + 0.02), UDim2.new(0.24, 0, 0, 1))

local rarityLabel = label(altar, {
	Font = titleFont,
	Anchor = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.775),
	Size = UDim2.fromScale(0.3, 0.03),
	Max = 20,
})
local descriptionLabel = label(altar, {
	FontFace = italicFont,
	Color = C.muted,
	Anchor = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.808),
	Size = UDim2.fromScale(0.42, 0.034),
	Max = 17,
})

local rowScale = 1 / 3
local reelLabels = {}

local function clearReel()
	for _, reelLabel in ipairs(reelLabels) do
		reelLabel:Destroy()
	end
	table.clear(reelLabels)
end

local function addReelLabel(raceName)
	local index = #reelLabels + 1
	local reelLabel = label(reelHolder, {
		Text = string.upper(raceName),
		Font = titleFont,
		Color = rarityOf(raceName).Color,
		Position = UDim2.fromScale(0, (index - 1) * rowScale),
		Size = UDim2.fromScale(1, rowScale),
		Max = 40,
	})
	table.insert(reelLabels, reelLabel)
end

-- Puts the label at a (fractional) index in the middle row and fades the others by
-- their distance from it.
local function setReelCenter(center)
	reelHolder.Position = UDim2.fromScale(0, (2 - center) * rowScale)
	for index, reelLabel in ipairs(reelLabels) do
		local distance = math.abs(index - center)
		reelLabel.TextTransparency = math.clamp(distance * 0.6, 0, 1)
		reelLabel.Size = UDim2.fromScale(1, rowScale * math.clamp(1.15 - distance * 0.35, 0.6, 1))
		reelLabel.Position =
			UDim2.fromScale(0, (index - 1) * rowScale + (rowScale - reelLabel.Size.Y.Scale) / 2)
	end
end

local function showReelRace(raceName)
	clearReel()
	addReelLabel(raceName)
	setReelCenter(1)
end

local skipRequested = false

-- Spins the reel from the race on show to the rolled race. Yields until it stops.
-- @duration: seconds, or 0 to stop at once
-- @count: how many names pass by
local function spinReel(fromRace, finalRace, duration, count)
	clearReel()
	addReelLabel(fromRace)
	for _ = 1, count do
		addReelLabel(raceOrder[math.random(1, #raceOrder)])
	end
	addReelLabel(finalRace)
	local last = #reelLabels

	skipRequested = false
	local started = os.clock()
	local lastRow = 1
	while duration > 0 and not skipRequested do
		local t = math.min((os.clock() - started) / duration, 1)
		-- Quint ease-out: fast at first, then a long slow crawl onto the result.
		local eased = 1 - (1 - t) ^ 5
		local center = 1 + (last - 1) * eased
		setReelCenter(center)
		local row = math.floor(center + 0.5)
		if row ~= lastRow then
			lastRow = row
			playTick()
		end
		if t >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
	setReelCenter(last)
end

reel.MouseButton1Click:Connect(function()
	skipRequested = true
end)

---------------------------------------------------------------------------------------
-- The traits panel.
---------------------------------------------------------------------------------------

local traitsPanel = create("CanvasGroup", {
	Name = "Traits",
	BackgroundColor3 = C.panel,
	BackgroundTransparency = 0.2,
	Position = UDim2.fromScale(0.775, 0.14),
	Size = UDim2.fromScale(0.2, 0.7),
	Parent = altar,
})
corner(traitsPanel)
edge(traitsPanel)
label(traitsPanel, {
	Text = "TRAITS",
	Font = titleFont,
	Color = C.gold,
	Position = UDim2.fromScale(0, 0.015),
	Size = UDim2.fromScale(1, 0.06),
	Max = 28,
})
rule(traitsPanel, UDim2.fromScale(0.5, 0.085), UDim2.new(0.7, 0, 0, 1))
local traitsList = create("ScrollingFrame", {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Position = UDim2.fromScale(0.06, 0.105),
	Size = UDim2.fromScale(0.88, 0.875),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = C.edge,
	Parent = traitsPanel,
})
create("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 10),
	Parent = traitsList,
})

local function formatTrait(value, info, rarityColor)
	if info.Kind == "passive" then
		return "PASSIVE", rarityColor
	elseif info.Kind == "flat" then
		local text = if value >= 0 then "+" .. value else tostring(value)
		return text, if value >= 0 then C.good else C.bad
	elseif info.Kind == "seconds" then
		return string.format("%.1fs", value), if value >= info.Base then C.good else C.bad
	end
	return string.format("x%.2f", value), if value >= 1 then C.good else C.bad
end

local function fillTraits(raceName)
	for _, child in ipairs(traitsList:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local data = RaceConfig.Races[raceName]
	local stats = data and data.Stats or {}
	local rarityColor = rarityOf(raceName).Color

	for order, key in ipairs(traitOrder) do
		local value = stats[key]
		local info = traitInfo[key]
		if value == nil or value == false or (info.Kind == "mult" and value == 1) then
			continue
		end
		local valueText, valueColor = formatTrait(value, info, rarityColor)

		local row = create("Frame", {
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Size = UDim2.new(1, -4, 0, 52),
			Parent = traitsList,
		})
		label(row, {
			Text = info.Name,
			Font = titleFont,
			AlignX = Enum.TextXAlignment.Left,
			Size = UDim2.new(0.65, 0, 0, 24),
			Max = 21,
		})
		label(row, {
			Text = valueText,
			Font = titleFont,
			Color = valueColor,
			AlignX = Enum.TextXAlignment.Right,
			Position = UDim2.fromScale(0.65, 0),
			Size = UDim2.new(0.35, 0, 0, 24),
			Max = 21,
		})
		local text = label(row, {
			Text = info.Text,
			Color = C.muted,
			AlignX = Enum.TextXAlignment.Left,
			AlignY = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(0, 26),
			Size = UDim2.new(1, 0, 0, 24),
			Max = 13,
		})
		text.TextWrapped = true
	end

	-- A race with no traits worth listing still says so.
	if #traitsList:GetChildren() == 1 then
		label(traitsList, {
			Text = "No traits.",
			FontFace = italicFont,
			Color = C.dim,
			Size = UDim2.new(1, 0, 0, 24),
			Max = 16,
		})
	end
end

---------------------------------------------------------------------------------------
-- The index panel: the rarity odds and every race, unseen ones hidden.
---------------------------------------------------------------------------------------

local indexPanel = panel(altar, "Index", UDim2.fromScale(0.025, 0.14), UDim2.fromScale(0.2, 0.7))
label(indexPanel, {
	Text = "RACES",
	Font = titleFont,
	Color = C.gold,
	Position = UDim2.fromScale(0, 0.015),
	Size = UDim2.fromScale(1, 0.06),
	Max = 28,
})
local foundLabel = label(indexPanel, {
	FontFace = italicFont,
	Color = C.muted,
	Position = UDim2.fromScale(0, 0.07),
	Size = UDim2.fromScale(1, 0.03),
	Max = 14,
})
rule(indexPanel, UDim2.fromScale(0.5, 0.11), UDim2.new(0.7, 0, 0, 1))
local indexList = create("ScrollingFrame", {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Position = UDim2.fromScale(0.06, 0.125),
	Size = UDim2.fromScale(0.88, 0.8),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = C.edge,
	Parent = indexPanel,
})
create("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 2),
	Parent = indexList,
})
label(indexPanel, {
	Text = "Click a race to auto-roll for it.",
	FontFace = italicFont,
	Color = C.dim,
	Position = UDim2.fromScale(0, 0.94),
	Size = UDim2.fromScale(1, 0.035),
	Max = 13,
})

local indexRows = {}
local onIndexClicked -- Set below, once the auto-roll exists.

do
	local order = 0
	local lastRarity = nil
	for _, raceName in ipairs(raceOrder) do
		local rarity = rarityName(raceName)
		local info = rarityByName[rarity]
		if rarity ~= lastRarity then
			lastRarity = rarity
			order += 1
			local header = create("Frame", {
				BackgroundTransparency = 1,
				LayoutOrder = order,
				Size = UDim2.new(1, -4, 0, 28),
				Parent = indexList,
			})
			label(header, {
				Text = spaced(rarity),
				Font = titleFont,
				Color = info.Color,
				AlignX = Enum.TextXAlignment.Left,
				AlignY = Enum.TextYAlignment.Bottom,
				Size = UDim2.fromScale(0.7, 1),
				Max = 15,
			})
			label(header, {
				Text = string.format(
					"%g%%",
					math.floor(info.Weight / totalWeight * 1000 + 0.5) / 10
				),
				Color = C.muted,
				AlignX = Enum.TextXAlignment.Right,
				AlignY = Enum.TextYAlignment.Bottom,
				Position = UDim2.fromScale(0.7, 0),
				Size = UDim2.fromScale(0.3, 1),
				Max = 14,
			})
		end

		order += 1
		local row = create("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = C.row,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Size = UDim2.new(1, -4, 0, 26),
			Parent = indexList,
		})
		corner(row, UDim.new(0, 3))
		local marker = create("Frame", {
			BackgroundColor3 = info.Color,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(0, 0.2),
			Size = UDim2.new(0, 2, 0.6, 0),
			Visible = false,
			Parent = row,
		})
		local nameLabel = label(row, {
			AlignX = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(0.7, -10, 1, 0),
			Max = 16,
		})
		local tagLabel = label(row, {
			Font = titleFont,
			Color = C.gold,
			AlignX = Enum.TextXAlignment.Right,
			Position = UDim2.fromScale(0.6, 0),
			Size = UDim2.new(0.4, -4, 1, 0),
			Max = 13,
		})
		row.MouseButton1Click:Connect(function()
			if onIndexClicked then
				onIndexClicked(raceName)
			end
		end)
		row.MouseEnter:Connect(function()
			row.BackgroundTransparency = 0.4
		end)
		row.MouseLeave:Connect(function()
			row.BackgroundTransparency = if marker.Visible then 0.55 else 1
		end)
		indexRows[raceName] = { Row = row, Marker = marker, Name = nameLabel, Tag = tagLabel }
	end
end

---------------------------------------------------------------------------------------
-- The footer: pity, roll, auto-roll, and skip.
---------------------------------------------------------------------------------------

local footer = create("Frame", {
	Name = "Footer",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 0.965),
	Size = UDim2.fromScale(0.84, 0.065),
	Parent = altar,
})

-- Pity.
local pityBlock = create("Frame", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(0.24, 1),
	Parent = footer,
})
label(pityBlock, {
	Text = "PITY",
	Font = titleFont,
	Color = C.muted,
	AlignX = Enum.TextXAlignment.Left,
	Size = UDim2.fromScale(0.5, 0.45),
	Max = 16,
})
local pityCount = label(pityBlock, {
	Font = titleFont,
	AlignX = Enum.TextXAlignment.Right,
	Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.fromScale(0.5, 0.45),
	Max = 16,
})
local pityTrack = create("Frame", {
	BackgroundColor3 = C.row,
	BorderSizePixel = 0,
	Position = UDim2.fromScale(0, 0.58),
	Size = UDim2.fromScale(1, 0.2),
	Parent = pityBlock,
})
corner(pityTrack, UDim.new(1, 0))
edge(pityTrack, C.edge, 0.3)
local pityFill = create("Frame", {
	BackgroundColor3 = C.gold,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(0, 1),
	Parent = pityTrack,
})
corner(pityFill, UDim.new(1, 0))
local pityHint = label(pityBlock, {
	FontFace = italicFont,
	Color = C.dim,
	AlignX = Enum.TextXAlignment.Left,
	Position = UDim2.fromScale(0, 0.82),
	Size = UDim2.fromScale(1, 0.3),
	Max = 12,
})

-- Roll.
local rollButton = create("TextButton", {
	Name = "RollButton",
	Text = "",
	AutoButtonColor = false,
	BackgroundColor3 = C.gold,
	Position = UDim2.fromScale(0.29, -0.1),
	Size = UDim2.fromScale(0.18, 1.2),
	Parent = footer,
})
corner(rollButton)
edge(rollButton, Color3.fromRGB(240, 220, 160), 0.4)
local rollText = label(rollButton, {
	Text = "ROLL",
	Font = titleFont,
	Color = C.panel,
	Position = UDim2.fromScale(0, 0.06),
	Size = UDim2.fromScale(1, 0.56),
	Max = 30,
})
local spinsText = label(rollButton, {
	FontFace = italicFont,
	Color = Color3.fromRGB(70, 58, 36),
	Position = UDim2.fromScale(0, 0.6),
	Size = UDim2.fromScale(1, 0.3),
	Max = 14,
})

-- Auto-roll and its target.
local autoButton = create("TextButton", {
	Name = "AutoButton",
	Text = "",
	AutoButtonColor = false,
	BackgroundColor3 = C.panel,
	BackgroundTransparency = 0.2,
	Position = UDim2.fromScale(0.52, 0),
	Size = UDim2.fromScale(0.09, 1),
	Parent = footer,
})
corner(autoButton)
local autoEdge = edge(autoButton)
local autoText = label(autoButton, { Text = "AUTO", Font = titleFont, Color = C.gold, Max = 22 })

local targetBlock = panel(footer, "Target", UDim2.fromScale(0.65, 0), UDim2.fromScale(0.17, 1))
local function arrow(text, x)
	local button = create("TextButton", {
		Text = text,
		Font = titleFont,
		TextScaled = true,
		TextColor3 = C.gold,
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(x, 0),
		Size = UDim2.fromScale(0.16, 1),
		ZIndex = 3,
		Parent = targetBlock,
	})
	maxText(button, 26)
	return button
end
local prevTarget = arrow("<", 0)
local nextTarget = arrow(">", 0.84)
label(targetBlock, {
	Text = "UNTIL",
	Font = titleFont,
	Color = C.muted,
	Position = UDim2.fromScale(0.16, 0.06),
	Size = UDim2.fromScale(0.68, 0.36),
	Max = 12,
})
local targetText = label(targetBlock, {
	Font = titleFont,
	Position = UDim2.fromScale(0.16, 0.4),
	Size = UDim2.fromScale(0.68, 0.52),
	Max = 18,
})

-- Skip.
local skipButton = create("TextButton", {
	Name = "SkipToggle",
	Text = "",
	AutoButtonColor = false,
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.87, 0),
	Size = UDim2.fromScale(0.13, 1),
	Parent = footer,
})
local skipBox = create("Frame", {
	BackgroundColor3 = C.panel,
	BackgroundTransparency = 0.2,
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.fromScale(0, 0.5),
	Size = UDim2.fromScale(0.5, 0.5),
	Parent = skipButton,
})
create("UIAspectRatioConstraint", { AspectRatio = 1, Parent = skipBox })
corner(skipBox, UDim.new(0, 3))
edge(skipBox)
local skipCheck = create("Frame", {
	BackgroundColor3 = C.gold,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.55, 0.55),
	Visible = false,
	Parent = skipBox,
})
corner(skipCheck, UDim.new(0, 2))
label(skipButton, {
	Text = "Skip reel",
	Font = titleFont,
	Color = C.white,
	AlignX = Enum.TextXAlignment.Left,
	Position = UDim2.fromScale(0.36, 0),
	Size = UDim2.fromScale(0.64, 1),
	Max = 18,
})

---------------------------------------------------------------------------------------
-- The confirm dialog and the reveal effects.
---------------------------------------------------------------------------------------

local confirmLayer = create("TextButton", {
	Name = "Confirm",
	Text = "",
	AutoButtonColor = false,
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.45,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 20,
	Visible = false,
	Parent = races,
})
local confirmPanel =
	panel(confirmLayer, "Panel", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.3, 0.22))
confirmPanel.AnchorPoint = Vector2.new(0.5, 0.5)
confirmPanel.BackgroundTransparency = 0.05
confirmPanel.ZIndex = 21
local confirmTitle = label(confirmPanel, {
	Font = titleFont,
	Position = UDim2.fromScale(0.05, 0.08),
	Size = UDim2.fromScale(0.9, 0.24),
	ZIndex = 22,
	Max = 30,
})
local confirmBody = label(confirmPanel, {
	FontFace = italicFont,
	Color = C.muted,
	Position = UDim2.fromScale(0.08, 0.34),
	Size = UDim2.fromScale(0.84, 0.24),
	ZIndex = 22,
	Max = 17,
})
confirmBody.TextWrapped = true

local function dialogButton(x, fill)
	local button = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if fill then C.gold else C.row,
		Position = UDim2.fromScale(x, 0.66),
		Size = UDim2.fromScale(0.38, 0.22),
		ZIndex = 22,
		Parent = confirmPanel,
	})
	corner(button)
	edge(button)
	local text = label(button, {
		Font = titleFont,
		Color = if fill then C.panel else C.white,
		ZIndex = 23,
		Max = 20,
	})
	return button, text
end
local yesButton, yesText = dialogButton(0.08, false)
local noButton, noText = dialogButton(0.54, true)

local answerEvent = Instance.new("BindableEvent")
yesButton.MouseButton1Click:Connect(function()
	answerEvent:Fire(true)
end)
noButton.MouseButton1Click:Connect(function()
	answerEvent:Fire(false)
end)

-- Asks a yes or no question over the screen. Yields for the answer. The safe choice
-- (no) is the gold button.
local function ask(title, titleColor, body, yes, no)
	confirmTitle.Text = title
	confirmTitle.TextColor3 = titleColor or C.white
	confirmBody.Text = body
	yesText.Text = yes
	noText.Text = no
	confirmLayer.Visible = true
	local answer = answerEvent.Event:Wait()
	confirmLayer.Visible = false
	return answer
end

local flash = create("Frame", {
	BackgroundColor3 = C.gold,
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 10,
	Parent = races,
})

local function burst(color, strong)
	local ring = create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.725),
		Size = UDim2.fromScale(0.08, 0.08),
		ZIndex = 3,
		Parent = altar,
	})
	create("UIAspectRatioConstraint", { AspectRatio = 1, Parent = ring })
	corner(ring, UDim.new(1, 0))
	local stroke =
		create("UIStroke", { Color = color, Thickness = if strong then 4 else 2, Parent = ring })
	local info =
		TweenInfo.new(if strong then 1.1 else 0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	TweenService:Create(ring, info, { Size = UDim2.fromScale(if strong then 0.7 else 0.3, 1) })
		:Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	game:GetService("Debris"):AddItem(ring, 1.2)

	if strong then
		flash.BackgroundColor3 = color
		flash.BackgroundTransparency = 0.7
		TweenService:Create(flash, TweenInfo.new(0.9), { BackgroundTransparency = 1 }):Play()
		halo.Size = UDim2.fromScale(0.62, 0.9)
		TweenService:Create(
			halo,
			TweenInfo.new(1.4, Enum.EasingStyle.Quart),
			{ Size = UDim2.fromScale(0.5, 0.66) }
		):Play()
	end
end

---------------------------------------------------------------------------------------
-- State and refreshes.
---------------------------------------------------------------------------------------

local currentRace = raceValue.Value
local busy = false
local autoRunning = false
local skipReel = false
-- The auto-roll target: a minimum rarity rank (2 to 5), or one race.
local targetRank = 4
local targetRace = nil
-- The races the player has rolled. Any other race shows as "? ? ?", even as the target.
local seenRaces = {}

local function meetsTarget(raceName)
	if targetRace then
		return raceName == targetRace
	end
	return rarityOf(raceName).Rank >= targetRank
end

local function refreshTarget()
	if targetRace then
		local known = seenRaces[targetRace] == true
		targetText.Text = if known then string.upper(targetRace) else "? ? ?"
		targetText.TextColor3 = rarityOf(targetRace).Color
	else
		local rarity = RaceConfig.Rarities[targetRank]
		targetText.Text = string.upper(rarity.Name)
			.. (if targetRank < #RaceConfig.Rarities then "+" else "")
		targetText.TextColor3 = rarity.Color
	end
	for raceName, row in pairs(indexRows) do
		row.Tag.Text = if raceName == targetRace then "TARGET" else ""
	end
end

local function refreshIndex()
	local seenText = player:GetAttribute("RacesSeen") or ""
	local seen = {}
	seenRaces = seen
	for name in string.gmatch(seenText, "[^,]+") do
		seen[name] = true
	end
	seen[currentRace] = true

	local found = 0
	for raceName, row in pairs(indexRows) do
		local isSeen = seen[raceName] == true
		if isSeen then
			found += 1
		end
		row.Name.Text = if isSeen then raceName else "? ? ?"
		row.Name.TextColor3 = if isSeen then rarityOf(raceName).Color else C.dim
		row.Marker.Visible = raceName == currentRace
		row.Row.BackgroundTransparency = if raceName == currentRace then 0.55 else 1
	end
	foundLabel.Text = string.format("%d of %d found", found, #raceOrder)
	-- A target race that was just rolled can now show its name.
	refreshTarget()
end

local function refreshCounters()
	local threshold = RaceConfig.PityThreshold
	local pity = math.min(pityValue.Value, threshold)
	pityCount.Text = string.format("%d / %d", pity, threshold)
	pityCount.TextColor3 = if pity >= threshold then rarityByName.Legendary.Color else C.white
	pityFill.BackgroundColor3 = if pity >= threshold then rarityByName.Legendary.Color else C.gold
	TweenService
		:Create(pityFill, TweenInfo.new(0.35), { Size = UDim2.fromScale(pity / threshold, 1) })
		:Play()
	pityHint.Text = if pity >= threshold
		then "Your next roll is Legendary."
		else string.format("A Legendary is certain in %d.", threshold - pity)

	local spins = spinsValue.Value
	spinsText.Text = if spins == 1 then "1 roll left" else string.format("%d rolls left", spins)
end

local function refreshButtons()
	rollText.Text = if autoRunning then "STOP" else "ROLL"
	autoText.Text = if autoRunning then "RUNNING" else "AUTO"
	autoEdge.Color = if autoRunning then C.gold else C.edge
	local idle = not busy and not autoRunning
	rollButton.BackgroundTransparency = if idle or autoRunning then 0 else 0.35
	skipCheck.Visible = skipReel
end

-- Shows a race on the altar: the halo, the reel, the rarity, the text, and the traits.
local function showRace(raceName)
	local info = rarityOf(raceName)
	for _, ring in ipairs(haloRings) do
		ring.BackgroundColor3 = info.Color
	end
	rarityLabel.Text = spaced(rarityName(raceName))
	rarityLabel.TextColor3 = info.Color
	local data = RaceConfig.Races[raceName]
	descriptionLabel.Text = data and data.Description or ""
	fillTraits(raceName)
	updateViewport(raceName)
end

---------------------------------------------------------------------------------------
-- Rolling.
---------------------------------------------------------------------------------------

local function isPrecious(raceName)
	return rarityOf(raceName).Rank >= preciousRank
end

-- Asks before a roll that would replace a precious race. Returns true to go ahead.
local function confirmReplace(raceName)
	if not isPrecious(raceName) then
		return true
	end
	return ask(
		"Roll away " .. raceName .. "?",
		rarityOf(raceName).Color,
		"Your " .. rarityName(raceName) .. " race will be gone for good.",
		"Roll away",
		"Keep it"
	)
end

-- Rolls once and plays the reel. Yields until the reel stops.
-- @fast: true for the short reel of the auto-roll
--
-- Return: the new race, or nil if the roll did not happen.
local function rollOnce(fast)
	if busy then
		return nil
	end
	if spinsValue.Value <= 0 then
		setStatus("You have no rolls left.", C.bad)
		return nil
	end
	busy = true
	refreshButtons()

	local ok, result = pcall(function()
		return RollRaceFunction:InvokeServer()
	end)
	if not ok or result == "NoSpins" or result == "Busy" or not RaceConfig.Races[result] then
		busy = false
		refreshButtons()
		setStatus(
			if result == "NoSpins" then "You have no rolls left." else "The roll failed. Try again.",
			C.bad
		)
		return nil
	end

	local precious = isPrecious(result)
	local duration, count
	if skipReel then
		duration, count = 0, 0
	elseif fast then
		duration, count = 0.9, 8
	else
		-- A rare result crawls in for a little longer.
		duration, count = if precious then 3.8 else 3, 26
	end

	TweenService:Create(traitsPanel, TweenInfo.new(0.15), { GroupTransparency = 0.6 }):Play()
	if duration > 0 and rollSound then
		rollSound:Play()
	end
	spinReel(currentRace, result, duration, count)
	if rollSound then
		rollSound:Stop()
	end

	currentRace = result
	showRace(result)
	TweenService:Create(traitsPanel, TweenInfo.new(0.4), { GroupTransparency = 0 }):Play()
	burst(rarityOf(result).Color, precious)
	if rarityName(result) == "Legendary" and winSound then
		winSound:Play()
	end
	refreshIndex()

	busy = false
	refreshButtons()
	return result
end

local function runAuto()
	if autoRunning or busy then
		return
	end
	if meetsTarget(currentRace) then
		local go = ask(
			"You already have " .. currentRace .. ".",
			rarityOf(currentRace).Color,
			"It already meets the auto-roll target.",
			"Roll anyway",
			"Keep it"
		)
		if not go then
			return
		end
	elseif not confirmReplace(currentRace) then
		return
	end

	autoRunning = true
	refreshButtons()
	while autoRunning do
		local result = rollOnce(true)
		if not result then
			break
		end
		if meetsTarget(result) then
			break
		end
		if isPrecious(result) then
			local keep = not ask(
				"Keep " .. result .. "?",
				rarityOf(result).Color,
				"A " .. rarityName(result) .. " race, but not your target.",
				"Keep rolling",
				"Keep it"
			)
			if keep then
				setStatus("Stopped on " .. result .. ".", rarityOf(result).Color)
				break
			end
		end
		if spinsValue.Value <= 0 then
			setStatus("Out of rolls. The auto-roll stopped.", C.bad)
			break
		end
		task.wait(if skipReel then 0.3 else 0.5)
	end
	autoRunning = false
	refreshButtons()
end

rollButton.MouseButton1Click:Connect(function()
	if autoRunning then
		-- Stop after the roll in progress.
		autoRunning = false
		refreshButtons()
		setStatus("The auto-roll stops after this roll.")
		return
	end
	if busy then
		skipRequested = true
		return
	end
	if not confirmReplace(currentRace) then
		return
	end
	rollOnce(false)
end)

autoButton.MouseButton1Click:Connect(function()
	if autoRunning then
		autoRunning = false
		refreshButtons()
		return
	end
	task.spawn(runAuto)
end)

skipButton.MouseButton1Click:Connect(function()
	skipReel = not skipReel
	if skipReel then
		skipRequested = true
	end
	refreshButtons()
end)

local function stepTarget(step)
	targetRace = nil
	targetRank = math.clamp(targetRank + step, 2, #RaceConfig.Rarities)
	refreshTarget()
end
prevTarget.MouseButton1Click:Connect(function()
	stepTarget(-1)
end)
nextTarget.MouseButton1Click:Connect(function()
	stepTarget(1)
end)

onIndexClicked = function(raceName)
	targetRace = if targetRace == raceName then nil else raceName
	refreshTarget()
end

for _, button in ipairs({
	rollButton,
	autoButton,
	skipButton,
	prevTarget,
	nextTarget,
	yesButton,
	noButton,
}) do
	button.MouseEnter:Connect(function()
		playTick()
	end)
end

-- Closing the popup stops the auto-roll.
races:GetPropertyChangedSignal("Position"):Connect(function()
	if races.Position.Y.Scale > 0.5 and autoRunning then
		autoRunning = false
		refreshButtons()
	end
end)

spinsValue.Changed:Connect(refreshCounters)
pityValue.Changed:Connect(refreshCounters)
player:GetAttributeChangedSignal("RacesSeen"):Connect(refreshIndex)

-- A race change from somewhere else, such as the profile loading late.
raceValue.Changed:Connect(function(raceName)
	if not busy and raceName ~= currentRace and RaceConfig.Races[raceName] then
		currentRace = raceName
		showReelRace(raceName)
		showRace(raceName)
		refreshIndex()
	end
end)

-- After a respawn, show the character again once the appearance has loaded.
player.CharacterAdded:Connect(function()
	task.delay(1.5, function()
		updateViewport(currentRace)
	end)
end)

showReelRace(currentRace)
showRace(currentRace)
refreshIndex()
refreshTarget()
refreshCounters()
refreshButtons()
