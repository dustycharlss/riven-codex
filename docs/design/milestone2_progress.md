# Milestone 2 progress

Dec 28, 2026. Shipped on master to the live web build and the Android APK.

## 1. Milestone 1 art polish (Squid Batch A, 99 files)

Every file is copied into `assets/` with its 2x twin under `assets/hd/`.

- [x] **Utility cards** (`ore_pulse`, `stone_bridge`, `short_blink`): HUD chips, spellbook row icons, and the card art. The spellbook now shows the selected card's art in its right column (`scripts/ui/spellbook_panel.gd`).
- [x] **Smart cursor**: `btn_smart` / `btn_smart_on` touch buttons (normal and pressed) and the `cursor_smart_mine_32` / `cursor_smart_torch_32` reticles.
- [x] **POI props**: shrine, shrine_used, rescue_cage, trap_telegraph, trap_armed, cabin_crate and card_pickup. The shrine and card pickup draw their `_e` glow; a used shrine loses it.
- [x] **Delver**: `town_npcs.gd` points at `"art": "delver"` and the placeholder tint is gone. All eight clips load. The Delver's raid bolt leaves from `bolt_spawn` (mirrored with facing) and draws `fx_bolt`.

## 2. Two new bosses (Squid Batch B, 162 files)

`scripts/entities/field_boss.gd` is shared by `Rootwarden` and `Lodekeeper`; `scripts/systems/field_arena.gd` hosts the fight.
The bosses are called into the open world, so world generation stays at GEN_VERSION 13 and older saves can host them.

- Three phases (60 % and 30 % HP), each change a 1.6 s `transition` with super armour. Phase 3 opens the heart for 3 s (`heart_open`), taking x1.5 damage.
- `hurt`, `stagger` and `death` clips. Phase 1 stands still; phases 2 and 3 walk toward the hero along the ground.
- Hurtbox [60, 110] for both, matching the torso. Rootwarden's antlers reach about 143 px and sit above it.
- Phase 1 timings are Squid's; phases 2 and 3 shorten windup, delay and recovery by 10 % and 20 %.
- The fight ends on the boss's death, the hero's fall, or the hero leaving (900 px). Travel, autosave and raids wait during it.

### The Rootwarden (`rootwarden`), 320 HP, Ashwood, before the Embercantor
| Attack | Counter | Notes |
|---|---|---|
| `bough_slam` | parry | melee slam in front |
| `root_snare` | jump | floor line + `fx_root_snare` under the hero (a second snare from phase 2) |
| `seed_volley` | dodge | `fx_seed_volley` in front of the boss |

- Summon: **Roothollow Chime** (bench: 6 wood, 2 ember resin, 3 Gulth). Use on the Ashwood surface.
- Drops: **Heartsap Amber** (accessory: +1 armor, +10 % charge gain, +5 % run speed), 30-45 Gulth, 2-4 ember resin, and a spell page (utility or rare).

### The Lodekeeper (`lodekeeper`), 700 HP, deep caves, after the Embercantor
| Attack | Counter | Notes |
|---|---|---|
| `pick_fall` | parry | overhead cleave in front |
| `vein_quake` | jump | 128 px floor line + `fx_vein_quake` along it and under the hero |
| `shard_sweep` | dodge | `fx_shard_sweep` in front of the boss |

- Summon: **Deepvein Chime** (bench, after the Embercantor is beaten: 3 ember bars, 4 cutstone, 4 ember ore, 10 Gulth). Use in the deep caves (45 % of the way from the surface to the bottom of the world).
- Drops: **Lode Crystal** (accessory: +2 armor, +25 % mining speed, +3 tiles of light, +1 tile of reach), 80-110 Gulth, 2-4 ember bars, and a rare spell page.

### Tracking and saves
- Wins go into `bosses_beaten`; both bosses have Bestiary pages and an achievement (Root Felled, Lode Claimed).
- All boss chimes are now listed on the bench's gear tab.
- No new save fields. v11, v12 and v13 worlds round-trip unchanged.

### Emissive and comfort
Every boss clip and fx strip draws its `_e` mask at full strength by default. With Reduced Motion / Comfort on, the glow is softened to 70 % under the existing 246 cap, and bloom, shake and flash stay off.

## 3. Tests and shots
- `_milestone2` in `tests/smoke_test.gd`: polish art, Delver clips and bolt_spawn, boss art and timings, chime crafting and use, spawning, each attack's telegraph and counter, phases, heart window, death and loot, rematch, and save compatibility.
- Shots: `docs/shots/render/milestone2/` (`tools/shot_director.gd` scenes `m2_rootwarden`, `m2_lodekeeper`, `m2_polish`).
