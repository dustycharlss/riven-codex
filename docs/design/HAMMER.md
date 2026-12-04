# Bevel Mallet

Batch 4, feature 5. Original name: the **Bevel Mallet**. Not a Terraria hammer.

A bench craft (8 wood, 4 stone). Use it on a solid tile in reach (R / USE / a tap) to cycle the tile through the existing slope atlas slots, then back to a full block:

full → 45° right → 45° left → low half-ramp right → low half-ramp left → full

Works on placed and natural tiles. Dirt, ash grass, ash soil and plank use the forest slots; stone, ember ore and bedrock use the cave slots; cutstone uses the ruin slots. Ice has no slope art and is refused. Destroying a tile clears its shape.

Shapes are stored on the world (`slopes`) like back walls. Old saves start with no shapes. GEN_VERSION does not bump.

Collision polygons follow the visible slope or half-ramp. Colours and the icon stay at or under 246. Touch: select the mallet and tap a tile in reach with USE.
