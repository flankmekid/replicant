---
name: "replicant-animation"
description: Animate R6 combat and stance animations in Replicant's house style. Use when making, editing, or reviewing any KeyframeSequence for Replicant (M1, M2, skills, block, parry, idles).
---

# Replicant animation style

This skill records how Replicant's existing animations are built. The data comes from a sweep of every live KeyframeSequence in the place (about 480 sequences on 45 rigs), and from the published scythe animations. Use it to make new animations that match the old ones, and to check new work against the house style.

## 1. Rig facts

- Every combat rig is **R6**. Do not make R15 animations.
- Pose tree: `HumanoidRootPart > Torso > Head, Left Arm, Right Arm, Left Leg, Right Leg`.
- The weapon is a rig part on a Motor6D with `Part0 = Right Arm`. The weapon pose is a child of the Right Arm pose. Weapon joint names:
  - Katana family: `Uchigatana`
  - Greatsword family: `Greatsword`
  - Scythe and Guandao: `mainPart`
  - Dagger and Tanto: `Blade`
  - Fists: `bandageL`, `bandageR` (cloth only, position offset 0.5 down, no rotation)
- The weapon is animated directly. It is not welded rigidly. Weapon flicks carry a large part of the motion. Peak weapon speed is often higher than the arm speed.
- R6 axes, as the data uses them:
  - Torso Z = body twist (yaw). This is the main power axis. Swings use 40 to 180 degrees of twist.
  - Torso X = lean forward or back. Torso Y = side tilt.
  - Arm and leg Z = raise the limb forward and up. Arm X = move the arm out to the side. Arm Y = twist along the arm.
  - Head Z = look left or right. The head counter-turns against the torso twist to keep the eyes on the target.
- Source rigs for each family live in Workspace:
  - Fists, generic skills: `TemplateR6`, `Caestus`, `AnimDummies`
  - Dagger, Tanto: `daggerAnims`, `ryougi`
  - Katana, Vermillion, Excalibur: `katanaAnims2`, `excAnims`
  - Scythe, Guandao: `Scythe`, `Guandao`
  - Greatsword, Dragon Slayer, Deathbringer: `dslayerAnims3`, `darkKnightAnims`
  - Sword and shield: `swordAnims`

## 2. Find the live animations first

The name of a KeyframeSequence in `AnimSaves` does not tell you if the game plays it. Many rigs hold old versions next to the live ones.

1. Read the asset IDs from `WeaponConfig[weapon].client` (`m1.comboAnims`, `m2.animID`, `e.animID`, `lungeAnim`, `airAnim`) and from `SkillFunctions`.
2. Load each one with `KeyframeSequenceProvider:GetKeyframeSequenceAsync(id)`.
3. Study the loaded copies. Match them to `AnimSaves` by keyframe count and length only if you need the source file.

Example: the live scythe M1s are `Scythe.AnimSaves.Swing1` to `Swing4`. The `scytheAtk*FAST` sequences are not the M1s. Only `scytheAtk3FAST` is live, as the scythe E. The scythe M2 is `Guandao.AnimSaves.gaundaoM2`.

## 3. Keyframe style

Every pose uses `EasingStyle = Linear`, `EasingDirection = In`. Do not use Cubic, Elastic, or Bounce. Two keying methods are in use:

- **60 fps bake.** Fists, katana, and most skills. Key poses, then baked frames at 1/60 s (0.0167 s) spacing.
- **Sparse, hand-keyed.** The scythe M1s. 13 to 18 keyframes over 1.0 to 1.45 s. The timing comes from **key spacing**: the keys bunch together at the strike and spread out through the recovery.

**Overlap is the most important rule.** The editor writes only the joints that are keyed at a time. Each joint interpolates between its own keys, so the joints move at different times:

- A keyframe that keys only the blade holds the chain `HumanoidRootPart > Torso > Right Arm` at weight 0 and the blade pose at weight 1.
- A marker keyframe (for example `Hit`) holds no poses.
- In `Swing2`, the blade has its own keys at 0.43, 0.45, and 0.47, the legs at 0.53 and 1.08, and the torso alone at 0.58 and 1.10.
- The blade usually has the fewest keys. It sweeps long, smooth arcs while the body works under it.

Never key every joint on every frame through a whole move. Lockstep joints look robotic.

An attack has these parts:

1. **Anticipation.** The body creeps into the wind-up with sparse keys. Fists use 0.00 to 0.30 s. The scythe parks the blade **behind the body** (4 to 8 studs back) and drifts at 6 to 40 studs per second for 0.3 to 0.5 s.
2. **Snap.** The pose changes over one to four frames. Peak joint speed is 3000 to 10800 degrees per second. The scythe tip moves at 100 to 300 studs per second.
3. **Hang.** Heavy weapons hold the blade at full extension for 0.15 to 0.5 s after the strike.
4. **Follow-through.** The blade keeps going around the body. It does not stop dead. The scythe E goes into a second full, crouched spin. The M2 sweeps around to the back.

Attacks end in the follow-through pose. They do not return to idle. The default 0.1 s fade on `track:Play()` blends back to the stance. The parry is the exception. It ends on the pose it started from.

Idles, blocks, and stances leave the Torso at zero and animate arms and weapon only, so they layer over the walk and run.

## 4. Pose style

- **Big twists and big reach.** The power comes from Torso Z (yaw). The scythe tip reaches **8 to 9 studs in front** at contact. A new heavy-weapon attack that never passes 6 studs of reach looks cramped.
- **Extreme poses at contact.** Arms reach 140 to 175 degrees at full extension. The dsM2 spin goes to a full 180 degree torso turn. Do not soften these.
- **Off-hand works.** The free arm pulls back or guards during a strike. It is never left hanging at zero.
- **Head tracks the target.** When the torso twists one way, the head turns the other way.
- **Start from the stance.** Frame 0 of `fistAtk1Fast` is the exact arm pose of `bandageIdle`. New combo hits start from the weapon's idle pose, so the first blend frame does not pop.
- **Sheathed weapon pose is fixed.** The katana rest pose is `Uchigatana r(-90, 90, 0) p(0, -1.0, -2.44)`. The greatsword rest pose is `Greatsword r(19, 6, -67) p(-0.10, 0.18, -3.54)`. Use these at the start of every animation for that weapon.

## 5. Timing rules

The M1 hit timing is not taken from the animation. The server waits `WeaponConfig[weapon].server.m1.windup` seconds, and the client plays the track at `client.m1.animSpeed`. So the contact frame must be at:

```
contact time in the animation = windup * animSpeed
```

Examples from the live config:

| Family | windup | animSpeed | Contact frame | Length | Notes |
|---|---|---|---|---|---|
| Fists, Caestus, Shackles | 0.333 | 1.2 | 0.40 | 0.55 to 0.58 | `Hit` keyframe at 0.40 |
| Dagger, Tanto | 0.30 | 1.0 (no speed set) | 0.30 | 0.40 to 0.67 | Sparse: 5 to 8 keys |
| Katana, Vermillion | 0.41 | 1.2 | 0.49 | 0.78 to 0.83 | Dense section 0.40 to 0.63 |
| Sword, Excalibur | 0.41 | 1.2 | 0.49 | 0.63 to 0.83 | |
| Greatsword family | 0.60 | 1.2 | 0.72 | 0.50 to 1.20 | |
| Scythe (Swing1 to 4) | 0.60 | 1.0 | 0.60 | 1.00 to 1.45 | Sparse keys. The `Hit` keyframes sit at 0.37 to 0.62 (see Section 10) |
| Guandao | 0.50 | 1.0 | 0.50 | 0.83 to 1.20 | |

If you change the contact frame, change the windup in WeaponConfig too. Do not change one without the other.

For a skill, the server function waits for each event. Its waits must match the named keyframes in the animation. Put the keyframe time in the comment above each wait, for example `-- Hit@0.92: ...`.

Lengths and structure by move type:

| Move | Priority | Length | Structure |
|---|---|---|---|
| M1 combo hit | Action2 | 0.40 to 1.45 | Hold, snap at contact, settle |
| Running lunge | Action2 | 0.65 to 1.67 | Dense from frame 0, contact 0.50 or later |
| Air M1 | Action2 or Action3 | 0.63 to 1.00 | Hold 0.00 to 0.40, snap 0.40 to 0.53 |
| M2 (heavy) | Action3 | 0.75 to 1.77 | Long wind-up, `Hit` at 0.58 to 0.95 |
| Weapon skill | Action3 or Action4 | 1.2 to 2.7 (ult up to 5.0) | See Section 6 |
| Parry | Action4 | 0.42 to 0.50 | Snap out in 0.10 s or less, return to start pose |
| Parried (stagger) | Action4 | 0.50 | Hold 0.12 s, then slow baked recoil at 300 to 750 deg/s |
| Block | Action3 or Action4, looped | 3.00 | 181 frames, near static: 6 degrees and 0.2 studs of drift |
| Weapon idle stance | Idle or Action, looped | 3.0 to 10.0 | Arms and weapon only, 5 to 20 degrees of drift |

## 6. Skills

Skills are longer and heavier than M1s. The live skills measure:

- Length 1.2 to 2.2 s (Guandao S2 1.83, scytheE 1.33, gsSkill1V3 2.00, dsSkill1 2.17). A skill under 1 s reads as an M1.
- A slow, loaded wind-up, then a fast strike, a hang, and a real recovery. Do not end the skill at the hit.
- Torso travel of 1 to 3 studs on at least one axis (a crouch, a lunge, or a rise).
- The body is still (all joints under 60 degrees per second) for less than 25% of the length.

Use a weapon's own live animations as the source of motion. Mixing in poses from a different weapon family breaks the style.

## 7. Named keyframes (markers)

`animationHandler.LoadAnim` passes the keyframe name to `KeyframeReached`. Named keyframes found in live animations:

- `Hit`: the contact frame (fists, katana M2, dagger crit, Excalibur, scythe M1s).
- `HitboxStart`, `HitboxEnd`: hitbox window (scythe E).
- `slash`, `lastframe`: dagger E and Etherial Strike.
- `shriek`: Dragon Slayer burst and skill 2.
- `EnableUpDraftParticle`, `StartGlowing`: Excalibur ult FX.
- `summon`, `yank`, `reap`: the scythe skills.

Rules:

- Put a `Hit` keyframe on the contact frame of every new attack, even when the server windup drives the damage. It documents the contact frame and lets FX hook into it.
- Use `HitboxStart` and `HitboxEnd` for a hitbox window. Do not use `HitboxStop`. One scythe animation uses `HitboxStop`, and it is the odd one out.
- Name FX keyframes in camelCase that says what happens, for example `swordTrail` or `groundSlam`.
- Place markers from measured data, not by eye. A strike marker goes on the frame of peak blade-tip speed. A reach marker goes on the first frame the tip arrives at full reach, not the end of the hang.

## 8. Hitstop and speed

- On a confirmed hit, `animationHandler.Hitstop(char, 0.12)` freezes both fighters' tracks for 0.12 s. The pose on the contact frame is held on screen for that time. Make the contact pose readable on its own: full extension, clear weapon line.
- `PauseAnim` drops tracks to 0.25 speed. Slow-motion moments show every frame, so do not leave gaps in a dense section.

## 9. Procedure: make a new animation with the MCP

1. Find the weapon's live animations (Section 2). Read `windup` and `animSpeed` from WeaponConfig.
2. Trace each source animation with a **per-joint evaluator**. For each joint, interpolate between that joint's own weighted keys. Do not treat a missing pose as identity. Sample the blade tip at 1/60 s in HumanoidRootPart space to see the arcs, the reach, and the speed.
3. Build the new animation from **phrases** of the live animations: a wind-up, a strike, a hang, a sweep. Keep each phrase's per-joint keys as they are, so its overlap survives. You may retime a phrase.
4. Join phrases only at **slow moments** (a hold, a hang, or the end of a wind-up). Do not cut in the middle of a strike.
5. At a join between very different poses, blend all joints together over 0.08 to 0.12 s. Do not add per-joint lag across a large pose change. It makes the arm turn first with the old blade angle, and the blade flails.
6. Check every join. Across the blend window, the tip path length divided by the straight distance must be under about 2.5, with at most one direction reversal at under about 150 studs per second. One slow reversal reads as a re-chamber. Two or more fast ones read as a glitch.
7. Write the KeyframeSequence in the editor's format: one keyframe per key time, only the keyed joint chains (parents at weight 0), Linear easing, marker keyframes with no poses.
8. Place markers from tip data (Section 7). Set `Priority` from the table in Section 5. Set `Loop` only for idle, block, and stance.
9. Save into the rig's `AnimSaves` folder under a camelCase name, for example `scytheWraithRise`.
10. Check the result:
    - Run the structure check below and compare it to Sections 5 and 6.
    - Preview poses and take screenshots. In edit mode, `Motor6D.Transform` does not render. Preview by setting `C0 = originalC0 * pose` on clones of the rig, then delete the clones and confirm the source rig's C0 values are unchanged.
    - Make the server waits match the markers, then test the skill in a playtest against an unanchored dummy.

Structure check (run with `execute_luau`, target `edit`):

```lua
local function check(ks)
	local list = {}
	for _, k in ks:GetChildren() do
		if k:IsA("Keyframe") then table.insert(list, k) end
	end
	table.sort(list, function(a, b) return a.Time < b.Time end)
	local bad, names, perJoint = 0, {}, {}
	for _, k in list do
		if k.Name ~= "Keyframe" then table.insert(names, k.Name .. "@" .. string.format("%.2f", k.Time)) end
		for _, p in k:GetDescendants() do
			if p:IsA("Pose") then
				if p.EasingStyle ~= Enum.PoseEasingStyle.Linear then bad += 1 end
				if p.Weight > 0 then perJoint[p.Name] = (perJoint[p.Name] or 0) + 1 end
			end
		end
	end
	local pj = {}
	for j, n in perJoint do table.insert(pj, j .. "=" .. n) end
	print(ks.Name, ks.Priority.Name, "loop=" .. tostring(ks.Loop),
		string.format("len=%.2f", list[#list].Time), "frames=" .. #list,
		"nonLinear=" .. bad, table.concat(names, ","))
	print("  keys per joint: " .. table.concat(pj, " "))
end
```

If every joint has the same key count, the joints move in lockstep. Go back to step 3.

## 10. Things not to copy

The sweep found some problems. Do not repeat them in new work.

- Duplicate rigs: `katanaAnims`, `katanaAnims2`, `katanaAnims3`, `dslayerAnims` 1 to 3, `excAnims` and `excAnims2`, `gsAnims` and `gsAnims2`. Work from the rigs listed in Section 1.
- `katana2NEW`, `katana3NEW`, and `katana4NEW` have the same keyframe data. Each new combo hit needs its own pose.
- `Scythe.AnimSaves.Swing` is empty (0 keyframes).
- Most dagger M1s have no `Hit` keyframe. New dagger work needs one.
- The scythe M1 `Hit` keyframes (0.50, 0.37, 0.37, 0.62) do not match the server windup of 0.60. Swing2 lands about 0.13 s before the server registers the hit.
- Dead trees (`OLDSCRIPTS`, `archived`, `*_DISABLED_MIGRATION`, `oldSpellTools`) hold old animations. Do not use them as references.
