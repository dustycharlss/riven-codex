# Waychart (minimap and full map)

Batch 4, feature 4. Original name: the **Waychart**. Pins are **waymarks**. Not a Terraria minimap.

A 56×56 minimap sits on the HUD (top right, under the touch menu row). Tapping it, or pressing **N**, opens the full Waychart. Only discovered tiles are drawn. Reveal is incremental: newly seen tiles are stamped onto a persistent 1-pixel-per-tile image; nothing rebuilds the whole chart each frame or each open.

## Reveal

A 14-tile Chebyshev radius around the player is marked discovered when the player’s cell changes (and once on world start, including a modest radius around spawn). Old saves with no chart data start empty, then stamp from the current position.

Tile colours stay at or under 246. Undiscovered cells stay empty (transparent / not drawn).

## Waymarks

On the full Waychart, a tap or click on a discovered cell places a waymark, or removes one already there. Hits use a 40 px target around each mark. Waymarks are stored on the world and survive save/load.

## Comfort and touch

- No zoom, no camera reaction, no flash, no pulse. The player mark is a still chevron.
- The minimap itself is the 56×56 open-map control (≥ 40 px). The full chart’s Close button is 40 px. Drag pans the chart if the world is larger than the view; a tap that didn’t drag places or removes a waymark.
- HUD cover: the 56×56 minimap is included in the overview footprint (still under 22,141 px).

## Cost

Reveal and image stamps run only on a cell change or a tile edit of an already-discovered cell. The minimap blits a 56×56 window from the persistent image; it does not rescan the world.

## Cost (trim, 12:07 CST)

Reveal on a walk only stamps the new fringe (the cells in the current square that were not in the last one). The HUD minimap is a 56×56 texture blitted from the CPU image when the player cell changes; the full-world texture is uploaded only when the Waychart panel opens. Visually identical: same colours, same discovered window, same waymarks.
