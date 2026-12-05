# Pale Fen (batch 7, feature 1)

An original surface reach. Names are original to Riven Codex; this is not a Terraria biome.

## Theme
Still, pale wetland: sage grass over dark peat, palegleam ore in the stone under it, and a slow mist when the sky is raining or storming. Comfort: no flash, no shake, no camera zoom, colours at or under 246.

## Worldgen (GEN_VERSION 11)
- Own streams (`palefen`, `stillvault`). Worlds made at version 10 or older keep their terrain.
- One reach, width scaled by the Pale Fen density slider (None / Low / Normal / High). It never overlaps a frost reach, the spawn lot, the house, the nave or the cistern.
- Surface tiles in the reach become fen grass and fen peat. Some stone under the reach becomes palegleam (a new ore tier).
- The Stillvault, a reserved peat hall for The Veilwick, is always placed on gen 11+, preferably inside the reach.

## Contents
- Tiles: fen grass, fen peat, palegleam. Simple original art in `assets/tiles/palefen_32.png` (no official peering set or normal maps yet).
- Grade: a mild green-gold LUT (`assets/luts/palefen.png`). The weight is `1 - (ash+cut+frost)` so existing biomes stay pixel-identical.
- Weather: rain or storm in a Pale Fen column reads as mist (8 motes, 16 px/s, a slow sideways drift).
- Foes: Fenling, Reedskulk, Brumemite (Pale Fen only).
- Fishing: Mistgill (common), Fenpearl (uncommon).
- Herb: Veilfrond, an air prop on the fen surface.
- Summon: the Stillvault Chime, crafted at the bench (palegleam, fenpearl, ash coin). It only starts the fight inside the Stillvault.

## Tuning slider
Pale Fen density is on the second page of the World Creation Tuning tab (buttons 1 / 2, 40 px targets to the right of the World / Tuning tabs). Page 1 still holds the original ten sliders in two columns of five. Nothing scrolls or spills at 640x360. Default Normal; older saves without the key load as Normal.
