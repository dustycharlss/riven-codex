# Riven Codex — architecture (prototype, Godot 4.7, GDScript, GL Compatibility)

## Boot flow
`scenes/frontend.tscn` (Title → Character Select → World Select/Create) → `scenes/menus/character_creator.tscn` → `scenes/main.tscn`.
`Session` autoload carries the chosen `CharacterData` and `WorldSettings` between scenes.

## Folders
- `scripts/autoload/` GameData (JSON data), Settings (comfort + assists), Session, Sfx (audio events).
- `scripts/systems/` WorldSettings, WorldGen (pure data, deterministic), TilesetBuilder, World (chunked TileMapLayers), Deck, Spells, Fx.
- `scripts/entities/` Player, Enemy (data-driven), EnemyProjectile, Bolt, Drop, FloatText.
- `scripts/character/` CharacterData, HeroLayers (art loader + procedural fallback), PaperDoll.
- `scripts/ui/` HUD, touch controls, creator, previews, UiKit. `scripts/save/saves.gd` all disk IO.
- `data/` cards, enemies (+spawn tables), blocks, origins (+difficulties), creator_options, sfx.
- `assets/player/` Squid's hero layers + palettes, `assets/tiles/` 32 px atlas (not wired, see Known gaps), `assets/sfx/` Beans's pack.

## World
- 16 px tiles, 32×32-tile chunks, load radius 2 chunks, unload (4,3). Two TileMapLayers per chunk (fg collides, bg walls).
- Generation is a pure function of `WorldSettings` (`GEN_VERSION` 3). Each subsystem has its own RNG stream:
  `hash("seed|stream|GEN_VERSION")` → biomes, surface, soil, caves_a/b, caverns, ore, structures, nave, traders, bedrock.
  Changing one knob (e.g. ore) can't reshuffle the others (tested).
- Order: biomes → surface → columns → caves → ore → decorate → **Embercantor nave** (mandatory) → traders → bedrock → spawn valley → **starter house** (mandatory).
- World tier (Settled/Wild/Riven) is fixed at creation and scales only enemy HP/damage. Parry windows come only from character difficulty.

## Saves (JSON, atomic: write `.tmp`, flush, rename)
- Character: `user://characters/<uuid>.json` + `index.json`. Appearance (string variant ids + palette ids), pronouns, voice,
  origin, difficulty, deck (1–100 cards, free deckbuilding), collection, inventory, house binding, stats.
- World: `user://worlds/<world_id>.json` = settings (regenerates the world) + tile diff (`cells`/`ids`) + houses + traders +
  nave state + raids (`enabled:false` when `raid_frequency <= 0`). Temporary ice is cleared before save.

## Combat
- Player states: FREE, ATTACK (3-hit string + heavy), DODGE (0.20 s i-frames), PARRY (0.13 s, 0.20 with assist ×difficulty), CAST, HURT.
- Answers: parry +2 Charge and a card draw (queued if the only free slot is the one being cast), dodge +1, jump a low +1.
- Enemies: CHASE → WINDUP → (HOLD if delayed) → ACTIVE → RECOVERY. Each attack in `enemies.json` has `glyph`, `pose`,
  optional `lunge`, `projectile`, `parryable`, `land`. Super armour during the tell. Root status (`root_t`) from Glass Bind.
- Deck: hand 5, Charge 0–5, reshuffle wind-up 1.5 s, timed cue window on every cast.

## Hero art pipeline
- 64×64 frames, horizontal strips, pivot (32,56); doll at Player (0,13), `offset (-32,-56)`, flip via `scale.x`.
- Loader: `layers/<slot>/<variant>/<body_type>/<anim>.png` → `layers/<slot>/<variant>/<anim>.png` → procedural painter.
- Index format: greys R = 0/85/170/255 → `stops4[0..3]` in `shaders/palette_swap.gdshader` (vertex colour kept for modulate).
- Cast VFX anchor: doll-frame (44,30) on cast frames 2–4 (`Player.cast_glyph_anchor()`).

## Enemy + boss art (Squid)
- `CreatureArt` (scripts/entities/creature_art.gd) caches strips from `assets/enemies/<kind>/`, `assets/boss/<kind>/`,
  `assets/npc/<kind>/` (`<kind>.json`: frame size, pivot, fps, loop, `seg` windup/active/recovery frames, `tell_frame`).
  Pivot = floor point; facing right, mirrored with a negative-width draw. Art is 1:1 px (hero density) on the 16 px grid.
- Comfort: hit feedback is a 0.1 s warm tint `Color(1.25,1.1,1.0)` eased out (no white flash). Delayed-strike outline
  pulses at 1.2 Hz (alpha 0.75–1.0), steady when Settings.reduce_motion.

## Embercantor (BOSS_01)
- `Boss extends Enemy` (scripts/entities/boss.gd) + `NaveArena` (scripts/systems/nave_arena.gd). Data: `enemies.json/embercantor`.
- Arena size from `ArenaSpec.for_tile(World.TILE)` (`enemies.json/embercantor.arena.by_tile_px`):
  16 px: interior 32×12 (+walls 34×14 = 544×224 px); 32 px: interior 18×9 (+walls 20×11 = 640×352). Fits one 640×360 screen.
- Fixed camera: `CameraRig.lock_to(arena.framing_point())`, floor at screen y 304 (above the card hand), zoom 1, no follow.
- Gates are arena tiles (`World.set_arena_tile`, never saved as edits); death unseals + resets; victory saves `defeated`.
- Gold hint at windup frame 20 (phase 1) / 17 (phases 2–3); Downbeat Cue = a spell resolving within ±6 frames of the downbeat.

## House raids (HOUSE_RAIDS.md, data/defences.json = docs/design/defences.proposed.json)
- `RaidDirector` (scripts/raids/raid_director.gd): idle → omen (T−60 HUD pip) → warning (T−10 banner + horn/banner/approach,
  raiders walk in from 20–28 tiles off the lot) → active (90 s) → ending → idle (+180 s grace). Interval
  `max(240, tier_base / freq × difficulty_mult)`; first-house grace 600 s; paused while the nave is sealed. Standard/Hard only
  arm at dusk/night (`WorldClock.can_arm_raid`): an interval that runs out by day holds at 60.5 s (idle) until dusk; Relentless
  any hour.
- Raiders = slice enemies with `raider=true`; `Enemy._chase` defers to `RaidDirector.drive_raider` (player within 40 px →
  normal fight; else the first blocking piece toward the chest, then a 2 s uninterrupted loot channel at the chest).
- `RaidPiece` (scripts/raids/raid_piece.gd): plank/stone door, barricade, ward totem, spike trap, chest. HP states
  intact → damaged (≤60%) → broken; fire ×1.25 on flammable; stone floors by difficulty. Placeholder art (house/defence atlas
  waits on the tile size). Keys: G place selected defence, H cycle, E repair / door / chest stash-or-take.
- Anti-grief: house-core chest only, ≤20% per stack, ≤8 stacks, skip 1–4, never uniques; 70% scatter pile + 16 wood/4 stone
  rebuild crate 4 tiles east of the lot; pack/deck/bed never touched. Trader within 80 tiles walks to the yard and bolts
  the nearest raider (6 dmg / 4 s) — idle/talk clips only (no defend clip yet).
- Starter pieces: door, house-core chest (`core`), bed (2×1), crafting bench. Saved in `world.raid_state.pieces` with
  `removed` / `core` flags; a save without furniture gets the defaults.

## Slice gaps (SLICE_GAPS.md → data/slice.json, paste-ready blocks)
- **Wall breach** (`RaidDirector._tick_breach / try_start_breach`): door blocks + a raider attacking the door/barricade for
  `path_blocked_s` (8 s) → starters (cinderhide/keywarden; pitchurn adds damage; glasschoir never) hit a `plank_wall` /
  `stone_wall` RaidPiece over a **floor-level frame column beside the door** (Chaz's call; ceil(32/TILE) = 2 tiles). Never
  above the door; the door stays in its frame with its own HP and raiders can always just break it. Cap
  `wall_break_cap(house_wall_tiles())`; Standard/Hard stone only dents. **Open layout question:** in side view a column beside
  a 1-thick wall's door is in series with it (the player could not get in either), so the 16 px starter house still has no
  frame column and raiders break the door; breach logic is tested on a synthetic frame (`breach_cells_override`).
- **Pack-up** (`pack_up`, hold E 0.8 s): `RaidPiece.refund_for` 100/50/25% (floor, min 1 if cost ≥2). Only barricades during a
  raid (not mid-hit), never the last bed, chests only when empty. Door / core chest leave a `removed` slot (a gap) until a
  new kit is placed. House wall tiles are still "packed" by mining (tile grid undecided).
- **Bench** (`scripts/raids/bench.gd` + `BenchPanel`): 16 recipes → kits in the pack (item id = recipe id) placed with G
  (`place_kit`, H cycles): defences, doors into the doorway gap, plank_wall (PLANK tile), stone_wall (upgrades a PLANK house
  tile to CUTSTONE), window (wall cell), furniture (`max_per_lot`); newest bed = spawn. Card pages once per character via
  `Unlocks.grant_card` (collection, + deck if < 100, else house chest). No crafting during a raid.
- **Clock** (`WorldClock`, main child): 1080 s = 660 day + 60 dusk + 300 night + 60 dawn; saved as `world.clock_s`.
  Surface CanvasModulate = clock colour × weather tint, min'd with the cave darkness. Sky: Squid's static day/night bands
  cross-faded linearly + sun/moon discs (nothing moves). Roaming spawns ×1.2 at night. `day_began` → Peddler restock.
  `clock_dusk` one-shot at dusk.
- **Trader** (`TraderNPC`): HP 80 × [1, 1.35, 1.8]; only raider swing rects hurt him; downed at 0 (kneel_down → downed loop,
  invulnerable, no bolts), gets up 2 s after the raid; `defend` clip while active, `cast` per bolt (range 8 tiles, 6 dmg/4 s);
  away = shop closed ("They're at your house."). On a loss he walks via the scatter point, then home.
- **Peddler shop** (`Shop` + `ShopPanel`, both on `ListPanel` 360×260, 44 px rows, ≥40 px targets): one price list, sell 40%
  floor (min 1 if buy ≥3; dirt/wood 0; pages, stone door kit, cards, uniques unsellable). Stock per tier, seeded at world
  creation, saved in `world.shop_state`; dawn restock raises materials to max(current, roll), refills empty page/kit slots.
- **Relentless weather** (`Weather`, CanvasLayer 4 + backdrop): clear → overcast → ash_haze, rolled durations, 20 s fades.
  Overcast sheets drawn in the sky backdrop (≤0.35 alpha, near 8 / far 4 px/s, whole-pixel steps, stop under Reduce
  motion); haze veil (≤0.20, kept under Reduce motion — it's colour) + ≤8 motes ≤12 px/s (hidden by Reduce motion or F6).
  No lightning/flash/camera. Standard/Hard: off.
- **Downbeat** (cards.json from cards.proposed.json): arcane, cost 2, `tempo_slam` 16 dmg / 20 poise in a 32×28 front box,
  cue +1 charge. Taught by the Embercantor win (`NaveArena._on_won`, once).
- UI art: Squid's 9-slice panels/buttons/tabs/rows (`assets/ui`) + 32 px icons (`assets/icons`; stone_wall uses Squid's `cutstone` per
  the icons README HOLD alias). SFX: Beans pack 5 per its README — spell_downbeat_cast at cast start / _cue on the ±4 f card cue, shop_open/close/buy/sell,
  craft_succeed/fail, pack_up at hold end, pack_place on placement (incl. defences), `_stone` for stone/ward/lantern pieces,
  trader_bolt/hurt/downed (no death sound), clock_dusk once per dusk at 660. Menu plays `menu_loop` (−24 LUFS; m18 not shipped).
- Ambience: second player `Sfx._wx` plays `weather_overcast_loop` (Loop on) at −7 dB × weather weight under the biome loop for
  both overcast and ash haze, so it cross-fades with the 20 s weather fades; off for Standard/Hard.
- Not wired: `ghost/` placement ghosts (32 px tile-grid art — tile size undecided), house/defence/stone-door tile art (16 px placeholders stay).

## Audio
Buses (`default_bus_layout.tres`): Master → SFX → Combat (→ Tells) | Spells | Foley | Voice | Boss; UI and Ambience are
siblings of SFX. No sidechain ducking anywhere, so Tells are never ducked. Prefix routing in `sfx.json`: `tell_` Tells,
`enemy_` Voice, `boss_embercantor_` Boss, `raid_` UI, `defence_`/`craft_`/`pack_` Foley, `shop_`/`clock_` UI, `trader_` Voice, `weather_` Ambience. Ambience loops: `loop=true` in the .import files and
forced on `AudioStreamOggVorbis.loop`. `Sfx.play(event)` picks a
random `_0N` variation (never the same twice in a row) with ±5% pitch; `data/sfx.json` maps events/cards → files and gain
(pickaxe/block break +3.5 dB; Gale Lift uses dodge_whoosh until the wind set).

## Camera / comfort
Exponential follow (speed 2.4), long look-ahead blend, vertical deadzone, **no zoom, no shake** (shake slider defaults to 0),
hit-stop is animation-only. Framing is set by internal resolution (640×360), never camera zoom.

## Cards
`cards.json` carries `element` (fire / frost / gale / arcane / shadow). Hand chips draw Squid's 64×40 `assets/cards/chips/chip_<id>.png`
under the text (dark wash on the text side); frames/full 80×112 cards are copied for the deck screen.

## Tests
`tools/test.sh` (headless, `--fixed-fps 60`, 200 checks; duels run on a flat stone pad), `tools/check.sh` (boot main 120 frames), `tools/shots.sh` (xvfb screenshots).
