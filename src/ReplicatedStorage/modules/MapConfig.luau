--!strict
-- SPDX-License-Identifier: MIT
--
-- The settings of the world map: the two Workspace marker parts that set the map
-- bounds. MapTransform, WorldMapBaker, and the map UI read them.

local Workspace = game:GetService("Workspace")

local MapConfig = {}

-- The corner marker parts in workspace.worldMap. Min holds the lowest X and Z, and Max
-- the highest.
MapConfig.BOUND_FOLDER = "worldMap"
MapConfig.BOUND_MIN = "MapBound_Min"
MapConfig.BOUND_MAX = "MapBound_Max"

-- Known fixed map boundaries used as fallback when parts are streaming in:
MapConfig.DEFAULT_MIN_X = -5150
MapConfig.DEFAULT_MAX_X = 6550
MapConfig.DEFAULT_MIN_Z = -10400
MapConfig.DEFAULT_MAX_Z = 6100

-- MapConfig.getBounds() - read the map bounds from the marker parts
--
-- Return: minX, minZ, maxX, maxZ.
function MapConfig.getBounds(): (number, number, number, number)
	local folder = Workspace:FindFirstChild(MapConfig.BOUND_FOLDER)
	local minPart = folder and folder:FindFirstChild(MapConfig.BOUND_MIN)
	local maxPart = folder and folder:FindFirstChild(MapConfig.BOUND_MAX)

	if minPart and minPart:IsA("BasePart") and maxPart and maxPart:IsA("BasePart") then
		local a = minPart.Position
		local b = maxPart.Position
		local minX = math.min(a.X, b.X)
		local maxX = math.max(a.X, b.X)
		local minZ = math.min(a.Z, b.Z)
		local maxZ = math.max(a.Z, b.Z)
		return minX, minZ, maxX, maxZ
	end

	return MapConfig.DEFAULT_MIN_X,
		MapConfig.DEFAULT_MIN_Z,
		MapConfig.DEFAULT_MAX_X,
		MapConfig.DEFAULT_MAX_Z
end

return MapConfig
