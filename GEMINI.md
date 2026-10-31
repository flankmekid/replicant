# REPLICANT Project Memory & Guidelines

## Core Rules & Constraints
- **No AI Co-Author / Attribution**: Never add `Co-Authored-By: ...` lines or any AI attribution to commit messages or PR descriptions. Commits and PRs must show only the user (`flankmekid`) as author.
- **Hands Off Player Inventory During Playtests**: NEVER clone weapons/tools into the player's character or Backpack from server scripts, and never destroy player tools. Modifying or destroying tools breaks hotbar slot references. Test skills using existing equipped weapons or test against spawned mobs.
- **Studio Sync Workflow**: The user runs `rojo serve` to sync repo files to Studio automatically. Always run `stylua` from the repo root so it catches `stylua.toml`.
- **Currency Data Key**: Void Shards are stored under the data key `Ichor` in profile data. Never rename this key.
- **Quest Table Indexing**: Remotes drop tables keyed from `[0]`, so the client reads its own `QuestConfig`.

---

## Place-Only Assets (Exist in Studio place file, not in repo)
*Always remind the user to save the Roblox place file when modifying place-dependent features.*
- **NPCs & Mobs**:
  - `workspace.Maren`: The world merchant NPC located at Redmore settlement (`Vector3.new(589.255, 133.515, -3183.802)`). Synced to `ReplicatedStorage.NPCS.Maren` and `ServerStorage.Mobs.Maren`. Has `MerchantPrompt` ("Trade Relics" [E]) for relic/trinket sales via `MerchantServer`, an adjacent `DialoguePrompts.Shops.ShopKeep` prompt ("Talk" [E]) for dialogue via `StarterGui.DialogueKit.DialogueStorage.ShopWeapons.ShopKeeper`, and an idle animation script running `marenLoop`.
  - `ServerStorage.Mobs.OniTrial`, `ServerStorage.Mobs.Castellan`, `ServerStorage.Mobs.Caelis`. When adding new boss models, place them in `ReplicatedStorage.NPCS` (Workspace copies are previews only).
- **Auras & FX**: `ReplicatedStorage.assets.auras.title.Asura`.
- **World Anchors**: `workspace.WorldAnchors.Story` (`CastellanAltar`, `HollowCrownAltar`, `MaraAltar`, `MaraArena`).
- **UI & Map**:
  - MainMenu `MainScript` edit
  - `LiturgyDisplay` HUD resize and DrawnIcon book/scroll icons
  - `StarterGui.VoidShardHud`
  - `StarterGui.BossHealthGUI`: Place-authored Souls-style boss health bar at screen bottom (`HPBackground` at `UDim2.new(0.5, 0, 0.82, 0)`), ornate border `rbxassetid://80520875747208`, `Bodoni` font for `BossName`, 9 segment notch dividers. Driven cleanly by `BossHealthController.client.luau` without layout modifications. ResetOnSpawn set to false.
  - Restyled `DropFrameGUI` with rewritten `DropScript`
  - `StarterGui.DeathScreen`: DisplayOrder set to 4, ResetOnSpawn set to false, and Handler updated to coordinate smooth death/respawn transitions and cancel stale quote sessions
  - `VoidMerchantSpot` part and `MapBound` positions
  - Placeholder `NightMob` spawner attributes

---

## Studio Place-Only Scripts (Audited via Roblox MCP; not in Git / not synced by Rojo)
- **StarterGui (80 scripts)**:
  - `StarterGui.DialogueKit.DialogueStorage` (51 LocalScripts storing dialogue tree branches: `ShopWeapons.ShopKeeper` for Maren, `ShopWeapons` starter weapon shops, `Armors.Tradesman`, `Trainers.*`, `DeliveryNPCs.*`, `QuestPrompts.*`, `Sidurgu`, `Aldric`, `Aelira`).
  - Core UI scripts: `MainMenu.MainFrame` (8 scripts including `MainScript`), `DropFrameGUI.DropFrame` (2 scripts), `LiturgyDisplay` (`DropScript`, `DropButton`, `ImageButton`), `StaminaAndHealth` (`ManaHandler`, `OverlayHandler`, `TextLabel`), `ZoneGui.AreaGuiScript`, `CompassUI.CompassFrame`, `DeathScreen.Handler`, `TransitionUI.LocalScript`, `CooldownUI.KickTextLabel`.
- **ServerStorage (119 scripts)**:
  - `ServerStorage.OLDSCRIPTS` (Legacy disabled combat scripts for Deathbringer, Katana, Fists, Scythe, Excalibur, Dragon Slayer, Sword, Guandao, Caestus, Vermillion, Greatsword, Tanto, Dagger, Shackles).
  - `ServerStorage.Weapons` (weapon tool scripts).
  - `ServerStorage.Mobs` (scripts in place-only mob models: OniTrial, Castellan, Caelis, etc.).
- **ReplicatedStorage (124 place-only scripts)**:
  - `ReplicatedStorage.OLDSCRIPTS` (83 legacy ability scripts: Satchel, Vermillion, Caestus, Greatsword, Sword, Fists, Dragon Slayer).
  - `ReplicatedStorage.archived` (24 scripts in `archivedRS` and `archivedSSS`).
  - `ReplicatedStorage.NPCS` (6 scripts inside preview mob models).
  - `ReplicatedStorage.LensFlare` (4 scripts for sun flares).
  - `ReplicatedStorage.assets` & `Magic` & `effects`.
- **Workspace (157 scripts)**:
  - `Workspace.house.SlidingDoor` (20 sliding door controllers).
  - `Workspace.models.Model` (18 door & sound scripts).
  - `Workspace.VOID.Part` (16 kill zone / void boundary touch scripts).
  - `Workspace.Part.Script` (12 touch scripts).
  - `Workspace.plrManager.alive.dummies.*` (13 dummy combat AI scripts: dodging, blocking, parrying, idle dummy respawners & local animators).
  - `Workspace.Adonis_Loader` (5 admin scripts).
  - Interactive scripts: `Workspace.DialoguePrompts.Cleanup` (hides prompt billboards on run), `Workspace.DialoguePrompts.TutorialEnd.PromptPart.ProximityPrompt.Script`, `Workspace.Maren.Script` (plays `marenLoop` idle animation).
- **StarterPlayer (place-only items)**:
  - `StarterPlayer.StarterPlayerScripts.PlayerModule` (35 Roblox default camera and player controller modules).
  - `StarterPlayer.StarterCharacterScripts` backup/place-only overrides (`QuestClientBACKUP`, `Movement/DashOLD`, `LocalFootsteps`).

---

## World & Combat Systems Architecture
- **Curio Merchant (Maren)**: `MerchantServer.server.luau` and `MerchantClient.client.luau`. Maren buys relics, ancient trinkets, and ritual offerings from players in exchange for Liturgy and bonus Void Shards (`TrinketConfig`). Validates interaction distance (22 studs), provides batch "Sell All" and stack selling, and connects to both her in-world prompt and DialogueKit (`LocalOpenMerchant`).
- **WorldEvents**: Handles Day / Night / FullMoon periods, map markers, and broadcast banners. Spawners take `NightMob`, `FullMoonMob`, and `NightOnly` attributes. Maren has a persistent `"Merchant"` map marker.
- **Boss Announcements**: Centered in the middle of the screen (`AnchorPoint = (0.5, 0.5)`, `Position = (0.5, 0.5)`), main title only with subtext and dividing rule removed.
- **Boss AI & Aggression**: `BossAI.luau` provides player-like combat behavior (M1 tracking/whiff punish, strafing, aerial strikes, reaction delay, guard bar, parry tells/trades). Boss `Aggression` index (1–10) in `MobConfig` sets temperament (low aggression holds ground, parries on `liveAt`, trades parries, dashes; high aggression chains attacks).
- **Lag Compensation (Chrono v2.2.3)**: Vendored at `ReplicatedStorage.Packages.chrono` in NATIVE mode (`ChronoConfig.luau`). `ChronoService` tracks mobs/bosses as server-owned entities. `HitRewind` rewinds targets for player hitboxes.
- **Party System**: `PartyService` (max 4 members, leader invites/kicks/challenges, attributes `PartyId`/`PartyLeader`/`PartyOrder`, remote `remotes.Party`). Allies deal 10% damage, never stun (`StunImmuneUntil`), and share kill credit within 150 studs. `BossClaims` restricts each story boss fight to one party.
- **Story Boss & Replay Altars**: `StoryBoss.Register{ Replay = { Altar, AltarPosition, Unlocked, LockedHint, Liturgy, Shards }, AltarOnly, YieldAt }`. Bosses can be rechallenged at altars; spoils are rewarded once per hour per boss per player (key `Replay:<Event>` in quest data cooldowns).
- **Spire Fast Travel & Boss Shrines**: Travel map supports both Spires (250 L) and Boss Shrines / Race Boss Triggers (500 L, no cooldown). Only boss fights attempted at least once are unlocked. Resolves physical altars (`CastellanAltar`, `HollowCrownAltar`, `MaraAltar`, `AelanaAltar`, `PrimalMawAltar`) or race trigger NPCs (`arcBossFight` for Arcueid, `seerBoss` for Master Lindamea). For Master Lindamea, the player is safely teleported behind the NPC (`TeleportBehind = true`) onto the cliff ground so they are never cast over the cliff edge.
- **Spire Checkpoints (Bonfire Respawns)**: Resting or attuning at any Spire (`SpireHandler.server.luau`) persists `LastSpireRested` to the player's profile via `DataManager`. Upon death or world respawn, `mainGameHandler.server.luau` spawns the player directly at their last rested Spire rather than the race spawn.
- **Covenants Architecture**:
  - **The Illyrian Wardens**: Led by **Lady Morrighan** at Vael's Rest with **Sidurgu** as cynical mentor / last sane Abysswalker. Overrun warzone at Fort Dusk. Seeks to preserve humanity at all costs, hiding the truth that Spires burn living Liturgy. Capstone: *Radiant Aegis & Banner*.
  - **The Apostles of Ruin**: Led by **First Apostle Malakor** at Azim Perimeter / Chasm depths; **Hierophant Caelis** is their fallen icon at the Azim. Seeks to unmake mortal vessels into immortal Void Archons. Capstone: *Void Archon Form*.
  - **The Verdant Cradle**: Led by **Matron Elora** in the Verdant Wound. Completely separate from Wick. Views the Void as cosmic compost; nature reclamation and acceptance of deep time. Capstone: *Living Briar & Stonehide*.

---

## Next Steps & Roadmap
1. **Race Lineage Quests**: For the two rarest tiers only:
   - Epic: *Marasi*, *Seer*
   - Legendary: *Maw*, *Ancestor*, *Aegir*
   - (Check `RaceConfig.luau` for current lists). Each unlocks a hidden extra racial passive. Not for common races.
2. **Bounty Board**: Rotating named elite world mobs (marked on minimap) and player PvP bounties for high kill streaks (medium stakes). Confirm board location with user.
3. **Story Expansion**: New NPCs, Nessa / O-Ren, Aelira (Vael's Rest ~ -523, 127, 588), and Proving Grounds trials.
4. **Future Long-Term Project**: Roguelike dungeon mode (Palace of the Dead style: procedural/random floors, scaling mobs, unique run rewards, integrating `PartyService`).
