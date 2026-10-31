-- SPDX-License-Identifier: MIT
--
-- The Seer racial passive: highlights every living character within maxDistance
-- through walls while the local character has the SeerESP attribute.
-- Awakened Lineage unlocks minimal floating health and ability cooldown readout.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- Ethereal Astral Sight colors
local espFillColor = Color3.fromRGB(130, 45, 245)
local espOutlineColor = Color3.fromRGB(200, 185, 255)

-- In studs.
local maxDistance = 150
local billboardMaxDistance = 105
local FADE_START = 35
local FADE_END = 100

local highlightName = "SeerHighlight"
local billboardName = "SeerInfoBillboard"

-- The active highlights and billboards, cached so they are not recreated every frame.
local activeHighlights = {}
local activeBillboards = {}

local function CreateInfoBillboard(targetChar)
	local head = targetChar:FindFirstChild("Head") or targetChar:FindFirstChild("HumanoidRootPart")
	if not head then
		return nil
	end

	local offset = if head.Name == "Head" then Vector3.new(0, 2.2, 0) else Vector3.new(0, 3.6, 0)

	local bb = Instance.new("BillboardGui")
	bb.Name = billboardName
	bb.Adornee = head
	bb.Size = UDim2.new(0, 72, 0, 26)
	bb.StudsOffset = offset
	bb.AlwaysOnTop = true
	bb.MaxDistance = billboardMaxDistance
	bb.ResetOnSpawn = false
	bb.Parent = targetChar

	-- Floating compact HP label above the bar
	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HPLabel"
	hpLabel.Size = UDim2.new(1, 0, 0, 10)
	hpLabel.Position = UDim2.new(0, 0, 0, 0)
	hpLabel.BackgroundTransparency = 1
	hpLabel.Font = Enum.Font.RobotoMono
	hpLabel.TextSize = 9
	hpLabel.TextColor3 = Color3.fromRGB(230, 225, 240)
	hpLabel.TextStrokeColor3 = Color3.fromRGB(12, 10, 18)
	hpLabel.TextStrokeTransparency = 0.5
	hpLabel.Text = "100 / 100"
	hpLabel.TextXAlignment = Enum.TextXAlignment.Center
	hpLabel.ZIndex = 2
	hpLabel.Parent = bb

	-- Clean health track (frameless micro-bar)
	local track = Instance.new("Frame")
	track.Name = "HPTrack"
	track.Size = UDim2.new(1, 0, 0, 3)
	track.Position = UDim2.new(0, 0, 0, 11)
	track.BackgroundColor3 = Color3.fromRGB(15, 12, 22)
	track.BackgroundTransparency = 0.4
	track.BorderSizePixel = 0
	track.Parent = bb

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1
	stroke.Color = Color3.fromRGB(50, 40, 70)
	stroke.Transparency = 0.5
	stroke.Parent = track

	local hpFill = Instance.new("Frame")
	hpFill.Name = "Fill"
	hpFill.Size = UDim2.new(1, 0, 1, 0)
	hpFill.BackgroundColor3 = Color3.fromRGB(215, 55, 80)
	hpFill.BorderSizePixel = 0
	hpFill.Parent = track

	-- Minimal cooldown countdown underneath the bar (only visible when on CD)
	local cdLabel = Instance.new("TextLabel")
	cdLabel.Name = "CDLabel"
	cdLabel.Size = UDim2.new(1, 0, 0, 10)
	cdLabel.Position = UDim2.new(0, 0, 0, 16)
	cdLabel.BackgroundTransparency = 1
	cdLabel.Font = Enum.Font.RobotoMono
	cdLabel.TextSize = 9
	cdLabel.TextColor3 = Color3.fromRGB(210, 175, 255)
	cdLabel.TextStrokeColor3 = Color3.fromRGB(12, 10, 18)
	cdLabel.TextStrokeTransparency = 0.5
	cdLabel.Text = ""
	cdLabel.Visible = false
	cdLabel.TextXAlignment = Enum.TextXAlignment.Center
	cdLabel.ZIndex = 2
	cdLabel.Parent = bb

	activeBillboards[targetChar] = {
		gui = bb,
		track = track,
		stroke = stroke,
		fill = hpFill,
		hpLabel = hpLabel,
		cdLabel = cdLabel,
	}
	return activeBillboards[targetChar]
end

local function UpdateBillboard(targetChar, targetHum, showLineageInfo, distance)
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

	-- Distance fading calculation:
	-- Clear & sharp within FADE_START studs, smoothly dissolving out towards FADE_END studs
	local fade = 1 - math.clamp((distance - FADE_START) / (FADE_END - FADE_START), 0, 1)

	if fade <= 0.02 then
		entry.gui.Enabled = false
		return
	else
		entry.gui.Enabled = true
	end

	local hp = math.max(0, math.floor(targetHum.Health + 0.5))
	local maxHp = math.max(1, math.floor(targetHum.MaxHealth + 0.5))
	local ratio = math.clamp(targetHum.Health / math.max(1, targetHum.MaxHealth), 0, 1)

	entry.fill.Size = UDim2.new(ratio, 0, 1, 0)
	local normalHpColor = Color3.fromRGB(215, 55, 80)
	local lowHpColor = Color3.fromRGB(255, 40, 50)
	entry.fill.BackgroundColor3 = lowHpColor:Lerp(normalHpColor, ratio)

	entry.hpLabel.Text = string.format("%d / %d", hp, maxHp)

	-- Smart Visibility: only show cooldown countdown while actively recharging
	local cdEnd = targetChar:GetAttribute("UltCooldownEnd")
	local skillName = targetChar:GetAttribute("UltSkillName") or "ULT"
	local now = workspace:GetServerTimeNow()

	if cdEnd and cdEnd > now then
		local rem = cdEnd - now
		entry.cdLabel.Visible = true
		entry.cdLabel.Text = string.format("%s %.1fs", skillName, rem)
	else
		entry.cdLabel.Visible = false
	end

	-- Apply distance fade transparency
	entry.track.BackgroundTransparency = 0.4 + (1 - fade) * 0.6
	entry.stroke.Transparency = 0.5 + (1 - fade) * 0.5
	entry.fill.BackgroundTransparency = 1 - fade
	entry.hpLabel.TextTransparency = 1 - fade
	entry.hpLabel.TextStrokeTransparency = 0.5 + (1 - fade) * 0.5
	entry.cdLabel.TextTransparency = 1 - fade
	entry.cdLabel.TextStrokeTransparency = 0.5 + (1 - fade) * 0.5
end

local function AddHighlight(targetChar)
	if targetChar:FindFirstChild(highlightName) then
		return
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = highlightName
	highlight.FillColor = espFillColor
	highlight.OutlineColor = espOutlineColor
	highlight.FillTransparency = 0.85
	highlight.OutlineTransparency = 0.45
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

	-- Clean up stale highlights for destroyed or despawned characters
	for char, _ in pairs(activeHighlights) do
		if not char.Parent or not char:IsDescendantOf(workspace) then
			RemoveHighlight(char)
		end
	end

	for _, targetChar in ipairs(workspace.plrManager.alive:GetDescendants()) do
		if
			targetChar:IsA("Model")
			and targetChar:FindFirstChild("Humanoid")
			and targetChar ~= myChar
		then
			local targetRoot = targetChar:FindFirstChild("HumanoidRootPart")
			local targetHum = targetChar:FindFirstChild("Humanoid")

			if targetRoot and targetHum and targetHum.Health > 0 then
				local distance = (myRoot.Position - targetRoot.Position).Magnitude

				if distance <= maxDistance then
					if not activeHighlights[targetChar] then
						AddHighlight(targetChar)
					end
					UpdateBillboard(targetChar, targetHum, hasLineage, distance)
				else
					if activeHighlights[targetChar] then
						RemoveHighlight(targetChar)
					end
				end
			else
				if activeHighlights[targetChar] then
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

LocalPlayer.CharacterAdded:Connect(function()
	for char, _ in pairs(activeHighlights) do
		RemoveHighlight(char)
	end
end)
