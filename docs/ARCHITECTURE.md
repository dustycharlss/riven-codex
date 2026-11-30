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

## Audio
Buses (`default_bus_layout.tres`): Master → SFX → Combat | Spells | Foley; UI is a sibling of SFX. `Sfx.play(event)` picks a
random `_0N` variation (never the same twice in a row) with ±5% pitch; `data/sfx.json` maps events/cards → files and gain
(pickaxe/block break +3.5 dB; Gale Lift uses dodge_whoosh until the wind set).

## Camera / comfort
Exponential follow (speed 2.4), long look-ahead blend, vertical deadzone, **no zoom, no shake** (shake slider defaults to 0),
hit-stop is animation-only. Framing is set by internal resolution (640×360), never camera zoom.

## House raids (planned)
Raiders are reskinned slice enemies (Cinderhide, Pitchurn). Timer in world save; disabled when frequency ≤ 0.

## Tests
`tools/test.sh` (headless, `--fixed-fps 60`, 84 checks), `tools/check.sh` (boot main 120 frames), `tools/shots.sh` (xvfb screenshots).
