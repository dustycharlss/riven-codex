# Wiring (Batch 5)

Original giltstrand network. Nothing flashes, lamps fade over 250 ms, traps never hurt townsfolk.

## Pieces

- **Giltstrand** — the wire itself. Crafted in bundles at the bench (1 wood, 1 stone → 8). Sits on any cell, including walls. Visible only while a wiring item is in hand, as a steady gilt line (no pulse).
- **Filament Spool** — the tool. R / USE lays a strand if the cell is empty (consumes one Giltstrand) or snips one and returns it. The spool is not consumed.
- **Latch** — a throw switch. A tap sends a pulse along connected giltstrand.
- **Tread Plate** — fires a pulse when first stepped on (the player, an enemy, or a townsfolk can press it).
- **Tock Relay** — a 2-second timer. A tap turns it on or off. While on, it pulses every 2 seconds. The face mark eases between poses; it does not blink.
- **Plank Hatch** — a 2-wide trapdoor. A pulse (or a tap) opens or closes it. Closed, it is a solid floor; open, it is a gap.
- **Doors and lamps** — every door (including the themed set doors) and every lamp (themed lamps, wall lanterns, torches, candles) is a sink. A pulse toggles it. Lamps lerp their light energy over 250 ms; they never snap or flash. An unlit lamp no longer counts as a room light.
- **Spike trap** — the existing defence, now also fired by a pulse at any hour. Still rearms. Hits the player and enemies, never townsfolk.
- **Quillport** — a dart trap. A pulse fires one gilt dart in the facing it was placed with.
- **Ember Vent** — a short warm cone (300 ms fade, no flash) in front of the vent.

A pulse travels 4-way through giltstrand. A device is on the network if any of its cells, or a cell beside it, holds a strand. Sources (latches, plates, relays) do not toggle each other.

## Craft

| Item | Station | Cost |
| --- | --- | --- |
| Giltstrand (×8) | bench | 1 wood, 1 stone |
| Filament Spool | bench | 4 wood, 2 stone |
| Latch | bench | 4 wood, 1 stone |
| Tread Plate | bench | 4 stone |
| Tock Relay | bench | 6 wood, 2 stone, 1 ember_ore |
| Plank Hatch | bench | 6 wood |
| Quillport | anvil | 6 cutstone, 4 wood |
| Ember Vent | kiln | 6 cutstone, 2 ember_ore |

## Old saves

No strands, no wiring devices. Existing lamps stay lit. Existing spike traps keep their raid-only step trigger and also answer a pulse if you later wire them.
