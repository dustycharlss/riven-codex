# Biomes and World Generation — Riven Codex

> **Live sync (2026-11-29, 21:10 CT).** After this file was first drafted, Fern landed `WorldSettings`, `WorldGen.GEN_VERSION = 2`, `generate_with`, per-subsystem stream seeds, trader camps, and slider hooks. Medium is now **1000×260** (`WorldSettings.SIZE_PRESETS`); `generate(seed, 800, 220)` is only a back-compat helper. Classic places **2** traders. Ore / cave / structure math is already in code (see the live formulae in §3). This document keeps the two-biome design, readability, house / nave / blight *gaps*, and spawn tables, but defers slider ranges, presets, and the save schema to `WORLD_CREATION.md`, which now describes the live implementation. Tier multipliers below were updated to the live `WorldSettings` values (HP 1.00 / 1.35 / 1.80, damage 1.00 / 1.25 / 1.60).


Generation rules for the two vertical-slice biomes, **Ashwood** and **Cutstone**, plus seeds, world tiers, readability, houses, and traders. Slider ranges, presets, the creation UI, and the saved JSON schema live in **`WORLD_CREATION.md`** — this file is the sim side of that screen.

Fern owns the code. This document does not modify `scripts/systems/world_gen.gd` or any other existing file. Live behaviour is labelled **(live)**. New rules are **(proposal)**.

**Sources (read 2026-11-29):** `scripts/systems/world_gen.gd`, `scripts/systems/world.gd`, `scripts/systems/tileset_builder.gd`, `scripts/ui/backdrop.gd`, `scripts/main.gd`, `data/blocks.json`, `tests/smoke_test.gd`, `docs/shots/*`. `docs/ART_DIRECTION.md` and `docs/ARCHITECTURE.md` were not in the repo yet.

Open questions that matter here:

- **World tier is fixed at creation** (`Settled` / `Wild` / `Riven`), matching `CHARACTER_CREATOR.md` §6.1 and live `WorldSettings`. It does **not** scale to the strongest character who enters.
- **House raids happen.** Live Classic sets `raid_frequency` 1.0. Character difficulty then modifies raid pressure. `raid_frequency <= 0` should be a hard off (today a 0 still schedules a very distant raid — `WORLD_CREATION.md` §3.9). Raid *state* lives in the world file; the character only stores a house binding.
- **Deck / hand size** does not change generation. Traders may later sell cards; their stock is not rolled from ore abundance (see guardrails).

---

## 1. Live baseline (do not forget this)

`WorldGen.generate(seed, w=800, h=220)` is deterministic: same seed + `GEN_VERSION` (currently **2**) ⇒ identical `tiles` (asserted by `tests/smoke_test.gd` on seeds 777 / 778). `checksum()` is MD5 of the tile buffer.

| Constant | Live value | Meaning |
|----------|------------|---------|
| Default size | Morning helper `generate(seed, 800, 220)` still exists. Live Medium is **1000 × 260** (`WorldSettings`). Small 600×200, Large 1600×320. `World.TILE` is **16 px**. |
| Biomes | `ASHWOOD = 0`, `CUTSTONE = 1` | `BIOME_NAMES = ["Ashwood", "Cutstone"]`. Both always present (smoke test). |
| Band width | `randi_range(140, 230) * biome_size * (width/1000 if width<1000 else 1)`, min 60 **(live)** | Alternating bands, starting biome random. Both always present. |
| Surface base | `height * 0.32` ± 22 (4-octave noise, freq 0.006) | ~70 on Medium. Clamped to `[20, height-60]`. |
| Ashwood detail | + 2-octave noise × 3 (freq 0.05) | Soft, irregular hills. |
| Cutstone terrace | `round(hgt / 3) * 3` | Ruined streets in 3-tile steps. Seams of a band are *not* smoothed if `_is_inside_band` (4 tiles of the same biome on both sides); edges *are* smoothed with a 7-column average. |
| Dirt depth | 4 + `(noise+1)*2` → **4–8** | Ashwood: surface `ash_grass`, 1 tile `ash_soil`, then `dirt`, then `stone`. Cutstone: surface `cutstone`, 1 extra `cutstone`, then `dirt`, then `stone`. |
| Caves | See §3 | Worms, surface mouths, deep blobs. Never carve the top 3 tiles of a column (`depth < 3`). |
| Ember ore | In `stone` only, `depth > 14`, threshold `clamp(0.62 + (1 - ore_abundance)*0.12, 0.35, 0.95)`, freq 0.12 **(live)** | Single-cell pockets. No other ore exists. Classic abundance 1.0 ⇒ 0.62. |
| Ashwood decor | Burnt trees, height 4–8, canopy r=1–2, every **6–13** tiles on flat ground (`±1` surface) | `trunk` (non-solid, flammable, drops `wood`), `leaves` (non-solid, flammable, no drop). |
| Cutstone decor | 25% ruin hall (7–11 wide, 4–6 high, 70% roof), else a pillar 2–6 tall; spacing 14–24 / 8–18 | `cutstone`. |
| Bedrock | Last **2–4** rows | `hardness: -1`, unbreakable. |
| Spawn | Column `width/2`, flatten `±6` tiles, clear 12 tiles of air, write 3 tiles of dirt + a surface cap, `spawn_cell = (cx, s-2)` | Quiet: `_maintain_enemies` will not spawn if the player is within **6** tiles of spawn. |
| Streaming | Chunk 32×32 tiles, load radius (2,2), unload (4,3), max 3 loads/frame | Unrelated to gen, but the player can walk into uncarved chunks at the edge. |
| Enemies | Always `cinderhide`, cap **3** within 600 px, respawn every **6 s**, 22–32 tiles away | No biome table yet. Wire `enemy_spawn_rate` if it is still a constant. |

`main.new_world(seed)` keeps inventory, calls `player.setup()` (which **resets the deck** to `GameData.starter_deck`), and prints seed / size / gen time / checksum. Travel is a seed change, not a saved world file. `CHARACTER_CREATOR.md` already plans `user://saves/worlds/<uuid>.json`.

**Ice is not a biome.** Tile id 9 is the Rime Wall spell (`set_temp_tile`). `docs/shots/ice.png` is that ledge, in Ashwood.

**Tile vs art size:** gen is in tiles. Today's atlas is 16 px. The art target is 32 px tiles / 48–64 px heroes. Keep tile counts stable; do not silently double `TILE` (a Medium world would become 40 screens wide and would fight the no-zoom camera rule). Prefer authoring at 32 and displaying at 16, or a later dedicated pass.

---

## 2. The two slice biomes

### 2.1 Ashwood

Burnt mixed woodland under a violet-to-ember dusk (`backdrop.gd`: sky `#1c1430` → `#b0533a`, burnt hills, far ruin silhouettes). Surface is `ash_grass` (`#4f5a3a`) over `ash_soil` / `dirt`. Trees are already dead (charred trunks, ragged rust canopy). Mood: Calamity-dark forest, residual fire, not a bright autumn.

**Harvestables (live + proposal):**

| Thing | Live | Proposal |
|-------|------|----------|
| Wood | Burnt trees, 6–13 apart, `trunk` hardness 0.4 | Abundance slider scales spacing (see `WORLD_CREATION.md`). Never remove all trees from a 40-tile window. |
| Ember ore | Depth >14 in stone | Same, plus a **guaranteed** pocket in the first cave mouth west or east of spawn when abundance is Scarce (so a Scarce world is still completable). |
| Ash bloom | — | Optional surface plant every 18–28 tiles, hardness 0.1, drops `ash_bloom` (new item). Skip until a use exists. |

**Enemies (proposal, settled):** Cinderhide 0.60, Pitchurn 0.40 on the surface; 50/50 in caves. See `ENEMY_ROSTER.md`.

**Readability:** grey-green grass lip already contrasts the dusk sky. Enemy glows (`#ff7a2f`) must sit on the dark hide, not on orange leaves. Do not paint new canopy in a mid-ember that camouflages a Pitchurn glob.

### 2.2 Cutstone

Terraced ruined streets. Surface and shallow fill are `cutstone` brick (`#8a8173`, 4 px courses in the atlas). Far backdrop already shows "bell tower" caps — lean into a fallen city, not a cave biome. Mood: dark masonry, gold-lock highlights on Keywardens, stained glass on moths and the Embercantor.

**Harvestables:**

| Thing | Live | Proposal |
|-------|------|----------|
| Cutstone | Mine the surface and ruins, hardness 0.8, drops `cutstone` | Structure frequency scales ruin halls; surface cutstone itself is not thinned (it *is* the ground). |
| Ember ore | Same rule, in the stone under the dirt band | A later `ward_ore` / pale ore is *not* in the slice. Do not add a second ore until a recipe needs it. |
| Scrap piles | — | Optional 1×1 `cutstone`+glow deco in halls, drop `ash_coin` 0–1. Skip until traders buy it. |

**Enemies (proposal, settled):** Glasschoir 0.45, Keywarden 0.40, Cinderhide 0.15 (seam wanderers). Caves: Glasschoir 0.70, Keywarden 0.30 in blob caverns only (Keywardens do not squeeze into worm tunnels).

**Readability:** brick courses already help the eye track floors and ledges. Keywarden plate is close to cutstone — the **lock-core glow** and silhouette (headless, too tall) must do the work, not hue. Glasschoir wings stay dark until the tell so they do not vanish against the dusk.

### 2.3 Biome placement

Live: alternating bands, 140–230 tiles, both always present, starting colour random. On Medium (800) that is typically 4–5 bands.

**(Proposal)** the "biome density / size" slider changes only the band-width range. Narrow = patchwork, wide = continents. Guardrails, always:

1. Both biomes appear at least once, each with a contiguous run **≥ 80 tiles** (60 on Small).
2. The spawn column sits in a band that is allowed to be either biome (live already randomizes). The flattened valley keeps its own surface cap (`ash_grass` or `cutstone` per the local biome).
3. The Embercantor nave wants the first +X Cutstone band ≥ 36 tiles (32 + 2-tile shoulders). If no Cutstone band on +X is wide enough, flatten and restyle 36 tiles of whatever is there into a Cutstone nave — a local biome override, not a second world type.
4. Seams stay smoothed as live so the player does not hit a 6-tile cliff at a biome border.

---

## 3. Layers, caves, ore (live numbers, then sliders)

Vertical layers, Medium 220 tall, typical surface ~70:

| Layer | Rows (typical) | Fill | Notes |
|-------|----------------|------|-------|
| Sky / decor | 0–surface | Air, trunks, leaves, ruins, pillars | Non-solid decor does not block the player (`trunk` / `leaves` have `solid: false`). |
| Surface cap | 1 | `ash_grass` or `cutstone` | |
| Soil | 4–8 | `ash_soil` / `dirt` or extra `cutstone` / `dirt` | |
| Stone | down to bedrock | `stone`, carved into caves, ember ore | |
| Deep stone | depth > 22 | Blob caverns possible | |
| Bedrock | last 2–4 | Uncarvable, unminable | |

**Caves (live tests):**

- Worm A: `abs(noise) < 0.06` at depth > 8 (freq 0.035, y scaled 1.6).
- Worm B: `abs(noise) < 0.045` at depth > 8 (freq 0.035, x scaled 1.3).
- Surface mouth: `abs(wormA) < 0.03` at depth ≥ 3 (occasional).
- Blob: noise `> 0.38` at depth > 22 (freq 0.025, 3 octaves).

Smoke test only asserts "more than 200 air cells in a 400×160 slice between rows 80–150." There is no published density percent. A later tool pass should log carved-cell percent so sliders can be tuned; until then, treat the live thresholds as **100% cave density**.

Slider mapping (proposal, see `WORLD_CREATION.md` for the UI):

| Cave density | Worm A / B | Surface mouth | Blob threshold |
|--------------|------------|---------------|----------------|
| 50% | 0.030 / 0.022 | 0.015 | 0.52 (rarer) |
| 100% (live) | 0.060 / 0.045 | 0.030 | 0.38 |
| 150% | 0.090 / 0.070 | 0.045 | 0.28 (more) |

Linear between the points. Guardrails: never carve bedrock; never carve `depth < 3` except the existing mouth rule; never carve the spawn valley (`±6`, and the house lot in §5); never carve the Embercantor nave floor; leave enough stone that a Rich + 150% cave world still has ember ore (if a pocket would be carved, try a 2-tile offset first).

**Ore (live):** one tile, `stone`, depth > 14, noise > 0.62.

| Abundance | Threshold | Min depth | Extra |
|-----------|-----------|-----------|-------|
| Harsh 0.6 (live) | 0.668 | 14 (not scaled live) | **Proposal:** guaranteed 4-tile vein in the first cave within 80 tiles of spawn. |
| Classic 1.0 (live) | 0.62 | 14 | — |
| Rich 1.8 (live) | 0.524 | 14 | **Proposal:** occasional 2-tile clusters when two neighbours also pass. Min-depth 10 is a proposal, not live. |

Custom % interpolates threshold and min depth. Guardrails in §7 and `WORLD_CREATION.md`: Rich does **not** drop cards, uniques, or extra boss loot. It is a convenience.

---

## 4. Structures, house, trader

Live structures: burnt trees, pillars, ruin halls, and **plank trader camps** (`_place_traders`, count from `settings.trader_count`, Classic 2). No player house and no boss nave yet.

**(Proposal)** place, in this order, after `_decorate` so they overwrite decor:

1. **Spawn valley** (live `_make_spawn`) — last word on the mid 13 columns, except the house is allowed to sit inside it.
2. **Player house** — a 7×5 plank room (`plank` / tile 10, flammable, drops `wood`, hardness 0.35) on the **west** side of the valley, door facing east toward spawn, one empty interior, a 2-tile "chest" marker (for now a distinct plank rectangle; a real chest entity comes later), and a bed tile that will later write `Player.spawn_point`. Roof is plank. Do not use `cutstone` for the starter house (that is the city's language). The house is **mandatory** at every size and preset. Coordinates are stored in the world file; the character file stores only the binding (`CHARACTER_CREATOR.md` §7.2).
3. **Trader housing** — **live:** `_place_traders` already stamps 7-wide plank shelters (doors on both sides, roof at +5), spreads them, and stays 20 tiles clear of mid-spawn. Classic 2, Rich 3, Harsh 1. **Proposal on top:** prefer a completed Cutstone hall when one exists; add a 3×3 back room (later `ward_key`); the trader is a named NPC, not an enemy, and is not agroable. Stock is a later economy pass, keyed by world tier, **not** by ore abundance. Do not let a slider of 0 sneak in through a preset (none currently do).
4. **Embercantor nave** — mandatory, see `BOSS_01.md` §4. Does not count against the structure-frequency budget and is never omitted.
5. Random trees / pillars / ruin halls already placed by `_decorate`. **Structure frequency** scales those random ones only (tree spacing, `randf() < 0.25` ruin chance, column step).

Quiet rules: no enemy spawn within 6 tiles of spawn (live), 12 tiles of the house door (proposal), 8 tiles of the trader door, 20 tiles of the nave door.

---

## 5. Enemy spawn tables

Today: `MAX_ENEMIES_NEAR = 3`, interval 6 s, distance 22–32, kind always `cinderhide`, skip if the player is near spawn.

Proposal tables (settled, 100% spawn rate) are in `ENEMY_ROSTER.md`. The spawn-rate slider scales the interval and the cap, not the weights:

| Spawn rate | Interval | Cap (surface) | Cap (caves) |
|------------|----------|---------------|-------------|
| 50% | 9 s | 2 | 1 |
| 100% (live) | 6 s | 3 | 2 |
| 150% | 4 s | 4 | 3 |

Hard cap **5** on screen, even if a `riven` tier wants more (readability and 100 HP). Weights then gain the tier multipliers in §6 (higher tiers may up-weight Keywardens slightly). Always pick a kind the current biome table allows. Until the four slice enemies are in `enemies.json` and `enemy.gd` is data-driven, keep spawning `cinderhide` so the prototype does not break.

---

## 6. World tiers (fixed at creation)

Labels from `CHARACTER_CREATOR.md` §6.1: **`settled`**, **`wild`**, **`riven`**. Picked on the world-creation screen, then frozen. Any character who enters uses these world-side numbers. Loot follows *world tier only*; character difficulty does not change drops.

| | settled (default) | wild | riven |
|--|-------------------|------|-------|
| Enemy / boss HP | 1.00× | 1.35× | **1.80×** (live `tier_hp_mult`) |
| Enemy / boss damage | 1.00× | 1.25× | **1.60×** (live `tier_damage_mult`) |
| Poise | 1.00× | 1.25× | 1.50× (**proposal** — not in `WorldSettings` yet) |
| Spawn rate multiplier (on top of the slider) | 1.00× | 1.15× | 1.30× |
| Loot quantity (coins, ore from enemies and the boss chest) | 1.00× | 1.25× | 1.50× |
| Telegraph length | as written | as written | −10% windup, **never below 24 f** (0.40 s) |
| Boss | 3 phases as written | 3 phases | Optional single Glasschoir add in phase 3, one at a time |

Stacking with character difficulty (incoming 1.00 / 1.35 / 1.70) is allowed. Relentless + `riven` makes a 22-damage slam feel like ~60 (1.70 × 1.60). Live code also multiplies the parry *window* by 0.85 / 0.75 on Wild / Riven — **recommend removing that** (`WORLD_CREATION.md` §3.3). World Select should say so in one line. Assists never change tier or loot (`Settings.gd` already states this).

Tier does **not** change band layout, cave shapes, or ore noise — those belong to the seed and the abundance sliders — so two players can share a seed+settings world and then pick different tiers only if they created *two* worlds. Same seed + same settings + same tier ⇒ same world. If we allowed "one world, later retier," checksums and loot would drift; we do not.

---

## 7. Guardrails (generation and balance)

1. Both biomes always present, min run length in §2.3.
2. Spawn valley, house, trader, and nave are mandatory and un-carved, un-blighted, un-raided-until-toggled.
3. Bedrock is sacred.
4. **Rich ore does not skip progression.** No cards, no unique boss drops, no extra `ward_key` chance from veins. Traders on Rich worlds charge **+15%** `ash_coin` (proposal) so mined ore is convenience, not a gold rush. Enemy `ember_ore` drops use the low end of their range on Rich (Cinderhide 0–1 stays 0–1; do not add a new ore drop).
5. **Scarce is completable.** One guaranteed vein near spawn, trader still stocks a small ember-ore trickle, enemy coin drops use the high end of their range, trader prices **−10%**.
6. Cave density cannot hollow the ore layer (offset rule in §3).
7. Structure frequency cannot delete the house, trader, or nave. On 50% frequency, random ruins / trees thin out; the city still reads as Cutstone because the *surface tile* is cutstone.
8. Seeds are reproducible only when **settings are included** in the generation hash (`WORLD_CREATION.md` §4). `GEN_VERSION` bumps when placement rules change.

---

## 8. Cinderblight (evil / corruption toggle)

**(Proposal.)** A spreading ash-infection, original (not a Crimson/Corruption copy). Default **off**. When on, a single crater 40–80 tiles from spawn, in Ashwood if possible, converts a 8-tile seed of surface into blighted variants (recolour `ash_grass` / `ash_soil` / `dirt` / `leaves` / `trunk`; stone and cutstone resist). Spread is slow (a tile every 8–12 s on active screens, paused far away). Blocked by `cutstone`, `bedrock`, and a 12-tile buffer around house, spawn, trader, and nave. Cannot eat ore veins whole (stops at the tile, does not destroy the drop).

This is a *toggle*, not a slider, because even a slow spread is a systems project (new tile ids, conversion, containment). If the toggle is on in v1 without new tiles, recolour-only (modulate) is acceptable as a placeholder. Do not turn this on in the Classic or Harsh presets by stealth.

Blight does not add enemies in the slice. A later pass can hang Sootveil spawns on blighted columns.

---

## 9. Readability rules

These bind worldgen, art, and combat:

1. **Shape-first tells.** Diamonds, chevrons, floor lines, delay pulses — see `ENEMY_ROSTER.md`. Colour is secondary. The existing Cinderhide draw already does this.
2. **Contrast against the biome.** No enemy body colour may match its floor within a just-noticeable range without a darker outline or glow seam. Cutstone vs Keywarden is the risky pair.
3. **1 px edge** on solid tiles stays (already in `TilesetBuilder`). Keep it on any new harvestable.
4. **Do not bury hitboxes.** Ruins, trees, and platforms cannot overlap an attack rect so a glyph is hidden. The nave platforms sit *behind* mid-attack lanes or at +4, which is above a low sweep.
5. **Cave dark** uses the live `CanvasModulate` lerp and the player's `PointLight2D`. No lightning flashes, no flicker > 0.4 Hz, no bloom pulses. Bloom is a player setting and defaults to whatever ART_DIRECTION later says; the user is motion-sick — default conservative.
6. **Camera.** Slow follow, no zoom, no default shake, 40 px look-ahead, 28 px vertical dead zone. Parallax in `backdrop.gd` is already low (0.08 / 0.20) — keep it. Do not add a faster dust layer.
7. **Surface mouths** should be at least 2 tiles wide so a jump in is readable, not a one-tile trap. (Proposal: after carve, widen mouths that are 1 tile.)
8. **HUD / seed.** The live HUD already shows biome name + seed. Keep it. Add tier later as a short word, not a new colour-only pip.

---

## 10. Conflicts with live data and code

1. **Now live:** settings-driven gen, traders, sliders, world saves (`user://worlds/<slug>.json`), fixed tiers, a creation screen. **Still missing:** player house, Embercantor nave, biome spawn tables, blight, Rich/Scarce economic guardrails, spawn-rate wiring (confirm), raid-frequency 0 as a hard off.
2. `main.new_world` resets the deck via `Player.setup()` while keeping inventory — this fights "characters travel with a deck" in `CHARACTER_CREATOR.md`. Generation does not fix that; the travel hook must stop wiping the deck.
3. Only one ore and one enemy kind exist. Spawn tables must stay behind a flag until the roster lands, or the world will try to spawn missing ids.
4. `GEN_VERSION` is **2**. Reproducibility uses per-subsystem stream seeds plus threshold/density knobs (changing abundance does not reshuffle the noise field). Keep that model; do not introduce a second hashed seed.
5. Smoke test builds a 400×160 world and only checks determinism, both biomes, and "some caves." New reserved structures need tests on a full-size generate, including "same settings ⇒ same checksum."
6. `blocks.json` has no blight tiles, no bed, no chest, no trader stall. Houses can be stamped in `plank` without a new id; blight and beds need new ids or a placeholder convention.
7. Art size 16 vs 32, as in §1.

