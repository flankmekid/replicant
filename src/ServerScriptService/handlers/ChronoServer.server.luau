-- SPDX-License-Identifier: MIT
--
-- Starts Chrono on the server, and makes player hits count where the attacker saw the
-- target.

local ServerScriptService = game:GetService("ServerScriptService")

require(ServerScriptService.modules.ChronoService)
require(ServerScriptService.modules.HitRewind).Install()
