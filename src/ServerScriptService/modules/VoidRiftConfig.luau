-- SPDX-License-Identifier: MIT
--
-- The tuning of the Void Rift event. VoidRiftServer reads it. The rift sites are the
-- parts in workspace.Spawners.VoidRifts, and an optional model in
-- ServerStorage.RiftAssets.Rift replaces the plain rift core.

local VoidRiftConfig = {}

-- Scheduling, in seconds. A rift opens about once per day-night cycle (20 minutes).
VoidRiftConfig.FirstRiftDelay = { 300, 480 }
VoidRiftConfig.RiftGap = { 960, 1320 }
-- When a rift comes due by day, it waits for nightfall with this chance, but never
-- longer than MaxNightWait.
VoidRiftConfig.WaitForNightChance = 0.5
VoidRiftConfig.MaxNightWait = 480
-- A full moon opens a rift this soon, if none is open.
VoidRiftConfig.FullMoonDelay = { 20, 60 }
-- After a Rift Lure opens a rift, the next Lure on the server waits this long.
VoidRiftConfig.LureCooldown = 600

-- The phases, in seconds.
VoidRiftConfig.WarningTime = 30
-- How long an open rift waits for a player to come close before it collapses.
VoidRiftConfig.WaitForPlayersTime = 360
VoidRiftConfig.WaveTimeout = 120
VoidRiftConfig.WaveBreak = 4
VoidRiftConfig.WardenTimeout = 240
-- A rift with no player inside LeashRadius for this long collapses.
VoidRiftConfig.AbandonTime = 60
VoidRiftConfig.CacheLifetime = 600

-- Distances, in studs.
VoidRiftConfig.EngageRadius = 150
VoidRiftConfig.LeashRadius = 320
VoidRiftConfig.SpawnRadius = 28
VoidRiftConfig.MarkerRadius = 220
VoidRiftConfig.BearerMarkerRadius = 180
-- A Rift Lure works within this distance of a rift site.
VoidRiftConfig.LureRange = 60

-- The waves, in order. Each entry is a MobConfig name and a count.
VoidRiftConfig.Waves = {
	{ { "Nurse", 3 }, { "Knight", 2 } },
	{ { "SamuraiEnemy", 3 }, { "StoneGolem", 2 } },
	{ { "Knight", 3 }, { "AmalgamGolem", 1 } },
}
-- Voidtouched mobs get this much more health.
VoidRiftConfig.MobHealthMult = 1.6
-- The Void Shards a voidtouched mob always gives its top damage dealer, { min, max }.
VoidRiftConfig.MobIchor = { 1, 2 }

-- The Warden is a boss from MobConfig with more health and its own name.
VoidRiftConfig.WardenMob = "MasterKnight"
VoidRiftConfig.WardenName = "Rift Warden"
VoidRiftConfig.WardenHealthMult = 1.75

-- The Bearer moves at this share of their full speed.
VoidRiftConfig.BearerSpeedMult = 0.85
-- The hold time of the prompts, in seconds.
VoidRiftConfig.TakeHold = 1.5
VoidRiftConfig.SealHold = 4

-- What sealing the cache at an attuned spire gives. A full moon doubles the shards.
VoidRiftConfig.SealIchor = { 25, 35 }
VoidRiftConfig.SealLiturgy = 1500

VoidRiftConfig.Color = Color3.fromRGB(170, 110, 235)

return VoidRiftConfig
