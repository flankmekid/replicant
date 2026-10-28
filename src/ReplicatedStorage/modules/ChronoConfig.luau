-- SPDX-License-Identifier: MIT
--
-- Chrono's settings. Chrono.Start runs this module on the server and on every client.
-- Characters and NPCs keep Roblox's own replication (NATIVE), so server code sees the
-- same bodies as before. Chrono adds a faster stream for other clients to draw, and a
-- history of positions that the server checks hits against.

local Config = require(script.Parent.Parent.Packages.chrono.Shared.Config)

local ChronoConfig = {}

-- The fixed interpolation delay of NPCs on every client. The server rewinds an NPC by
-- this much, plus the attacker's ping, to find where the attacker saw it.
ChronoConfig.NpcBuffer = 0.1

Config.SetConfig("CHECK_NEW_VERSION", false)
Config.SetConfig("WARNING_SEVERITY", "HIGH")
-- Deaths and server teleports already reach the owner through Roblox's replication.
Config.SetConfig("REPLICATE_DEATHS", "NONE")
Config.SetConfig("REPLICATE_CFRAME_SETTERS", "NONE")

Config.RegisterEntityType("PLAYER", {
	MODEL_REPLICATION_MODE = "NATIVE",
	-- Zero lets each client size the delay to its own connection.
	BUFFER = 0,
	TICK_RATE = 1 / 30,
	HALF_TICK_DISTANCE = math.huge,
	-- A body welded to another, as in a carry or a grab, is left to Roblox.
	ASSEMBLY_ROOT_PART_CHECK = true,
})

Config.RegisterEntityType("NPC", {
	MODEL_REPLICATION_MODE = "NATIVE",
	BUFFER = ChronoConfig.NpcBuffer,
	TICK_RATE = 1 / 30,
	NORMAL_TICK_DISTANCE = 80,
	HALF_TICK_DISTANCE = 200,
	STORE_SNAPSHOTS = true,
	ASSEMBLY_ROOT_PART_CHECK = true,
})

return ChronoConfig
