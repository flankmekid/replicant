-- SPDX-License-Identifier: MIT
--
-- The Void Merchant's dialogue, in the same DialogueKit as the other NPCs. Her prompt
-- runs on the server (VoidShopServer), which advances the Void storyline's merchant
-- step if it waits and then sends "MerchantTalk" with whether it did. With the quest
-- step, she answers the question about the shards; otherwise she offers her wares,
-- which opens her shop through VoidShop.LocalShop.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local shopFolder = ReplicatedStorage:WaitForChild("VoidShop")
local openShopRemote = shopFolder:WaitForChild("OpenShop") :: RemoteEvent
local localShop = shopFolder:WaitForChild("LocalShop") :: BindableEvent
local questStateRequest = ReplicatedStorage:WaitForChild("QuestSystem")
	:WaitForChild("QuestStateRequest")

local dialogueGui = playerGui:WaitForChild("DialogueKit")
local dialogueKit = require(dialogueGui:WaitForChild("DialogueKit"))
local config = dialogueGui:WaitForChild("Configs"):WaitForChild("ClassicConfig")

local title = "Void Merchant"

local function layer(lines, replies, exec)
	return {
		Dialogue = lines,
		DialogueSounds = { nil, nil },
		DialogueImage = nil,
		Title = title,
		Replies = replies or {},
		Exec = exec or {},
	}
end

local function openWares()
	local skin = dialogueGui:FindFirstChild("Skins") and dialogueGui.Skins:FindFirstChild("Dark2")
	if skin then
		skin.Visible = false
	end
	for _, name in ipairs({ "CinematicBarTop", "CinematicBarBottom" }) do
		local bar = dialogueGui:FindFirstChild(name)
		if bar and bar:IsA("GuiObject") then
			bar.Visible = false
			bar:Destroy()
		end
	end
	localShop:Fire("Open", "Merchant")
end

local function storyDone(): boolean
	local ok, state = pcall(function()
		return questStateRequest:InvokeServer("VoidStory4")
	end)
	return ok and type(state) == "table" and state.completed == true
end

local function questDialogue()
	return {
		Layer1 = layer({ "You're not here to browse. I can see it on you." }, {
			reply1 = { ReplyText = "Who sells you the shards?", ReplyLayer = "Layer_Answer" },
			reply2 = { ReplyText = "Show me your wares." },
			_goodbye = { ReplyText = "I'll take my leave." },
		}, {
			Open = { Function = openWares, ExecTime = "Before", ExecContent = "reply2" },
		}),
		Layer_Answer = layer({
			"Walkers in grey bring them down from the hills. They bleed for the glass, I pay in coin, and nobody asks questions. Good business.",
			"Their Hierophant asked me when the moon would be full over the Azim. I told her. What people do beneath that light isn't my concern, as long as their coin spends.",
		}, {
			reply1 = { ReplyText = "Show me your wares anyway." },
			_goodbye = { ReplyText = "That is all I needed." },
		}, {
			Open = { Function = openWares, ExecTime = "Before", ExecContent = "reply1" },
		}),
		Layer_Wares = layer({ "Look, then. Touch nothing unless you can pay for it." }, {
			_goodbye = { ReplyText = "..." },
		}, {
			onEnter = { Function = openWares, ExecTime = "Before", ExecContent = 1 },
			onGoodbye = { Function = openWares, ExecTime = "Before", ExecContent = "_goodbye" },
		}),
	}
end

local function tradeDialogue()
	local replies = {
		reply1 = { ReplyText = "Show me your wares." },
		reply2 = { ReplyText = "Who are you?", ReplyLayer = "Layer_Who" },
		_goodbye = { ReplyText = "Not tonight." },
	}
	local layers = {
		Layer_Wares = layer({ "Look, then. Touch nothing unless you can pay for it." }, {
			_goodbye = { ReplyText = "..." },
		}, {
			onEnter = { Function = openWares, ExecTime = "Before", ExecContent = 1 },
			onGoodbye = { Function = openWares, ExecTime = "Before", ExecContent = "_goodbye" },
		}),
		Layer_Who = layer({
			"Just a merchant who buys whatever spills out of the rifts, and passes it to folks with more ambition than sense.",
			"The camps pack up before sunrise. I stay put. The night always brings someone with shards.",
		}, {
			reply1 = { ReplyText = "Show me your wares." },
			_goodbye = { ReplyText = "I see." },
		}, {
			Open = { Function = openWares, ExecTime = "Before", ExecContent = "reply1" },
		}),
		Layer_Caelis = layer({
			"...Then my best customer is gone.",
			"The rifts will quiet down for a spell. Less noise out there, I suppose... and fewer treasures for my shelves.",
		}, {
			reply1 = { ReplyText = "Show me what you have left." },
			_goodbye = { ReplyText = "I suppose." },
		}, {
			Open = { Function = openWares, ExecTime = "Before", ExecContent = "reply1" },
		}),
	}
	if storyDone() then
		replies.reply3 = { ReplyText = "Caelis is gone.", ReplyLayer = "Layer_Caelis" }
	end
	layers.Layer1 = layer(
		{ "Looking to trade some shards, traveller? Or just warming your hands at my lamp?" },
		replies,
		{
			Open = { Function = openWares, ExecTime = "Before", ExecContent = "reply1" },
		}
	)
	return layers
end

openShopRemote.OnClientEvent:Connect(function(action: unknown, askedAboutShards: unknown)
	if action ~= "MerchantTalk" then
		return
	end
	dialogueKit.CreateDialogue({
		InitialLayer = "Layer1",
		SkinName = "Dark2",
		Config = config,
		Layers = if askedAboutShards == true then questDialogue() else tradeDialogue(),
	})
end)
