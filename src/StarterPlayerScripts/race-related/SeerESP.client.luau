-- SPDX-License-Identifier: MIT
--
-- The Seer racial passive: highlights every living character within maxDistance
-- through walls while the local character has the SeerESP attribute.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

local espColor = Color3.fromRGB(121, 11, 255)
-- In studs.
local maxDistance = 150
local highlightName = "SeerHighlight"
local billboardName = "SeerInfoBillboard"

-- The active highlights, so they are not created and destroyed every frame.
local activeHighlights = {}
local activeBillboards = {}

local function CreateInfoBillboard(targetChar)
	local head = targetChar:FindFirstChild("Head") or targetChar:FindFirstChild("HumanoidRootPart")
	if not head then
		return nil
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = billboardName
	bb.Adornee = head
	bb.Size = UDim2.new(0, 140, 0, 42)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = maxDistance
	bb.Parent = targetChar

	local bg = Instance.new("Frame")
	bg.Name = "Container"
	bg.Size = UDim2.new(1, 0, 1, 0)
	bg.BackgroundColor3 = Color3.fromRGB(18, 12, 28)
	bg.BackgroundTransparency = 0.35
	bg.BorderSizePixel = 0
	bg.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(145, 70, 255)
	stroke.Thickness = 1
	stroke.Transparency = 0.4
	stroke.Parent = bg

	local hpBarBg = Instance.new("Frame")
	hpBarBg.Name = "HPBarBg"
	hpBarBg.Size = UDim2.new(1, -12, 0, 14)
	hpBarBg.Position = UDim2.new(0, 6, 0, 5)
	hpBarBg.BackgroundColor3 = Color3.fromRGB(40, 20, 30)
	hpBarBg.BorderSizePixel = 0
	hpBarBg.Parent = bg

	local hpCorner = Instance.new("UICorner")
	hpCorner.CornerRadius = UDim.new(0, 3)
	hpCorner.Parent = hpBarBg

	local hpFill = Instance.new("Frame")
	hpFill.Name = "Fill"
	hpFill.Size = UDim2.new(1, 0, 1, 0)
	hpFill.BackgroundColor3 = Color3.fromRGB(210, 45, 65)
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpBarBg

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 3)
	fillCorner.Parent = hpFill

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HPLabel"
	hpLabel.Size = UDim2.new(1, 0, 1, 0)
	hpLabel.BackgroundTransparency = 1
	hpLabel.Font = Enum.Font.RobotoMono
	hpLabel.TextSize = 11
	hpLabel.TextColor3 = Color3.fromRGB(245, 245, 245)
	hpLabel.Text = "HP: 100/100"
	hpLabel.ZIndex = 3
	hpLabel.Parent = hpBarBg

	local cdLabel = Instance.new("TextLabel")
	cdLabel.Name = "CDLabel"
	cdLabel.Size = UDim2.new(1, -12, 0, 16)
	cdLabel.Position = UDim2.new(0, 6, 0, 22)
	cdLabel.BackgroundTransparency = 1
	cdLabel.Font = Enum.Font.RobotoMono
	cdLabel.TextSize = 11
	cdLabel.TextColor3 = Color3.fromRGB(185, 140, 255)
	cdLabel.Text = "ULT: READY"
	cdLabel.Parent = bg

	activeBillboards[targetChar] = {
		gui = bb,
		fill = hpFill,
		hpLabel = hpLabel,
		cdLabel = cdLabel,
	}
	return activeBillboards[targetChar]
end

local function UpdateBillboard(targetChar, targetHum, showLineageInfo)
	if not showLineageInfo then
		local entry = activeBillboards[targetChar]
		if entry then
			if entry.gui then
				entry.gui:Destroy()
			end
			activeBillboards[targetChar] = nil
		end
		return
	end

	local entry = activeBillboards[targetChar]
	if not entry or not entry.gui or not entry.gui.Parent then
		entry = CreateInfoBillboard(targetChar)
	end
	if not entry then
		return
	end

	local hp = math.max(0, math.floor(targetHum.Health + 0.5))
	local maxHp = math.max(1, math.floor(targetHum.MaxHealth + 0.5))
	local ratio = math.clamp(targetHum.Health / math.max(1, targetHum.MaxHealth), 0, 1)
	entry.fill.Size = UDim2.new(ratio, 0, 1, 0)
	entry.hpLabel.Text = string.format("HP: %d/%d", hp, maxHp)

	local cdEnd = targetChar:GetAttribute("UltCooldownEnd")
	local skillName = targetChar:GetAttribute("UltSkillName") or "ULT"
	local now = workspace:GetServerTimeNow()
	if cdEnd and cdEnd > now then
		local rem = cdEnd - now
		entry.cdLabel.Text = string.format("%s: %.1fs", skillName, rem)
		entry.cdLabel.TextColor3 = Color3.fromRGB(255, 130, 90)
	else
		entry.cdLabel.Text = "ULT: READY"
		entry.cdLabel.TextColor3 = Color3.fromRGB(140, 255, 170)
	end
end

local function AddHighlight(targetChar)
	if targetChar:FindFirstChild(highlightName) then
		return
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = highlightName
	highlight.FillColor = espColor
	highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 0.5
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Adornee = targetChar
	highlight.Parent = targetChar

	activeHighlights[targetChar] = highlight
end

local function RemoveHighlight(targetChar)
	local hl = targetChar:FindFirstChild(highlightName)
	if hl then
		hl:Destroy()
	end
	activeHighlights[targetChar] = nil

	local bb = targetChar:FindFirstChild(billboardName)
	if bb then
		bb:Destroy()
	end
	activeBillboards[targetChar] = nil
end

local function UpdateESP()
	local myChar = LocalPlayer.Character

	if not myChar or not myChar:GetAttribute("SeerESP") then
		-- Not a Seer, or dead: clear every highlight.
		for char, _ in pairs(activeHighlights) do
			RemoveHighlight(char)
		end
		return
	end

	local myRoot = myChar:FindFirstChild("HumanoidRootPart")
	if not myRoot then
		return
	end

	local stats = LocalPlayer:FindFirstChild("PlayerStats")
	local hasLineage = myChar:GetAttribute("LineageUnlocked") == true
		or (
			stats
			and stats:FindFirstChild("LineageUnlocked")
			and stats.LineageUnlocked.Value == true
		)

	for _, targetChar in ipairs(workspace.plrManager.alive:GetDescendants()) do
		if
			targetChar:IsA("Model")
			and targetChar:FindFirstChild("Humanoid")
			and targetChar ~= myChar
		then
			local targetRoot = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
			local targetHum = targetChar and targetChar:FindFirstChild("Humanoid")

			if targetChar and targetRoot and targetHum and targetHum.Health > 0 then
				local distance = (myRoot.Position - targetRoot.Position).Magnitude

				if distance <= maxDistance then
					if not activeHighlights[targetChar] then
						AddHighlight(targetChar)
					end
					UpdateBillboard(targetChar, targetHum, hasLineage)
				else
					if activeHighlights[targetChar] then
						RemoveHighlight(targetChar)
					end
				end
			else
				if targetChar and activeHighlights[targetChar] then
					RemoveHighlight(targetChar)
				end
			end
		end
	end
end

local lastEspUpdate = 0
local ESP_INTERVAL = 0.1

RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now - lastEspUpdate < ESP_INTERVAL then
		return
	end
	lastEspUpdate = now
	UpdateESP()
end)

Players.PlayerRemoving:Connect(function(player)
	if player.Character then
		RemoveHighlight(player.Character)
	end
end)
