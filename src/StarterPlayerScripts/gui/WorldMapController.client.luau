--!strict
-- SPDX-License-Identifier: MIT
--
-- The minimap. It is always on screen with the rest of the HUD, in the top-right corner
-- above the INDEX list. M or its button moves it to the middle of the screen at a larger
-- size and back. It turns with the camera, so the view direction is always up. The wheel zooms it while
-- the mouse is over it, a drag pans it, and it drifts back to the player a few seconds
-- after the last drag.
--
-- The map is drawn, not an image, so it stays sharp at any zoom. From the bottom up:
-- the relief that WorldMapBaker bakes on the server, the zone names from
-- workspace.Locations and ZoneConfig, the spires, the world event markers, the party
-- members, and a marker with a facing arrow for the local character. MapTransform sets
-- the base layout, and the whole map turns inside a CanvasGroup, which clips turned
-- content.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MapConfig = require(ReplicatedStorage.modules.MapConfig)
local MapTransform = require(ReplicatedStorage.modules.MapTransform)
local Settings = require(ReplicatedStorage.modules:WaitForChild("Settings"))
local ZoneConfig = require(ReplicatedStorage.modules.ZoneConfig)
local SpireConfig = require(ReplicatedStorage.SpireSystem.SpireConfig)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local expandKey = Enum.KeyCode.M
-- The docked size and corner match the INDEX list, which moves down under the map.
local dockedSize = 250
local dockedMargin = 20
-- The docked map sits below the clock bar (ClockClient), which takes the top corner.
local dockedTop = dockedMargin + 32
local indexGap = 12
-- The expanded map takes this share of the shorter side of the screen.
local expandedShare = 0.8
local moveTime = 0.25

-- The zoom, in studs per pixel.
local defaultZoom = 5
local minZoom = 1.5
local maxZoom = 16
local zoomStep = 0.15
-- After a drag, the view waits this long and then drifts back to the player.
local snapBackDelay = 3
local snapBackRate = 6

local markerSizePx = 14
local eventMarkerSizePx = 12

-- The colors of the Journal, so the map matches.
local C = {
	bg = Color3.fromRGB(14, 12, 10),
	panel = Color3.fromRGB(22, 18, 14),
	border = Color3.fromRGB(70, 60, 50),
	muted = Color3.fromRGB(140, 128, 108),
	white = Color3.fromRGB(230, 218, 195),
	gold = Color3.fromRGB(200, 180, 120),
}

-- The relief bands from WorldMapBaker: "0" is open air, "w" is water, and "1" to "8"
-- go from the lowest ground to the highest. The walkable valleys (3 and 4) are the
-- lightest, so the roads read before the cliffs. The rim of a drop, the higher cell
-- next to a lower one, is drawn darker (see shadeRims), which gives the map its
-- contour lines.
local reliefColors: { [string]: Color3 } = {
	["0"] = Color3.fromRGB(12, 10, 10),
	["1"] = Color3.fromRGB(30, 24, 32),
	["2"] = Color3.fromRGB(54, 46, 38),
	["3"] = Color3.fromRGB(104, 90, 68),
	["4"] = Color3.fromRGB(112, 98, 74),
	["5"] = Color3.fromRGB(88, 76, 58),
	["6"] = Color3.fromRGB(66, 56, 45),
	["7"] = Color3.fromRGB(54, 46, 38),
	["8"] = Color3.fromRGB(44, 38, 32),
	w = Color3.fromRGB(46, 66, 78),
}
local rimShade = 0.7
-- Rim cells use the letters "a" to "h" for bands 1 to 8.
for band = 1, 8 do
	local rim = string.char(string.byte("a") + band - 1)
	local base = reliefColors[tostring(band)]
	reliefColors[rim] = Color3.new(base.R * rimShade, base.G * rimShade, base.B * rimShade)
end

local gui = Instance.new("ScreenGui")
gui.Name = "MinimapGui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 2
gui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Name = "Minimap"
frame.AnchorPoint = Vector2.new(1, 0)
frame.Position = UDim2.new(1, -dockedMargin, 0, dockedTop)
frame.Size = UDim2.fromOffset(dockedSize, dockedSize)
frame.BackgroundColor3 = C.bg
frame.BackgroundTransparency = 0.35
frame.BorderSizePixel = 0
frame.Active = true
frame.Visible = false
frame.Parent = gui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 8)
frameCorner.Parent = frame

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = C.border
frameStroke.Thickness = 1
frameStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
frameStroke.Parent = frame

local view = Instance.new("CanvasGroup")
view.Name = "View"
view.Position = UDim2.fromOffset(6, 6)
view.Size = UDim2.new(1, -12, 1, -12)
view.BackgroundColor3 = reliefColors["0"]
view.BorderSizePixel = 0
view.Parent = frame

local viewCorner = Instance.new("UICorner")
viewCorner.CornerRadius = UDim.new(0, 6)
viewCorner.Parent = view

-- A zero-size frame at the middle of the view. The map turns around it.
local pivot = Instance.new("Frame")
pivot.Name = "Pivot"
pivot.AnchorPoint = Vector2.new(0.5, 0.5)
pivot.Position = UDim2.fromScale(0.5, 0.5)
pivot.Size = UDim2.fromOffset(0, 0)
pivot.BackgroundTransparency = 1
pivot.Parent = view

local mapCanvas = Instance.new("Frame")
mapCanvas.Name = "MapCanvas"
mapCanvas.BackgroundColor3 = reliefColors["0"]
mapCanvas.BorderSizePixel = 0
mapCanvas.Parent = pivot

local reliefLayer = Instance.new("Frame")
reliefLayer.Name = "ReliefLayer"
reliefLayer.Size = UDim2.fromScale(1, 1)
reliefLayer.BackgroundTransparency = 1
reliefLayer.Parent = mapCanvas

local zoneLayer = Instance.new("Frame")
zoneLayer.Name = "ZoneLayer"
zoneLayer.Size = UDim2.fromScale(1, 1)
zoneLayer.BackgroundTransparency = 1
zoneLayer.ZIndex = 2
zoneLayer.Parent = mapCanvas

local markerLayer = Instance.new("Frame")
markerLayer.Name = "MarkerLayer"
markerLayer.Size = UDim2.fromScale(1, 1)
markerLayer.BackgroundTransparency = 1
markerLayer.ZIndex = 3
markerLayer.Parent = mapCanvas

local playerMarker = Instance.new("Frame")
playerMarker.Name = "PlayerMarker"
playerMarker.AnchorPoint = Vector2.new(0.5, 0.5)
playerMarker.Size = UDim2.fromOffset(markerSizePx, markerSizePx)
playerMarker.BackgroundColor3 = Color3.fromRGB(90, 170, 255)
playerMarker.BorderSizePixel = 0
playerMarker.ZIndex = 5
playerMarker.Visible = false
playerMarker.Parent = markerLayer

local pmCorner = Instance.new("UICorner")
pmCorner.CornerRadius = UDim.new(1, 0)
pmCorner.Parent = playerMarker

local pmStroke = Instance.new("UIStroke")
pmStroke.Color = Color3.fromRGB(255, 255, 255)
pmStroke.Thickness = 2
pmStroke.Parent = playerMarker

-- The facing arrow is a pivot frame on the dot that turns a diamond above it, so it
-- needs no image asset.
local facingArrow = Instance.new("Frame")
facingArrow.Name = "FacingArrow"
facingArrow.AnchorPoint = Vector2.new(0.5, 0.5)
facingArrow.Size = UDim2.fromScale(1, 1)
facingArrow.Position = UDim2.fromScale(0.5, 0.5)
facingArrow.BackgroundTransparency = 1
facingArrow.ZIndex = 4
facingArrow.Parent = playerMarker

local pointer = Instance.new("Frame")
pointer.Name = "Pointer"
pointer.AnchorPoint = Vector2.new(0.5, 0.5)
pointer.Size = UDim2.fromScale(0.6, 0.6)
pointer.Position = UDim2.fromScale(0.5, -0.2)
-- A square turned 45 degrees reads as a tip.
pointer.Rotation = 45
pointer.BackgroundColor3 = Color3.fromRGB(140, 205, 255)
pointer.BorderSizePixel = 0
pointer.ZIndex = 4
pointer.Parent = facingArrow

-- N, E, S, and W on the rim show the compass as the map turns. Each sits at its turn
-- clockwise from north; N stands out, the others are quieter.
local compassLabels = {}
for i, letter in ipairs({ "N", "E", "S", "W" }) do
	local isNorth = letter == "N"
	local label = Instance.new("TextLabel")
	label.Name = "Compass" .. letter
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromOffset(18, 18)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Fondamento
	label.TextSize = if isNorth then 18 else 15
	label.TextColor3 = if isNorth then C.gold else Color3.fromRGB(190, 176, 150)
	label.TextStrokeTransparency = 0.2
	label.Text = letter
	label.ZIndex = 6
	label.Parent = frame
	compassLabels[label] = (i - 1) * 90
end

-- The expand button. Its icon is a small outlined square that grows when expanded.
local expandButton = Instance.new("TextButton")
expandButton.Name = "Expand"
expandButton.Position = UDim2.fromOffset(10, 10)
expandButton.Size = UDim2.fromOffset(24, 24)
expandButton.BackgroundColor3 = C.panel
expandButton.BackgroundTransparency = 0.15
expandButton.AutoButtonColor = false
expandButton.Text = ""
expandButton.ZIndex = 7
expandButton.Parent = frame

local expandCorner = Instance.new("UICorner")
expandCorner.CornerRadius = UDim.new(0, 4)
expandCorner.Parent = expandButton

local expandStroke = Instance.new("UIStroke")
expandStroke.Color = C.border
expandStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
expandStroke.Parent = expandButton

local expandIcon = Instance.new("Frame")
expandIcon.Name = "Icon"
expandIcon.AnchorPoint = Vector2.new(0.5, 0.5)
expandIcon.Position = UDim2.fromScale(0.5, 0.5)
expandIcon.Size = UDim2.fromScale(0.4, 0.4)
expandIcon.BackgroundTransparency = 1
expandIcon.ZIndex = 7
expandIcon.Parent = expandButton

local expandIconStroke = Instance.new("UIStroke")
expandIconStroke.Color = C.gold
expandIconStroke.Thickness = 1.5
expandIconStroke.Parent = expandIcon

-- Labels on the map turn back against the map every frame, so they stay upright.
local uprightLabels: { GuiObject } = {}

local function toScale(worldX: number, worldZ: number): UDim2
	local u, v = MapTransform.worldToNormalized(worldX, worldZ)
	return UDim2.fromScale(u, v)
end

-- Marks every land cell that stands above one of its four neighbors as a rim.
local function shadeRims(grid: string, cols: number, rows: number): string
	local out = table.create(cols * rows)
	local function heightAt(col: number, row: number): number?
		if col < 0 or col >= cols or row < 0 or row >= rows then
			return nil
		end
		return tonumber(string.sub(grid, row * cols + col + 1, row * cols + col + 1))
	end
	for row = 0, rows - 1 do
		for col = 0, cols - 1 do
			local index = row * cols + col + 1
			local band = string.sub(grid, index, index)
			local height = tonumber(band)
			local isRim = false
			if height and height > 0 then
				for _, offset in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
					local neighbor = heightAt(col + offset[1], row + offset[2])
					if neighbor and neighbor < height then
						isRim = true
						break
					end
				end
			end
			out[index] = isRim and string.char(string.byte("a") + (height :: number) - 1) or band
		end
	end
	return table.concat(out)
end

type Rect = { col: number, len: number, row: number, height: number, band: string }

-- One frame per rectangle of equal cells: runs along each grid row, merged into the
-- rows after it while the columns and the band match. This keeps the frame count low.
-- Grid columns follow world X and rows follow world Z, so each rectangle goes through
-- MapTransform by its corners.
local function buildRelief(rawGrid: string, cols: number, rows: number, cellSize: number)
	reliefLayer:ClearAllChildren()
	local grid = shadeRims(rawGrid, cols, rows)
	local open: { [string]: Rect } = {}
	local finished: { Rect } = {}

	for row = 0, rows - 1 do
		local rowText = string.sub(grid, row * cols + 1, (row + 1) * cols)
		local seen: { [string]: boolean } = {}
		local col = 0
		while col < cols do
			local band = string.sub(rowText, col + 1, col + 1)
			local len = 1
			while col + len < cols and string.sub(rowText, col + len + 1, col + len + 1) == band do
				len += 1
			end
			if band ~= "0" then
				local key = `{col}:{len}:{band}`
				local rect = open[key]
				if rect then
					rect.height += 1
				else
					open[key] = { col = col, len = len, row = row, height = 1, band = band }
				end
				seen[key] = true
			end
			col += len
		end
		for key, rect in pairs(open) do
			if not seen[key] then
				table.insert(finished, rect)
				open[key] = nil
			end
		end
	end
	for _, rect in pairs(open) do
		table.insert(finished, rect)
	end

	local minX, minZ = MapConfig.getBounds()
	for _, rect in ipairs(finished) do
		local x0 = minX + rect.col * cellSize
		local z0 = minZ + rect.row * cellSize
		local u0, v0 = MapTransform.worldToNormalized(x0, z0)
		local u1, v1 =
			MapTransform.worldToNormalized(x0 + rect.len * cellSize, z0 + rect.height * cellSize)

		local cell = Instance.new("Frame")
		cell.BorderSizePixel = 0
		cell.BackgroundColor3 = reliefColors[rect.band] or reliefColors["0"]
		cell.Position = UDim2.fromScale(math.min(u0, u1), math.min(v0, v1))
		-- A pixel of overlap hides the seams between neighbors.
		cell.Size = UDim2.new(math.abs(u1 - u0), 1, math.abs(v1 - v0), 1)
		cell.Parent = reliefLayer
	end
end

local function loadRelief()
	local folder = Workspace:WaitForChild(MapConfig.BOUND_FOLDER, 10)
	if not folder then
		return
	end
	local function tryBuild()
		local grid = folder:GetAttribute("ReliefGrid")
		local cols = folder:GetAttribute("ReliefCols")
		local rows = folder:GetAttribute("ReliefRows")
		local cellSize = folder:GetAttribute("ReliefCell")
		if
			type(grid) == "string"
			and type(cols) == "number"
			and type(rows) == "number"
			and type(cellSize) == "number"
		then
			buildRelief(grid, cols, rows, cellSize)
		end
	end
	folder:GetAttributeChangedSignal("ReliefGrid"):Connect(tryBuild)
	tryBuild()
end

-- Zone labels, largest zone first. Where two labels would overlap, the smaller zone's
-- label is hidden (see layoutZoneLabels).
local zoneLabels: { { label: TextLabel, area: number } } = {}
local zoneTextSize = 18

local function buildZones()
	local locations = Workspace:FindFirstChild("Locations")
	if not locations then
		return
	end

	-- Area-weighted centers, so a zone made of several parts gets one label.
	local centers: { [string]: { x: number, z: number, area: number } } = {}
	for _, part in ipairs(locations:GetChildren()) do
		if part:IsA("BasePart") then
			local weight = part.Size.X * part.Size.Z
			local c = centers[part.Name] or { x = 0, z = 0, area = 0 }
			c.x += part.Position.X * weight
			c.z += part.Position.Z * weight
			c.area += weight
			centers[part.Name] = c
		end
	end

	for zoneName, c in pairs(centers) do
		local zone = ZoneConfig.zones[zoneName]
		local label = Instance.new("TextLabel")
		label.Name = "Label_" .. zoneName
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = toScale(c.x / c.area, c.z / c.area)
		label.Size = UDim2.fromOffset(280, 24)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Fondamento
		label.TextSize = zoneTextSize
		label.TextColor3 = C.white
		label.TextStrokeColor3 = Color3.fromRGB(10, 8, 6)
		label.TextStrokeTransparency = 0.2
		label.Text = string.upper(zone and zone.title or zoneName)
		label.ZIndex = 4
		label.Parent = zoneLayer
		table.insert(uprightLabels, label)
		table.insert(zoneLabels, { label = label, area = c.area })
	end
	table.sort(zoneLabels, function(a, b)
		return a.area > b.area
	end)
end

-- Places the zone labels largest first and hides any that would overlap a placed one.
-- The width is estimated from the text, because TextBounds lags a frame behind a resize.
local function layoutZoneLabels(canvasSize: Vector2)
	local placed: { { left: number, top: number, right: number, bottom: number } } = {}
	for _, entry in ipairs(zoneLabels) do
		local label = entry.label
		local halfWidth = #label.Text * zoneTextSize * 0.3
		local halfHeight = zoneTextSize * 0.6
		local cx = label.Position.X.Scale * canvasSize.X
		local cy = label.Position.Y.Scale * canvasSize.Y
		local box = {
			left = cx - halfWidth,
			top = cy - halfHeight,
			right = cx + halfWidth,
			bottom = cy + halfHeight,
		}
		local clear = true
		for _, other in ipairs(placed) do
			if
				box.left < other.right
				and other.left < box.right
				and box.top < other.bottom
				and other.top < box.bottom
			then
				clear = false
				break
			end
		end
		label.Visible = clear
		if clear then
			table.insert(placed, box)
		end
	end
end

local function buildSpires()
	for _, spire in ipairs(SpireConfig.Spires) do
		local part = Workspace:FindFirstChild(spire.PartName, true)
		local pos = (part and part:IsA("BasePart")) and part.Position or spire.Position
		if not pos then
			continue
		end
		local holder = Instance.new("Frame")
		holder.Name = spire.Id
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = toScale(pos.X, pos.Z)
		holder.Size = UDim2.fromOffset(12, 12)
		holder.BackgroundTransparency = 1
		holder.ZIndex = 3
		holder.Parent = zoneLayer

		local icon = Instance.new("Frame")
		icon.Name = "Icon"
		icon.Size = UDim2.fromScale(1, 1)
		icon.Rotation = 45
		icon.BackgroundColor3 = C.gold
		icon.BorderSizePixel = 0
		icon.ZIndex = 3
		icon.Parent = holder
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(20, 16, 14)
		stroke.Thickness = 2
		stroke.Parent = icon

		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.new(0.5, 0, 1, 4)
		label.Size = UDim2.fromOffset(200, 16)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Fondamento
		label.TextSize = 15
		label.TextColor3 = C.gold
		label.TextStrokeTransparency = 0.3
		label.Text = spire.Name
		label.ZIndex = 3
		label.Parent = holder
		table.insert(uprightLabels, label)
	end
end

-- World event markers mirror the instances in ReplicatedStorage.WorldEvents.Markers.
-- A marker with a radius is a circle that scales with the map. One without is a dot.
local eventMarkersFolder = ReplicatedStorage:WaitForChild("WorldEvents"):WaitForChild("Markers")
local eventMarkerFrames: { [Instance]: Frame } = {}

local function updateEventMarker(source: Instance, markerFrame: Frame)
	local x = source:GetAttribute("X") or 0
	local z = source:GetAttribute("Z") or 0
	local radius = source:GetAttribute("Radius") or 0
	local color = source:GetAttribute("Color") or C.gold

	local u, v = MapTransform.worldToNormalized(x, z)
	markerFrame.Position = UDim2.fromScale(u, v)
	markerFrame.Visible = MapTransform.isOnMap(u, v)

	local dot = markerFrame:FindFirstChild("Dot") :: Frame
	local area = markerFrame:FindFirstChild("Area") :: Frame
	local label = markerFrame:FindFirstChild("Label") :: TextLabel
	if source:GetAttribute("Kind") == nil then
		dot.BackgroundColor3 = color
	end
	label.Text = source:GetAttribute("Title") or ""
	label.TextColor3 = color

	if radius > 0 then
		local edgeU, edgeV = MapTransform.worldToNormalized(x + radius, z + radius)
		area.Size = UDim2.fromScale(math.abs(edgeU - u) * 2, math.abs(edgeV - v) * 2)
		area.BackgroundColor3 = color
		area.Visible = true
	else
		area.Visible = false
	end
end

-- Gives a marker of a known kind its own glyph: a black spire for a rift, a pulsing
-- ring for the Bearer, a lantern for the merchant, and a black shard for the cache. The
-- glyphs use the marker's color for their light and black for their body.
local function styleGlyph(dot: Frame, stroke: UIStroke, kind: string?, color: Color3)
	local black = Color3.fromRGB(14, 11, 18)
	if kind == "Rift" then
		dot.Rotation = 0
		dot.Size = UDim2.fromOffset(7, 18)
		dot.BackgroundColor3 = black
		stroke.Color = color
		stroke.Thickness = 1.5
		local core = Instance.new("Frame")
		core.AnchorPoint = Vector2.new(0.5, 0.5)
		core.Position = UDim2.fromScale(0.5, 0.45)
		core.Size = UDim2.fromOffset(3, 4)
		core.BackgroundColor3 = color
		core.BorderSizePixel = 0
		core.ZIndex = 4
		core.Parent = dot
		table.insert(uprightLabels, dot)
	elseif kind == "Bearer" then
		dot.Rotation = 0
		dot.Size = UDim2.fromOffset(16, 16)
		dot.BackgroundTransparency = 1
		stroke.Color = color
		stroke.Thickness = 2.5
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = dot
		local scale = Instance.new("UIScale")
		scale.Parent = dot
		TweenService:Create(
			scale,
			TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.5 }
		):Play()
	elseif kind == "Merchant" then
		dot.Rotation = 0
		dot.Size = UDim2.fromOffset(10, 10)
		dot.BackgroundColor3 = color
		stroke.Color = black
		stroke.Thickness = 2
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = dot
		local glow = Instance.new("UIStroke")
		glow.Color = color
		glow.Thickness = 5
		glow.Transparency = 0.7
		glow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		-- A second stroke is not allowed on one frame, so the glow sits on a frame behind.
		local halo = Instance.new("Frame")
		halo.AnchorPoint = Vector2.new(0.5, 0.5)
		halo.Position = UDim2.fromScale(0.5, 0.5)
		halo.Size = UDim2.fromScale(1, 1)
		halo.BackgroundTransparency = 1
		halo.ZIndex = 2
		halo.Parent = dot
		local haloCorner = corner:Clone()
		haloCorner.Parent = halo
		glow.Parent = halo
	elseif kind == "Cache" then
		dot.Size = UDim2.fromOffset(9, 9)
		dot.BackgroundColor3 = black
		stroke.Color = color
		stroke.Thickness = 2
	elseif kind == "Quest" then
		-- The tracked quest's target: a ring with an exclamation mark, like the quest
		-- givers' icons. QuestClient adds it on this client only.
		dot.Rotation = 0
		dot.Size = UDim2.fromOffset(16, 16)
		dot.BackgroundColor3 = black
		stroke.Color = color
		stroke.Thickness = 2
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = dot
		local mark = Instance.new("TextLabel")
		mark.BackgroundTransparency = 1
		mark.Size = UDim2.fromScale(1, 1)
		mark.Font = Enum.Font.Fondamento
		mark.TextSize = 14
		mark.TextColor3 = color
		mark.Text = "!"
		mark.ZIndex = 4
		mark.Parent = dot
		table.insert(uprightLabels, dot)
	end
end

local function addEventMarker(source: Instance)
	-- The holder is as large as the map and centered on the marker, so a scale size on
	-- the area is a share of the map.
	local markerFrame = Instance.new("Frame")
	markerFrame.Name = "EventMarker_" .. source.Name
	markerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	markerFrame.Size = UDim2.fromScale(1, 1)
	markerFrame.BackgroundTransparency = 1
	markerFrame.ZIndex = 3
	markerFrame.Parent = markerLayer

	local area = Instance.new("Frame")
	area.Name = "Area"
	area.AnchorPoint = Vector2.new(0.5, 0.5)
	area.Position = UDim2.fromScale(0.5, 0.5)
	area.BackgroundTransparency = 0.75
	area.BorderSizePixel = 0
	area.ZIndex = 2
	area.Parent = markerFrame
	local areaCorner = Instance.new("UICorner")
	areaCorner.CornerRadius = UDim.new(1, 0)
	areaCorner.Parent = area

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(eventMarkerSizePx, eventMarkerSizePx)
	dot.Rotation = 45
	dot.BorderSizePixel = 0
	dot.ZIndex = 3
	dot.Parent = markerFrame
	local dotStroke = Instance.new("UIStroke")
	dotStroke.Color = Color3.fromRGB(20, 16, 14)
	dotStroke.Thickness = 2
	dotStroke.Parent = dot
	styleGlyph(dot, dotStroke, source:GetAttribute("Kind"), source:GetAttribute("Color") or C.gold)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 0.5, -eventMarkerSizePx)
	label.Size = UDim2.fromOffset(220, 18)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Fondamento
	label.TextSize = 16
	label.TextStrokeTransparency = 0.3
	label.ZIndex = 3
	label.Parent = markerFrame
	table.insert(uprightLabels, label)

	eventMarkerFrames[source] = markerFrame
	updateEventMarker(source, markerFrame)
	source.AttributeChanged:Connect(function()
		updateEventMarker(source, markerFrame)
	end)
end

local expanded = false
local zoom = defaultZoom
-- The pan, in canvas pixels away from the player.
local pan = Vector2.zero
local lastPanAt = 0
local dragging = false
local lastDragPos: Vector2? = nil
-- The camera angle on the map, clockwise from screen up, in degrees.
local cameraAngle = 0

local savedMinZoom: number? = nil
local savedMaxZoom: number? = nil

local function getRootPart(): BasePart?
	local char = player.Character
	if not char then
		return nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

local function canvasSize(): Vector2
	-- North-south runs across the base layout, so the Z span sets the width.
	local _, minZ, _, maxZ = MapConfig.getBounds()
	local width = (maxZ - minZ) / zoom
	return Vector2.new(width, width / MapTransform.getAspect())
end

local function applyZoom()
	local size = canvasSize()
	mapCanvas.Size = UDim2.fromOffset(size.X, size.Y)
	layoutZoneLabels(size)
end

-- Turns a screen-space vector into canvas space: the map is turned by -cameraAngle.
local function screenToCanvas(v: Vector2): Vector2
	local a = math.rad(cameraAngle)
	local c, s = math.cos(a), math.sin(a)
	return Vector2.new(v.X * c - v.Y * s, v.X * s + v.Y * c)
end

-- The INDEX list moves down under the docked map, and back when the map closes or
-- leaves the corner.
local function placeIndexList()
	local leaderboard = playerGui:FindFirstChild("ReplicantLeaderboard")
	local container = leaderboard and leaderboard:FindFirstChild("Container")
	if not container or not container:IsA("GuiObject") then
		return
	end
	local docked = frame.Visible and not expanded
	local top = if docked then dockedTop + dockedSize + indexGap else dockedTop
	TweenService:Create(container, TweenInfo.new(moveTime), {
		Position = UDim2.new(1, -dockedMargin, 0, top),
	}):Play()
end

local function placeFrame()
	local info = TweenInfo.new(moveTime, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	if expanded then
		local screen = gui.AbsoluteSize
		local side = math.floor(math.min(screen.X, screen.Y) * expandedShare)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		TweenService:Create(frame, info, {
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(side, side),
		}):Play()
		expandIcon.Size = UDim2.fromScale(0.6, 0.6)
	else
		frame.AnchorPoint = Vector2.new(1, 0)
		TweenService:Create(frame, info, {
			Position = UDim2.new(1, -dockedMargin, 0, dockedTop),
			Size = UDim2.fromOffset(dockedSize, dockedSize),
		}):Play()
		expandIcon.Size = UDim2.fromScale(0.4, 0.4)
	end
	placeIndexList()
end

-- The main menu hides the HUD, and the map with it.
local function isHudShown(): boolean
	local liturgyGui = playerGui:FindFirstChild("LiturgyDisplay")
	return liturgyGui == nil or (liturgyGui :: ScreenGui).Enabled
end

local function refreshVisible()
	-- The Options menu can hide the docked map; M still opens it large.
	local shown = isHudShown() and (expanded or Settings.HudVisible("Minimap"))
	if shown and not frame.Visible then
		applyZoom()
	end
	frame.Visible = shown
	placeIndexList()
end

-- The wheel zooms the map while the mouse is over it, so the camera must not zoom too.
local function lockCameraZoom()
	if savedMinZoom then
		return
	end
	savedMinZoom = player.CameraMinZoomDistance
	savedMaxZoom = player.CameraMaxZoomDistance
	local current = player.CameraMaxZoomDistance
	local cam = Workspace.CurrentCamera
	local head = player.Character and player.Character:FindFirstChild("Head")
	if cam and head and head:IsA("BasePart") then
		current = (cam.CFrame.Position - head.Position).Magnitude
	end
	-- Zoom 0 would force first person.
	current = math.max(current, 0.5)
	player.CameraMinZoomDistance = current
	player.CameraMaxZoomDistance = current
end

local function restoreCameraZoom()
	if savedMinZoom then
		player.CameraMinZoomDistance = savedMinZoom
	end
	if savedMaxZoom then
		player.CameraMaxZoomDistance = savedMaxZoom
	end
	savedMinZoom = nil
	savedMaxZoom = nil
end

-- Party members show as round gold dots. A member too far away to stream in has no
-- position on this client, so their dot hides.
local partyDots: { [Player]: Frame } = {}

local function partyDot(member: Player): Frame
	local existing = partyDots[member]
	if existing then
		return existing
	end
	local dot = Instance.new("Frame")
	dot.Name = "Party_" .. member.Name
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(9, 9)
	dot.BackgroundColor3 = C.gold
	dot.BorderSizePixel = 0
	dot.ZIndex = 4
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = dot
	local dotStroke = Instance.new("UIStroke")
	dotStroke.Color = C.bg
	dotStroke.Thickness = 1.5
	dotStroke.Parent = dot
	dot.Parent = markerLayer
	partyDots[member] = dot
	return dot
end

local function updatePartyDots()
	local id = player:GetAttribute("PartyId")
	for member, dot in pairs(partyDots) do
		if id == nil or not member.Parent or member:GetAttribute("PartyId") ~= id then
			dot:Destroy()
			partyDots[member] = nil
		end
	end
	if id == nil then
		return
	end
	for _, member in ipairs(Players:GetPlayers()) do
		if member ~= player and member:GetAttribute("PartyId") == id then
			local character = member.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local dot = partyDot(member)
			if root then
				local u, v = MapTransform.vectorToNormalized(root.Position)
				local cu, cv = MapTransform.clampNormalized(u, v)
				dot.Position = UDim2.fromScale(cu, cv)
				dot.Visible = true
			else
				dot.Visible = false
			end
		end
	end
end

local function update(dt: number)
	local cam = Workspace.CurrentCamera
	if cam then
		local look = cam.CFrame.LookVector
		local sx, sy = MapTransform.directionToScreen(look.X, look.Z)
		cameraAngle = math.deg(math.atan2(sx, -sy))
	end
	pivot.Rotation = -cameraAngle
	for _, label in ipairs(uprightLabels) do
		label.Rotation = cameraAngle
	end

	-- North is to the right in the base layout, at 90 degrees from screen up.
	local radius = frame.AbsoluteSize.X / 2 - 14
	for label, turn in pairs(compassLabels) do
		local angle = math.rad(90 + turn - cameraAngle)
		label.Position = UDim2.new(0.5, math.sin(angle) * radius, 0.5, -math.cos(angle) * radius)
	end

	if not dragging and os.clock() - lastPanAt > snapBackDelay then
		pan = pan:Lerp(Vector2.zero, math.min(1, dt * snapBackRate))
	end

	updatePartyDots()

	local hrp = getRootPart()
	if not hrp then
		playerMarker.Visible = false
		return
	end
	local u, v = MapTransform.vectorToNormalized(hrp.Position)
	local cu, cv = MapTransform.clampNormalized(u, v)
	playerMarker.Position = UDim2.fromScale(cu, cv)
	playerMarker.Visible = true

	local look = hrp.CFrame.LookVector
	local sx, sy = MapTransform.directionToScreen(look.X, look.Z)
	facingArrow.Rotation = math.deg(math.atan2(sx, -sy))

	local size = mapCanvas.AbsoluteSize
	local center = Vector2.new(cu * size.X, cv * size.Y) + pan
	mapCanvas.Position = UDim2.fromOffset(-center.X, -center.Y)
end

local function toggleExpanded()
	expanded = not expanded
	placeFrame()
	refreshVisible()
end

Settings.OnHudChanged("Minimap", refreshVisible)

task.spawn(loadRelief)
buildZones()
buildSpires()
for _, source in ipairs(eventMarkersFolder:GetChildren()) do
	addEventMarker(source)
end
eventMarkersFolder.ChildAdded:Connect(addEventMarker)
eventMarkersFolder.ChildRemoved:Connect(function(source)
	local markerFrame = eventMarkerFrames[source]
	if markerFrame then
		for _, name in ipairs({ "Label", "Dot" }) do
			local child = markerFrame:FindFirstChild(name)
			local index = child and table.find(uprightLabels, child :: GuiObject)
			if index then
				table.remove(uprightLabels, index)
			end
		end
		markerFrame:Destroy()
		eventMarkerFrames[source] = nil
	end
end)

expandButton.MouseButton1Click:Connect(toggleExpanded)

frame.MouseEnter:Connect(lockCameraZoom)
frame.MouseLeave:Connect(restoreCameraZoom)

view.InputBegan:Connect(function(input)
	if
		input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		dragging = true
		lastDragPos = Vector2.new(input.Position.X, input.Position.Y)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not frame.Visible then
		return
	end
	if
		dragging
		and (
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		)
	then
		local p = Vector2.new(input.Position.X, input.Position.Y)
		if lastDragPos then
			-- The map follows the cursor, so the view center moves the other way.
			pan -= screenToCanvas(p - lastDragPos)
			lastPanAt = os.clock()
		end
		lastDragPos = p
	elseif input.UserInputType == Enum.UserInputType.MouseWheel and savedMinZoom then
		local oldZoom = zoom
		zoom = math.clamp(zoom * (1 - input.Position.Z * zoomStep), minZoom, maxZoom)
		-- Keep the same spot of the world under the view center.
		pan *= oldZoom / zoom
		applyZoom()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if
		input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		if dragging then
			lastPanAt = os.clock()
		end
		dragging = false
		lastDragPos = nil
	end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == expandKey then
		toggleExpanded()
	elseif input.KeyCode == Enum.KeyCode.Escape and expanded then
		expanded = false
		placeFrame()
	end
end)

task.spawn(function()
	local liturgyGui = playerGui:WaitForChild("LiturgyDisplay") :: ScreenGui
	liturgyGui:GetPropertyChangedSignal("Enabled"):Connect(refreshVisible)
	refreshVisible()
end)

-- The INDEX list may be built after this script runs, so place it once it exists.
task.spawn(function()
	local leaderboard = playerGui:WaitForChild("ReplicantLeaderboard")
	leaderboard:WaitForChild("Container")
	placeIndexList()
end)

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if expanded then
		placeFrame()
	end
end)

RunService.RenderStepped:Connect(function(dt)
	if frame.Visible then
		update(dt)
	end
end)
