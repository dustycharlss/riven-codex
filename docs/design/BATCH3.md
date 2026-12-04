# Terraria batch 3 (2026-12-04)

Five approved extras. Original names. Comfort: no flash, no pulse, colours capped at 246. Old saves get sensible defaults. GEN_VERSION becomes 9 only because the guaranteed vein and a Cinderblight crater can change tiles; old worlds keep their terrain and get a one-time steady note.

## 1. Latchwright (rescued tinkerer)

Per world, a Latchwright is bound in a cave (own `_rng("latchwright")` stream, air prop, no tile writes, skips spawn / house / nave / camps). Use / E or the interact button frees them. They then wait for a queued valid room and move in at dawn, same path as the Salvewright (they never auto-take the starter house). Unlock is `world.latchwright_freed` (per world, not a travel flag).

Shop (tinker goods): ember bars, a Tinker's Anvil, and recipes for the Ironbark Pick Charm and Deepreach Gloves. Buys ember bars, ore, wood, and cutstone. Neighbour: likes the Peddler (the Peddler already likes any company).

Art: Peddler rig, brass and soot palette, cap 246. Bound world sprite is a still first idle frame with ropes.

## 2. Mossstep and Gloamsee

Mixed at the Wortalembic, same drink rules as the other draughts.

| Id | Name | Buff | Time | Recipe |
|---|---|---|---|---|
| mossstep | Mossstep Draught | `mossstep` — no fall damage | 45 s | 1 stillflask + 2 rimefrond + 1 ashsprig |
| gloamsee | Gloamsee Tincture | `gloamsee` — lift dark areas | 60 s | 1 stillflask + 2 cinderspore + 1 rimefrond |

Gloamsee amount lerps toward on/off over 2.5 s (no sharp ramp). Only cave / dark mixes are lifted, toward a still muted colour under 246. Glyphs: M and G.

## 3. Cinderblight

World Creation density 0–3 (Off / Low / Normal / High). Default 0, and 0 on Classic / Rich / Harsh. Missing save key = Off. In `GEN_KEYS` (it can place a crater). Turning it on marks the preset Custom.

When density > 0 and gen_version >= 9: a crater 40–80 tiles from spawn, Ashwood if possible, plus an 8-tile (scaled) blighted surface seed. Recolour of ash grass / soil / dirt / leaves / trunk (overlay + optional tile ids as needed); stone, cutstone, bedrock, and ember ore resist. Runtime spread one tile every 8–12 s on-screen, paused far away, blocked by cutstone, bedrock, and a 12-tile buffer around spawn, house, traders, and the nave. No extra blight enemies in this pass. No flash or pulse.

## 4. First-cave ember vein

gen_version >= 9 and `ore_abundance <= 0.6` only: four connected ember-ore tiles in the first cave within 80 tiles of spawn. Own stream, after ice, does not reshuffle earlier streams.

## 5. Felt-danger preview

One steady line on the World Create screen, recalculated when a stepper moves. It names the picked character's difficulty and the world tier, the hit multiple versus Settled/Standard (incoming × tier damage), whether raids are off / on / frequent, whether roams are off or thick, and whether Cinderblight is seeded. No motion, no colour-only warning.

Old-world note (gen_version < 9): "New worlds may have a first-cave ember vein and Cinderblight."
