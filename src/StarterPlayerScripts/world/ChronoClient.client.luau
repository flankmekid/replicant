-- SPDX-License-Identifier: MIT
--
-- Starts Chrono on this client: it sends this player's character to the server and
-- draws the other characters and the NPCs from Chrono's stream.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

require(ReplicatedStorage.Packages.chrono).Start(ReplicatedStorage.modules.ChronoConfig)
