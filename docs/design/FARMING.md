# Farming and cooking (batch 7)

Original crops, tools and food. Plots are a saved world overlay, not worldgen tiles, so `GEN_VERSION` stays 11 and the tile checksum does not change when you till, plant or harvest.

## Plots

A Rillhoe tills `ASH_GRASS`, `DIRT`, `FEN_GRASS` or `ASH_SOIL` when the cell above is air. The tilled face is a steady brown strip on the ground (darker when watered). No pulse, no flash.

Plant a seed on an empty plot. Growth ticks at dawn if the plot was watered by a Rillcan or by rain, storm, mist or snow that day. Unwatered plots stay put. Mature crops harvest into 1–2 of the crop and sometimes a seed; the soil stays tilled.

Breaking the ground (or filling the air above) clears the plot.

## Crops and seeds

| Crop | Seed | Days | Seed sources |
| --- | --- | --- | --- |
| Embergrain | Embergrain seed | 2 | Ashsprig (chance on gather, or 1:1 at the bench), Peddler, Peddler quest |
| Rimeleek | Rimeleek seed | 2 | Rimefrond, Peddler |
| Cinderpod | Cinderpod seed | 2 | Cinderspore |
| Veilshoot | Veilshoot seed | 3 | Veilfrond (Pale Fen) |
| Siltgrain | Siltgrain seed | 2 | A low extra chance on a fishing catch (does not change the fish itself), Peddler |

## Tools and station

- **Rillhoe** and **Rillcan** — made at the workbench. The can holds 8 uses and refills when used on fishable water.
- **Ashhearth** — 1×1 house kit (bench recipe, one per lot). Use it to open the Cook panel (40 px rows, confirm is "Cook"). Furniture only: it never counts toward room validity.

## Well fed

Cooked food eats into a single **well fed** slot, separate from StatusSet draughts. Eating another dish replaces the current one; a draught can stay on at the same time. The HUD shows a reserved plate to the right of the draught row, with a steady shortening bar (no pulse).

| Dish | Ingredients | Duration | Effect |
| --- | --- | --- | --- |
| Emberloaf | 2 Embergrain, 1 wood | 120s | +10% run speed |
| Rimebroth | 2 Rimeleek, 1 Ashfin | 150s | +1 armor |
| Cinderpie | 2 Cinderpod, 1 wood | 120s | +20% mine speed |
| Veilstew | 2 Veilshoot, 1 Pale Blind | 180s | a small lamp |
| Siltcake | 2 Siltgrain, 1 wood | 120s | +2 magnet tiles and a little extra drop luck |
