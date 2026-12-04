# Sky weather (batch 6)

Original names. Comfort: no lightning, no shake, no flash, no snap darkening, colours cap at 246. Camera is unchanged.

## States

The Relentless overlay (clear / overcast / ash haze, 20 s fades, no combat modifiers) is unchanged and still applies only to Relentless characters.

Sky weather runs for every difficulty, unless Comfort → Weather is off (default on):

- **Clear**
- **Rain** — a slow, sparse fall. In a frost column this becomes **Snow** (same roll, different look, catch, and critters).
- **Storm** — a slightly thicker, wind-blown fall and a darker sky. No lightning, no flash, no camera move, no shake.

A **forecast** line sits beside the biome name: `Rain`, `Snow`, `Storm`, or `Rain due` when the next bout is within 45 s.

Fades (including any darkening) take **2.5 s**. Rain and storm tints only darken; they never raise a channel.

## Particles

| Kind  | Count cap | Fall speed |
|-------|-----------|------------|
| Rain  | 10        | 32 px/s    |
| Snow  | 8         | 18 px/s    |
| Storm | 14        | 40 px/s, 10 px/s drift |

Reduce motion and the existing Weather visuals toggle hide particles. Comfort → Weather off keeps the sky clear (no cycle, no tint, no weather fishing or spawns). Old saves default to clear.

## Fishing

Weather-only catches, rolled in still water while that weather is up (the basin biome still picks snow vs rain):

- Rain: **Dripfin**
- Snow: **Stillwhisk**
- Storm: **Squallscale**

## Critters and foes

Harmless critters (despawn when the weather ends, no combat):

- Rain: **Puddleskip**
- Snow: **Stillmoth**

Foes (surface roamers, only while that weather is up; not on the regular spawn table):

- Rain: **Rillskulk**
- Snow: **Rimegnat**
- Storm: **Galescour**

## Stress

The official stress scenario sets a storm (fully on, so the gate measures the particle and tint cost).
