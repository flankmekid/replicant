-- SPDX-License-Identifier: MIT
--
-- Every lore entry of the codex: its title, region, look, place in the world, and text.
-- LoreServer builds an object for each entry at its Position (dropped onto the ground
-- below it) and records the entries a player has read. The Journal's Lore tab lists
-- them by region, in the order of Regions.
--
-- Kind sets the look and the prompt: "Tablet" is a carved stone (Read), "Journal" is a
-- book on a lectern (Read), and "Echo" is a violet mote of the Void (Listen). An entry
-- without a Position has no object in the world: a quest gives it (LoreReward, or a
-- quest site's GrantsLore). "Account" is a story an NPC tells, and has no object.

local LoreConfig = {}

export type Entry = {
	Title: string,
	Region: string,
	Kind: "Tablet" | "Journal" | "Echo" | "Account",
	Position: Vector3?,
	Text: { string },
}

LoreConfig.Regions = {
	"The Spires",
	"The Order",
	"Ashenmere",
	"The Verdant Wound",
	"Vael's Rest",
	"Redmore",
	"The Void",
	"The Voidwalkers",
}

-- The title for reading every entry.
LoreConfig.CompletionTitle = "the Archivist"
-- Void Shards for the first read of an entry.
LoreConfig.ShardsPerEntry = 2

LoreConfig.Entries = {
	-- The Spires.
	spire_vael = {
		Title = "Inscription at Vael's Rest",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(-110, 153, 640),
		Text = {
			"WE RAISED THESE STONES SO THE ROADS WOULD NOT FORGET US.",
		},
	},
	spire_ashenmere = {
		Title = "Inscription at Ashenmere",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(1182, 223, -728),
		Text = {
			"THE FOG CAME IN THE SAME YEAR AS THE SPIRE.",
		},
	},
	spire_fortdusk = {
		Title = "Inscription at Fort Dusk",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(-868, 68, -1016),
		Text = {
			"RAISED BY THE ORDER, IN THE NAME OF THE ORDER, FOR THE LIVING.",
			"The last three words appear to be almost carved out.",
		},
	},
	spire_redmore = {
		Title = "Inscription at Redmore",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(656, 134, -3150),
		Text = {
			"THE LAST LIGHT BEFORE THE FOREST. REST HERE, TRAVELLER, AND COUNT YOUR COMPANIONS.",
			"Below runs a tally of names.",
		},
	},
	spire_azim = {
		Title = "The Azim Seal",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(1236, 145, -6494),
		Text = {
			"HERE THE KING WAS UNMADE. HERE HE IS KEPT.",
			"The Azim was never meant to carry travellers. Its roots go down into a vault the old texts call the Hollow, where the Void that swallowed the world was pressed back into a single point and sealed.",
			"Whoever opens it opens the Apocrypha again.",
			"Someone has been chiselling at the seal. The marks are fresh, and very careful.",
		},
	},

	-- The Order.
	order_orders = {
		Title = "Last Orders of the Garrison",
		Region = "The Order",
		Kind = "Journal",
		Position = Vector3.new(-1639, 106, -98),
		Text = {
			"Hold the gate. Do not go to the light in the valley, whatever it sounds like. The men who went came back walking, but they were not walking for themselves.",
			"If the relief column comes, tell them we held. If it does not come, tell no one anything. There will be no one left to tell.",
			"Castellan Hadrien, Fort Dusk.",
		},
	},

	-- Ashenmere.
	ashen_fisher = {
		Title = "A Fisherman's Complaint",
		Region = "Ashenmere",
		Kind = "Journal",
		Position = Vector3.new(1274, 226, -751),
		Text = {
			"The grey-robes came down the Span again last night. They paid in purple shards, far more than what the whole catch was worth.",
			"They did not want the fish. They wanted to know when the fog is thickest, and which way it drifts.",
			"My wife tells me to take their shards and stop asking.",
		},
	},
	kensei_exile = {
		Title = "The Exile of the Kensei",
		Region = "Ashenmere",
		Kind = "Tablet",
		Position = Vector3.new(1118, 111, -200),
		Text = {
			"BY DECREE OF THE IMPERIAL RULER, THE MONKS OF ZHENDAO ARE FOUND GUILTY OF TREASON.",
		},
	},

	-- The Verdant Wound.
	elezen_notes = {
		Title = "Elezen Field Notes",
		Region = "The Verdant Wound",
		Kind = "Journal",
		Position = Vector3.new(421, 197, -2648),
		Text = {
			"The eleventh specimen has taken root. The experiments appear to be advancing steadily.",
			"Soon, the Verdis will gain their own consciousness, and be able to defend the Wound by themselves.",
		},
	},

	-- Vael's Rest.
	vael_waiting = {
		Title = "The Waiting Stone",
		Region = "Vael's Rest",
		Kind = "Tablet",
		Position = Vector3.new(-486, 127, 576),
		Text = {
			"THEY TOLD US THE WAR WOULD END WHEN THE KING DID.",
		},
	},

	-- Given by quests.
	karu_account = {
		Title = "Karu's Account",
		Region = "The Order",
		Kind = "Account",
		Text = {
			"I carried the Order's banner for nine years. Hadrien handed it to me himself, the day the light came up out of the valley.",
			"He sent me to find the relief column. I rode for three days and found nothing but road. When I came back the gate was shut, and the men on the walls did not turn their heads.",
			"I sat on this hill ever since. Someone has to remember they were men.",
		},
	},
	samurai_poem = {
		Title = "A Samurai's Death Poem",
		Region = "Ashenmere",
		Kind = "Account",
		Text = {
			"Red-red fog in the water. What can I say for my brothers, for they have been sent away from their mothers. Towards this fate I shall go too.",
		},
	},
	wick_answer = {
		Title = "What Wick Knows",
		Region = "The Verdant Wound",
		Kind = "Account",
		Text = {
			"The golems came first. Before the Verdis. The Elezen wanted a guardian that would not eat, or sleep, or ask to be paid.",
			"Wood for patience. Stone for weight. When neither was enough, they bound the two together and called it an amalgam. It did not like being two things.",
		},
	},
	yuna_note = {
		Title = "Yuna's Last Note",
		Region = "Redmore",
		Kind = "Journal",
		Text = {
			"Saru, if you find this: I went into the tall building because I heard someone crying... There was no one there.",
			"Don't come in after me. Go home and light the lamp on the sill like we used to, so I can find my way if I get out.",
			"I'm sorry about the supplies. I'm so sorry about everything Saru...",
		},
	},
	saru_vigil = {
		Title = "Saru's Vigil",
		Region = "Redmore",
		Kind = "Account",
		Text = {
			"She used to call Redmore the last safe place, and then laugh, because nowhere is.",
			"I put her lamp on the sill every night anyway. Maybe she can find her way back sometime.",
		},
	},

	-- The Void.
	chasm_echo = {
		Title = "Echo in the Chasm",
		Region = "The Void",
		Kind = "Echo",
		Position = Vector3.new(-835, 11, 190),
		Text = {
			"...the rope's gone, Sidurgu, the rope's gone...",
			"...tell Caelis it's deeper than we thought. Tell her it's listening...",
		},
	},
	rift_echo = {
		Title = "Echo of the First Rift",
		Region = "The Void",
		Kind = "Echo",
		Position = Vector3.new(570, 213, 640),
		Text = {
			"The tether shall be held at all costs. Holding onto it is crucial for our species' survival.",
			"Sidurgu, you go first, and I shall follow.",
		},
	},
	surface_echo = {
		Title = "Echo from the Surface",
		Region = "The Void",
		Kind = "Echo",
		Position = Vector3.new(2196, -76, 2128),
		Text = {
			"Quiet... So quiet, I can hear my own blood.",
		},
	},

	-- The Voidwalkers. The abandoned camp east of Redmore.
	vw_orders = {
		Title = "The Hierophant's Orders",
		Region = "The Voidwalkers",
		Kind = "Journal",
		Position = Vector3.new(2798, 147, -3250),
		Text = {
			"To every walker still loyal:",
			"The Void hasn't stopped its advance. It merely slowed down since it didn't need to consume any more.",
			"Its appetite for destruction was filled up when it swallowed the previous world whole. For now, its hunger is sated.",
			"But in its slowness it's become deceptive. For it is still going, but we will prevail. We will open the rifts, one by one, such that we can finally put and end to the Void's hunger.",
			"When we have shards enough, we go to the Azim. Hierophant Caelis.",
		},
	},
	vw_ledger = {
		Title = "A Shard Ledger",
		Region = "The Voidwalkers",
		Kind = "Journal",
		Position = Vector3.new(2786, 147, -3268),
		Text = {
			"We sold the shards to the mysterious woman who came to us at night.",
			"She told us to keep gathering the shards, bringing them to her. Are we doing the right thing here?",
		},
	},
	vw_letter = {
		Title = "An Unsent Letter",
		Region = "The Voidwalkers",
		Kind = "Journal",
		Position = Vector3.new(2810, 147, -3268),
		Text = {
			"Sidurgu,",
			"You were right, and I am too frightened to say anywhere where Caelis can hear me. I haven't seen her sleep in days. We shouldn't have drank from those rifts.",
			"If you read this, go to the Azim before she does. She must be stopped at all costs.",
			"Enkara.",
		},
	},
}

return LoreConfig
