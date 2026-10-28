-- SPDX-License-Identifier: MIT
--
-- Places in the world that a designer moves in Studio instead of in a script. Each is a
-- part in workspace.WorldAnchors.<Group>.<Name>: the lore objects (Lore), the quest
-- sites (QuestSites), and the story places such as the Voidwalker camp and the boss
-- arenas (Story). A script asks for an anchor by group and name, and uses its own
-- default when the part is missing. The parts are see-through in Studio, and the
-- server hides them when the game runs (WorldAnchors.HideAll).
--
-- A Lore anchor's front face (its LookVector, marked by a gold arrow and a FRONT label
-- in Studio) is the side the reader stands on, and a boss altar's front is the side its
-- challenger stands on. Anchors tagged "position only" ignore
-- their rotation.

local Workspace = game:GetService("Workspace")

local WorldAnchors = {}

-- WorldAnchors.Get() - find an anchor part
-- @group: the folder in workspace.WorldAnchors, such as "Lore"
-- @name: the part name
--
-- Return: the part, or nil.
function WorldAnchors.Get(group: string, name: string): BasePart?
	local root = Workspace:FindFirstChild("WorldAnchors")
	local folder = root and root:FindFirstChild(group)
	local part = folder and folder:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part
	end
	-- Fallback: check Workspace directly or recursively if the anchor was moved
	local direct = Workspace:FindFirstChild(name, true)
	if direct then
		if direct:IsA("BasePart") then
			return direct
		elseif direct:IsA("Model") and direct.PrimaryPart then
			return direct.PrimaryPart
		end
	end
	return nil
end

-- WorldAnchors.CFrame() - get an anchor's place and facing
-- @group: the folder in workspace.WorldAnchors
-- @name: the part name
-- @default: used when the part is missing
--
-- Return: the part's CFrame, or the default.
function WorldAnchors.CFrame(group: string, name: string, default: CFrame): CFrame
	local part = WorldAnchors.Get(group, name)
	return if part then part.CFrame else default
end

-- WorldAnchors.Position() - get an anchor's place
-- @group: the folder in workspace.WorldAnchors
-- @name: the part name
-- @default: used when the part is missing
--
-- Return: the part's position, or the default.
function WorldAnchors.Position(group: string, name: string, default: Vector3): Vector3
	local part = WorldAnchors.Get(group, name)
	return if part then part.Position else default
end

-- WorldAnchors.HideAll() - make every anchor part invisible and untouchable
--
-- Called once by the server when the game starts.
--
-- Return: nothing.
function WorldAnchors.HideAll()
	local root = Workspace:FindFirstChild("WorldAnchors")
	if not root then
		return
	end
	for _, instance in ipairs(root:GetDescendants()) do
		if instance:IsA("BasePart") then
			instance.Transparency = 1
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
		elseif instance:IsA("LayerCollector") then
			-- The name tags and FRONT labels are for Studio.
			instance.Enabled = false
		end
	end
end

return WorldAnchors
