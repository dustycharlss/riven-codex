# Pack rework (2026-11-30): art still needed (Squid)

The Terraria-style pack ships on existing art. Placeholders / stand-ins to replace when Squid has time:

1. **Generic grid slot, 40x40** (normal / selected / held-source): the grid uses Squid's 48 px equip frames
   (`slot_body_48_filled` / `_selected`) 9-sliced to 40 px. A native 40 px piece would keep the corner rivets crisp.
2. **Closed hotbar slot frame, 40x40, light**: drawn now as a steady 1 px dark ring + a 2 px brass ring for the
   selected slot (kept light on purpose: HUD coverage). A thin ring piece (no fill) would match the HUD set.
3. **Trash slot glyph** (16 or 24 px): the trash slot shows the word "Trash".
4. **Sort and Split glyphs** (16 px) for the 40x40 buttons: text labels now.
5. **Held-stack slot glyph** (the empty "Held" box): text label now.
6. **Crafting list row, 176x40** (normal / pressed / disabled): rows use `button_96x40` 9-sliced.
7. Optional: up / down arrows for the crafting list pages (left / right 16 px arrows used now).

Steady states only (no pulse), nothing above 246 per channel, as with the rest of the UI kit.
