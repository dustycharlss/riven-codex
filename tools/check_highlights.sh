#!/usr/bin/env bash
# Chaz's light-budget check: render forest / frost_cave / torch_room clean (no HUD, no cursor, settled light) and fail
# if any non-flame pixel has a channel above 246. Flames = the screen rects of steady-light pieces the shot reports.
# Characters (refine step 3): pixels under the shot's emissive mask (<shot>.em.png: ember / kiln / lantern / spell-core
# _e pixels as drawn) may go over too; everything else may not.
# Writes docs/shots/render/highlights.json (default set only; a SHOTS override writes OUT_DIR/highlights.json). SHOTS / OUT_DIR override; KEEP=1 keeps the clean PNGs in OUT_DIR.
cd "$(dirname "$0")/.." || exit 1
SHOTS=${SHOTS:-"forest frost_cave torch_room lineup lineup_night chars_cave"}
TMP=${OUT_DIR:-$(mktemp -d)}
mkdir -p "$TMP" docs/shots/render
for s in $SHOTS; do
  xvfb-run -a -s "-screen 0 1280x720x24" timeout 120 godot --path . res://scenes/main.tscn --rendering-driver opengl3 \
    -- --seed=4242 --shot=$s --out="$TMP/$s.png" --clean >/dev/null 2>&1
  [ -s "$TMP/$s.png" ] || { echo "no clean shot for $s"; exit 1; }
done
python3 - "$TMP" $SHOTS <<'PY'
import json, os, sys
from PIL import Image
tmp, shots = sys.argv[1], sys.argv[2:]
CAP = 246
res = {"cap": CAP, "shots": {}}
ok = True
for s in shots:
    im = Image.open(f"{tmp}/{s}.png").convert("RGB"); px = im.load(); W, H = im.size
    flames = json.load(open(f"{tmp}/{s}.json"))["flames"]
    emp = f"{tmp}/{s}.em.png"
    em = Image.open(emp).convert("L").load() if os.path.exists(emp) else None
    def in_flame(x, y):
        if em is not None and em[x, y] > 0:
            return True
        return any(r[0] <= x < r[0] + r[2] and r[1] <= y < r[1] + r[3] for r in flames)
    over = [(x, y) for y in range(H) for x in range(W) if max(px[x, y]) > CAP]
    bad = [o for o in over if not in_flame(*o)]
    mx = max((max(px[x, y]) for y in range(H) for x in range(W) if not in_flame(x, y)), default=0)
    em_px = sum(1 for y in range(H) for x in range(W) if em is not None and em[x, y] > 0)
    res["shots"][s] = {"non_flame_over": len(bad), "flame_over": len(over) - len(bad), "max_non_flame": mx, "flames": len(flames), "emissive_px": em_px, "first_bad": bad[:5]}
    ok = ok and not bad
    print(f"{s:11s} max non-flame {mx:3d}  non-flame > {CAP}: {len(bad):5d}  flame px > {CAP}: {len(over) - len(bad)}  ({len(flames)} flames, {em_px} emissive px)")
res["ok"] = ok
# The committed record (read by the smoke test) only comes from the default shot set; a custom SHOTS run writes
# <tmp>/highlights.json instead, so checking extra scenes can't drop forest / frost_cave / torch_room from the record.
default = shots == "forest frost_cave torch_room lineup lineup_night chars_cave".split()
json.dump(res, open("docs/shots/render/highlights.json" if default else f"{tmp}/highlights.json", "w"), indent=1)
print("HIGHLIGHTS OK" if ok else "HIGHLIGHTS FAIL")
sys.exit(0 if ok else 1)
PY
