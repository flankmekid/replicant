-- SPDX-License-Identifier: MIT
--
-- Every lore entry of the codex: its title, region, look, place in the world, and text.
-- LoreServer builds an object for each entry at its Position (dropped onto the ground
-- below it) and records the entries a player has read. The Journal's Lore tab lists
-- them by region, in the order of Regions.
--
-- Kind sets the look and the prompt: "Tablet" is a carved stone (Read), "Journal" is a
-- book on a lectern (Read), and "Echo" is a violet mote of the Void (Listen).

local LoreConfig = {}

export type Entry = {
	Title: string,
	Region: string,
	Kind: "Tablet" | "Journal" | "Echo",
	Position: Vector3,
	Text: { string },
}

LoreConfig.Regions = {
	"The Spires",
	"The Order",
	"Ashenmere",
	"The Verdant Wound",
	"Vael's Rest",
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
			"Every spire hums at the same pitch as the next. Stand still long enough and you can hear all of them at once, like a choir that never takes a breath.",
			"Whoever carved this did not sign it.",
		},
	},
	spire_ashenmere = {
		Title = "Inscription at Ashenmere",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(1182, 223, -728),
		Text = {
			"THE FOG CAME IN THE SAME YEAR AS THE SPIRE.",
			"The villagers blamed the stone. The stone was raised to hold the fog back, and it is losing.",
			"Beneath it, in a newer and smaller hand: it is not losing. It is being let in.",
		},
	},
	spire_fortdusk = {
		Title = "Inscription at Fort Dusk",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(-868, 68, -1016),
		Text = {
			"RAISED BY THE ORDER, IN THE NAME OF THE ORDER, FOR THE LIVING.",
			"A later hand has struck through the last three words.",
		},
	},
	spire_redmore = {
		Title = "Inscription at Redmore",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(656, 134, -3150),
		Text = {
			"THE LAST LIGHT BEFORE THE FOREST. REST HERE, TRAVELLER, AND COUNT YOUR COMPANIONS.",
			"Below it runs a tally of names. It grows longer every year, and the last one stops halfway through.",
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
			"The grey-robes came down the Span again last night. They paid in shards, the purple kind, more than the whole catch was worth.",
			"They did not want the fish. They wanted to know when the fog is thickest, and which way it drifts.",
			"My wife says to take their shards and stop asking. My wife has not seen what the shards do to the water.",
		},
	},
	kensei_exile = {
		Title = "The Exile of the Kensei",
		Region = "Ashenmere",
		Kind = "Tablet",
		Position = Vector3.new(1118, 111, -200),
		Text = {
			"BY DECREE OF THE IMPERIAL RULER, THE MONKS OF ZHENDAO ARE FOUND GUILTY OF TREASON.",
			"Their crime was teaching that the Void can be listened to, and that it answers.",
			"The monks were sent up into the mountains. Their students stayed behind. Their students are still here, in a way.",
		},
	},

	-- The Verdant Wound.
	elezen_notes = {
		Title = "Elezen Field Notes",
		Region = "The Verdant Wound",
		Kind = "Journal",
		Position = Vector3.new(421, 197, -2648),
		Text = {
			"Specimen eleven has taken root. It has a pulse. It turns its face to the light, and lately it turns its face to us.",
			"We set out to grow a forest that would not die. It does not die. It does not do much of anything else, except wait.",
			"Note for the council: stop calling them specimens. They have started calling themselves Verdis.",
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
			"The King ended. The war never heard about it.",
			"We are waiting for someone to come back and tell us it is over. We have forgotten who.",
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
			"Hold the tether. Hold it. When it opens, take what spills and let the Warden have the rest.",
			"The Hierophant says the Void gives back what is given to it. We have given it a great deal.",
		},
	},
	surface_echo = {
		Title = "Echo from the Surface",
		Region = "The Void",
		Kind = "Echo",
		Position = Vector3.new(2196, -76, 2128),
		Text = {
			"Quiet. So quiet. I can hear my own blood.",
			"I can hear something else's.",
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
			"The Void is slowing because it is full. For a thousand years it has held the King's ruin, and it can hold no more. We will open it gently, rift by rift, and take the overflow before the overflow takes the world.",
			"Every shard we sell is a shard that does not drown a village. Remember that when the Wardens come through.",
			"Sidurgu disagrees. Sidurgu always disagrees. If Sidurgu comes, do not speak to Sidurgu.",
			"When we have shards enough, we go to the Azim. Hierophant Caelis.",
		},
	},
	vw_ledger = {
		Title = "A Shard Ledger",
		Region = "The Voidwalkers",
		Kind = "Journal",
		Position = Vector3.new(2786, 147, -3268),
		Text = {
			"Sold to the woman at the night camps: 40. 55. 70. 120. 200.",
			"She never asks where they come from. She only asks when the next rift opens.",
			"In the margin, in different ink: she knows before we do.",
		},
	},
	vw_letter = {
		Title = "An Unsent Letter",
		Region = "The Voidwalkers",
		Kind = "Journal",
		Position = Vector3.new(2810, 147, -3268),
		Text = {
			"Sidurgu,",
			"You were right, and I am too frightened to say it where Caelis can hear. She does not sleep anymore. None of the ones who drank from the rifts sleep anymore.",
			"If you read this, go to the Azim before she does. Bring someone who is not afraid of falling.",
			"Enkara.",
		},
	},
}

return LoreConfig
