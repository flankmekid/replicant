--!strict
-- SPDX-License-Identifier: MIT
--
-- The world map panel, on the right of the Journal. It opens and closes with the
-- Journal and the Titles panel: J, the book button, and the Journal's close button. The
-- map is always zoomed in, opens centered on the player, and follows them until the
-- player drags or scrolls it.
--
-- The map is drawn, not an image, so it stays sharp. From the bottom up: the relief
-- that WorldMapBaker bakes on the server, the zone names from workspace.Locations and
-- ZoneConfig, the spires, the world event markers, and a marker with a facing arrow
-- for the local character. MapTransform sets the layout, with north to the right.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MapConfig = require(ReplicatedStorage.modules.MapConfig)
local MapTransform = require(ReplicatedStorage.modules.MapTransform)
local ZoneConfig = require(ReplicatedStorage.modules.ZoneConfig)
local SpireConfig = require(ReplicatedStorage.SpireSystem.SpireConfig)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("remotes")

local toggleKey = Enum.KeyCode.J
-- How many studs of the world the panel shows across.
local visibleStuds = 2400
local markerSizePx = 16
local eventMarkerSizePx = 14

-- The colors of the Titles panel, so the three panels match.
local C = {
	bg = Color3.fromRGB(14, 12, 10),
	panel = Color3.fromRGB(22, 18, 14),
	border = Color3.fromRGB(70, 60, 50),
	muted = Color3.fromRGB(140, 128, 108),
	white = Color3.fromRGB(230, 218, 195),
	gold = Color3.fromRGB(200, 180, 120),
}

local fadeIn = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local fadeOut = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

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
gui.Name = "WorldMapGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local panel = Instance.new("CanvasGroup")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.fromScale(0.985, 0.251)
panel.Size = UDim2.fromScale(0.265, 0.36)
panel.BackgroundColor3 = C.bg
panel.BackgroundTransparency = 0.35
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color = C.border
panelStroke.Thickness = 1
panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
panelStroke.Parent = panel

local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 48)
header.BackgroundColor3 = C.panel
header.BackgroundTransparency = 0.05
header.BorderSizePixel = 0
header.Parent = panel

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 8)
headerCorner.Parent = header

local headerMask = Instance.new("Frame")
headerMask.Size = UDim2.new(1, 0, 0, 10)
headerMask.Position = UDim2.new(0, 0, 1, -10)
headerMask.BackgroundColor3 = C.panel
headerMask.BackgroundTransparency = 0.05
headerMask.BorderSizePixel = 0
headerMask.Parent = header

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.fromScale(1, 1)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "MAP"
titleLbl.Font = Enum.Font.Fondamento
titleLbl.TextSize = 25
titleLbl.TextColor3 = Color3.fromRGB(167, 167, 167)
titleLbl.Parent = header

local headerDiv = Instance.new("Frame")
headerDiv.Size = UDim2.new(1, -24, 0, 1)
headerDiv.Position = UDim2.fromOffset(12, 48)
headerDiv.BackgroundColor3 = C.border
headerDiv.BackgroundTransparency = 0.5
headerDiv.BorderSizePixel = 0
headerDiv.Parent = panel

-- A ScrollingFrame, so the wheel and the scroll bars move the map. A mouse drag moves it
-- too (see the input handlers).
local viewport = Instance.new("ScrollingFrame")
viewport.Name = "Viewport"
viewport.Position = UDim2.fromOffset(12, 56)
viewport.Size = UDim2.new(1, -24, 1, -88)
viewport.BackgroundColor3 = reliefColors["0"]
viewport.BorderSizePixel = 0
viewport.ScrollingDirection = Enum.ScrollingDirection.XY
viewport.ElasticBehavior = Enum.ElasticBehavior.Never
viewport.ScrollBarThickness = 2
viewport.ScrollBarImageColor3 = C.gold
viewport.Parent = panel

local viewportCorner = Instance.new("UICorner")
viewportCorner.CornerRadius = UDim.new(0, 5)
viewportCorner.Parent = viewport

local footer = Instance.new("TextLabel")
footer.Name = "Footer"
footer.AnchorPoint = Vector2.new(0, 1)
footer.Position = UDim2.new(0, 12, 1, -6)
footer.Size = UDim2.new(1, -24, 0, 20)
footer.BackgroundTransparency = 1
footer.Font = Enum.Font.Fondamento
footer.TextSize = 16
footer.TextColor3 = C.muted
footer.TextXAlignment = Enum.TextXAlignment.Left
footer.Text = "Drag or scroll to look around."
footer.Parent = panel

local mapCanvas = Instance.new("Frame")
mapCanvas.Name = "MapCanvas"
mapCanvas.BackgroundColor3 = reliefColors["0"]
mapCanvas.BorderSizePixel = 0
mapCanvas.Parent = viewport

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
	local folder = Workspace:WaitForChild(MapConfig.BOUND_FOLDER)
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
		if not part or not part:IsA("BasePart") then
			continue
		end
		local holder = Instance.new("Frame")
		holder.Name = spire.Id
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = toScale(part.Position.X, part.Position.Z)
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
	end
end

-- World event markers mirror the instances in ReplicatedStorage.WorldEvents.Markers.
-- A marker with a radius is a circle that scales with the map. One without is a dot.
local eventMarkersFolder = ReplicatedStorage:WaitForChild("WorldEvents"):WaitForChild("Markers")
local eventMarkerFrames: { [Instance]: Frame } = {}

local function updateEventMarker(source: Instance, frame: Frame)
	local x = source:GetAttribute("X") or 0
	local z = source:GetAttribute("Z") or 0
	local radius = source:GetAttribute("Radius") or 0
	local color = source:GetAttribute("Color") or C.gold

	local u, v = MapTransform.worldToNormalized(x, z)
	frame.Position = UDim2.fromScale(u, v)
	frame.Visible = MapTransform.isOnMap(u, v)

	local dot = frame:FindFirstChild("Dot") :: Frame
	local area = frame:FindFirstChild("Area") :: Frame
	local label = frame:FindFirstChild("Label") :: TextLabel
	dot.BackgroundColor3 = color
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

local function addEventMarker(source: Instance)
	-- The holder is as large as the map and centered on the marker, so a scale size on
	-- the area is a share of the map.
	local frame = Instance.new("Frame")
	frame.Name = "EventMarker_" .. source.Name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.ZIndex = 3
	frame.Parent = markerLayer

	local area = Instance.new("Frame")
	area.Name = "Area"
	area.AnchorPoint = Vector2.new(0.5, 0.5)
	area.Position = UDim2.fromScale(0.5, 0.5)
	area.BackgroundTransparency = 0.75
	area.BorderSizePixel = 0
	area.ZIndex = 2
	area.Parent = frame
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
	dot.Parent = frame
	local dotStroke = Instance.new("UIStroke")
	dotStroke.Color = Color3.fromRGB(20, 16, 14)
	dotStroke.Thickness = 2
	dotStroke.Parent = dot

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
	label.Parent = frame

	eventMarkerFrames[source] = frame
	updateEventMarker(source, frame)
	source.AttributeChanged:Connect(function()
		updateEventMarker(source, frame)
	end)
end

local isOpen = false
-- While true, the view follows the player. Dragging or scrolling turns it off, and
-- opening the map turns it back on.
local following = true
local dragging = false
local lastDragPos: Vector2? = nil
-- Set while this script moves the view, so the scroll listener can tell a player's
-- scroll from the follow.
local movingView = false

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
	-- North-south runs across the map, so the Z span sets the width.
	local _, minZ, _, maxZ = MapConfig.getBounds()
	local width = viewport.AbsoluteSize.X * (maxZ - minZ) / visibleStuds
	return Vector2.new(width, width / MapTransform.getAspect())
end

local function applyLayout()
	local size = canvasSize()
	mapCanvas.Size = UDim2.fromOffset(size.X, size.Y)
	viewport.CanvasSize = UDim2.fromOffset(size.X, size.Y)
	layoutZoneLabels(size)
end

local function setView(canvasPos: Vector2)
	movingView = true
	viewport.CanvasPosition = canvasPos
	movingView = false
end

local function updatePlayerMarker()
	local hrp = getRootPart()
	if not hrp then
		playerMarker.Visible = false
		return
	end

	local u, v = MapTransform.vectorToNormalized(hrp.Position)
	local cu, cv = MapTransform.clampNormalized(u, v)
	playerMarker.Position = UDim2.fromScale(cu, cv)
	playerMarker.Visible = true

	-- Rotation is clockwise from screen up.
	local look = hrp.CFrame.LookVector
	local sx, sy = MapTransform.directionToScreen(look.X, look.Z)
	facingArrow.Rotation = math.deg(math.atan2(sx, -sy))

	if following then
		local size = mapCanvas.AbsoluteSize
		local half = viewport.AbsoluteWindowSize / 2
		setView(Vector2.new(cu * size.X, cv * size.Y) - half)
	end
end

local function openMap()
	if isOpen then
		return
	end
	isOpen = true
	following = true
	applyLayout()
	panel.GroupTransparency = 1
	panel.Visible = true
	-- The canvas gets its size on the next frame, and the follow needs it.
	task.defer(updatePlayerMarker)
	TweenService:Create(panel, fadeIn, { GroupTransparency = 0 }):Play()
end

local function closeMap()
	if not isOpen then
		return
	end
	isOpen = false
	dragging = false
	lastDragPos = nil
	local out = TweenService:Create(panel, fadeOut, { GroupTransparency = 1 })
	out:Play()
	out.Completed:Once(function()
		if not isOpen then
			panel.Visible = false
		end
	end)
end

local function toggleMap()
	if isOpen then
		closeMap()
	else
		openMap()
	end
end

task.spawn(loadRelief)
buildZones()
buildSpires()
for _, source in ipairs(eventMarkersFolder:GetChildren()) do
	addEventMarker(source)
end
eventMarkersFolder.ChildAdded:Connect(addEventMarker)
eventMarkersFolder.ChildRemoved:Connect(function(source)
	local frame = eventMarkerFrames[source]
	if frame then
		frame:Destroy()
		eventMarkerFrames[source] = nil
	end
end)

viewport:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
	if not movingView then
		following = false
	end
end)

viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if isOpen then
		applyLayout()
	end
end)

viewport.InputBegan:Connect(function(input)
	if
		input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		dragging = true
		lastDragPos = Vector2.new(input.Position.X, input.Position.Y)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not isOpen or not dragging then
		return
	end
	if
		input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch
	then
		local p = Vector2.new(input.Position.X, input.Position.Y)
		if lastDragPos then
			following = false
			viewport.CanvasPosition -= p - lastDragPos
		end
		lastDragPos = p
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if
		input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		dragging = false
		lastDragPos = nil
	end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == toggleKey then
		toggleMap()
	end
end)

-- The Journal's close button closes this panel too, as it does the Titles panel.
local closeTitlePanel = remotes:WaitForChild("CloseTitlePanel") :: BindableEvent
closeTitlePanel.Event:Connect(closeMap)

-- The book button by the Liturgy display opens the Journal, and this panel with it.
task.spawn(function()
	local liturgyGui = playerGui:WaitForChild("LiturgyDisplay", 20)
	local bookButton = liturgyGui and liturgyGui:WaitForChild("ImageButton", 20)
	if bookButton and bookButton:IsA("GuiButton") then
		bookButton.MouseButton1Click:Connect(toggleMap)
	end
end)

RunService.RenderStepped:Connect(function()
	if isOpen then
		updatePlayerMarker()
	end
end)
