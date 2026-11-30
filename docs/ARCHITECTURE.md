# Riven Codex — architecture (0.2.0-beta, Godot 4.7, GDScript, GL Compatibility)

## Boot flow
`scenes/frontend.tscn` (Title → Character Select → World Select/Create) → `scenes/menus/character_creator.tscn` → `scenes/main.tscn`.
`Session` autoload carries the chosen `CharacterData` and `WorldSettings` between scenes.
The version (`application/config/version`, now `0.2.0-beta`) shows on the title. World Create has two tabs, **World** (name, seed,
Dice, Preview, Size / Preset / Tier) and **Tuning** (the ten world sliders as `◀ value ▶` step buttons in two columns of
five). Each step clamps to the slider's range and snaps to its step. Every menu target (title, select, world create, all
four creator tabs) is at least 40x40, and nothing on World Create scrolls at 640x360; the tests check this. The arrows
use Squid's 40x40 TextureButtons (`assets/ui/step_{left,right}_40x40_{normal,pressed,disabled}.png`, KEEP_CENTERED, hover =
normal, the 2 px focus ring as a child Panel). Pressed and disabled looks are in the art and are never modulated.
At a value's min the left button is disabled, at its max the right; `set_stepper_locked(key)` disables both and greys
the label. Rows are Squid's mock: dark plum row, label left, ◀ [value box] ▶. The 16 / 24 px arrows are in assets/ui for
compact steppers.

## Android (debug APK, sideload only)
- `tools/build_android.sh` writes `builds/riven-codex-<version>-debug.apk` (builds/ is git-ignored), then runs
  `apksigner verify` and `aapt dump badging`. Preset "Android":
  - gradle build off, arm64-v8a + armeabi-v7a, landscape (`display/window/handheld/orientation=0`), immersive.
  - `com.dustycharlss.rivencodex`, version code 2 / name from `config/version`; ETC2/ASTC import is on for the export.
- Toolchain, per the Godot 4.7 docs; no NDK / CMake because there is no gradle build:
  - JDK 17 at /workspace/jdk/current.
  - SDK at /workspace/android-sdk: platform-tools, build-tools 35.0.1, platforms;android-35, cmdline-tools;latest.
- Debug key /workspace/android-keys/debug.keystore (androiddebugkey / android), outside the repo; the script makes it if missing.
- Godot's export templates for this exact version supply min SDK 24 and target SDK 36.

## Folders
- `scripts/autoload/` GameData (JSON data), Settings (comfort + assists), Session, Sfx (audio events).
- `scripts/systems/` WorldSettings, WorldGen (pure data, deterministic), TilesetBuilder, World (chunked TileMapLayers), Deck, Spells, Fx.
- `scripts/entities/` Player, Enemy (data-driven), EnemyProjectile, Bolt, Drop, FloatText.
- `scripts/character/` CharacterData, HeroLayers (art loader + procedural fallback), PaperDoll.
- `scripts/ui/` HUD, touch controls, creator, previews, UiKit. `scripts/save/saves.gd` all disk IO.
- `data/` cards, enemies (+spawn tables), blocks, origins (+difficulties), creator_options, sfx.
- `assets/player/` Squid's hero layers + palettes, `assets/tiles/` 32 px terrain atlas (wired), `assets/house|stone|defences|ghost/` Squid's 32 px sets, `assets/sfx/` Beans's pack.

## World
- **32 px tiles** (`World.TILE` 32, `LEGACY_TILE` 16), 16×16-tile chunks (512 px, same as before), load radius 2 chunks,
  unload (4,3). Two TileMapLayers per chunk (fg collides, bg walls + the house's plank back wall).
- **32 px port (Chaz):** everything set in pixels kept its pixel value (run 150, jump arc, hitboxes, spell px, arena framing
  640×360 integer-scaled, no zoom/shake); everything set in tiles halved (worldgen bands, caves, structures, raid
  distances, data `*_tiles`; `World.legacy_tiles()` converts cards.json's 16 px tile counts). World size keeps its pixels
  (presets 300×100 / 500×130 / 800×160). Exceptions: JUMP_VELOCITY −335 → −360 (apex 59 → ~68 px so a full jump clears
  2 tiles); natural tiles drop 2, placed tiles return 1; caves are post-passed so no tunnel is under 2 tiles.
- **Tileset** (`TilesetBuilder`): source 0 = generated atlas from Squid's `riven_tiles_32` (ids → forest / cave / ore /
  bg cells; leaves + ice still procedural). Sources 1 (`house_32`, plank) and 2 (`stone_32`): 1×1 wall pieces chosen by
  the N1/E2/S4/W8 neighbour mask (README table), the lintel cell set by hand over a door / hole, and the hole cells from
  each json's `hole_lookup` (`World.open_hole` sets both cells without re-running terrain; placing a tile back restores
  wall). Cutstone draws as `stone_32` wall only when player-built or part of the house envelope.
- **Saves v2** (`tile_px` 32, `holes`, `lintels`). A v1 (16 px) world migrates on load: size halves, each new cell takes
  the majority of its 4 old edits (tie → air), built cells and defences halve + dedupe, the old door keeps its state,
  starter bed / bench / windows are re-placed on the new 5×3 house, shop state rerolls.
- Generation is a pure function of `WorldSettings` (`GEN_VERSION` 5). Each subsystem has its own RNG stream:
  `hash("seed|stream|GEN_VERSION")` → biomes, surface, soil, caves_a/b, caverns, ore, structures, nave, traders, bedrock.
  Changing one knob (e.g. ore) can't reshuffle the others (tested).
- Order: biomes → surface → columns → caves → ore → decorate → **Embercantor nave** (mandatory) → traders → bedrock → spawn valley → **starter house** (mandatory).
- World tier (Settled/Wild/Riven) is fixed at creation and scales only enemy HP/damage. Parry windows come only from character difficulty.

## Saves (JSON, atomic: write `.tmp`, flush, rename)
- Character: `user://characters/<uuid>.json` + `index.json`. Appearance (string variant ids + palette ids), pronouns, voice,
  origin, difficulty, deck (1–100 cards, free deckbuilding), collection, inventory, house binding, stats.
- World: `user://worlds/<world_id>.json` = settings (regenerates the world) + tile diff (`cells`/`ids`) + houses + traders +
  nave state + raids (`enabled:false` when `raid_frequency <= 0`). Temporary ice is cleared before save.

Robustness (beta): the `.tmp` must parse back at full length before it replaces anything, and the previous good file is
kept as `.bak`. `Saves._read` falls back to the `.bak` (quiet JSON parse, noted in `Saves.recovered` and shown on
character select). Autosave (`main.autosave`): every 120 s at a calm moment (no raid / sealed nave / temp tiles /
downed), and forced on window close, Android pause and the web tab going hidden (`visibilitychange`). It shows a steady
"Saved" note on the HUD. See docs/BETA_CHECKLIST.md.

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
  Pivot = floor point; facing right, mirrored with a negative-width draw. Art is 1:1 px (hero density) on the 32 px grid.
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
- **Raid sides + breach (Chaz option B, both sides):** each raid picks east/west from
  `RaidDirector.side_for(world seed, raid number)` (String hash, deterministic; `raid_count` saved). From T−30 the HUD raid
  timer shows a steady side arrow (no pulse/flash; the house pip no longer pulses either). East raiders break the door (own
  HP; nothing above it is ever cut). West raiders hit the starter house's breachable 2-tile floor-level west column
  (`house.breach_col`, plank; promoted to a `plank_wall`/`stone_wall` piece at T0, counts toward the 25%/6 house cap, stone only
  dents on Standard/Hard), then walk in to the chest. **8 s sealed-path rule:** a hole-starter pressed against a wall the
  player built (`world.built`, saved; ≥2 tiles tall so it can't be hopped, on the lot, every cell player-placed or house — natural tiles are never cut) runs the shared `path_blocked_s`; at 8 s
  that wall's 2 floor tiles become a wall piece (player walls don't count toward the house cap). Short hop gaps (<0.5 s)
  don't reset the timer. Mining house walls is still deferred.
- **Raid spawn planning (Chaz):** at T-30 `plan_raid()` path-checks surface tiles 6-10 out
  from the lot on the picked side (`walk_path_ok`: climb <=1, drop <=15 tiles / 480 px, 2 tiles headroom) and spawns
  on the nearest reachable one; if none, it flips sides before the HUD arrow shows. If neither side
  has a path the raid is skipped (`skipped_raids`), `raid_count` still increments. No worldgen ramps or
  digging. The west breach column is 2 tiles (64 px) so a Keywarden (28x36) fits.
- **64 px openings (32 px port):** the starter house is 5×3 (160×96 px; chest + bed inside, bench in the west yard), the
  door is 2 tiles (RaidPiece doors 1x2, Squid's door art) under a plank lintel. Holes cut by the 8 s sealed-path rule
  are 2 floor-level tiles. The 25% house-wall cap (min 2 = one column, max 6) counts house tiles only; separately at most
  6 holes per raid (`holes_made`), house and player walls together.
  A skipped raid shows "The raiders couldn't find a way in." steady 3 s, then a 1 s fade; silent, no flash.
- **Creature art mirroring:** west-facing art is drawn with a flipped `draw_set_transform` (a negative-width rect
  keeps its left edge, which drew west-facing enemies one frame width to the right of their bodies).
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
- UI art: Squid's 9-slice panels/buttons/tabs/rows (`assets/ui`) + 32 px icons (`assets/icons`; stone_wall has
  Squid's own icon now). SFX: Beans pack 5 per its README — spell_downbeat_cast at cast start / _cue on the ±4 f card cue, shop_open/close/buy/sell,
  craft_succeed/fail, pack_up at hold end, pack_place on placement (incl. defences), `_stone` for stone/ward/lantern pieces,
  trader_bolt/hurt/downed (no death sound), clock_dusk once per dusk at 660. Menu plays `menu_loop` (−24 LUFS; m18 not shipped).
- Ambience: second player `Sfx._wx` plays `weather_overcast_loop` (Loop on) at −7 dB × weather weight under the biome loop for
  both overcast and ash haze, so it cross-fades with the 20 s weather fades; off for Standard/Hard.
- Placement ghosts: the selected kit draws Squid's `ghost_*_32` (ok / blocked) at the G target cell on the lot (no lift anim yet).

## Audio
Buses (`default_bus_layout.tres`): Master → SFX → Combat (→ Tells) | Spells | Foley | Voice | Boss; UI and Ambience are
siblings of SFX. No sidechain ducking anywhere, so Tells are never ducked. Prefix routing in `sfx.json`: `tell_` Tells,
`enemy_` Voice, `boss_embercantor_` Boss, `raid_` UI, `defence_`/`craft_`/`pack_` Foley, `shop_`/`clock_` UI, `trader_` Voice, `weather_` Ambience. Ambience loops: `loop=true` in the .import files and
forced on `AudioStreamOggVorbis.loop`. `Sfx.play(event)` picks a
random `_0N` variation (never the same twice in a row) with ±5% pitch; `data/sfx.json` maps events/cards → files and gain
(pickaxe/block break +3.5 dB; Gale Lift uses dodge_whoosh until the wind set).
Beans packs 6 + 7 (CC0, mono 48 kHz; credits in assets/sfx/credits.json now cover 258 files) are mapped in `sfx.json`:
- `torch_place` / `candle_place` and `backwall_place|remove_wood|stone` (about 5 dB under pack_place / pack_up), on the Foley bus.
- `room_valid` (UI bus): played once by `HUD._room_sound` when the inspect line first turns "Valid room". It does not replay on the 0.5 s re-check, and an invalid room makes no sound.
- `footstep_ice_01..04` every 0.32 s while walking on ice, and `thin_ice_crack` once per thin pool-edge cell ("sheet_e" / "sheet_w"). Both come from `Player._ice_foley`.
- `ice_slide`: a quiet loop while the player slides on ice.
- `torch_crackle`: a quiet loop, only with Flame flicker on (default off) and a torch within 112 px (`Main.crackle_wanted`, checked every 0.25 s). It is never keyed to the 0.7 s lean.
- Both loops live in `Sfx.set_loop` slots (Foley bus) that ease in and out over 0.4 s and go quiet while the game is paused.
- `ambience/frost_loop` plays on Frost columns (`Main.ambience_for`). Every bed change cross-fades over 2.5 s (`Sfx.AMB_FADE_S`, linear gain).
- Loop = On in the .import files of frost_loop, ice_slide and torch_crackle (and forced in code).
- Pack 7:
  - `ice_form` when Rime Wall sets its tiles (`Spells._ice_wall`), under the card's spell_frost.
  - `ice_melt` once per expired temp-tile batch (`World._process`): the wall collapsing into its ledge, and the ledge melting.
  - `ice_break` when an ICE tile is mined (`Player.finish_mine`), at 0 dB (not block_break's +3.5).
  - `torch_pack` / `candle_pack` when the 0.8 s pack-up hold completes (`RaidDirector.pack_up`), not during the hold.
- `Sfx.cue(event, fallback)` logs the call in `Sfx.cues` and plays the file, falling back only if a file goes missing.
- `ambience/frost_cave_loop` (arrived late in pack 7) plays in Frost caves and cross-fades with `frost_loop`. The cave edge has hysteresis: the cave bed comes in past 0.35 depth and leaves above 0.2.

## Camera / comfort
Exponential follow (speed 2.4), long look-ahead blend, vertical deadzone, **no zoom, no shake** (shake slider defaults to 0),
hit-stop is animation-only. Framing is set by internal resolution (640×360), never camera zoom.
Pause menu (`scripts/ui/pause_menu.gd`, Esc / Start / touch MENU) pauses the tree: Resume, Spellbook, Comfort, Travel,
Check room, Save. Comfort = Reduce motion, Bloom (emissive halos only, default 0), Haze (far background, default on), Camera shake
(default 0), Screen flash, Weather visuals, Flame flicker, Touch controls, Low graphics; saved to `user://settings.cfg` (`Settings.save_cfg/load_cfg`; tests and shots
never read or write it). `TapToClick` runs while paused so taps press the menu.

## Travel
`main.travel_new(seed)` / `travel_to_saved(dict)` save the current world + character first, then open the other world
(new worlds get a fresh `world_id`, so the old file is never overwritten). Refused during a raid or a sealed nave.
`World.setup_with` drops old chunk layers out of the tree immediately (`_free_chunk`): a `queue_free`d TileMapLayer
keeps its collision for the rest of the frame and used to shove the newly placed player into the new world's ground.

## Trader housing (`scripts/systems/housing.gd`, Chaz's Terraria-style rules)
A room is valid when the air around the player's cell is enclosed (tiles and door pieces are walls), holds 12-150 tiles
of air, has a 3-wide floor with 2 tiles of headroom, a door in its walls, a light inside (`LIGHT_KINDS`: lantern, wall
torch, ground torch, candle) and full back-wall coverage (every air cell has `World.has_back_wall`, else "Missing: back
wall"; the starter house's interior wall covers it). Doors and lights go anywhere: off the lot `RaidDirector.place_room_piece`
puts them in `room_pieces` (saved with `"room": true`, ignored by raids). The starter house is valid as built, and the
first homeless camp trader moves in there at dawn. Inspect (I, the bench, pause "Check room") queues a valid room and shows
one steady HUD line, "Valid room" or "Missing: door / light / ...", re-checked every 0.5 s while the player stays inside
(`Hud.room_check`). At dawn (`main.housing_dawn`) a trader moves into a queued room; an invalid room sends him back to
camp. A `RoomMarker` plaque ("Peddler's room") hangs under each home's ceiling. Saved in the world file
(`traders[].home`, `housing_pending`). Shop stock stays keyed to his camp.

## Lights, torches, candles (`scripts/systems/lights.gd`)
Torch: 1 wood + 1 ember_ore -> 3, hand-crafted (C / pause "Craft", `BenchPanel.open_hand`; recipes with `"hand": true`).
One `torch` item: placed on a floor it becomes a 1x2 `torch_ground`, up on a back wall or beside a wall a `torch_wall`
(`RaidDirector.torch_variant`; G places, hold up for head height). Candle: 1 cutstone + 1 ember_ore -> 1 at the bench,
on a floor or a bed / bench / chest top. Pieces use Squid's house_32 cells (torch_wall (4,9), torch_ground (6,9) 1x2,
candle (0,10)); the flame draws unshaded. Every light (and the lantern) is a static `PointLight2D` from `Lights.make`:
Squid's textures / scale / offsets, Add, white, no shadows, energy x0.9 under `Lights.CAP` 2.0, trimmed 20 % at full
Bloom; never animated. Comfort "Flame flicker" (`Settings.light_flicker`, default off) only swaps in the 1 px lean frame
every 0.7 s. Bloom = a steady additive, unshaded halo Sprite2D ("Bloom") on each light (Squid's `<kind>_e.png` mask when
present, else a soft disc); there is no WorldEnvironment glow. Caves: `main.light_want()` lerps CanvasModulate toward a cave dark that is cooler and lifted in the Frost
biome (0.42, 0.44, 0.55), lifted up to 35 % under open sky (`sky_openness`), and never above the surface light.

## Back walls (own layer, like Terraria)
`World.back_walls` (cell -> wood | stone) draws on each chunk's `bw` TileMapLayer (z -4, between the cave backdrop and
the terrain; no collision, not in the tile diff, saved as `back_walls`). Wood: house_32 `backwall/wood_a` / `wood_b`,
`wood_wainscot` on the floor row; stone: stone_32 `backwall/a` / `b` / `wainscot`. The starter house interior paints on
the same layer. Wood back wall: 1 wood -> 4 by hand; stone: 1 cutstone -> 4 at the bench. Q / BLK selects one, R / PUT
places it (aimed cell, else behind you), holding F / DIG on a cell with no block takes it down (item back). Back walls
never change solids, `built` or raid paths, so a holey back wall never lets raiders in. Deep cave backdrops draw their
own cobble stone (Squid's frost mock) instead of the flat #26262d.

## Ice / frost (`WorldGen._place_ice`, post-pass on its own "ice" / "frost_props" streams)
Runs after every other stage, so GEN_VERSION 6 / STREAM_VERSION 5 terrain is unchanged; it only turns tiles into ICE
(plus open water cells of partly frozen pools). Frost is a real biome (`Biome.FROST`, BIOME_NAMES "Frost"): the reach's
columns are relabelled Frost after the pass (HUD "Frost reach", Ashwood's spawn table, calm ambience). Per-biome density
(World Creation, None / Low / Normal / High, default Normal = the classic mix bit for bit, golden checksums in the tests):
Ashwood / Cutstone scale their band widths after the same rng draws (None gives the band to the other biome); Frost
scales the reach width (x0.6 / x1.5) and High adds a reach. A frost reach (1 band, 2 on Large, width x Biome size, Ashwood preferred)
gets surface ice patches and frozen cave pools (1-2 rows, never deeper: Chaz's call; 2 air rows above, some partly frozen); Wild / Riven worlds add
2 / 3 small ponds on the highest 30 % of the ground. `ice_clear(x)` keeps the spawn valley, house lot, nave and camps
free. Art: TileSet source 3 (`TilesetBuilder.SRC_FROST`) is Squid's sheet rows 20-28; `World.frost_art` paints snow tops
(snow_grass / snow_dirt edge_n, fade_e / fade_w at plain grass), pond pieces + glazed join walls, water, and static props
(icicles under ceilings, shrubs / rime rocks on ground). Pond ice is ICE, so friction 0.15 comes from `blocks.json`.

## Touch
`TouchControls`: USE (interact) shows only when something is in reach (`main.can_interact`); every button hides while a
panel or menu holds the input. List panels: drag the list to scroll (the drag's release never picks a row); hold - / +
to repeat (0.4 s, then every 0.08 s).

## Cards
`cards.json` carries `element` (fire / frost / gale / arcane / shadow). Hand chips draw Squid's 64×40 `assets/cards/chips/chip_<id>.png`
under the text (dark wash on the text side); frames/full 80×112 cards are copied for the deck screen.
Spellbook (`scripts/ui/spellbook_panel.gd`, B / pause menu / touch BOOK): Deck tab removes, Cards tab adds owned copies;
deck 1-100 (`Deck.validate`), hand 5. The hand is redealt once when the book closes (`Player.rebuild_deck`, Charge kept);
the book refuses mid-raid, in the nave fight, or mid-cast.

## Lit pixel-art rendering (`scripts/render/render_fx.gd`, `shaders/world_grade.gdshader`)
Support for Squid's refine pass (STYLE_RULES.md); art drops in by file name, pivots and atlas coords unchanged.
- Variants: `RenderFX.pick(cell, n, salt)` (32-bit position hash) picks fill rows in `TilesetBuilder.coord_for`, wall
  fill_b, trunk mids and pool surfaces. New variant rows go in `TilesetBuilder.FILL_ROWS` / `TOP_ROWS` per id (raise
  `VARIANTS` if a row index passes 5).
- Nearest + snap: project default filter nearest, `snap_2d_transforms_to_pixel` + vertices; `CameraRig` follows on a
  float `exact` and sits on whole pixels (under 1 px of ease left it lands on the goal in one step, so the
  snapped camera never creeps 1 px at a time; an idle look-ahead under 1 px snaps to 0); backdrop parallax (`far_offset`, `ridge_x0`) scrolls in whole pixels.
- Normal maps: `RenderFX.lit(tex, path)` returns a `CanvasTexture` with `<name>_n.png` when it exists (and the tier
  allows), else the plain texture. Used by the terrain atlas (the `_n` sheets composed cell for cell, flat normal
  elsewhere), wall / frost sources, RaidPiece, HeroLayers and CreatureArt. Sprite caches pick up a tier change on the
  next load; tiles switch at once (`TilesetBuilder.apply_tier`).
- Sun: one `DirectionalLight2D` (main.sun) from the top left, eased over seconds, fading with depth / night. With the
  normal-mapped atlas it runs at `SUN_ENERGY_LIT` 0.8 (Chaz) and the surface ambient tints toward `SUN_AMBIENT` so
  shadowed faces stay cool; without normals it stays at 0.14. Point lights sit at `POINT_LIGHT_HEIGHT` 80 so they still
  light normal-mapped faces.
- Highlight cap (Chaz, 246): `shaders/highlight_cap.gdshader` on CanvasLayer 3 (above the world, below the HUD), a
  static soft knee from 0.86 that keeps hue and never lets a channel pass 246. `tools/check_highlights.sh` renders
  forest / frost_cave / torch_room clean (`--clean`: no HUD / cursor, flame rects in `<shot>.json`) and fails on any
  non-flame pixel above 246 -> `docs/shots/render/highlights.json`.
- Emissive (`_e` masks): a sparse unshaded `Emissive_x_y` TileMapLayer per chunk mirrors the fg cells whose `_e` mask
  has lit pixels (`TilesetBuilder.emissive_tileset`, CanvasTexture specular = mask, `world_grade_emissive.gdshader`),
  so ore glints read in the dark. Off on the low tier; a chunk loaded on low gets its layer when the tier returns.
- Characters (refine step 3): every creature / boss / NPC / hero strip loads through `RenderFX.load_lit` (its `_n`).
  Strips with an `_e` mask (embers, kiln, lantern, furnace / heart, spell cores) get an unshaded emissive pass:
  `CreatureArt.draw_frame` draws the same frame again on a child canvas item of the entity (RenderingServer,
  `RenderFX.emissive_material()`, specular = mask), cleared on the first draw of each frame; the hero's accent runes use
  `PaperDoll.glow`, an unshaded palette twin of the accent layer (`palette_swap_emissive.gdshader`). Off on low.
  Hero creator palettes (`data/creator_options.json`) carry Squid's refined `stops4`; the grey sources are unchanged.
  `tools/check_highlights.sh` also renders `lineup` / `lineup_night` / `chars_cave`; the shot's `<shot>.em.png` (the
  `_e` pixels as drawn, from `CreatureArt.em_log` + the hero glow) is the only place besides flames allowed over 246.
- Auto-tiling (Squid's `terrain_set_0` peering): natural dirt / grass (forest), stone (cave), ash soil, leaves and
  loose ice paint from the sheet source (`SRC_FROST` = riven_tiles_32 itself) through `World.terrain_art`: 8-neighbour
  bits (ground joins any solid cell, leaves join leaves / trunks) -> `TilesetBuilder.terrain_piece` (exact peering,
  else the closest corner set, else `SIDE_FALLBACK` for the 1-wide shapes forest / cave have no art for: column middle
  -> fill, top / row / single -> edge_n, bottom -> edge_s, row ends -> outer corners). Equal-peering variants
  (fill_a-d, edge_n_b/c, edge_s_b) are position-hashed. Dug dirt keeps a plain top (north counts as joined); frost-reach
  dirt uses the snow_dirt set; snow caps use outer_nw / outer_ne / col_top at cliff ends. Canopy pieces with an open
  north are one-way tops. `set_tile` repaints all 8 neighbours. Bedrock, ore, cut stone and trunks keep source 0.
- Halos: `RenderFX.flame_halo(kind)` = the light piece's own art (house_32 decor/<kind>_0, _1) kept only where
  `house_32_e.png` is lit, placed on the art; `RaidPiece` swaps the frame only when the flicker toggle is on.
- Caves grade at `CAVE_GRADE_STRENGTH` 0.4 (Squid's cave previews are ungraded); point lights at height 160.
- UI / cards (refine step 4, STYLE_RULES §10): `UiKit.make_theme()` ends in Squid's `scripts/ui/ui_skin.gd`
  (StyleBoxTexture skin: plum secondary buttons, brass `PrimaryButton`, `SelectedButton`, fields, scroll bar, check
  boxes; cream text). The creator uses `UiSkin.selected()` / `normal()` for chosen options and a brass Confirm;
  `SwatchTile` draws Squid's swatch frames. `hud.gd` (Squid's `hud_step4.patch`): HP frame / fill, charge diamonds,
  cost pips, chip frames with a steady brass cue frame (no white flash), a cream cast bar and the deck / disc plate.
  `ListPanel.skin_button` takes the `_hover` pieces (tabs, rows, buttons). `tests/skin_check.gd` loads every piece.
- Refine step 2 variants: atlas rows 6-9 come from Squid's rows 29-32 (`TilesetBuilder.EXTRA`), picked by
  `FILL_ROWS` / `TOP_ROWS`; stone / wood / house back walls hash over fill_a-d. Dug-out surface back walls use the
  biome walls (frost 14, ice 16 under pools, ash 15 in Cutstone); deeper caves keep the cobble (Chaz).
- Biome grade: `world_grade.gdshader` on every chunk TileMapLayer; `assets/luts/<ashwood|cutstone|frost>.png` (256x16,
  16 slices of 16x16, x = b*16 + r, y = g) or identity (neutral default). A per-column weight map blends borders over
  13 columns. Static (no TIME). `caves.png` blends in by depth (from 3 to 8 tiles under the surface, via the weight
  map alpha).
- Painted parallax (`scripts/ui/backdrop.gd`, `assets/bg/`): far 0.08 / mid 0.2 (Chaz) / near 0.3 (Squid suggests 0.4,
  pending Chaz), whole-pixel scroll, 2 s crossfade between biomes, caves set by depth. The haze is drawn at runtime on
  the far layers (silhouette tint), so the Haze toggle still works; `caves_near_e` adds a steady halo with Bloom only.
  The procedural ruins / hills are the fallback when a set is missing.
- Mining cursor: `assets/ui/cursor_tile_32(_blocked).png` plus a 30x3 progress strip under the cell, steady (no pulse).
- Haze: `Settings.haze` (default on, comfort toggle) lifts only the far ruins (35 %) and hills (16 %) toward the sky.
- Tiers: `RenderFX.tier()` = full (desktop) / mobile (phones, same features) / low (no normal maps, bloom, grade or sun).
  `Settings.gfx_quality` auto | full | low ("Low graphics" toggle). On a phone in auto, `main.perf_watch` drops to low
  once after a 5 s average above 22 ms. Perf: `tools/perf_render.sh` -> `docs/perf/render_perf.json`.

## Canopies (world v7, `WorldGen._canopy_tree`)

Art: Squid's leafy redraw (riven_tiles_32 row 35, ids 280-287) adds same-peering variants of fill / edge_n / edge_s / edge_w / edge_e / col_mid; `TilesetBuilder.terrain_pieces` pools them by peering and `terrain_piece` position-hashes between them, so no code mapping is needed.
- `WorldSettings.gen_version` is saved with each world. New worlds get `GEN_VERSION` (7); a save keeps its own, and a
  save without the key loads as 6. Worlds regenerate from settings and replay the tile diff, so a v6 world rebuilds its
  v6 trees exactly (`tests/fixtures/world_v6_seed4242.json` was written by the v6 build and must hash identically).
- v7 crowns are leafy: 3-5 rows, a style per tree (tiered / lopsided / spread / twin top) from the "canopy" stream,
  per-side jittered tier widths, edge bites, a top notch, 1-tile holes, and 0-2 twig trunk tiles on the top / a ledge
  (painted with the forked `trunk/top`). Crowns never fuse (one air cell between trees), keep `CANOPY_HEADROOM` (2)
  open cells over the ground, stay `HOUSE_KEEP` columns off the house, and `_prune_canopies` removes a whole tree that
  ends up over a structure or without headroom. `crown_is_open` (sky inside the crown) is required for every tree.
- Leaves stay one-way tops (Down+Jump), trunks / twigs non-solid. Squid's redrawn leaf pieces drop in via the sheet.

## HUD + list panels (step 5)
- Inventory: Squid's `hud_plate_9s_24` sized to its 6 lines (9 px, no outline on the plate; widths cached); a back-wall
  pick shows one outlined line under it. The biome name stays top left; seed + tier moved to the pause menu title.
- `HUD.footprint_rects()` / `footprint_area()` model every rect the HUD draws; the test keeps the new layout at or
  under the legacy layout (`legacy = true`) for desktop / touch / back-wall / 4-digit states.
- Shop / bench / spellbook (`ListPanel`): 360x232 frame at (140, 58) with tabs + Close on its top edge (footprint
  360x258 < the old 360x260), 222x44 rows (icon, name over info, coin + price), a right column with the coin count,
  glyph steppers, quantity, message and Confirm. No focus ring on open; the first ui_up/down/left/right focuses the
  first row, and refresh keeps focus on the same row.

## Step 6: plate, twigs, touch, spell variety, enemy AI
- **HUD plate** (`hud.gd plate_texture`): every painted pixel a uniform 82 % alpha (steady, no blur, same size). Keyboard hint
  lines show for the first 20 s and on F1 / Pause > Help, then fade linearly over 1 s (`hud.hint_alpha`). Coverage gate
  `tools/check_hud_cover.sh` (hide-HUD frame diff after the fade, limit 22,141 px overview) runs inside `tools/check.sh`.
- **Twigs** (`World.twig_art`, tiles 288-295 `twig/`): art-only decor on AIR / TRUNK cells round v7 crowns (branch_l/r, tuft_top,
  sprig_hang); no collision, saves and raid paths untouched; Squid's `_peer` patch applied.
- **Touch** (`scripts/ui/touch_controls.gd`): floating stick (left 40 %, dead zone 18 %, base clamped at/above its rest row) or
  d-pad (`DPAD_C`); right-thumb `CLUSTER` tucked in the bottom-right corner (JUMP 64 / ATTACK / CAST / USE / DODGE / PARRY / HVY, all Squid art,
  52 px), 8 px clear of the hand row, every card hit area and the deck plate (moves right of the hand
  left-handed); menu row 40 px; Squid's atlas at native
  size, 0.55 opacity, nearest; tap-to-select cards, tap tiles to mine / place, optional auto-aim. Settings > Comfort > Touch layout.
- **Status** (`scripts/systems/status_set.gd`): haste / ward / empower / regen, slow / weaken / vulnerable / root / burn / poison;
  re-apply refreshes to the longer timer and stacks to the cap. Steady icon rows on the HUD and above foes.
- **Spell shapes** (`Spells` kinds `shape` / `buff`): range bands melee 32 / short 72 / long 160 / projectile 220; areas single,
  cone, line, self_circle, target_circle; steady area preview while a card is selected (`Player._draw_aoe_preview`).
- **Enemy AI** (`Enemy._chase`, data `enemies.json` "ai"): pattern melee / ranged / rusher, a range band and a rest pause; sub-state
  `ai` idle / approach / hold / strafe / retreat / rest inside S.CHASE, WINDUP / RECOVERY for the attack.

## Step 7: gear (`scripts/systems/gear.gd`, `data/gear.json`)
- **Slots** on `CharacterData.gear`: head / body / feet + trinket_1..3 (the 3rd opens when `bosses_beaten` has the Embercantor
  or the downbeat card is owned). Unworn pieces live in the pack (inventory ints). One of each trinket at a time.
  `Gear.equip / unequip` -> `Player.gear_changed()` (lamp, deck gain / hand size, doll overlays). `Gear.fx(ch)` sums
  numbers and ORs flags; `Player.g(key)` / `has_fx(key)` read them.
- **Effects** (Player): run_speed, safe_fall_tiles (fall damage is new: safe 12 tiles, 4 HP / tile, never lethal),
  air_jumps (second jump at 70 % height), glide (Jump held while falling, fall <= MAX_FALL / 3), grapple_tiles (pull to a
  solid tile <= 8 tiles, 220 px/s, normal camera follow), ice_grip + wall_cling_s, dash_tiles + dash_cd (Ember Sprint),
  lamp_tiles (steady PointLight2D), reach_tiles, magnet_tiles (Drop), mine_speed, compass (HUD edge arrow,
  `Settings.compass_mode` home / biome / off, `CharacterData.visited_biomes`), raidbell_s (bell beside the raid pip),
  hand_size (6 cards -> 52 px chips, same footprint), charge_gain, thorns (non-raider foes only), parry_frames,
  bonus_drop (Keeper's Satchel: 15 % one extra drop per natural tile mined, `Player.harvest_rng` seeded per world).
  Fall damage has a Comfort toggle (`Settings.fall_damage`, on by default, saved).
- **Crafting**: station hand / bench / anvil (`Gear.recipes_at`, `why_not`, `craft`). Bench panel "gear" tab, the C hand menu
  lists hand gear, `AnvilPanel` = the Tinker's Anvil (slice bench recipe `tinker_anvil`, house tab, 1 per lot, Squid's 1x1
  piece (fits the starter house; the 2x1 tongs variant is kept unused in tinker_anvil_32 cols 1-2), furniture: never
  part of room validity). Trader recipes: `Shop.roll` adds 2 seeded `recipe_<id>` entries (drawn after the
  older stock so old shelves keep their seeded counts); each dawn restock replaces them; buying learns
  `CharacterData.gear_recipes`.
- **Materials**: rime_shard (natural ice blocks; non-raider Glasschoir 0-1; any non-raider foe dying in the Frost reach 1),
  ember_resin (1 in 3 Ashwood trunk cells, decided by the cell + seed).
- **Pack** (`Pack`, user steer 2026-11-30 11:14, Terraria-style): 40 slots = the hotbar row (slots 0-7) + 4 backpack
  rows of 8; `Player.inventory` (id -> count) stays the one truth every system reads, `Player.slots` is its layout,
  reconciled by `Pack.sync` on read (gains top up that id's stacks, then the first empty slot, hotbar first; spends come
  off the selected hotbar slot, then from the back). Stacks 999, gear 1. `Player.cursor` = the stack held while moving
  (still counted), `Player.trash` = the trash slot (not counted). A full grid leaves drops on the ground
  (`Player.room_for`). Saved as `CharacterData.pack_slots` + `hot_sel`; old saves migrate in sort order.
- **Hotbar** (HUD, top left x 8-356 / y 36-76, 40 px slots 4 px apart): steady 1 px ring, icon, count; the selected slot
  a steady 2 px brass frame. Select (Chaz 12:48): tap, wheel, [ ], or Q / pad BACK (next filled slot); no modifier+digit
  combos (Shift is parry only; 1-6 stay the spell keys). Pad d-pad left / right stay movement and LB / RB are spell_2 / parry, so the pad hotbar is Back only. While parry
  is held no card casts from any source (`Player.try_cast`). It replaced the top-right pack plate; biome line / trinket icons / hint lines moved under it.
- **Inventory panel** (`InventoryPanel`, V / touch PACK / Pause > Inventory; replaces the Worn / Gear / Pack tabs): the
  grid opens under the hotbar row in place; Head / Body / Feet + trinket column (Squid's 48 px equip frames 9-sliced
  to 40), Sort (backpack rows only), Split, trash, held stack, compass arrow toggle, and a crafting list of what the
  stations in reach (hand; bench / anvil within 4 tiles) can make now. Tap pick / place / merge / swap, long-press
  (0.45 s) / Split / right-click = half, double-tap or Shift+click gear = wear (the replaced piece takes its slot),
  Shift+click = hotbar <-> backpack. Touches are handled as presses; Godot's emulated mouse copies are skipped.
- **Gulth** (`Gulth`, user / Chaz 11:41): the gold currency. Shown as Gulth everywhere; the item id stays `ash_coin`
  so saves, recipes and stock load 1:1. Every enemy drops it by toughness (small 2-5, Keywarden / Glasschoir 8-15,
  Embercantor 60-80) as steady coin drops (one fixed glint pixel, no bob, drawn once) the magnet pulls in. HUD
  counter right of the hotbar (x 365, y 46); the pack shows "Gulth N". Peddler: buys at `shop.base` (wood 1, stone 1,
  cutstone 2, ember ore 4, ice 2, rime / resin 6; dirt won't sell), sells at `shop.markup` 3x; trader recipes 50-80
  (Raidbell recipe + craft = 68 Gulth = 3.0 settled raids at 22.5 each, tested).
- **Chests** (`WorldGen.chests`, gen v8 = `CHEST_VERSION`): a read-only post-pass on its own stream, ~1 per 60-80
  columns (surface ruin floor or cave floor) + a 40 % deep-cave extra per stretch; never near spawn / house / nave /
  camps or in water. Loot rolled at gen from the seed (15-45 Gulth, deep 40-60; biome material; recipe 12 % / 25 %
  deep, card page 10 % / 15 % deep; known ones turn into +15 Gulth). `WorldChest` nodes, E / touch USE opens once
  (`World.opened_chests`, saved as `chests_opened`). v7 and older worlds keep their terrain and get no chests (the
  whole map is generated at creation, so there are no ungenerated chunks to add them to); such a world shows a steady
  one-time "Chests appear in new worlds." plate (`HUD.show_note`, `World.chest_note_shown`, saved). Art: Squid's
  `assets/gulth` (biome chest rows Cutstone / Ashwood / Frost, coin face frame 0 only: nothing spins; 12 / 16 px HUD
  coins; Sell tab icon). The coin pile sprite is in but unused (coins drop one by one).
- **Use / Mine touch button**: the user's own pickaxe art (`assets/touch/user_pickaxe`, copied byte-for-byte into
  `single/btn_use_*` and the atlas; import `fix_alpha_border` off so even its 1-alpha edge pixels stay as drawn).
  Squid's previous Use art loads from `assets/touch/squid_fallback/` if those files are missing.
- **Text cap** (`RenderFX.ui_col` / `cap_theme`): every UI colour (HUD text, card tags, labels, floats, Godot's default
  and our themes) is scaled to <= 246 with the hue kept; `tools/check_highlights.sh` also renders 8 HUD-on shots where
  nothing at all may pass 246.
- **Doll overlays** (`PaperDoll.set_gear`): Squid's wearables batch in `assets/player/layers/{boots,cape_back,cape_front,pack,headwear}/<id>`
  (same rig, frames, pivots, body types); boots / cape replace the creator piece while worn, pack goes after top,
  headwear after hair; item palettes `assets/player/palettes/gear`; _e masks get a steady unshaded twin.
- **Saves**: old characters load with empty slots; wrong-slot / doubled pieces go back to the pack; unknown ids drop.

## Tiles
Leaves: the canopy-top variant (`edge_n`, atlas row 2) has a one-way collision polygon on TileSet physics layer 1
(`TilesetBuilder.LEAF_TOP_LAYER` = 8). Only the player's mask has it; down + jump drops through (0.25 s). Ice friction
0.15 comes from `blocks.json`. The starter house back wall uses `stone_32` backwall art once most of its walls are stone.

## Tests
Test and shot runs save into `user://scratch/run-<pid>/` (`Saves.root`) and delete it when they finish.
`tools/publish_web.sh` exports, runs `tools/web_smoke.js` (headless Chromium, phone landscape, touch: title -> character
-> world -> in game -> MENU -> BOOK -> tab hidden autosaves -> reload keeps the character + world; any console error or timeout fails) against the local build, deploys to gh-pages,
waits for Pages to serve the new `version.txt`, then runs the same smoke against the live URL.
`tools/test.sh` (headless, `--fixed-fps 60`, 366 checks; duels run on a flat stone pad), `tools/check.sh` (boot main and the title screen, 120 frames each), `tools/shots.sh` (xvfb screenshots).
