# Enemy Roster — Riven Codex

> **Live sync (2026-11-29, 21:10 CT).** `data/enemies.json` still contains only `cinderhide`. Card rules are now hand 5 / deck 1–100 / no copy limit, and the live pool has ten uniques including Glass Bind, Guard Breaker (40–65 poise), and Vein Draw — see `CARD_BALANCE.md`. World tier multipliers are live in `WorldSettings` (HP 1.00 / 1.35 / 1.80, damage 1.00 / 1.25 / 1.60). House raids are on in the Classic preset. The four slice enemies and six later ones below are unchanged as proposals.


Vertical-slice roster (4) plus six later archetypes. Fern owns implementation; this file is design only and does not change `data/enemies.json` or any script.

**Sources (read 2026-11-29):** `data/enemies.json`, `data/cards.json`, `data/blocks.json`, `scripts/entities/enemy.gd`, `scripts/entities/player.gd`, `scripts/systems/spells.gd`, `scripts/main.gd`. `docs/BESTIARY_THEMES.md`, `docs/ART_DIRECTION.md`, and `docs/ARCHITECTURE.md` were not in the repo yet, so themes follow the live `_doc` on `enemies.json` ("Elemental-corrupted beast") and Fern's brief: Calamity *themes* only, every design original.

**Live baseline (not a proposal):** the only shipped enemy is `cinderhide` (Cinderhide Stalker). Player `max_hp` is 100. Light string is 6 / 7 / 12 (25 total), heavy is 16. Card reference damages: Cinder Snap 10 (14 cued), Flare Thrust 14 + 8 per Ignite stack, Red Hour 30 (40 cued, executes Ignited foes at ≤35% HP). Ignite ticks at **2 HP/s per stack for 4 s**, max 5 stacks (`enemy.gd`; not in JSON). Parry window 0.13 s (8 f) / 0.20 s assist; dodge i-frames 0.20 s (12 f). Each attack already has **one intended defensive answer**; non-low hits can still be dodged on i-frames, and low hits cannot be parried (`Player.receive_attack`).

Numbers marked **(live)** are copied from data or code. Numbers marked **(proposal)** are new.

Open questions (see also `CHARACTER_CREATOR.md` and `CARD_BALANCE.md`):

- **World tier is fixed at world creation** (`Settled` / `Wild` / `Riven`). HP, damage, poise, and spawn weight below are **Settled / tier 1** values. Multiply with live `WorldSettings.tier_*` (and `BIOMES_WORLDGEN.md` §6). A strong character entering a low-tier world still fights these numbers.
- **Character difficulty** (Standard / Hard / Relentless) scales *incoming* damage to the player, not these HP pools. They stack with world-tier damage (Relentless + Riven ≈ 2.7× a Settled/Standard slam). Flag that on World Select.
- **House raids happen** on Classic (`raid_frequency` 1.0). Raiders should be reskins of slice enemies (Pitchurn and Cinderhide), not new ids, and only when frequency > 0.
- Hand size is live **5**. Charge rewards from parry (+2), dodge (+1), and jump (+1) are the player's sustain. **Guard Breaker** (live, 18 dmg / 40 poise, 65 cued) one-shots Cinderhide and Pitchurn poise and, when cued, staggers a Keywarden (50). Watch it in playtests (`CARD_BALANCE.md` §1.2).

---

## Telegraph language (all enemies)

Standardize the glyphs already used by the Cinderhide placeholder so a correct answer is readable without colour:

| Intended answer | Silhouette | Glyph (shape, not colour-only) |
|-----------------|------------|--------------------------------|
| **Parry** | Rears or raises a weapon / head | Diamond crest above the striker |
| **Jump** | Drops flat or coils along the floor | Down-chevron + a line crawling along the ground |
| **Dodge** | Horizontal lunge, spit, or dive | Side chevron / dash arrow in the travel direction |
| **Delayed** (any answer) | Pose held after windup | White double outline that pulses (already on delayed Maul) |

Do not hide glyphs in foliage or cave dark. Super-armour during `WINDUP` / `HOLD` / `ACTIVE` stays as in `enemy.gd` (lights do not cancel a tell). A parry still spends 60% of max poise and opens the full recovery window.

Frame times are at **60 fps**. Convert with `frames = round(seconds * 60)`.

---

## Vertical slice (ship these four)

Two Ashwood, two Cutstone. The set teaches all three answers before the boss.

### 1. Cinderhide Stalker — `cinderhide` (live)

| Field | Value |
|-------|--------|
| Biome | Ashwood surface (also wanders Cutstone seams at low weight) |
| Theme | Elemental-corrupted beast (Ashwood). Keep the live description. |
| Role | **Striker** — closes fast, mixes a mid hit with a low sweep |
| HP / poise / speed | **60 / 30 / 55** (live) |
| Aggro / attack range | 220 / 26 (live) |
| Colour / glow | `#5a3a33` / `#ff7a2f` (live) |
| Size (live hurtbox) | 22×16 px |

**HP vs cards:** 6 un-cued Cinder Snaps, 2 un-cued Red Hours, or one full light string (25) + Snap (10) + heavy (16) + leftover chip. A cued Flare Thrust on 2 Ignite stacks deals 14+16=30, half its life. Poise 30: one parry (60% = 18) does not stagger; a second parry or a heavy (18 poise) after a parry does. A live **Guard Breaker** (40 poise) staggers this enemy in one connect.

**Attacks (live timings, frames added):**

| Id | Dmg | Windup | Delay | Active | Recovery | Reach | Low | Weight | Answer | Tell (live) |
|----|-----|--------|-------|--------|----------|-------|-----|--------|--------|-------------|
| `maul` | 15 | 0.55 s / **33 f** | 35% → 0.40 s / **24 f** | 0.12 s / **7 f** | 0.70 s / **42 f** | 26 | no | 0.7 | **Parry** (dodge works) | Rears up, ember mane flares into a diamond crest; delayed version holds the rear |
| `tail_sweep` | 10 | 0.60 s / **36 f** | none | 0.14 s / **8 f** | 0.60 s / **36 f** | 34 | yes | 0.3 | **Jump** | Drops flat, tail coils, ember line crawls along the floor |

Maul is 7 hits to kill a 100-HP player (or 5 on Hard 1.35×, 4 on Relentless 1.70×). Tail is 10 hits. Reward: parry +2 Charge, jump/dodge +1.

**Drops (live):** `ember_ore` 0–1, `ash_coin` 1–3.

**Art brief (upgrade the placeholder, do not copy any Calamity creature):** A low, four-legged ash-beast about 48×32 px at the HD-2D target (today's draw is ~20×16). Cracked charcoal hide with *ember seams* that can be read in silhouette. A mane that physically flares into a diamond during Maul. Tail long enough that the low coil is obvious. Death already collapses into ash and embers — keep that, no gore (T-rated). Idle: slow breathing glow, no flicker strobe (motion comfort).

---

### 2. Pitchurn Spitter — `pitchurn` (proposal)

| Field | Value |
|-------|--------|
| Biome | Ashwood surface and Ashwood caves |
| Theme | Walking kiln / pitch-urn. Molten-elemental *mood*, original design (not a slime clone). |
| Role | **Artillery** — wants distance, punishes face-tanks, teaches dodge + jump |
| HP / poise / speed | **45 / 16 / 40** |
| Aggro / attack range | 260 / 72 (spit) and 22 (stomp) |
| Colour / glow | `#4a3a32` body, `#ff9a3c` pitch glow |
| Size | 18×22 px placeholder; art target ~40×48 px, still shorter than the player |

**HP vs cards:** Dies to 5 Cinder Snaps, one un-cued Red Hour (30) + a light or Snap, or a Flare Thrust on a single Ignite stack (22) plus two lights. Poise 16: one heavy (18), one parry, or a live Guard Breaker staggers it — the punish window is the point.

**Attacks:**

| Id | Dmg | Windup | Delay | Active | Recovery | Reach | Low | Weight | Answer | Tell |
|----|-----|--------|-------|--------|----------|-------|-----|--------|--------|------|
| `pitch_glob` | 12 | 0.70 s / **42 f** | none | 0.20 s / **12 f** (projectile travel may extend; hit is the glob's hurtbox) | 0.80 s / **48 f** | 72 | no | 0.65 | **Dodge** | Urn-lid tips back, a side-chevron appears, a bright glob charges in the mouth |
| `kiln_stomp` | 8 | 0.50 s / **30 f** | none | 0.16 s / **10 f** | 0.55 s / **33 f** | 36 | yes | 0.35 | **Jump** | Legs bunch, body drops, ember line runs along the floor, down-chevron |

`pitch_glob` needs a small enemy projectile (the player already has `bolt.gd`). Until that exists, implement it as a short-lived mid hurtbox that advances 4 px/f from the mouth (same pattern as a slow bolt) so `receive_attack` can stay unchanged. **Do not make the glob parryable in the slice** — it is the dodge lesson. Stomp is the jump reminder.

Damage: glob is 8 hits to kill (slightly softer than Maul) because the enemy dictates range. Stomp is a chip (13 hits).

**Drops (proposal):** `ember_ore` 0–1, `ash_coin` 1–2, `clay_shard` 0–2 (`clay_shard` is a new item, not in `blocks.json`; vendor trash / later crafting. Safe to omit until the economy lands).

**Art brief:** A cracked ceremonial urn on two thick clay legs, about chest-high to the adept. The lid is a face. Pitch light leaks from cracks and from the mouth during the glob tell — saturated, Calamity-bright, but the body stays matte and dark so the tell pops. Stomp pose must read as "flat" against the horizon. No screen shake on the stomp (hitstop and a floor-line glyph only).

---

### 3. Keywarden Husk — `keywarden` (proposal)

| Field | Value |
|-------|--------|
| Biome | Cutstone surface; only in *blob caverns* underground (too wide for worm tunnels) |
| Theme | Hollow ceremonial construct still walking the ruined streets. Dungeon-automata *mood*, original (lock-core, not a copied paladin or robot). |
| Role | **Brute** — high HP, slow, delayed mid swipe that punishes early parries |
| HP / poise / speed | **110 / 50 / 32** |
| Aggro / attack range | 200 / 30 |
| Colour / glow | `#8a8173` plate, `#c8b56a` lock-core |
| Size | 28×36 px placeholder; art target ~56×64 px (about two tiles wide, taller than the player) |

**HP vs cards:** 11 Cinder Snaps, ~3 Red Hours, or a real combo (cued Red Hour 40 + string 25 + Flare). A single Red Hour is a chunk (~27–36%), not a kill. Execute kicks in at 38.5 HP if 2+ Ignite stacks are up — a clean finish, not an accident. Poise 50: one parry strips 30, does **not** stagger; a second parry or a heavy + a parry does. This is the "learn to parry twice" enemy. A *cued* Guard Breaker (65) staggers it in one hit; un-cued 40 does not. That is the watch-item.

**Attacks:**

| Id | Dmg | Windup | Delay | Active | Recovery | Reach | Low | Weight | Answer | Tell |
|----|-----|--------|-------|--------|----------|-------|-----|--------|--------|------|
| `lockstep_slam` | 22 | 0.80 s / **48 f** | none | 0.14 s / **8 f** | 0.90 s / **54 f** | 30 | no | 0.45 | **Parry** (dodge works) | Both arms rise, lock-core flips into a large diamond crest; very long, honest windup |
| `pavement_cleave` | 14 | 0.50 s / **30 f** | 40% → 0.35 s / **21 f** | 0.12 s / **7 f** | 0.70 s / **42 f** | 34 | no | 0.30 | **Dodge** | Shoulder drops into a horizontal pose, side-chevron; delayed version holds, white pulse — early parry whiffs into 0.38 s stagger |
| `cobble_rake` | 12 | 0.60 s / **36 f** | none | 0.16 s / **10 f** | 0.65 s / **39 f** | 38 | yes | 0.25 | **Jump** | Husk kneels, gauntlet rakes the cobbles, floor line + down-chevron |

Slam is the scariest regular hit in the slice (5 hits to kill at 22; 4 on Hard, 3 on Relentless). The 48 f windup is the fairness. Cleave is the delay lesson already taught on Maul, now with "dodge, don't parry early" as the intended answer. Rake keeps jump in the kit.

**Drops (proposal):** `cutstone` 1–3, `ash_coin` 2–5, `ward_key` 0–1 (`ward_key` is a new item: opens the trader's inner room / later house upgrade. Omit drop until that door exists).

**Art brief:** A headless, slightly too-tall ceremonial plate body, seams of gold light in a lock-shaped core where a heart would be. One arm is a stone key, the other a cobble-worn gauntlet. Movement is a slow, even gait — no sudden pops, no camera pulse on footsteps. When staggered, the core sputters and the plate slumps (readable punish). Death: the plate opens and the light goes out; rubble, not gore.

---

### 4. Glasschoir Moth — `glasschoir` (proposal)

| Field | Value |
|-------|--------|
| Biome | Cutstone surface and Cutstone caves / ruin halls |
| Theme | Stained-glass moth, a shard of the Embercantor's nave given a body. Astral / prism *mood*, original. |
| Role | **Skirmisher** — low HP, fast, mixes a mid dive with a low shard fan |
| HP / poise / speed | **36 / 12 / 80** |
| Aggro / attack range | 240 / 40 (dive) |
| Colour / glow | `#3a3044` leading, `#e8d6ff` / `#8fd3ff` glass flash |
| Size | 20×14 px placeholder; art target ~48×32 px, wingspan wider than body |

**HP vs cards:** Dies to 4 Snaps, one Flare Thrust, or a cued Snap (14) + two lights. Poise 12: any parry or heavy staggers it. Fragile on purpose — the fight is the read, not the bar.

**Attacks:**

| Id | Dmg | Windup | Delay | Active | Recovery | Reach | Low | Weight | Answer | Tell |
|----|-----|--------|-------|--------|----------|-------|-----|--------|--------|------|
| `glass_dive` | 11 | 0.45 s / **27 f** | none | 0.16 s / **10 f** | 0.50 s / **30 f** | 40 | no | 0.6 | **Dodge** | Wings pin back, body lifts one body-height, side-chevron points at the player, then it scoops in |
| `shard_fan` | 8 | 0.55 s / **33 f** | none | 0.18 s / **11 f** | 0.55 s / **33 f** | 36 | yes | 0.4 | **Jump** | Lands, wings spread flat to the floor, glass line crawls out + down-chevron |

Dive is a tighter tell than Maul (27 f vs 33 f) but still wider than the 8 f parry window, so a calm dodge is reliable. Do **not** add camera tracking to the dive — the moth moves, the camera does not chase it (`CameraRig` follow stays 2.4). Shard fan is a low attack: jumping is the only correct answer.

**Drops (proposal):** `ash_coin` 1–2, `glass_sliver` 0–1 (new item, trader material; omit until needed).

**Art brief:** A moth of fused stained glass, lead-came outlines reading clearly at 16 px tiles. Wings are dark until the tell, then a single facet flashes (one flash, not a strobe). The dive silhouette must stay readable against Cutstone brick and the dusk sky. Death: it falls into a small pile of dark came and one dim shard. No screen flash (`Settings.screen_flash` stays off by default).

---

## Later six (post-slice)

Do not spawn these in the vertical slice. Ids and numbers are proposals so later passes do not start from zero. Scale is settled-tier.

### 5. Sootveil Cinderling — `sootveil` — Ashwood caves — **Swarm**

Theme: ash-mite, plague-cinder *mood*, original. Small (12×10). **HP 22 / poise 8 / speed 70.** Spawns in 2–3. One mid nip (7 dmg, 24 f windup, **Dodge** or parry) and no low attack — packs plus a low attack would be unfair. Drop: `ash_coin` 0–1. Art: a scurrying clump of soot with two ember eyes, not a cute pet and not gore. Reads as "fodder."

### 6. Rime-Bit Fox — `rimefox` — later frost pockets / deep Cutstone cellars — **Skirmisher**

Theme: cryo-beast *mood*, original. **HP 50 / poise 20 / speed 70.** Mid bite 12, **Parry**; a low frost ribbon 9, **Jump**, that leaves a 2 s ice patch (`World.set_temp_tile` as Ice, hardness already 0.15). Drop: `ash_coin` 1–2, proposed `rime_ore` 0–1. Art: lean fox-shape of packed rime, one bright blue-white rib, no cute mascot bounce.

### 7. Sulfur Bellwether — `bellwether` — later sulphurous biome — **Support**

Theme: toxic herder, sulphurous *mood*, original. **HP 70 / poise 24 / speed 36.** Does not hit hard (bell-pulse 8, mid, **Dodge**). Pulse grants nearby foes +0.15 speed for 4 s (proposal). Kill it first. Drop: `ash_coin` 2–4, proposed `sulfur_bell` 0–1. Art: a hunched, hooded beast with a cracked bell for a head; the bell tilts before the pulse (shape tell). No pain-tone siren; a low, short chime.

### 8. Gleamscar Serpent — `gleamscar` — later astral-infected surface — **Elite**

Theme: astral infection *mood*, original. **HP 160 / poise 60 / speed 50.** Long delayed mid lash (18 dmg, 30 f + 50% 24 f hold, **Dodge** or parry if you wait) and a low coil (12, **Jump**). Drop: `ash_coin` 4–8, proposed `gleam_scale` 1. Art: a long, dark serpent with a single star-cut scar that *opens* during the tell. Keep the body on the ground — no vertigo-inducing sky wraps, no camera pull.

### 9. Lantern-Angler — `lanternangler` — later deep caves / abyss — **Ambusher**

Theme: abyss lure *mood*, original. **HP 80 / poise 28 / speed 24** (almost stationary). Lure is a warm point light (the caves already go dark; do not add bloom pulses). Grab (20 dmg, 40 f, mid, **Parry** or dodge) and a low tail sweep (10, **Jump**). Drop: `ember_ore` 0–1, `ash_coin` 2–4, proposed `abyss_oil` 0–1. Art: a bulky, still body and a lantern-lure on a bent rod. The lure bob is slow (≤0.4 Hz) for motion comfort. Never moves the camera toward the lure.

### 10. Choir-Iron Automata — `choiriron` — later mechanical biome / deepest Cutstone — **Armored brute**

Theme: crafted war-husk, Draedon-like *mood*, original. **HP 200 / poise 80 / speed 28.** Two-part plate: first stagger sheds the shell (art swap), second kill. Slam 24, **Parry**; low piston rake 14, **Jump**; mid bolt volley 12, **Dodge**. Drop: `cutstone` 2–4, `ash_coin` 5–10, proposed `choir_cog` 1. Art: stained-glass inlay in dark iron, taller than a Keywarden, still fits a 640×360 view without zoom. Footfalls use hitstop, not shake.

---

## Spawn weights (slice, settled, 100% spawn rate)

Used by `BIOMES_WORLDGEN.md`. Today's `main.gd` always spawns `cinderhide`; this table is a proposal.

| Location | cinderhide | pitchurn | keywarden | glasschoir | Cap nearby (`MAX_ENEMIES_NEAR`) |
|----------|------------|----------|-----------|------------|----------------------------------|
| Ashwood surface | 0.60 | 0.40 | 0 | 0 | 3 (live cap, keep) |
| Cutstone surface | 0.15 | 0 | 0.40 | 0.45 | 3 |
| Ashwood cave | 0.50 | 0.50 | 0 | 0 | 2 (tighter spaces) |
| Cutstone cave / hall | 0 | 0 | 0.30 (blob caverns only) | 0.70 | 2 |
| Spawn valley (`±6` tiles, live) | 0 | 0 | 0 | 0 | 0 — stays quiet |

`main._maintain_enemies` currently respawns every 6 s, 22–32 tiles away. Keep those as the 100% / Classic values.

---

## Paste-ready JSON (proposal only)

Not a data file. If accepted, merge into `data/enemies.json` without removing `cinderhide`. Attack `tell` / `answer` / timings follow the live schema.

```json
{
  "pitchurn": {
    "name": "Pitchurn Spitter",
    "theme": "Walking kiln / pitch-urn (Ashwood)",
    "role": "Artillery",
    "hp": 45, "poise": 16, "speed": 40, "aggro_range": 260, "attack_range": 72,
    "color": "#4a3a32", "glow": "#ff9a3c",
    "attacks": {
      "pitch_glob": {"windup": 0.70, "delay_chance": 0.0, "delay": 0.0, "active": 0.20, "recovery": 0.80, "damage": 12, "reach": 72, "low": false, "weight": 0.65, "tell": "urn lid tips back, side chevron, pitch glob charges in the mouth", "answer": "dodge"},
      "kiln_stomp": {"windup": 0.50, "delay_chance": 0.0, "delay": 0.0, "active": 0.16, "recovery": 0.55, "damage": 8, "reach": 36, "low": true, "weight": 0.35, "tell": "legs bunch, body drops, ember line along the floor", "answer": "jump"}
    },
    "drops": {"ember_ore": [0, 1], "ash_coin": [1, 2]}
  },
  "keywarden": {
    "name": "Keywarden Husk",
    "theme": "Hollow ceremonial construct (Cutstone)",
    "role": "Brute",
    "hp": 110, "poise": 50, "speed": 32, "aggro_range": 200, "attack_range": 30,
    "color": "#8a8173", "glow": "#c8b56a",
    "attacks": {
      "lockstep_slam": {"windup": 0.80, "delay_chance": 0.0, "delay": 0.0, "active": 0.14, "recovery": 0.90, "damage": 22, "reach": 30, "low": false, "weight": 0.45, "tell": "both arms rise, lock-core flips into a large diamond crest", "answer": "parry (or dodge)"},
      "pavement_cleave": {"windup": 0.50, "delay_chance": 0.40, "delay": 0.35, "active": 0.12, "recovery": 0.70, "damage": 14, "reach": 34, "low": false, "weight": 0.30, "tell": "shoulder drops, side chevron; delayed version holds with a white pulse", "answer": "dodge"},
      "cobble_rake": {"windup": 0.60, "delay_chance": 0.0, "delay": 0.0, "active": 0.16, "recovery": 0.65, "damage": 12, "reach": 38, "low": true, "weight": 0.25, "tell": "kneels, gauntlet rakes cobbles, floor line and down chevron", "answer": "jump"}
    },
    "drops": {"cutstone": [1, 3], "ash_coin": [2, 5]}
  },
  "glasschoir": {
    "name": "Glasschoir Moth",
    "theme": "Stained-glass moth (Cutstone)",
    "role": "Skirmisher",
    "hp": 36, "poise": 12, "speed": 80, "aggro_range": 240, "attack_range": 40,
    "color": "#3a3044", "glow": "#e8d6ff",
    "attacks": {
      "glass_dive": {"windup": 0.45, "delay_chance": 0.0, "delay": 0.0, "active": 0.16, "recovery": 0.50, "damage": 11, "reach": 40, "low": false, "weight": 0.6, "tell": "wings pin back, body lifts, side chevron aims at the player", "answer": "dodge"},
      "shard_fan": {"windup": 0.55, "delay_chance": 0.0, "delay": 0.0, "active": 0.18, "recovery": 0.55, "damage": 8, "reach": 36, "low": true, "weight": 0.4, "tell": "lands, wings spread flat, glass line crawls along the floor", "answer": "jump"}
    },
    "drops": {"ash_coin": [1, 2]}
  }
}
```

`enemy.gd` currently hard-codes Maul lunge, Cinderhide drawing, and the `"maul"` / tail poses. New kinds need data-driven tells (pose id + glyph id) or a per-kind draw branch. Do not leave Pitchurn and Keywarden rendered as the ember quadruped.

---

## Conflicts with live data and code

1. Only `cinderhide` exists in `data/enemies.json`. `main.spawn_enemy_at` defaults to that kind and `_maintain_enemies` never reads a biome table.
2. `enemy.gd` is Cinderhide-shaped (size, draw, Maul velocity). Other enemies need a small generalization before these ids can spawn.
3. `pitch_glob` needs an enemy projectile or a moving hurtbox. None exists yet (player bolts only).
4. New drop ids (`clay_shard`, `ward_key`, `glass_sliver`, later ores) are not in `blocks.json` or the HUD inventory list. Slice JSON above omits them so a first merge does not spawn unknown items.
5. Placeholder tile size is **16 px** (`World.TILE`); the art target is 32 px tiles and 48–64 px heroes. Briefs give both. Hurtboxes should stay close to today's values until a dedicated combat pass.
6. Character Creator difficulty multiplies *incoming* damage; these raw attack damages are settled-tier / Standard.

