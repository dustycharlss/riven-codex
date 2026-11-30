# Boss 01 — The Embercantor

> **Live sync (2026-11-29, pass 2 / e672b49).** The Embercantor fight, fixed-camera nave, and `ArenaSpec` are live. Arena numbers in §3–§4 match `data/enemies.json` → `embercantor.arena` and switch with `World.TILE` (still 16 in `world.gd`; 32 px is ready in data). The **Downbeat** reward card is fully specified in §6.1 and `CARD_BALANCE.md`; it is still not in `data/cards.json` (`NaveArena._on_won` waits on it).


Vertical-slice world boss. Working title: **The Embercantor**. Id: `embercantor`. Fern implements; this file does not change any existing data or code.

The Embercantor is a seated, then standing, choirmaster of fused Cutstone masonry and Ashwood ember-wood — a furnace for a chest, stained-glass "wings" that are actually nave shutters, not a flying creature. Calamity-huge *in body and presence*, but **the camera stays calm**: no zoom, no punch-in, no freeze, no default shake. The arena is built so the boss and the player stay on screen at `Camera2D.zoom = (1, 1)`.

**Sources:** `scripts/systems/arena_spec.gd`, `scripts/systems/nave_arena.gd`, `scripts/systems/world_gen.gd` (`GEN_VERSION` 4, `_place_nave`), `scripts/entities/boss.gd`, `scripts/camera/camera_rig.gd`, `data/enemies.json` (`embercantor.arena`), `data/cards.json`. Related: `CARD_BALANCE.md`, `ENEMY_ROSTER.md`, `HOUSE_RAIDS.md` (no raid while the nave is sealed).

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

## 3. Camera — a hard constraint (live)

The nave is sized so the **entire footprint fits one 640×360 screen**. While the fight is sealed, the camera is **fixed**: `NaveArena.seal()` calls `camera.lock_to(framing_point())`. No follow, no look-ahead, no zoom, no punch-in, no freeze, no default shake.

- `zoom` stays `(1, 1)`.
- `Settings.camera_shake` stays **0** by default. **Do not call `add_shake`** on slams, landings, or transitions. Hit feedback is the live hitstop (0.05–0.08 s) plus a colour flash on the boss, not the camera.
- **Floor at screen y 304** of 360 (`embercantor.arena.floor_screen_y`, live). That parks jump-dodge tells and floor lines *above* the five-card hand. `framing_point()` is `center_x, floor_y * TILE - (304 - 180)`, so this is tile-size agnostic.
- Outside the nave, `CameraRig` still uses follow speed 2.4, 40 px look-ahead, and a 28 px vertical dead zone. Those rules do not apply once the camera is locked.
- Phase transitions shift `CanvasModulate` slowly over **~1.5 s** (`NaveArena.phase_tint`, live). No cut, no strobe, no bloom spike. `Settings.screen_flash` stays off unless the player has turned it on.
- The boss does not leap, fly, or burrow. The movement band is **20 tiles at 16 px, 10 tiles at 32 px** (`band_tiles` in the per-size table, live `boss.band_px = band_tiles * World.TILE`), centred on the nave, so it cannot pin the player to a gate.
- Stained-glass shutters open in place.

---

## 4. Arena layout (live numbers)

The nave is specified **in tiles**, and the tile counts **change with `World.TILE`**. Live data is `data/enemies.json` → `embercantor.arena.by_tile_px`, read by `ArenaSpec.for_tile(World.TILE)` and used by `_place_nave` / `NaveArena`. `World.TILE` is **16** today; when the project switches to the 32 px atlas, the 32 px row is used automatically. Do not keep a single 32-tile interior at 32 px — that footprint would be 1088 px wide and would force a zoom, which is forbidden.

Viewport is **640×360**. The whole nave (interior + 2 wall columns + floor row + ceiling row) must satisfy `ArenaSpec.fits_one_screen`.

| | **16 px tiles** (live default) | **32 px tiles** |
|--|-------------------------------|-----------------|
| Interior (clear floor × clear height) | **32 × 12** | **18 × 9** |
| With walls (inner + 2, clear + floor + ceiling) | **34 × 14** = **544 × 224 px** | **20 × 11** = **640 × 352 px** |
| Floor on screen | y **304** of 360 | y **304** of 360 |
| Movement band (`band_tiles`) | **20** tiles (320 px) | **10** tiles (320 px) |
| Platforms `platform_x`, width, top | 8 and 24, w 3, top 4 | 4 and 11, w 3, top 3 |
| Gates `gate_h` | 4 | 3 |
| Shutter columns `column_x`, w, h | 8 and 24, w 2, h 6 | 4 and 12, w 2, h 5 |

```
16 px:  |<------- 32 tile interior ------->|     footprint 34 x 14 tiles
         wall  platforms        platforms  wall     = 544 x 224 px
32 px:  |<---- 18 tile interior ---->|            footprint 20 x 11 tiles
         wall  plat          plat   wall           = 640 x 352 px  (8 px shy of 360)
Floor is a flat cutstone row. Ceiling is cutstone. No pits, no spikes, no void.
```

- **Fixed camera, one screen.** At 16 px the 544 px-wide nave sits inside 640 with 48 px of side margin. At 32 px the 640 px footprint is exactly the view width and 352 of 360 tall — 8 px remain under the floor for the card hand, which is why the floor is pinned at screen y 304.
- **Flat floor.** Low attacks (`cinder_aisle`, `kneel_sweep`, `collapsing_nave`) must be jumpable from any standing position.
- **Two platforms** use the per-size `platform_*` values above (cutstone). They are for jump-dodge landings and a Rime Wall ledge, and must not hide glyphs.
- **Gates** at both ends close when the player walks well inside the interior (`NaveArena` uses a 3-tile inset) and reopen on victory or player death. On death the boss resets and the camera unlocks (live). Prefer respawning at the nave threshold once the house bed / spawn hook is used; world spawn is the current fallback.
- **Reserved placement (live):** `_place_nave` runs after `_decorate`, +X of spawn, prefers Cutstone, always placed, never scaled by structure density (`GEN_VERSION` 4).
- **Quiet radius (live):** no regular enemy spawns inside 20 tiles of the nave door (`main.gd`).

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

**Transition (90 f / 1.5 s):** the seated body stands; two stained-glass **shutters** rise as solid columns at the per-size `column_x` (16 px: 8 and 24, 2×6; 32 px: 4 and 12, 2×5), on top of (or replacing) the platforms' inner edge. Super-armour, **0 damage**, slow `CanvasModulate` warm-up. The player can heal attention and walk. No roar-shake, no zoom.

The Embercantor now walks slowly (speed 28) but stays inside the **movement band** (20 tiles at 16 px, 10 at 32 px) so it cannot pin the player to a gate.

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
| Unique card **Downbeat** (`downbeat`) | 1 copy into the character **collection**, and into the deck if `deck.size() < 100`; otherwise into the nave chest | Full spec in §6.1. Not in any starter. Still missing from `data/cards.json`. |
| Nave remains | Permanent | The shutters and dais stay as a player-usable hall (a second house-like room). Not raided (arena is sealed from the raid system). |

Loot quality still follows **world tier only** (`CHARACTER_CREATOR.md` §6): `wild` / `riven` may bump the coin and ore ranges 25% / 50%, but they do not add a second unique card. Character difficulty never changes this table.

---

## 6.1 The Downbeat reward card (proposal)

Full card spec, also in `CARD_BALANCE.md` §2 and `docs/design/cards.proposed.json`. Not live. `NaveArena._on_won` already has the hook (`collection.has("downbeat")`) and then `pass`es.

This is a **player card**. Its cue uses the ordinary spell-cue window (`cue_time` 0.28 s / 17 f, `cue_window` ±0.07 s / ±4 f, resolve at `cast_time` 0.45 s / 27 f). That is separate from the boss-side **Downbeat Cue** in §5 (a spell *resolve* within ±6 f of `staff_downbeat` active start, which already grants +20 poise and +1 Charge on the boss). Landing both in one cast is allowed and is the intended “I learned the fight” flourish.

| Field | Value | Why these numbers |
|-------|--------|-------------------|
| `id` | `downbeat` | |
| Name | Downbeat | |
| `tag` | Choir | Souvenir tag, not a new class. HUD already prints tags as text. |
| `element` | `arcane` | Live chip frame `frame_arcane.png`. Ceremonial gold, not fire — it must not pretend to be an Ignite card. |
| `cost` | **2** | Same pip as Flare Thrust, Rift Step, Glass Bind, Guard Breaker, Vein Draw. |
| `kind` | `tempo_slam` | New `Spells` branch. **Do not** reuse `lunge_burst` (that detonates Ignite) or `armored_heavy` (that is Guard Breaker’s identity). |
| `damage` | **16** | Equal to the live melee heavy (16), just under Guard Breaker (18) and a cued Cinder Snap (14) is smaller. Un-cued Red Hour stays the 4-cost nuke at 30. |
| `poise` | **20** | A quarter of the Embercantor’s 80, two-thirds of a Cinderhide’s 30. Does **not** one-shot-stagger a Cinderhide (needs 30) or a Keywarden (50). Guard Breaker (40 / 65 cued) remains the poise specialist. |
| `cue_refund` | **1** | Cued, net cost is 1 — the same cue language as Flare Thrust and Slip Cut, and the same +1 Charge the boss’s Downbeat Cue already taught. |
| Cue window | live `0.28 ± 0.07` s | No special window on the card itself. |
| Hitbox | `_front_rect` **32 × 28** | Mid slam, no launch, no Ignite, no root, no heal. |
| `color` | `#ffe08a` | The gold bar already used for card cues and the boss hint. |

On victory: add `"downbeat"` to `character.collection`. If `character.deck.size() < rules.deck_max` (100), also append one copy to the deck (`max_copies` is 0, so no copy cap). If the deck is already 100, put the copy in the nave chest (or the house chest if the nave has no chest entity yet). Never silently eat the reward.

Paste-ready entry (same object as in `cards.proposed.json`):

```json
"downbeat": {
  "name": "Downbeat",
  "tag": "Choir",
  "element": "arcane",
  "cost": 2,
  "kind": "tempo_slam",
  "damage": 16,
  "poise": 20,
  "cue_refund": 1,
  "color": "#ffe08a",
  "desc": "A staff-fall slam. Heavy poise damage.",
  "cue": "Refund 1 Charge",
  "unlock": "embercantor"
}
```

Fallback until `tempo_slam` is written: a 32×28 front-rectangle hit, 16 damage, 20 poise, no launch, cue refunds 1 Charge. Squid still needs `assets/cards/chips/chip_downbeat.png`; the frame can reuse `frame_arcane.png`. Beans can reuse `spell_arcane_*` for the cast until a dedicated `spell_downbeat_*` exists.

---

## 7. Art brief (Squid)

- **Body:** a 5-tile-tall choirmaster idol, seated in phase 1, standing in 2–3. Lower half is Cutstone brick courses (use the same 4 px brick language as tile id 4). Upper half is charred timber ribs around an ember furnace. Head is a cracked mitre, not a human face.
- **Shutters / "wings":** stained-glass nave doors attached at the shoulders. They are architecture, not flapping wings. Open and close in slow arcs (≤90° per second).
- **Tells:** diamond crest, floor lines, side chevrons, and the gold downbeat bar must read at 16 px tiles and in cave-dark (`CanvasModulate` down to ~0.28). Shape first, colour second.
- **Heart:** a single steady core, not a strobing light. During the 3 s Exposed Heart window it shifts to white-gold and holds, then eases back.
- **Death:** light goes out, the timber slumps, bricks settle. A small, still core remains on the dais as a chest marker.
- **Scale vs camera:** designed to sit in a 640×360 view with both feet on the floor of the per-size nave (32-tile interior at 16 px, 18-tile at 32 px). No "taller than the screen" moments, no requested zoom.
- **Sound notes for Beans (not this file's owner):** staff downbeat is a low, short wood-and-bell hit, not a scream. Phase transitions are a slow choir swell, not a jump-scare sting. Cue the gold bar with a soft tick the player can hear without flinching.

---

## 8. Implementation notes for Fern

Pass 2 already has `Boss`, `NaveArena`, `ArenaSpec`, `_place_nave`, the Downbeat Cue (`±6` frames, live), and the fixed camera lock. Remaining:

- Merge the `downbeat` card into `data/cards.json`, add a `tempo_slam` branch, and finish `NaveArena._on_won` so the collection / deck / chest reward actually lands.
- Keep using `lock_to(framing_point())` while sealed; do not go back to a follow-camera with limits.
- Smoke already worth keeping: entering the nave seals gates; dying reopens and resets the boss; zoom stays 1; `fits_one_screen` is true for 16 and 32.

---

## 9. Conflicts with live data and code

1. The fight, nave, and Downbeat Cue are live. The **Downbeat card** is not: `data/cards.json` has no `downbeat` id, there is no `tempo_slam` branch, and `_on_won` still `pass`es on the collection hook. Boss *item* drops (`ash_coin` 15–25, `ember_ore` 3–6, `cutstone` 8–12) do fire from `Boss._die`.
2. `World.TILE` is still 16. The 32 px row is in data and must be the one used when `TILE` flips; do not keep the 32×12 interior after that flip (it would be 1088 px wide).
3. Player death still respawns at `spawn_point` (world mid / house bed once bound) after 1.2 s. The nave threshold is the nicer fight-reset, and is not wired yet.
4. Phase-2 shutter sizes now come from `column_*` in the per-size table (5 tall at 32 px, not 6).

