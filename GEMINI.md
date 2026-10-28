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
- **NPCs & Mobs**: `ServerStorage.Mobs.OniTrial`, `ServerStorage.Mobs.Castellan`, `ServerStorage.Mobs.Caelis`. When adding new boss models, place them in `ReplicatedStorage.NPCS` (Workspace copies are previews only).
- **Auras & FX**: `ReplicatedStorage.assets.auras.title.Asura`.
- **World Anchors**: `workspace.WorldAnchors.Story` (`CastellanAltar`, `HollowCrownAltar`, `MaraAltar`, `MaraArena`).
- **UI & Map**:
  - MainMenu `MainScript` edit
  - `LiturgyDisplay` HUD resize and DrawnIcon book/scroll icons
  - `StarterGui.VoidShardHud`
  - Restyled `DropFrameGUI` with rewritten `DropScript`
  - `VoidMerchantSpot` part and `MapBound` positions
  - Placeholder `NightMob` spawner attributes

---

## World & Combat Systems Architecture
- **WorldEvents**: Handles Day / Night / FullMoon periods, map markers, and broadcast banners. Spawners take `NightMob`, `FullMoonMob`, and `NightOnly` attributes.
- **Boss Announcements**: Centered in the middle of the screen (`AnchorPoint = (0.5, 0.5)`, `Position = (0.5, 0.5)`), main title only with subtext and dividing rule removed.
- **Boss AI & Aggression**: `BossAI.luau` provides player-like combat behavior (M1 tracking/whiff punish, strafing, aerial strikes, reaction delay, guard bar, parry tells/trades). Boss `Aggression` index (1–10) in `MobConfig` sets temperament (low aggression holds ground, parries on `liveAt`, trades parries, dashes; high aggression chains attacks).
- **Lag Compensation (Chrono v2.2.3)**: Vendored at `ReplicatedStorage.Packages.chrono` in NATIVE mode (`ChronoConfig.luau`). `ChronoService` tracks mobs/bosses as server-owned entities. `HitRewind` rewinds targets for player hitboxes.
- **Party System**: `PartyService` (max 4 members, leader invites/kicks/challenges, attributes `PartyId`/`PartyLeader`/`PartyOrder`, remote `remotes.Party`). Allies deal 10% damage, never stun (`StunImmuneUntil`), and share kill credit within 150 studs. `BossClaims` restricts each story boss fight to one party.
- **Story Boss & Replay Altars**: `StoryBoss.Register{ Replay = { Altar, AltarPosition, Unlocked, LockedHint, Liturgy, Shards }, AltarOnly, YieldAt }`. Bosses can be rechallenged at altars; spoils are rewarded once per hour per boss per player (key `Replay:<Event>` in quest data cooldowns).

---

## Next Steps & Roadmap
1. **Race Lineage Quests**: For the two rarest tiers only:
   - Epic: *Marasi*, *Seer*
   - Legendary: *Maw*, *Ancestor*, *Aegir*
   - (Check `RaceConfig.luau` for current lists). Each unlocks a hidden extra racial passive. Not for common races.
2. **Bounty Board**: Rotating named elite world mobs (marked on minimap) and player PvP bounties for high kill streaks (medium stakes). Confirm board location with user.
3. **Story Expansion**: New NPCs, Nessa / O-Ren, Aelira (Vael's Rest ~ -523, 127, 588), and Proving Grounds trials.
4. **Future Long-Term Project**: Roguelike dungeon mode (Palace of the Dead style: procedural/random floors, scaling mobs, unique run rewards, integrating `PartyService`).
