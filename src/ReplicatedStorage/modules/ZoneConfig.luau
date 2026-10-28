-- SPDX-License-Identifier: MIT
--
-- Every world zone that the zone GUI shows. To add a zone, add an entry to zones, keyed
-- by the exact name of its part in workspace.Locations (the raycast matches hit.Name),
-- with a title, a body, and a climate. The climate is a key in climates, which sets the
-- atmosphere and whether snow shows.

local ZoneConfig = {}

ZoneConfig.zones = {
	tutorial = {
		title = "Eclipsaris Isle",
		body = "A quiet island floating above the clouds. Warm wind, white stone, and nobody trying to kill you yet.",
		climate = "desert",
	},
	start = {
		title = "The Proving Grounds",
		body = "An old stone arena full of cracked pillars. People used to duel here; now it's just bandits and dust.",
		climate = "desert",
	},
	chasm = {
		title = "The Chasm",
		body = "A huge drop between the cliffs with old broken bridges hanging over the dark. Watch your footing.",
		climate = "desert",
	},
	fort = {
		title = "Fort Dusk",
		body = "A gray stone fortress in the valley. The garrison never got the order to retreat, so they're still marching the walls as husks.",
		climate = "desert",
	},
	samuraivillage = {
		title = "Ashenmere",
		body = "A damp town past the bridge. The fog is red, the lake water tastes like rust, and the locals keep their doors shut.",
		climate = "desert",
	},
	forest = {
		title = "The Verdant Wound",
		body = "Dense green woods full of overgrown roots and tall pines. Golems patrol the paths, and the silence feels heavy.",
		climate = "forest",
	},
	temple = {
		title = "Zhendao Temple",
		body = "A mountain temple where the Kensei monks were exiled. Snowy steps, cold wind, and empty courtyards.",
		climate = "desert",
	},
	littlevillage = {
		title = "Vaels' Rest",
		body = "A small cluster of stone huts by the road. Most of the people here are refugees who never found anywhere else to go.",
		climate = "desert",
	},
	bridge1 = {
		title = "The Ashen Span",
		body = "A long stone bridge connecting the Proving Grounds to Ashenmere. Cold wind and a very long fall.",
		climate = "desert",
	},
	void1 = {
		title = "The Void",
		body = "A pitch-black pit where nothing grows. It swallowed the old world, and it's still down there.",
		climate = "desert",
	},
	redmore = {
		title = "Redmore",
		body = "A walled village on the edge of the woods. Safe enough behind the gates, as long as you're inside before sundown.",
		climate = "forest",
	},
}

-- Atmosphere presets. default applies outside every zone.
ZoneConfig.climates = {
	desert = { Density = 0.34, Offset = 0.375, Color = Color3.fromRGB(72, 71, 63), snow = false },
	forest = { Density = 0.3, Offset = 0.3, Color = Color3.fromRGB(70, 72, 62), snow = false },
	snowy = { Density = 0.5, Offset = 0.286, Color = Color3.fromRGB(218, 201, 201), snow = true },
	caves = { Density = 0.68, Offset = 0.47, Color = Color3.fromRGB(106, 106, 106), snow = false },

	default = { Density = 0.34, Offset = 0.375, Color = Color3.fromRGB(72, 71, 63), snow = false },
}

return ZoneConfig
