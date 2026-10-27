-- SPDX-License-Identifier: MIT
--
-- Bakes the relief that the world map draws: a top-down grid of height bands over the
-- map bounds, made with a raycast per cell when the server starts. It runs at runtime,
-- so the map follows every change to the place without a new image. The rays pass
-- through props (trees, houses, rocks), so the map shows the lay of the land and not
-- the canopy.
--
-- The grid goes on workspace.worldMap as attributes: ReliefGrid (one character per
-- cell, row by row from the top-left), ReliefCols, ReliefRows, and ReliefCell (studs).
-- The client reads the bands as follows: "0" is open air or a bottomless drop, "w" is
-- water, and "1" to "8" go from the lowest ground to the highest.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapConfig = require(ReplicatedStorage.modules.MapConfig)

local cellSize = 50
-- A part narrower than this, across X and Z, is a prop and not ground.
local propSize = 80
-- How many props one ray may pass through.
local maxPropsPerRay = 12
local rowsPerYield = 8
local rayTop = 3000
local rayLength = 4500

-- The upper Y of each band, from band 1 up. Ground at or above the last value is
-- band 8. Ground below voidY counts as a bottomless drop.
local voidY = -150
local bandTops = { -50, 50, 150, 250, 350, 500, 700 }

local function bandFor(y: number): string
	if y < voidY then
		return "0"
	end
	for i, top in ipairs(bandTops) do
		if y < top then
			return tostring(i)
		end
	end
	return tostring(#bandTops + 1)
end

local function bake()
	local folder = Workspace:FindFirstChild(MapConfig.BOUND_FOLDER)
	if not folder then
		warn(`[WorldMapBaker] workspace.{MapConfig.BOUND_FOLDER} is missing, so there is no map.`)
		return
	end
	local minX, minZ, maxX, maxZ = MapConfig.getBounds()

	-- Zone volumes, spawners, and characters are not ground.
	local excluded = { folder }
	for _, name in ipairs({ "Locations", "Spawners", "plrManager" }) do
		local child = Workspace:FindFirstChild(name)
		if child then
			table.insert(excluded, child)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true
	params.IgnoreWater = false

	local cols = math.ceil((maxX - minX) / cellSize)
	local rows = math.ceil((maxZ - minZ) / cellSize)
	local down = Vector3.new(0, -rayLength, 0)
	local rowStrings = table.create(rows)

	for row = 0, rows - 1 do
		-- The bake takes a second or two, so it yields between rows to spare the frame.
		if row % rowsPerYield == 0 then
			task.wait()
		end
		local z = minZ + (row + 0.5) * cellSize
		local cells = table.create(cols)
		for col = 0, cols - 1 do
			local x = minX + (col + 0.5) * cellSize
			local origin = Vector3.new(x, rayTop, z)
			local result = Workspace:Raycast(origin, down, params)
			for _ = 1, maxPropsPerRay do
				local hit = result and result.Instance
				if
					not hit
					or hit == Workspace.Terrain
					or math.max(hit.Size.X, hit.Size.Z) >= propSize
				then
					break
				end
				-- A prop stays in the filter, so later rays skip it at once.
				params:AddToFilter(hit)
				result = Workspace:Raycast(origin, down, params)
			end
			if not result then
				cells[col + 1] = "0"
			elseif result.Material == Enum.Material.Water then
				cells[col + 1] = "w"
			else
				cells[col + 1] = bandFor(result.Position.Y)
			end
		end
		rowStrings[row + 1] = table.concat(cells)
	end

	folder:SetAttribute("ReliefCols", cols)
	folder:SetAttribute("ReliefRows", rows)
	folder:SetAttribute("ReliefCell", cellSize)
	-- The grid goes last: the client waits for it and then reads the other three.
	folder:SetAttribute("ReliefGrid", table.concat(rowStrings))
end

-- Let the map finish loading in before the rays go out.
task.defer(bake)
