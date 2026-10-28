-- SPDX-License-Identifier: MIT
--
-- StarterGui.DeathScreen.Handler: Displays death screen overlay, manages black fade,
-- tilts and shows death quotes for normal deaths, or defers to WorldEventsGui for boss prevails.

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = script.Parent
local background = gui:WaitForChild("Background")
local quoteLabel = background:WaitForChild("QuoteLabel")

-- Ensure proper layering and persistence across spawns
gui.DisplayOrder = 4
gui.ResetOnSpawn = false

-- CONFIGURATION
local FADE_TIME = 1.0 -- How long the screen takes to fade to black
local TEXT_DELAY = 1.0 -- How long to wait after black screen before text appears
local ROTATION_ANGLE = 5 -- How many degrees the text tilts
local ROTATION_SPEED = 2 -- How fast the text rocks back and forth

-- THE QUOTE LIST (Only displayed for normal non-boss deaths)
local deathQuotes = {
	"Your soul still doesn't waver...",
	"Do not give up yet...",
	"The end is not here...",
	"Fate has not abandoned you...",
	"Stay determined...",
}

local activeRotateTween = nil
local activeBgTween = nil
local activeTextTween = nil
local currentDeathSession = 0

-- FUNCTION TO ANIMATE THE ROTATION
local function startRotation()
	if activeRotateTween then
		activeRotateTween:Cancel()
	end
	quoteLabel.Rotation = -ROTATION_ANGLE

	local rotationInfo = TweenInfo.new(
		ROTATION_SPEED,
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.InOut,
		-1, -- Repeat forever
		true -- Reverse (rock back and forth)
	)

	activeRotateTween = TweenService:Create(quoteLabel, rotationInfo, { Rotation = ROTATION_ANGLE })
	activeRotateTween:Play()
end

local function isDyingToBoss(): boolean
	if player:GetAttribute("DiedToBoss") ~= nil then
		return true
	end
	if player:GetAttribute("InBossFight") ~= nil then
		return true
	end
	if player:GetAttribute("BossAnnouncementActive") == true then
		return true
	end
	local weGui = playerGui:FindFirstChild("WorldEventsGui")
	if weGui then
		local banner = weGui:FindFirstChild("Banner")
		if banner and banner.Visible then
			local title = banner:FindFirstChild("Title")
			if title and title:IsA("TextLabel") and string.find(title.Text, "PREVAILS") then
				return true
			end
		end
	end
	return false
end

-- FUNCTION TO HANDLE DEATH
local function onDied(humanoid)
	currentDeathSession += 1
	local session = currentDeathSession

	if activeBgTween then
		activeBgTween:Cancel()
	end
	if activeTextTween then
		activeTextTween:Cancel()
	end

	-- 1. Fade Background to Black
	local bgTweenInfo = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Linear)
	activeBgTween = TweenService:Create(background, bgTweenInfo, { BackgroundTransparency = 0 })
	activeBgTween:Play()

	-- 2. Wait for the specified delay (1 second after fade)
	task.wait(FADE_TIME + TEXT_DELAY)

	-- Check if session expired or player respawned
	if currentDeathSession ~= session or humanoid.Health > 0 then
		return
	end

	-- 3. If dying to ANY boss, suppress the default quote so only the boss defeat banner shows
	if isDyingToBoss() then
		quoteLabel.Text = ""
		quoteLabel.TextTransparency = 1
		quoteLabel.Visible = false
		if activeRotateTween then
			activeRotateTween:Cancel()
			activeRotateTween = nil
		end
		return
	end

	-- 4. Normal death: Pick a random quote
	local randomIndex = math.random(1, #deathQuotes)
	quoteLabel.Visible = true
	quoteLabel.Text = deathQuotes[randomIndex]

	-- 5. Start the rotation animation
	startRotation()

	-- 6. Fade Text In
	local textTweenInfo = TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	activeTextTween = TweenService:Create(quoteLabel, textTweenInfo, { TextTransparency = 0 })
	activeTextTween:Play()
end

-- CONNECT TO CHARACTER
local function characterAdded(character)
	currentDeathSession += 1

	if activeRotateTween then
		activeRotateTween:Cancel()
		activeRotateTween = nil
	end
	if activeTextTween then
		activeTextTween:Cancel()
		activeTextTween = nil
	end
	if activeBgTween then
		activeBgTween:Cancel()
		activeBgTween = nil
	end

	-- Smoothly dissolve the black screen on respawn
	local fadeOutInfo = TweenInfo.new(0.6, Enum.EasingStyle.Linear)
	activeBgTween = TweenService:Create(background, fadeOutInfo, { BackgroundTransparency = 1 })
	activeBgTween:Play()

	quoteLabel.TextTransparency = 1
	quoteLabel.Text = ""
	quoteLabel.Visible = false

	local humanoid = character:WaitForChild("Humanoid")
	local diedConn, healthConn

	local function triggerDeath()
		if diedConn then
			diedConn:Disconnect()
			diedConn = nil
		end
		if healthConn then
			healthConn:Disconnect()
			healthConn = nil
		end
		onDied(humanoid)
	end

	diedConn = humanoid.Died:Connect(triggerDeath)
	healthConn = humanoid:GetPropertyChangedSignal("Health"):Connect(function()
		if humanoid.Health <= 0 then
			triggerDeath()
		end
	end)
end

-- Initialize for the current character
if player.Character then
	characterAdded(player.Character)
end

-- Initialize for future spawns
player.CharacterAdded:Connect(characterAdded)
