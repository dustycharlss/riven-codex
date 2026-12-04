# Base building (Batch 5)

Original building kit. Nothing flashes. Old saves have no Spanboards, Rise Steps, Trace Frame copies or Haven Beacons; existing wood and stone back walls stay as they are.

## Background walls

Wood and stone back walls were already in the game (hand / bench recipes, 1 material → 4). They still go on any non-solid cell and still count for room validity. Holding R / PUT now lays a straight line of them (see Multi-place).

## Spanboard

A one-way wooden platform (`spanboard`). Bench: 1 wood → 4. Sits in air. The player, enemies and other bodies that walk the world can stand on it and jump up through it. Down + jump drops the player through, the same way as a canopy top. Mining it returns a Spanboard. Not a room wall or a solid floor for housing.

## Rise Step

A wooden stair (`rise_step`). Bench: 1 wood → 2. Faces the way you were looking when you placed it. Walking into the low side climbs the 45° face. Jump through from below; down + jump drops through. Mining it returns a Rise Step.

## Multi-place

With a block, a back wall, a Spanboard or a Rise Step in hand, hold R / PUT and move the aim: tiles fill in a straight, axis-aligned line from the first cell (at most 16). Each cell costs one item. Stops early if you run out or a cell is blocked.

## Trace Frame

A copy / stamp tool (`trace_frame`). Bench: 6 wood + 2 cutstone. It is not consumed.

1. First use marks a corner.
2. Second use, on another cell, copies the axis-aligned rectangle (at most 8×8) of tiles, back walls, Spanboards and Rise Steps. Furniture, wires, chests and beacons are not copied.
3. A later use stamps the copy with its first corner on the aimed cell. It only writes into air (or empty back-wall / fixture cells), never digs. You pay the materials first; if any are missing, nothing is placed.
4. A use with no second corner yet, on the same cell as the first, clears the mark.

## Chests and Quick-stack

Opening a storage chest (tap USE) opens the chest board. **Quick-stack** (40 px target) moves every pack stack that already has a matching stack in the chest. Take all and deposit all are on the same board. Raid loot still reads the same `items` dictionary. You still cannot pack a chest that has items in it.

## Haven Beacon

A 1×2 standing marker (`haven_beacon`). Anvil: 8 cutstone + 4 wood + 2 ember_ore. Place it on a floor, then tap it (or place it) to set your respawn, the same way a bed does. Every placed Haven Beacon also wards Cinderblight: spread will not mark a new cell within 16 tiles of a beacon. The hearth is a still warm glow, never a flash. Old worlds with no beacon keep the old spread rules (spawn, house, nave and camps stay buffered as before).
