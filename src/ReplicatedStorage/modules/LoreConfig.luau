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
	spire_first_circuit = {
		Title = "The Awakening of Circuits",
		Region = "The Spires",
		Kind = "Tablet",
		Position = Vector3.new(-125, 153, 630),
		Text = {
			"BEFORE THE SPIRES, MAN BORE DORMANT VEINS. WHEN THE FIRST PILLAR SANG, THOSE HIDDEN RIVERS IGNITED WITH COLD LIGHT.",
			"ILLYRIA PRAISED THE SPARK AS MAGIC, BLIND TO THE SOURCE: EVERY SPELL SIPHONED A BLACK OCEAN SLEEPING BENEATH THE BEDROCK.",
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
			"Its roots reach down into the vault called the Hollow, where the Void that swallowed the old world was crushed into a single point and sealed.",
			"Whoever opens it opens the Apocrypha again.",
			"Someone has been chiselling at the seal lately. The marks are fresh, and very careful.",
		},
	},

	-- The Order.
	order_hadrien_oath = {
		Title = "Oath of the Illyrian Wardens",
		Region = "The Order",
		Kind = "Tablet",
		Position = Vector3.new(-1648, 106, -88),
		Text = {
			"WE STAND WATCH OVER THE HIGH ROAD SO ILLYRIA SLEEPS UNHARMED.",
			"IF THE RELIEF COLUMN DOES NOT REACH US BEFORE NIGHTFALL, BAR THE GATES AND DIE IN THE ARMOR YOU WERE GIVEN.",
		},
	},
	order_orders = {
		Title = "Last Orders of the Garrison",
		Region = "The Order",
		Kind = "Journal",
		Position = Vector3.new(-1639, 106, -98),
		Text = {
			"Hold the gate. Stay away from the light in the valley, whatever it sounds like. The men who went came back walking, but they were not walking for themselves.",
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
			"They wanted to know when the fog is thickest, and which way it drifts.",
			"My wife tells me to take their shards and stop asking questions.",
		},
	},
	kensei_exile = {
		Title = "The Exile of the Kensei",
		Region = "Ashenmere",
		Kind = "Tablet",
		Position = Vector3.new(1118, 111, -200),
		Text = {
			"BY DECREE OF THE IMPERIAL RULER, THE MONKS OF ZHENDAO ARE FOUND GUILTY OF TREASON.",
			"Beneath the broken imperial seal, someone has chiseled: 'The mountain does not answer the Emperor.'",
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
			"The King has been dust for generations. We still keep the watchfires burning, waiting for someone to come down the road and tell us who won.",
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
			"The golems came first. Before the Verdis. The Elezen wanted a guardian that would work without food or rest.",
			"Wood for patience. Stone for weight. When neither was enough, they bound the two together and called it an amalgam. It hated being two things at once.",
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
	chasm_bedrock_tablet = {
		Title = "The Deep Silver Vein",
		Region = "The Void",
		Kind = "Tablet",
		Position = Vector3.new(-845, 11, 200),
		Text = {
			"SEVENTY FATHOMS DOWN, CHILL BEDROCK FRACTURED INTO WHISPERING BLACK LIQUID.",
			"BY MORNING, HALF THE MINERS WERE WALKING WITH BLANK FACES AND EMPTY EYES.",
		},
	},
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
			"Hold the tether, Sidurgu! Don't let go of it.",
			"You go first, and I'll follow.",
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
	vw_corrupted_scroll = {
		Title = "Scripture of the Apostles",
		Region = "The Voidwalkers",
		Kind = "Journal",
		Position = Vector3.new(2802, 147, -3260),
		Text = {
			"'BLESSED BE THE TWELVE APOSTLES OF RUIN WHO DRANK THE VOID AND BECAME ARCHONS OF THE DEEP.'",
			"Beneath the translation, Sidurgu's handwriting cuts across the page: 'Rotten ink. They were torn apart and scattered into bottomless dark. Ignore her.'",
		},
	},
	vw_orders = {
		Title = "The Hierophant's Orders",
		Region = "The Voidwalkers",
		Kind = "Journal",
		Position = Vector3.new(2798, 147, -3250),
		Text = {
			"To every walker still loyal:",
			"The Void slowed down after swallowing the old world, but it is waking again. We will open the rifts one by one, harvest the overflow, and turn its power into our own.",
			"When we have gathered shards enough, we march on the Spire of the Azim. Hierophant Caelis.",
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

	-- Lineage accounts, recorded upon awakening a Legendary bloodline.
	aelana_wings = {
		Title = "Aelana's Account: The Torn Sky",
		Region = "Vael's Rest",
		Kind = "Account",
		Text = {
			"We lost our wings to the True Ancestors long before the first Spire was raised.",
			"They came down when the First King's court broke, and they tore our wings from our backs while we still lived so nothing above the clouds could look down on them.",
			"What we call forth now is memory: white light shaped like what was stolen. Make sure your blade is sharp enough when you meet them.",
		},
	},
	arc_true_ancestors = {
		Title = "Notes of the Record-Keeper",
		Region = "The Spires",
		Kind = "Account",
		Text = {
			"You really are a strange little thing, aren't you~? Flesh and blood, and yet stitched together from the wishes of a world that already ended once.",
			"The others who share our blood forgot why we were made to watch. They drank too deep, grew cruel, and tore the wings from the Aegir just to own the horizon.",
			"Don't go dying on me before you meet them, okay? It would be terribly boring to keep the records all by myself again.",
		},
	},
	primal_maw_ritual = {
		Title = "The First Hunger",
		Region = "Ashenmere",
		Kind = "Account",
		Text = {
			"Before names were carved into stone, the Maw had no voice and no master. It was only an open jaw at the bottom of the dark.",
			"Those who carry its marrow feel the pull when their strength matures: a hunger to test themselves against the root of what made them.",
		},
	},
	seer_kensei_oath = {
		Title = "The Blind Kensei's Lesson",
		Region = "The Order",
		Kind = "Account",
		Text = {
			"A Seer who looks only with the eyes is half-blind. The Spire drinks the Void's noise and leaves a thread of stillness behind.",
			"When the sun falls and the world goes quiet, your blade strikes by listening to what the air remembers.",
		},
	},
}

return LoreConfig
