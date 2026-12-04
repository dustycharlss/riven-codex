# Buff potions (Terraria batch 2, STEP 4)

Original names. Five draughts are mixed at a **Wortalembic** from herbs that grow in the world. Drinking one applies a timed buff. Timers are the existing steady StatusSet bars (they only shorten, no flash or pulse). Every new colour is capped at 246.

## Wortalembic

A 1×1 house kit (like the Emberkiln). Recipe at the workbench: 6 cutstone, 4 wood, 2 ember ore. One per lot. Use / E opens the alembic panel. Station id: `alembic`.

## Herbs (worldgen props, not new solid tiles)

Passable plants on air cells, seeded with the world, gathered with Use / E or the mine button when you stand in the cell (one herb, the prop goes). They are not furniture and not part of room validity.

| Id | Name | Where |
|---|---|---|
| `ashsprig` | Ashsprig | Ashwood surface grass, common |
| `rimefrond` | Rimefrond | Frost surface, uncommon |
| `cinderspore` | Cinderspore | Cave floors (not the nave, house, or camps) |

The Wortstill already sells reagents; they do not sell these herbs (you pick them). Old saves keep their world: herbs appear only in worlds generated after this step (same `GEN_VERSION`; props are placed in the decorate pass from the seed, so a re-open of an old save regenerates gen from settings and will grow herbs). If that would surprise old exploration, herbs are generated in `_decorate` from the existing seed streams and show up when that world is loaded from settings + tile diff — same as other decorate. Acceptable: decorate already isn't stored in the tile diff.

## Draughts (all at the Wortalembic, 1 stillflask + herbs)

**Stillflask**: 1 cutstone → 2 flasks, at the alembic (or 1 ice → 2 in a pinch — just cutstone to keep it simple).

| Id | Name | Ingredients | Buff | Duration |
|---|---|---|---|---|
| `reedpace` | Reedpace Draught | 1 stillflask, 2 ashsprig | haste (move ×1.3, existing) | 30 s |
| `shellbrew` | Shellbrew | 1 stillflask, 2 cinderspore, 1 cutstone | `shell` (hits taken ×0.8) | 30 s |
| `mendwort` | Mendwort Tea | 1 stillflask, 1 ashsprig, 1 rimefrond | regen (existing) | 20 s |
| `veinlight` | Veinlight Tincture | 1 stillflask, 2 rimefrond, 1 ember_resin | `veinlight` (spelunker) | 45 s |
| `hymnbrew` | Hymnbrew | 1 stillflask, 1 cinderspore, 1 ashsprig, 1 ember_resin | empower (existing) | 20 s |

Use the selected draught (the usual Use / place button, or tap the stack) to drink it. Re-applying refreshes the timer the usual StatusSet way. No flashing, no screen pulse.

## Veinlight (spelunker)

While the buff is on, ember ore (and world chests that have not been opened) within 24 tiles get a steady unshaded highlight, colour `#c8b46a` (capped), no animation, no bloom pulse. The highlight is a 1 px outline plus a soft fill at low alpha. Comfort: nothing moves or flashes; Bloom does not have to be on to see it.

## Design calls

- Five draughts, at the top of the brief's 4–5 range.
- Herbs are gatherable props, not new atlas tiles, so the tileset and min_pick table stay as they are.
- `shell` is a new defence buff (not Ward, which is a spell absorb pool). Veinlight is a new id. Haste, regen and empower reuse the spell buffs so the HUD row stays one set of icons.
- Stillflask is a crafted bottle, not a world drop, so potion recipes have a clear station cost.
