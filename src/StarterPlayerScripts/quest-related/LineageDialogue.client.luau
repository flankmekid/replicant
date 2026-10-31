-- SPDX-License-Identifier: MIT
--
-- Client dialogues for the four Legendary Race Lineage quest NPCs in Workspace.bossNPCs
-- (Aelana, Arcueid, the Maw Elder, and Master Lindamea) and the extra Spire resonance
-- dialogue that pops up when a Seer seals a Void Cache at a Spire during Lineage_Seer.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local QuestSystem = ReplicatedStorage:WaitForChild("QuestSystem")
local QuestActionRemote = QuestSystem:WaitForChild("QuestAction")
local QuestStateRequest = QuestSystem:WaitForChild("QuestStateRequest")
local LineageRemote = QuestSystem:WaitForChild("LineageEvent")

local function getDialogueKit()
	local gui = PlayerGui:WaitForChild("DialogueKit", 15)
	if not gui then
		return nil, nil
	end
	local mod = gui:FindFirstChild("DialogueKit")
	local configs = gui:FindFirstChild("Configs")
	local classic = configs and configs:FindFirstChild("ClassicConfig")
	if mod and mod:IsA("ModuleScript") and classic then
		return require(mod), classic
	end
	return nil, nil
end

local function openDialogue(initialLayer: string, layers)
	local dk, config = getDialogueKit()
	if not dk or not config then
		return
	end
	dk.CreateDialogue({
		InitialLayer = initialLayer,
		SkinName = "Dark2",
		Config = config,
		Layers = layers,
	})
end

local function queryState(questId: string)
	local ok, res = pcall(function()
		return QuestStateRequest:InvokeServer(questId)
	end)
	if ok and type(res) == "table" then
		return res
	end
	return {
		active = false,
		completed = false,
		progress = 0,
		hasLevel25 = false,
		race = "",
	}
end

local function makeExec(fn: () -> ())
	local ran = false
	local function runOnce()
		if ran then
			return
		end
		ran = true
		fn()
	end
	return {
		onGoodbye = {
			Function = runOnce,
			ExecTime = "After",
			ExecContent = "_goodbye",
		},
	}
end

---------------------------------------------------------------------------------------
-- 1. Aelana (Aegir Lineage: Lineage_Aegir)
---------------------------------------------------------------------------------------

local function openAelanaDialogue()
	local state = queryState("Lineage_Aegir")
	local char = LocalPlayer.Character
	local carryingCache = char ~= nil and char:GetAttribute("RiftBearer") == true

	if state.completed then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Aelana",
				Dialogue = {
					"Your wings hold their shape now. Should you wish to test your edge against mine again, the ritual stone on the peak above Fort Dusk will answer you.",
				},
				Replies = { _goodbye = { ReplyText = "Until next time." } },
				Exec = {},
			},
		})
		return
	end

	if state.race ~= "Aegir" then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Aelana",
				Dialogue = {
					"You carry no Aegir blood in your shoulders, traveller. The wind up here has nothing to say to you.",
				},
				Replies = { _goodbye = { ReplyText = "Leave." } },
				Exec = {},
			},
		})
		return
	end

	if not state.hasLevel25 and not state.active then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Aelana",
				Dialogue = {
					"You have our pale eyes, little Aegir, but your hands are still green.",
					"Reach Level 25 on your weapon first, then come back up here.",
				},
				Replies = { _goodbye = { ReplyText = "I will return when I am ready." } },
				Exec = {},
			},
		})
		return
	end

	if state.active and state.progress == 0 then
		if carryingCache then
			openDialogue("Layer1", {
				Layer1 = {
					Title = "Aelana",
					Dialogue = {
						"You actually carried the Rift Cache past the Spires without letting them drink it dry. Give it here.",
					},
					Replies = {
						reply1 = {
							ReplyText = "Hand over the Void Cache.",
							ReplyLayer = "Layer_Lore",
						},
					},
					Exec = {},
				},
				Layer_Lore = {
					Title = "Aelana",
					Dialogue = {
						"Feel how warm it is? That's the warmth of the world before it got swallowed.",
						"Before the Spires were raised, the True Ancestors turned on us. They hated that we could fly above the clouds, so they dragged our elders down and tore our wings out by the root.",
						"What we call forth now is white light shaped like what they stole. Climb up to the ritual stone on the peak above Fort Dusk and call me. Show me you can bear the sky's weight.",
					},
					Replies = {
						_goodbye = { ReplyText = "I will meet you on the peak." },
					},
					Exec = makeExec(function()
						LineageRemote:FireServer("TurnInAelanaCache")
						task.delay(0.25, function()
							LineageRemote:FireServer("FinishAelanaLore")
						end)
					end),
				},
			})
		else
			openDialogue("Layer1", {
				Layer1 = {
					Title = "Aelana",
					Dialogue = {
						"You're empty-handed. Take down a Rift Warden, grab its Cache, and bring it straight to me. Don't feed it to a Spire.",
					},
					Replies = { _goodbye = { ReplyText = "I am on my way." } },
					Exec = {},
				},
			})
		end
		return
	end

	if state.active and state.progress == 1 then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Aelana",
				Dialogue = {
					"Before the Spires were raised, the True Ancestors tore the wings right off our backs so nothing could fly above them.",
					"What we call forth now is white light shaped like what was stolen. Climb to the mountain peak above Fort Dusk and call me in the ritual. Show me you can bear the sky's weight.",
				},
				Replies = {
					_goodbye = { ReplyText = "I will climb to the peak." },
				},
				Exec = makeExec(function()
					LineageRemote:FireServer("FinishAelanaLore")
				end),
			},
		})
		return
	end

	if state.active and state.progress == 2 then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Aelana",
				Dialogue = {
					"The ritual stone waits on the high peak above Fort Dusk. Climb the mountain and call me there.",
				},
				Replies = { _goodbye = { ReplyText = "Understood." } },
				Exec = {},
			},
		})
		return
	end

	-- Not active yet, eligible (Aegir + Level 25 weapon).
	openDialogue("Layer1", {
		Layer1 = {
			Title = "Aelana",
			Dialogue = {
				"Another Aegir walking the dirt with folded shoulders. At least you know how to hold a weapon.",
				"I'm Aelana. Tell me: when you use your blood's gift and see those pale wings of light, do you ever wonder why they vanish?",
			},
			Replies = {
				reply1 = {
					ReplyText = "What happened to our wings?",
					ReplyLayer = "Layer2",
				},
				_goodbye = { ReplyText = "Not right now." },
			},
			Exec = {},
		},
		Layer2 = {
			Title = "Aelana",
			Dialogue = {
				"The Spires have swallowed enough of our history already.",
				"Next time a Void Rift opens, slay its Warden and bring the Cache straight to me. Don't take it to a Spire. Do that, and I'll tell you who grounded us.",
			},
			Replies = {
				_goodbye = { ReplyText = "I will bring the Cache to you." },
			},
			Exec = makeExec(function()
				QuestActionRemote:FireServer("Start", "Lineage_Aegir")
			end),
		},
	})
end

---------------------------------------------------------------------------------------
-- 2. Arcueid (Ancestor Lineage: Lineage_Ancestor)
---------------------------------------------------------------------------------------

local function openArcDialogue()
	local state = queryState("Lineage_Ancestor")

	if state.completed then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Arcueid",
				Dialogue = {
					"Back in the flower bed so soon~? I have to admit, it's nice having someone who doesn't break after the first tap.",
					"If you want another round to keep your blood warm, just say the word.",
				},
				Replies = {
					reply1 = {
						ReplyText = "Let's spar again.",
						ReplyLayer = "Layer_Fight",
					},
					_goodbye = { ReplyText = "Just visiting." },
				},
				Exec = {},
			},
			Layer_Fight = {
				Title = "Arcueid",
				Dialogue = {
					"Hah~ That's the spirit! Try not to bore me!",
				},
				Replies = { _goodbye = { ReplyText = "Here I come." } },
				Exec = makeExec(function()
					LineageRemote:FireServer("ChallengeArc")
				end),
			},
		})
		return
	end

	if state.race ~= "Ancestor" then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Arc",
				Dialogue = {
					"Well, well~ Look who wandered all the way up into my flowers. It's a lovely view, isn't it?",
					"Unfortunately, the little lesson I'm holding up here is strictly a family matter. Try not to step on the petals on your way down, okay~?",
				},
				Replies = { _goodbye = { ReplyText = "I'll leave you to it." } },
				Exec = {},
			},
		})
		return
	end

	if not state.hasLevel25 and not state.active then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Arc",
				Dialogue = {
					"Oh, look at you~ You found my real spot. And here I thought you'd still be stumbling around down in the fog.",
					"Still, don't get ahead of yourself! A True Ancestor who hasn't mastered a weapon (Level 25) is just prey with fancy teeth. Go sharpen your claws a little more first, then come back and entertain me~",
				},
				Replies = { _goodbye = { ReplyText = "I'll be back." } },
				Exec = {},
			},
		})
		return
	end

	openDialogue("Layer1", {
		Layer1 = {
			Title = "Arc",
			Dialogue = {
				"Welcome, welcome~ Look how far you've climbed since Eclipsaris Island... hah.",
				"Oh? You're staring at the hair. Well, consider the pale blue a polite travelling coat. When you've been keeping records through as many endings and messy little rebuildings as I have, it pays not to stand out too much at the door.",
			},
			Replies = {
				reply1 = {
					ReplyText = "You're a True Ancestor.",
					ReplyLayer = "Layer2",
				},
			},
			Exec = {},
		},
		Layer2 = {
			Title = "Arcueid",
			Dialogue = {
				"Guilty as charged~ Arcueid, if you want the full name, though 'Arc' still works just fine.",
				"Listen closely, because I'm only going to say the serious part once. I'm not the only True Ancestor left. The others of our blood... well, they decided watching the world wasn't enough. They went rotten, drank the sky red, and tore the wings right off the Aegir just to play god.",
				"Sooner or later, they're going to notice you carrying our blood. And frankly, if you go meet them as you are now, you'll be a smear on the pavement in three seconds flat.",
			},
			Replies = {
				reply1 = {
					ReplyText = "Then test me yourself.",
					ReplyLayer = "Layer_Fight",
				},
				_goodbye = { ReplyText = "Give me a moment to prepare." },
			},
			Exec = {},
		},
		Layer_Fight = {
			Title = "Arcueid",
			Dialogue = {
				"Aha~ Now that's the answer I was hoping to record! Don't expect me to hold back just because I greeted you at the start!",
			},
			Replies = {
				_goodbye = { ReplyText = "Begin." },
			},
			Exec = makeExec(function()
				LineageRemote:FireServer("ChallengeArc")
			end),
		},
	})
end

---------------------------------------------------------------------------------------
-- 3. Elder of the Maw (Maw Lineage: Lineage_Maw)
---------------------------------------------------------------------------------------

local function openMawDialogue()
	local state = queryState("Lineage_Maw")

	if state.completed then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Hollow Ascetic",
				Dialogue = {
					"The ancient altar still answers your calls. Call THE PRIMAL MAW whenever the hunger rises.",
				},
				Replies = { _goodbye = { ReplyText = "Understood." } },
				Exec = {},
			},
		})
		return
	end

	if state.race ~= "Maw" then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Hollow Ascetic",
				Dialogue = {
					"Your stomach knows only ordinary hunger. Move along.",
				},
				Replies = { _goodbye = { ReplyText = "Leave." } },
				Exec = {},
			},
		})
		return
	end

	if not state.hasLevel25 and not state.active then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Hollow Ascetic",
				Dialogue = {
					"I can hear your ribs ticking, kin, but your frame would crack right now.",
					"Master a weapon first (Level 25). Only then will your marrow endure calling the jaw.",
				},
				Replies = { _goodbye = { ReplyText = "I will return." } },
				Exec = {},
			},
		})
		return
	end

	if state.active then
		local msg = if (state.progress or 0) < 3
			then `You have gathered {state.progress or 0} of the 3 ritual offerings. Slay enemies until you have all three, then seek the ancient altar.`
			else "You gathered all the needed materials. Go to the ancient altar behind Vael's Rest and perform the ritual."
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Hollow Ascetic",
				Dialogue = { msg },
				Replies = { _goodbye = { ReplyText = "I understand." } },
				Exec = {},
			},
		})
		return
	end

	local alreadyHasOfferings = (state.primalOfferings or 0) >= 3
	local layer2Dialogue = if alreadyHasOfferings
		then {
			"The ancient altar behind Vael's Rest will accept your offerings.",
			"I see you already carry the sacred offerings of our kin. Take them directly to the altar, awaken THE PRIMAL MAW, and devour it before it devours you.",
		}
		else {
			"The ancient altar behind Vael's Rest will accept the needed offerings.",
			"Cut down enemies roaming this world and take three ritual offerings from them. Carry them to the altar, start the ritual, and devour THE PRIMAL MAW before it devours you.",
		}
	local layer2Reply = if alreadyHasOfferings
		then "I will go to the altar directly."
		else "I will gather the offerings."

	openDialogue("Layer1", {
		Layer1 = {
			Title = "Hollow Ascetic",
			Dialogue = {
				"You feel it, don't you? Stray rifts no longer satisfy the hunger in your ribs.",
				"Before our kind had names or speech, there was only THE PRIMAL MAW. The first jaw at the bottom of the dark.",
			},
			Replies = {
				reply1 = {
					ReplyText = "How do I face it?",
					ReplyLayer = "Layer2",
				},
				_goodbye = { ReplyText = "Not yet." },
			},
			Exec = {},
		},
		Layer2 = {
			Title = "Hollow Ascetic",
			Dialogue = layer2Dialogue,
			Replies = {
				_goodbye = { ReplyText = layer2Reply },
			},
			Exec = makeExec(function()
				QuestActionRemote:FireServer("Start", "Lineage_Maw")
			end),
		},
	})
end

---------------------------------------------------------------------------------------
-- 4. Master Lindamea (Seer Lineage: Lineage_Seer)
---------------------------------------------------------------------------------------

local function openSeerDialogue()
	local state = queryState("Lineage_Seer")
	local isNight = Lighting:GetAttribute("IsNight") == true

	if state.completed then
		if isNight then
			openDialogue("Layer1", {
				Layer1 = {
					Title = "Master Lindamea",
					Dialogue = {
						"The night is quiet, warrior. Shall we step into the arena and cross blades once more?",
					},
					Replies = {
						reply1 = {
							ReplyText = "Send me to the arena.",
							ReplyLayer = "Layer_Fight",
						},
						_goodbye = { ReplyText = "Not tonight." },
					},
					Exec = {},
				},
				Layer_Fight = {
					Title = "Master Lindamea",
					Dialogue = {
						"Close your eyes, and draw.",
					},
					Replies = { _goodbye = { ReplyText = "Enter." } },
					Exec = makeExec(function()
						LineageRemote:FireServer("ChallengeSeer")
					end),
				},
			})
		else
			openDialogue("Layer1", {
				Layer1 = {
					Title = "Master Lindamea",
					Dialogue = {
						"The daylight is too noisy for our art. Return to me at night if you wish to spar in the arena again.",
					},
					Replies = { _goodbye = { ReplyText = "Until nightfall." } },
					Exec = {},
				},
			})
		end
		return
	end

	if state.race ~= "Seer" then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Master Lindamea",
				Dialogue = {
					"Your eyes only see the surface of things. My blade has nothing to teach you.",
				},
				Replies = { _goodbye = { ReplyText = "Leave." } },
				Exec = {},
			},
		})
		return
	end

	if not state.hasLevel25 and not state.active then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Master Lindamea",
				Dialogue = {
					"You have the sight, but your hands aren't ready yet.",
					"Master a weapon first (Level 25), then come back when you can draw without hesitating.",
				},
				Replies = { _goodbye = { ReplyText = "I will train further." } },
				Exec = {},
			},
		})
		return
	end

	if state.active and state.progress == 0 then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "Master Lindamea",
				Dialogue = {
					"Find an open Void Rift, take down its Warden, and seal the Void Cache at any Spire you're attuned to. Listen to what the Spire leaves behind when the noise is gone.",
				},
				Replies = { _goodbye = { ReplyText = "I will seal a Rift Cache." } },
				Exec = {},
			},
		})
		return
	end

	if state.active and state.progress == 1 then
		if not isNight then
			openDialogue("Layer1", {
				Layer1 = {
					Title = "Master Lindamea",
					Dialogue = {
						"You heard the Spire's thread. Good. Come back to me at night, and I will take you to the arena.",
					},
					Replies = { _goodbye = { ReplyText = "I will wait for nightfall." } },
					Exec = {},
				},
			})
		else
			openDialogue("Layer1", {
				Layer1 = {
					Title = "Master Lindamea",
					Dialogue = {
						"Night has fallen, and the Spire's stillness lingers on your hands.",
						"Stand ready. I will take us to the arena where the Kensei swore their final oath. Show me what your eyes foresee.",
					},
					Replies = {
						reply1 = {
							ReplyText = "I am ready. Take me to the arena.",
							ReplyLayer = "Layer_Fight",
						},
						_goodbye = { ReplyText = "Wait a moment." },
					},
					Exec = {},
				},
				Layer_Fight = {
					Title = "Master Lindamea",
					Dialogue = {
						"Look beyond the steel.",
					},
					Replies = { _goodbye = { ReplyText = "Draw." } },
					Exec = makeExec(function()
						LineageRemote:FireServer("ChallengeSeer")
					end),
				},
			})
		end
		return
	end

	openDialogue("Layer1", {
		Layer1 = {
			Title = "Master Lindamea",
			Dialogue = {
				"You have the eyes of a Seer, and your hands know how to fight.",
				"Now you need to learn to anticipate. A Kensei reads where the strike will land before the blade even leaves the scabbard.",
			},
			Replies = {
				reply1 = {
					ReplyText = "Teach me the Kensei's sight.",
					ReplyLayer = "Layer2",
				},
				_goodbye = { ReplyText = "I must go." },
			},
			Exec = {},
		},
		Layer2 = {
			Title = "Master Lindamea",
			Dialogue = {
				"First, learn to listen.",
				"Clear an open Void Rift and offer its Void Cache to any Spire. When the Spire drinks the cache, listen closely, then return to me at night.",
			},
			Replies = {
				_goodbye = { ReplyText = "It will be done." },
			},
			Exec = makeExec(function()
				QuestActionRemote:FireServer("Start", "Lineage_Seer")
			end),
		},
	})
end

---------------------------------------------------------------------------------------
-- Prompt & Remote bindings.
---------------------------------------------------------------------------------------

ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
	if player ~= LocalPlayer then
		return
	end
	if LocalPlayer:GetAttribute("InBossFight") then
		return
	end
	local npcKey = prompt:GetAttribute("LineageNpc")
	if npcKey == "Aelana" then
		openAelanaDialogue()
	elseif npcKey == "Arc" then
		openArcDialogue()
	elseif npcKey == "MawGiver" then
		openMawDialogue()
	elseif npcKey == "SeerMaster" then
		openSeerDialogue()
	end
end)

LineageRemote.OnClientEvent:Connect(function(action)
	if action == "SeerSpirePopup" then
		openDialogue("Layer1", {
			Layer1 = {
				Title = "The Spire's Resonance",
				Dialogue = {
					"As the Void Cache sinks into the Spire, a sudden stillness washes over you. Master Lindamea's voice carries on the wind:",
					'"The Spire has drunk the noise. Come back to my cliff after dark, Seer. We finish your lesson at night."',
				},
				Replies = {
					_goodbye = { ReplyText = "Return to Master Lindamea at night." },
				},
				Exec = {},
			},
		})
	end
end)
