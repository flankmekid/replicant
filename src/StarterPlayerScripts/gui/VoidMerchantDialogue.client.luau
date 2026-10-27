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
		Layer1 = layer({ "You're not here to buy. I can see it on you." }, {
			reply1 = { ReplyText = "Who sells you the shards?", ReplyLayer = "Layer_Answer" },
		}),
		Layer_Answer = layer({
			"Walkers in grey bring them. I pay well, and I ask nothing.",
			"Their Hierophant asked me when the moon would be full over the Azim. I told her.",
			"What people do with the moon is not my business.",
		}, {
			reply1 = { ReplyText = "Show me your wares.", ReplyLayer = "Layer_Wares" },
			_goodbye = { ReplyText = "Thank you." },
		}),
		Layer_Wares = layer({ "Look, then. Touch nothing you can't pay for." }, {
			_goodbye = { ReplyText = "..." },
		}, {
			Open = { Function = openWares, ExecTime = "Before", ExecContent = "_goodbye" },
		}),
	}
end

local function tradeDialogue()
	local replies = {
		reply1 = { ReplyText = "Show me your wares.", ReplyLayer = "Layer_Wares" },
		reply2 = { ReplyText = "Who are you?", ReplyLayer = "Layer_Who" },
		_goodbye = { ReplyText = "Not tonight." },
	}
	local layers = {
		Layer_Wares = layer({ "Look, then. Touch nothing you can't pay for." }, {
			_goodbye = { ReplyText = "..." },
		}, {
			Open = { Function = openWares, ExecTime = "Before", ExecContent = "_goodbye" },
		}),
		Layer_Who = layer({
			"Someone who buys what falls out of the rifts, and sells it to people who need it more.",
			"The camps move every night. I don't, not really.",
		}, {
			reply1 = { ReplyText = "Show me your wares.", ReplyLayer = "Layer_Wares" },
			_goodbye = { ReplyText = "I see." },
		}),
		Layer_Caelis = layer({
			"...Then my best supplier is gone.",
			"The rifts will be quieter for a while. I suppose I will be selling you less.",
		}, {
			reply1 = { ReplyText = "Show me your wares.", ReplyLayer = "Layer_Wares" },
			_goodbye = { ReplyText = "I suppose." },
		}),
	}
	if storyDone() then
		replies.reply3 = { ReplyText = "Caelis is gone.", ReplyLayer = "Layer_Caelis" }
	end
	layers.Layer1 =
		layer({ "Shards, traveller? Or just warming your hands at my lantern?" }, replies)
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
