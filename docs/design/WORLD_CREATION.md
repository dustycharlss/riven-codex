# World Creation Screen — Riven Codex

**Status 2026-12-04 (STEP 0 audit):** the live screen is in `scripts/frontend/frontend.gd` and `scripts/systems/world_settings.gd` (`GEN_VERSION` 7, ten Tuning steppers, Size / Preset / Tier, raid 0 = Off, per-biome density, 40 px targets, two tabs, no scroll at 640×360). A Tuning change now labels the preset **Custom**; cycling Preset applies Classic / Rich / Harsh again. The starter house and Embercantor nave are placed. Several sections below still describe earlier gaps and are kept as history.

**Left as proposals (not built in this batch, needs a design call to start):** Cinderblight (§3.10), a guaranteed Scarce ore vein, and a one-line felt-danger preview on this screen.


Terraria-style world creation. **A first version is already live** in `scripts/frontend/frontend.gd` (`_show_world`), `scripts/systems/world_settings.gd`, `scripts/systems/world_gen.gd` (`GEN_VERSION` 2, `generate_with`), and `scripts/save/saves.gd`. This document describes that implementation, then lists design gaps (guardrails, touch targets, blight, player house, raid-off, motion comfort) so the next pass extends it instead of replacing it.

Related sim rules: `BIOMES_WORLDGEN.md`. Character / difficulty split: `CHARACTER_CREATOR.md` §6. Boss nave placement: `BOSS_01.md`.

**Sources (re-read 2026-11-29, 21:10 CT):** the files above, `tests/smoke_test.gd` (WorldSettings block), `project.godot` (640×360).

Open questions now mostly settled:

- **World tier is fixed at creation** (`Settled` / `Wild` / `Riven`). Live. It does not scale to the strongest character who enters.
- **House raids happen.** Live Classic preset sets `raid_frequency` 1.0. An earlier designer default of "raids off, optional toggle" is **superseded**. `raid_frequency` 0 should mean a hard off (see §3.9 — today a 0 still schedules a very distant raid).
- Character difficulty is not chosen here. World Select / this screen should still show a one-line felt-danger preview (not live yet).
- Deck / hand size do not appear here.

---

## 1. Live boot flow

```
Frontend (character page)
  → Create a world  (this screen, already in frontend.gd)
  → Create & Play   (Session.character + Session.world_settings → main.tscn)
```

Saves already split characters and worlds (`user://characters/<uuid>.json`, `user://worlds/<slug>.json`). `--skip-menu` / `--seed=` should keep working for smoke tests (`generate(p_seed, w, h)` is a back-compat helper that still defaults width/height to **800×220** if callers pass those arguments; `WorldSettings.make` alone uses Medium **1000×260**).

---

## 2. Live UI — keep the layout, raise the touch budget

The current screen already has: name field, seed field, Dice, Size / Preset / Tier steppers, seven sliders, a downsampled still preview (generated on the Preview button and on open, not while dragging — good for motion comfort), Back, Create & Play.

At 640×360 this is the right information architecture. Gaps:

| Issue (live) | Fix (proposal) |
|--------------|----------------|
| Slider track is 120×12, rows step 22 px | Minimum **40×28** thumb, 8 px gaps, row step ≥ 32 px. Move the slider list into a `ScrollContainer` if it no longer fits. 40×40 targets match the character-creator spec. |
| Seed `LineEdit` only accepts what `is_valid_int()` likes; otherwise `hash() & 0x7fffffff` | Good. Also *show the resolved integer* under a named seed so it is shareable. String length cap 32. |
| No "felt danger" line when a character is already picked | One sentence: "Relentless in a Riven world takes ~2.7× settled/Standard slams" (1.70 incoming × 1.60 world damage, live multipliers). |
| Slider change marks the preset name stale | When a slider moves, set `content_preset` to a fourth label `"Custom"` (not live today — the name stays "Classic" after a drag). |
| Preview can hitch on Large (1600×320) | Keep "on button / on open," maybe generate a 1/4-size world for the preview, never animate a wipe, no camera, no bloom, no parallax. Already a still `TextureRect`. |
| Create & Play skips a World Select list | Fine for the prototype. A later list (Load / Delete / Rename) should highlight the new slug. |

Motion: no page-turn wipes, no shake, no zoom. Focus rings 2 px light-on-dark, not red-only. `Settings.text_scale` (if present) should scale these labels too.

---

## 3. Settings — live ranges, hooks, and remaining guardrails

Defaults below are **Classic + Medium + Settled**, which is what `WorldSettings.make(seed)` produces. They no longer match this morning's 800×220 generator (that path remains only as `generate(seed, 800, 220)`).

### 3.1 World size (live)

| Size | Tiles (w × h) (live `SIZE_PRESETS`) | Pixels at TILE=16 | Run time at 150 px/s | Screens wide (640 px) |
|------|-------------------------------------|-------------------|----------------------|------------------------|
| Small | **600 × 200** | 9600 × 3200 | ~64 s | 15 |
| Medium (default) | **1000 × 260** | 16000 × 4160 | ~107 s | 25 |
| Large | **1600 × 320** | 25600 × 5120 | ~171 s | 40 |

Hook: `WorldSettings.apply_size` → `width` / `height`. Band widths already scale on worlds narrower than 1000 (`width / 1000.0` in `_place_biomes`), with a min band of 60. Guardrails (proposal, not all live): Small still gets a player house (once stamped), **at least one** trader, the Embercantor nave, and both biomes. Do not express size in 32 px tiles — a Large world at 32 px/tile would fight the no-zoom camera.

An earlier draft used 480×180 / 800×220 / 1200×280 to preserve the morning default. **Withdrawn** in favour of the live presets. Smoke tests that call `generate(777, 400, 160)` still use explicit sizes.

### 3.2 Seed (live)

`seed_value` is an int. The UI hashes non-integers. Dice rolls `randi() % 1000000`, matching today's ad-hoc range. Reproducibility uses **per-subsystem stream seeds** (`WorldSettings.stream_seed(subsystem)` = `hash(seed_value|subsystem|GEN_VERSION)`), not a single hashed "generation_seed." Changing `ore_abundance` raises or lowers the ore *threshold* on the same noise field, so Rich worlds are supersets of Normal veins rather than a reshuffle. **Keep this.** It is better than hashing all settings into one seed.

`GEN_KEYS` (signature, not the noise seed): `seed_value`, `width`, `height`, `tier`, `ore_abundance`, `biome_size`, `cave_density`, `structure_density`, `trader_count`. Runtime-only knobs (`enemy_spawn_rate`, `raid_frequency`) are correctly excluded. `tier` is in the signature even though it does not change tiles — that is fine for identity, so a Settled and a Riven copy of the same typed seed are different *worlds* if someone duplicates them.

### 3.3 World tier (live, fixed)

Enum `SETTLED` / `WILD` / `RIVEN`. Applied at spawn / combat, not in the tile painter.

| (live) | Settled | Wild | Riven |
|--------|---------|------|-------|
| `tier_hp_mult` | 1.00 | 1.35 | **1.80** |
| `tier_damage_mult` | 1.00 | 1.25 | **1.60** |
| `tier_parry_window_mult` | 1.00 | 0.85 | 0.75 |

**(Proposal.)** Drop `tier_parry_window_mult` from world tier. The comment says "tighter parry on Hard+" but this is the *world* slider; character difficulty and `Settings.assist_wide_parry` already own that feel. World tier should scale world-side HP / damage / poise / spawn / loot only (`BIOMES_WORLDGEN.md` §6, `CHARACTER_CREATOR.md` §6.1). Assists must not change tier or loot (`Settings.gd`).

Loot quantity still follows world tier only, not character difficulty.

### 3.4 Ore abundance (live)

Range 0.0–3.0, step 0.1. Classic 1.0, Rich preset **1.8**, Harsh 0.6.

Hook: `_place_ore` threshold `clamp(0.62 + (1.0 - abundance) * 0.12, 0.35, 0.95)` and min depth stays **14** (not scaled live).

| Abundance | Threshold (live formula) |
|-----------|--------------------------|
| 0.6 Harsh | 0.668 |
| 1.0 Classic | 0.62 (morning default) |
| 1.8 Rich | 0.524 |
| 3.0 cap | 0.38 (clamped off the 0.35 floor) |

**Missing guardrails (proposal):**

- Rich does **not** grant cards, unique drops, or extra boss uniques. Progression stays in the nave, trader story stock, and play.
- Rich: trader prices **+15%**; enemy ore drops stay at the low end of their range.
- Scarce / Harsh (0.6): a **guaranteed 4-tile vein** in the first cave within 80 tiles of spawn (not live); trader still sells a small ember-ore trickle; prices **−10%**; enemy `ash_coin` uses the high end of the range.
- Tree / harvestable density currently follows `structure_density`, not this slider — that is acceptable.

### 3.5 Biome size (live)

Range 0.5–2.0, Classic 1.0, Harsh 0.75, Rich 1.0. Hook: `_place_biomes` `randi_range(140, 230) * biome_size * (width/1000 if width < 1000 else 1)`, min 60. Guardrails already in spirit: both biomes always present, min band 60. Still propose: the Embercantor nave wants a 36-tile Cutstone (or restyled) run on +X of spawn (`BIOMES_WORLDGEN.md` §2.3) — not live.

### 3.6 Cave density (live)

Range 0.0–2.0. Classic 1.0, Rich 1.2, Harsh 1.4. Hook: worm thresholds `0.06*cd`, `0.045*cd`, mouth `0.03*cd`, blob `0.38 + (1-cd)*0.25`. At 1.0 this matches this morning's generator. Guardrails still missing: do not carve bedrock / spawn / future house / trader / nave; widen 1-tile mouths to 2; if a Rich world plus dense caves would hollow the ore layer, offset the pocket rather than delete it.

### 3.7 Structures and traders (live)

`structure_density` 0.0–2.0 (Classic 1.0, Rich 1.4, Harsh 0.7) scales ruin chance (`0.25 * density`) and gap (`range / density`).

`trader_count` 0–6 (Classic **2**, Rich **3**, Harsh **1**). `_place_traders` stamps plank camps, steers clear of mid-spawn by 20 tiles, and records `structures[{type:"trader_camp"}]`.

**Gaps:** there is still **no player house** stamp (the character file already has a house binding). Camps can be 0 on a manual slider — propose a soft min of 1 unless the user explicitly sets 0, and never auto-zero in a preset (Harsh already keeps 1). The Embercantor nave is not placed. Structure density must never delete house / trader / nave once those exist.

### 3.8 Enemy spawn rate (live, runtime only)

Range 0.0–3.0, Classic 1.0, Rich 0.8, Harsh 1.5. Not in `GEN_KEYS`. Hook should be `main._maintain_enemies` interval / cap; confirm it actually reads this setting (if it still uses a hard 6 s / cap 3, wire it). Cap still **5** on screen for readability. World tier may apply a further multiplier afterwards (`BIOMES_WORLDGEN.md` §5).

### 3.9 House raids (live)

Range 0.0–3.0. Classic **1.0**, Rich 0.6, Harsh 1.6. Runtime only. `Saves.world_to_dict` sets `next_raid_in_s = 900 / max(raid_frequency, 0.01)` — so **0 is not off**, it schedules a raid in 25 hours.

**Proposal:** `raid_frequency <= 0` means disabled (no scheduler, no `next_raid_in_s`). The slider can stay; treat 0 as the off stop, label it "Off." Character difficulty then *modifies* only worlds that are above 0 (Standard = night-time telegraphed, Hard = more frequent / tougher, Relentless = weather / door-breaking — `CHARACTER_CREATOR.md` §6.2). Guardrails: never raid the nave or the trader; never start a raid during the Embercantor fight; always a 10 s readable warning (banner + a distant bell, no camera shake, no red full-screen flash). Raiders are reskins of slice enemies.

### 3.10 Cinderblight (not live)

No toggle in `WorldSettings` or the frontend. See `BIOMES_WORLDGEN.md` §8. Default **off**. Not enabled by any preset. If added, it belongs in `GEN_KEYS` because it places a crater, and it must not eat spawn, house, trader, nave, bedrock, or cutstone.

---

## 4. Live presets (`CONTENT_PRESETS`)

Named **Classic / Rich / Harsh** in code (an earlier draft said "Abundant"; **use Rich**, it is already on the stepper). Presets do not change size, seed, or tier — live comment and behaviour, keep it.

| Setting | Classic | Rich | Harsh |
|---------|---------|------|-------|
| `ore_abundance` | 1.0 | 1.8 | 0.6 |
| `biome_size` | 1.0 | 1.0 | 0.75 |
| `cave_density` | 1.0 | 1.2 | 1.4 |
| `structure_density` | 1.0 | 1.4 | 0.7 |
| `trader_count` | 2 | 3 | 1 |
| `enemy_spawn_rate` | 1.0 | 0.8 | 1.5 |
| `raid_frequency` | 1.0 | 0.6 | 1.6 |
| Cinderblight | off (n/a) | off | off |

Harsh is allowed to raise raid frequency; it does not bump the world tier. The player can still set Riven themselves.

---

## 5. Saved world JSON (live, plus small additions)

Live path: `user://worlds/<slug>.json` (slug from the world name, not a uuid). `CHARACTER_CREATOR.md` §7.1 drafted `user://saves/worlds/<uuid>.json` — **do not add a second save layer.** If the two docs disagree, follow `Saves.gd`.

Live `Saves.world_to_dict`:

```json
{
  "save_version": 1,
  "settings": { "...WorldSettings.to_dict()..." },
  "tile_diff": {"cells": [], "ids": []},
  "houses": [],
  "traders": [{"cell": [x, y], "trader": "unassigned"}],
  "raids": {"next_raid_in_s": 900.0},
  "checksum_after": "hex md5 of tiles"
}
```

`WorldSettings.to_dict()` already writes `world_name`, `seed_value`, `size_preset`, `width`, `height`, `tier`, `content_preset`, all sliders, and `gen_version`.

Atomic write is live (`<path>.tmp` → flush → rename). Load path: `generate_with(settings)` then replay `tile_diff`.

**Proposed additions** (same file, no new folder): `blight_spread` (bool, default false) and a `blight_state` object once that ships; `placements.nave_origin` / `house_cell` once those structures ship; a hard `"raids": {"enabled": false}` when frequency is 0. House tiles and raid state stay in the *world* file; the character only stores the binding.

---

## 6. Implementation notes (next pass, not a rewrite)

Fern already owns `WorldSettings`, `WorldGen.generate_with`, the frontend page, and `Saves`. Preferred follow-ups, after acceptance of the gaps above:

1. Wire `enemy_spawn_rate` (and the cap) if `_maintain_enemies` still uses constants.
2. Treat `raid_frequency <= 0` as off; add the 10 s warning when on.
3. Stamp a player house in the spawn valley; reserve the Embercantor nave.
4. Raise slider hit targets; mark preset `Custom` after a drag; show resolved seed; show felt danger.
5. Decide on `tier_parry_window_mult` (recommend removing it).
6. Optional blight toggle, default off, never in a preset.
7. Rich / Scarce economic guardrails (prices, guaranteed vein) when the trader actually buys and sells.

---

## 7. Conflicts (this doc vs live code vs sister docs)

1. This morning's design draft used sizes 480/800/1200, preset name "Abundant," a single hashed `generation_seed`, and raids off by default. Live code has 600/1000/1600, "Rich," stream seeds, and Classic raids at 1.0. **This file now follows live code** and only proposes guardrails and UX.
2. `CHARACTER_CREATOR.md` save paths (`user://saves/worlds/<uuid>`) differ from `Saves.gd` (`user://worlds/<slug>`). One layer only.
3. `generate(seed, 800, 220)` back-compat vs Medium 1000×260 — tests and `--seed=` callers must be explicit about size.
4. No blight, no player house, no nave in `WorldGen` yet.
5. `raid_frequency` 0 is not a hard off.
6. `tier_parry_window_mult` cuts across the tier / difficulty split.
7. Slider thumbs are below the 40 px touch target used by the character-creator spec.
8. Art tile size 16 vs 32 px target: keep tile counts; do not silently double `World.TILE`.

