# Boss 01 — The Embercantor

> **Live sync (2026-11-29, 21:10 CT).** No boss exists in code yet. Card rules are now hand 5 / deck 1–100. World tier HP / damage multipliers are live (1.00 / 1.35 / 1.80 and 1.00 / 1.25 / 1.60). `WorldGen` has trader camps but no reserved nave. Downbeat remains a proposed unlock only (`cards.proposed.json`). Guard Breaker (live, 40–65 poise vs this boss's 80) is the new poise plan to account for.


Vertical-slice world boss. Working title: **The Embercantor**. Id: `embercantor`. Fern implements; this file does not change any existing data or code.

The Embercantor is a seated, then standing, choirmaster of fused Cutstone masonry and Ashwood ember-wood — a furnace for a chest, stained-glass "wings" that are actually nave shutters, not a flying creature. Calamity-huge *in body and presence*, but **the camera stays calm**: no zoom, no punch-in, no freeze, no default shake. The arena is built so the boss and the player stay on screen at `Camera2D.zoom = (1, 1)`.

**Sources:** `scripts/camera/camera_rig.gd`, `scripts/autoload/settings.gd`, `data/cards.json`, `data/enemies.json`, `scripts/entities/player.gd`, `scripts/entities/enemy.gd`. Related: `ENEMY_ROSTER.md` (Glasschoir is a shard of this nave), `BIOMES_WORLDGEN.md` (reserved structure), `CARD_BALANCE.md` (cue windows, Red Hour execute), `CHARACTER_CREATOR.md` (world tier is fixed; character difficulty is separate).

All timings are at **60 fps**. HP and damage are **settled-tier / Standard** and marked **(proposal)** unless noted.

Open questions that matter here:

- **World tier** is frozen at creation. Multiply HP / damage with live `WorldSettings.tier_hp_mult` / `tier_damage_mult` (and poise with the proposal in `BIOMES_WORLDGEN.md` §6). Do not retune this file per character.
- **Character difficulty** multiplies incoming damage only (Hard 1.35×, Relentless 1.70×, from `CHARACTER_CREATOR.md` §6.2). A Relentless character in a Riven world can take ~2.7× a Standard / Settled slam (1.70 × 1.60 live). Warn on world select; do not silently cap unless the user asks.
- **Hand size is live 5**, decks 1–100. The 3 s Exposed Heart window is long enough to cash a saved Red Hour if it is in the deck. Origin decks all include at least some ways to build Ignite except Pale Warden / Oathbound — those two lean on Guard Breaker and Glass Bind instead, so the Exposed Heart execute (which waives the 2-stack requirement for 3 s) is especially important for them.
- **House raids** do not apply inside the sealed arena (also a guardrail in `WORLD_CREATION.md`).

---

## 1. Role in the slice

One world, one boss. The Embercantor sits in a reserved nave on the **+X side of spawn**, in the first Cutstone band (or the first band that can fit a 32-tile flat floor — if the first Cutstone band is too narrow, the next one). The location is deterministic from the world's `generation_seed`.

Beating it is the vertical-slice clear. Rewards stay in this world (chest in the nave + a unique card unlock on the character). Travel to a new seed keeps inventory already (`main.new_world`); the unlock should travel with the character file once that exists.

---

## 2. Stats (proposal, settled / Standard)

| | Value | vs live cards / player |
|--|--------|------------------------|
| HP | **540** | 9 un-cued Red Hours (30), 54 Cinder Snaps, ~13.5 full light strings. A skilled player at ~30–40 dps (parry sustain + spells) fights **~90–150 s**. |
| Poise | **80** | One parry strips 48 (60% of max, same rule as `enemy.on_parried`). Does not stagger on one parry. Two parries, a parry + heavy (18) + another hit, two un-cued **Guard Breakers** (40+40), or a cued Guard Breaker (65) plus a parry, stagger for 0.9 s (live stagger time). |
| Speed | 18 (phase 1, almost a walk) / 28 (phase 2) / 22 (phase 3, heavier) | Must not outrun the camera or the player (`RUN_SPEED` 150). |
| Facing | Toward the player, snapped, no rapid flip-flops (min 0.4 s between facing changes). | Motion comfort. |
| Hurtbox | 48×80 px placeholder (3×5 tiles). Feet on the floor at all times. | Fits the 360 px view with 80 px of headroom. |
| Colour / glow | Body `#3a2a2c`, masonry `#8a8173`, furnace `#ff7a2f`, glass `#e8d6ff` | |

Phase gates: **Phase 1** 540–324 HP (100–60%), **Phase 2** 324–162 (60–30%), **Phase 3** 162–0 (30–0%). Red Hour's live `execute_ratio` 0.35 is **189 HP** — just inside phase 3, if 2+ Ignite stacks are up. That is the intended payoff, not a secret.

Ignite works as on any enemy (2 HP/s per stack, 4 s, max 5). At 5 stacks that is 10 HP/s, a useful burn but not a skip (~54 s to kill on burn alone). Leave it on.

---

## 3. Camera — a hard constraint

Copied from the live `CameraRig` / `Settings` and tightened for a large body:

- `zoom` stays `(1, 1)`. No punch-in on phase change, no "big boss" pull-back.
- `Settings.camera_shake` stays **0** by default. **Do not call `add_shake`** on slams, landings, or transitions. Hit feedback is the live hitstop (0.05–0.08 s) plus a colour flash on the boss, not the camera.
- Follow speed stays `Settings.camera_follow_speed` **2.4**. Look-ahead stays 40 px with `LOOK_BLEND` 0.9. Vertical dead zone 28 px while airborne.
- When the nave seals, set camera limits to the **arena bounds** (32 tiles × 16 px = 512 px wide, plus 64 px margins so a 640 px view can show the whole floor when centred). The Embercantor never walks so far that it leaves the frame.
- Phase transitions shift `CanvasModulate` (already used for cave dark) slowly over **1.5 s**. No cut, no strobe, no bloom spike. `Settings.screen_flash` stays off unless the player has turned it on.
- The boss does not leap, fly, or burrow. Stained-glass shutters open in place.

---

## 4. Arena layout (proposal)

All units in **tiles** (`World.TILE` is 16 today). If the art atlas later moves to 32 px, keep the tile counts.

```
|<---------------  32 tiles clear floor  --------------->|
|  gate   plat@1/4          nave             plat@3/4  gate
|  [=]    [--] @ height 4                     [--]     [=]
|  wall   3 tiles wide                      3 tiles    wall
|         2 tiles deep                      wide
|
|  Floor: cutstone, flat, no pits, no spikes.
|  Clear height: 12 tiles. Ceiling of cutstone (stops infinite juggle cheese
|  if a later double-jump lands; today the player has one jump).
|  Back wall: darker backwall stone, still nave silhouette, slow parallax only.
```

- **Width 32 / height 12 clear.** A 640×360 view shows the entire floor when the camera is centred, with ~4 tiles of side margin. Player and boss are always visible without zoom.
- **Flat floor.** Low attacks (`cinder_aisle`, `kneel_sweep`, `collapsing_nave`) must be jumpable from any standing position. No hidden pits.
- **Two platforms** at x = 8 and x = 24, top at +4 tiles, 3×2 cutstone. Used to land a jump-dodge and to place a Rime Wall ledge (`rime_wall` height 3, freeze 1.6 s). They must not hide glyphs.
- **Gates** at both ends: cutstone, 4 tiles high, close when the player walks past x = 3 and the fight arms. Reopen on victory or on player death (the player already respawns at `spawn_point` after 1.2 s — send them to the nave threshold, not the world spawn, once a per-world bed exists; until then, world spawn is acceptable and the gates reset).
- **No falling void.** World bounds already exist; the nave is a closed box.
- **Reserved placement:** flatten 32 tiles of surface, carve 12 tiles of air, write a nave of cutstone. Do this in WorldGen after `_decorate`, from the `generation_seed`, so the same seed + settings always produce the same nave. It counts as a structure (see `WORLD_CREATION.md` structure frequency: the *boss nave is mandatory* and does not scale down on Harsh or Scarce).
- **Quiet radius:** no regular enemy spawns inside 20 tiles of the nave door (stronger than the live spawn-valley rule of ±6).

---

## 5. Phases and attacks

Glyph language is the same as `ENEMY_ROSTER.md` (diamond = parry, down-chevron + floor line = jump, side-chevron = dodge, white pulse = delay). One intended answer per attack.

Between attacks, a **1.0–1.4 s** idle (proposal). Super-armour during windup / hold / active, as live. Recovery is the punish window.

### Phase 1 — Processional (100–60%, 540–324 HP)

The Embercantor stays seated on a stone dais in the centre, pivoting in place (no chase). This is the readable teaching phase.

| Id | Dmg | Windup | Delay | Active | Recovery | Low | Answer | Tell |
|----|-----|--------|-------|--------|----------|-----|--------|------|
| `staff_downbeat` | 16 | 0.667 s / **40 f** | none | 0.133 s / **8 f** | 0.70 s / **42 f** | no | **Parry** | Staff rises, a large diamond crest over the crown. At **frame 20** of windup a conductor glyph (a small gold bar) pulses once. |
| `cinder_aisle` | 12 | 0.60 s / **36 f** | none | 0.30 s / **18 f** (wave travels the floor) | 0.60 s / **36 f** | yes | **Jump** | Drops the staff butt; ember line crawls outward both ways + down-chevron. |
| `choir_reach` | 14 | 0.50 s / **30 f** | 40% → 0.333 s / **20 f** | 0.133 s / **8 f** | 0.70 s / **42 f** | no | **Dodge** | One shutter-wing extends, side-chevron; delayed version holds with a white pulse. Early parry whiffs. |

Weights (proposal): downbeat 0.40, aisle 0.30, reach 0.30.

**Card-cue moment (downbeat):** the gold bar at f20 is a *hint*, not a forced cue. If the player lands a spell cue whose *resolve* (end of `cast_time` 0.45 s / 27 f) falls within **±6 f of active start**, they get a **Downbeat Cue**: +20 poise damage to the boss and +1 Charge. Missed or unused casts still behave as live (base effect, no bonus). Do not auto-succeed the card's own cue window unless `Settings.assist_auto_cue` is on — this is a second, boss-side window. Telegraph it in the HUD with the same gold bar colour `#ffe08a` already used for card cues.

### Phase 2 — Glass Oratory (60–30%, 324–162 HP)

**Transition (90 f / 1.5 s):** the seated body stands; two stained-glass **shutters** rise as solid columns at the 1/4 and 3/4 marks, 2 tiles wide, 6 tiles tall, on top of (or replacing) the platforms' inner edge. Super-armour, **0 damage**, slow `CanvasModulate` warm-up. The player can heal attention and walk. No roar-shake, no zoom.

The Embercantor now walks slowly (speed 28) but stays inside a 20-tile centre band so it cannot pin the player to a gate.

| Id | Dmg | Windup | Delay | Active | Recovery | Low | Answer | Tell |
|----|-----|--------|-------|--------|----------|-----|--------|------|
| `staff_downbeat` | 16 | 0.567 s / **34 f** | none | 8 f | 36 f | no | **Parry** | Same as phase 1, slightly faster. Downbeat Cue still applies. |
| `pane_shatter` | 14 | 0.70 s / **42 f** | none | 0.20 s / **12 f** | 0.80 s / **48 f** | no | **Dodge** | One shutter rings and cracks; a side-chevron points inward. Shards travel mid-height from that column only. The other shutter stays as cover. |
| `kneel_sweep` | 16 | 0.80 s / **48 f** | none | 0.20 s / **12 f** | 0.90 s / **54 f** | yes | **Jump** | The whole body kneels (huge silhouette change), floor line across the nave, down-chevron. |

Weights: downbeat 0.30, shatter 0.35, kneel 0.35.

After a `pane_shatter`, that shutter is gone for **8 s**, then reforms (readable rebuild, 1 s). Never shatter both at once. The remaining column is a safe pocket, not a trap.

### Phase 3 — Open Furnace (30–0%, 162–0 HP)

**Transition (90 f / 1.5 s):** the chest furnace opens. A **standing cone** of ember light appears in a 4-tile wedge in front of the boss (not a screen overlay). Standing in the cone applies **1 Ignite stack per 1.5 s**. Walking around the boss is always possible — the cone does not wrap. Slow colour shift to a deeper ember, no bloom pulse, no shake.

The heart is visually exposed from here on (a bright, steady core — not flickering). Because 162 ≤ 35% of 540, **Red Hour's live execute already works** if the target has 2+ Ignite stacks. The cone helps the player get those stacks without burning their whole deck on Cinder Snap.

**One-time Exposed Heart window:** the first time phase 3 begins, the core flares steady white-gold for **3.0 s / 180 f**. During this window only, Red Hour executes **even with 0 Ignite stacks** if HP is still ≤35%. After 3 s, the live rule returns (need 2 stacks). This is the card-cue / payoff moment for players who saved the 4-cost. A soft HUD line, not a popup every time: "THE HEART IS OPEN" on the first fight only (tips-once, 10 s, matches the meadow tip rule the user already likes — if that system is not in this repo, a single 3 s banner is enough).

| Id | Dmg | Windup | Delay | Active | Recovery | Low | Answer | Tell |
|----|-----|--------|-------|--------|----------|-----|--------|------|
| `furnace_exhale` | 18 + Ignite 1 | 0.60 s / **36 f** | none | 0.20 s / **12 f** | 1.00 s / **60 f** | no | **Parry** | Furnace gulps, diamond crest, then a mid cone. Long recovery is the Red Hour / string punish. |
| `collapsing_nave` | 14 | 0.667 s / **40 f** | none | 0.33 s / **20 f** | 0.70 s / **42 f** | yes | **Jump** | Both arms drop; ember lines run from the centre to both gates + down-chevrons. |
| `staff_downbeat` | 16 | 34 f | none | 8 f | 36 f | no | **Parry** | Still present so the Downbeat Cue remains a habit. Weight is lower. |

Weights: exhale 0.45, collapsing 0.35, downbeat 0.20.

No summoned adds in the slice (a Glasschoir mid-fight would muddy reads and the nearby cap). If a later tier wants adds, they appear only on `riven`, one at a time, after a 1 s raise tell, and they use live Glasschoir attacks.

No enrage timer in the slice. If a later pass adds one, telegraph it with a slow colour change, not a shake or a sudden speed snap.

---

## 6. Rewards (proposal)

On death, collapse into cold masonry and a dim core (no gore, same tone as Cinderhide's ash). The gates open. A chest (plank + cutstone, 2×2) appears on the dais.

| Reward | Amount | Notes |
|--------|--------|--------|
| `ash_coin` | 15–25 | Live currency; no spend sink yet, still drop it. |
| `ember_ore` | 3–6 | Mining conveniences, not a unique skip. |
| `cutstone` | 8–12 | House / nave souvenir. |
| Unique card **Downbeat** (`downbeat`) | 1 copy added to the *character* deck if there is room under `max_copies` and the deck-size cap; otherwise placed in the chest | See `CARD_BALANCE.md`. Not in the 8-card starter. New kind `tempo_slam` needs a `Spells` branch; until then it can ship as a 16-damage front rectangle with a cue Charge refund. |
| Nave remains | Permanent | The shutters and dais stay as a player-usable hall (a second house-like room). Not raided (arena is sealed from the raid system). |

Loot quality still follows **world tier only** (`CHARACTER_CREATOR.md` §6): `wild` / `riven` may bump the coin and ore ranges 25% / 50%, but they do not add a second unique card. Character difficulty never changes this table.

---

## 7. Art brief (Squid)

- **Body:** a 5-tile-tall choirmaster idol, seated in phase 1, standing in 2–3. Lower half is Cutstone brick courses (use the same 4 px brick language as tile id 4). Upper half is charred timber ribs around an ember furnace. Head is a cracked mitre, not a human face.
- **Shutters / "wings":** stained-glass nave doors attached at the shoulders. They are architecture, not flapping wings. Open and close in slow arcs (≤90° per second).
- **Tells:** diamond crest, floor lines, side chevrons, and the gold downbeat bar must read at 16 px tiles and in cave-dark (`CanvasModulate` down to ~0.28). Shape first, colour second.
- **Heart:** a single steady core, not a strobing light. During the 3 s Exposed Heart window it shifts to white-gold and holds, then eases back.
- **Death:** light goes out, the timber slumps, bricks settle. A small, still core remains on the dais as a chest marker.
- **Scale vs camera:** designed to sit in a 640×360 view with both feet on the 32-tile floor. No "taller than the screen" moments, no requested zoom.
- **Sound notes for Beans (not this file's owner):** staff downbeat is a low, short wood-and-bell hit, not a scream. Phase transitions are a slow choir swell, not a jump-scare sting. Cue the gold bar with a soft tick the player can hear without flinching.

---

## 8. Implementation notes for Fern

- Prefer a `Boss` scene or an `Enemy` kind with a phase table rather than hard-coding another Cinderhide. Reuse `start_attack`, `on_parried`, Ignite, and drop spawning.
- Camera limit override is a new hook on `CameraRig.set_world_limits` (arena rect while sealed).
- Downbeat Cue is a small check in attack-active vs the player's current or just-resolved cast. Do not change global `cue_window` (0.07 s live).
- WorldGen: a reserved structure function `_embercantor_nave(seed)` called from `generate()`, after `_decorate` and before `_make_spawn` (so the spawn valley still wins if they ever overlap, which they should not — nave is +X of mid).
- Smoke tests later: entering the nave seals gates; dying reopens; a forced `staff_downbeat` can be parried; camera zoom never leaves 1.

---

## 9. Conflicts with live data and code

1. No boss type, no phase machine, no arena, no reserved structures in `WorldGen`. `main.gd` only maintains three Cinderhides.
2. `CameraRig` has world limits but no arena-limit mode and must not gain default shake on slams.
3. Card **Downbeat** and the Downbeat Cue are new. `data/cards.json` has no such id. Rewards cannot be wired until a chest / character-deck unlock exists (no chest entity today, only tile drops).
4. Player death respawns at `spawn_point` (world mid) after 1.2 s, inventory kept. The nave will feel far if that hook is not added.
5. Tile size 16 px vs 32 px art target: arena is specified in tiles so it survives either.

