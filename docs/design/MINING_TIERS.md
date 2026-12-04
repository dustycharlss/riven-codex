# Mining tiers (Terraria batch 2, STEP 1)

Original names only. The four picks are **Splinter**, **Ashiron**, **Emberlock**, and **Cantor**. There is no second ore in this step (BIOMES_WORLDGEN.md: don't add one until a recipe needs it). Ember ore stays the late vein; the first Emberlock is crafted from Peddler / chest / drop ember ore, then you can mine veins.

## Power

| Tool | Id | Power | Station | Recipe | Unlock |
|---|---|---|---|---|---|
| Bare hands | — | 0 | — | — | — |
| Splinter Pick | `splinter_pick` | 35 | hand | 8 wood, 4 stone | — |
| Ashiron Pick | `ashiron_pick` | 55 | bench | 8 cutstone, 4 wood | — |
| Emberlock Pick | `emberlock_pick` | 80 | bench | 8 ember ore, 6 cutstone | — |
| Cantor Pick | `cantor_pick` | 110 | Tinker's Anvil | 12 ember ore, 8 cutstone, 2 ember resin | Embercantor beaten |

The mine button uses the **best pick in the pack** automatically (it is its own action, so you don't have to take a pick off the hotbar). Picks stack to 1.

## Block minimums (`min_pick` in `data/blocks.json`)

| Tile | min_pick | Notes |
|---|---|---|
| dirt, ash grass, ash soil, trunk, leaves, plank, ice | 0 | Bare hands. A pick still speeds these up. |
| stone | 35 | Splinter |
| cutstone | 55 | Ashiron |
| ember ore | 80 | Emberlock (first ore comes from the Peddler, chests or drops) |
| bedrock | unbreakable | hardness -1, any power |

`hardness` is still seconds at Splinter power (35) = 1.0×, which is the old timing. Faster picks scale as `power / 35`. The Ironbark Pick Charm's +30% still applies on top when the tile is allowed.

## Refusal

A tile stronger than your best pick never chips. A steady HUD note, **"Needs a stronger pick."**, appears once per target per hold. No flash, no float, no pulse. It clears on its own like the other notes.

## Art

Four 32 px icons in `assets/icons/<id>.png`, drawn for this step (not from assets-incoming), cap 246. No new world tiles.

## Saves

No worldgen change, so checksums and old worlds are unchanged. Old characters have no pick until they craft a Splinter (8 wood, 4 stone, by hand).
