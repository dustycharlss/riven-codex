# Fishing

**Status 2026-12-04:** live in this batch. Original names; no Terraria vocabulary. Comfort: no bite flash, no splash pulse, no minigame. A still wait, then a still catch note. Every colour channel stays at or under 246. Old saves need no migration: a world simply has no rod until you craft one, and existing basins are already fishable (no GEN_VERSION bump).

## Tools

- **Rillrod** (`rillrod`): a short reed-and-line rod. Crafted at the bench from 8 wood and 2 stone. One in the pack (does not stack). Select it and place/use toward water in reach.
- **Glowgrub** (`glowgrub`): bait. Crafted by hand from 2 wood. Stacks. A catch uses one if you have it; you can fish without, but rares almost never appear.

## How it works

Stand next to a fishable basin, select the Rillrod, and use it (R / RMB / place). The HUD shows a steady **Fishing.** note. After a short wait (about three seconds, seeded) you either land a catch, or **Nothing this time.** Moving, jumping, dodging, or leaving reach cancels the wait with **The line came in.** No camera move, no zoom, no shake.

A tile is fishable when it is:

- open frost-pool water (the existing `water_*` / sheet roles), or
- a still basin: at least three tiles of air over a solid floor, with two tiles of headroom, and not a house or back-walled room. Surface basins need open sky; cave basins need a ceiling.

You may also aim from the shore at an adjacent fishable tile (reach is three tiles).

## Catches by water

The table follows the basin, not the player's feet.

| Water | Common | Uncommon | Notes |
|---|---|---|---|
| Forest (Ashwood or Cutstone surface) | **Ashfin** | **Canopy Minnow** | Fresh surface water. |
| Cave pools | **Gloamscale** | **Pale Blind** | Underground basins, any biome. |
| Frost | **Rimefin** | **Ice-gill** | Frost columns, or any frost-pool water. |
| Cinderblight | **Sootscale** | **Cinder Eel** | A basin within four tiles of blight, including the crater bowl. |

Rares (with bait, a small chance; almost never without):

- **Naveshimmer Pearl** — a still, pale pearl. Sells well.
- **Wakebone Lure** — a pale hook-shaped bone. Sells well; not a second rod.

The Peddler buys the catch at the listed Gulth. Nothing here is a weapon or a buff.

Odds are seeded from the world, the basin cell, and the day, so the same cast is reproducible in tests.

## Art and comfort

Pack icons are original 32×32 stills, channels ≤ 246. While fishing, a single still 1 px line runs from the rod to the water. It does not bounce, pulse, or change colour. The catch is a float-text name and a HUD note, the same language as a herb pickup.
