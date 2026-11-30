# Riven Codex (prototype)

Open-world 2D side-scrolling beat 'em up platformer: Terraria-style destructible world, spell-card deckbuilding,
Expedition 33-style dodge/parry. Godot 4.7 (GDScript), PC + Android target, 640×360 pixel art. Motion-sickness safe camera.

## Run
    godot --path /workspace/riven-codex                    # Title -> character select/creator -> world -> game
    godot --path . res://scenes/main.tscn -- --seed=4242   # straight into a world
    tools/test.sh      # 84 headless checks
    tools/check.sh     # boot smoke
    tools/shots.sh     # screenshots -> docs/shots/

## Controls (keyboard / gamepad)
Move A/D or stick · Jump Space/A · Light J/X · Heavy K/Y · Dodge L/B · Parry Shift or ;/RB · Spells 1–5 (LT, LB, RT, RS↑, RS↓) ·
Mine F/LMB · Place R/RMB · Cycle block Q · Save F5 · New world F2 · Touch overlay F3. Interact E: tap = door / chest stash-take / repair / bed (set spawn) / bench (craft menu) / Peddler (shop); **hold 0.8 s = pack up** a house piece for a refund · G place the selected crafted kit · H cycle kits · F6 weather visuals on/off (Relentless).

See `docs/ARCHITECTURE.md`, `docs/BESTIARY_THEMES.md`, and Chaz's specs in `docs/design/` (read-only).
Credits: SFX CC0 (Kenney + Beans, packs 1-7: 258 files in `assets/sfx/credits.json`), see `assets/sfx/README.md`. Hero and tile art by Squid.
