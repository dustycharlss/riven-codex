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
# Text counts too (user 2026-11-30 11:53): the same scenes with the HUD / panels / touch layer on, where nothing at all
# may go over the cap (text, card tags, chips, plates, Sell tab, chest float). HUD_SHOTS entries are name:shot:flags (flags +-joined).
HUD_SHOTS=${HUD_SHOTS:-"hud_overview:overview: hud_touch:pack:--touch hud_pack:pack:--touch+--open hud_sell:shop:--touch+--sell hud_bench:bench: hud_chest:chest:--touch+--open hud_cast:cast: hud_gear:gear_ui:--touch hud_m1_smart:m1_smart: hud_m1_ore:m1_utility:--card=ore_pulse"}
for e in $HUD_SHOTS; do
  IFS=: read -r name shot flags <<< "$e"
  xvfb-run -a -s "-screen 0 1280x720x24" timeout 120 godot --path . res://scenes/main.tscn --rendering-driver opengl3 \
    -- --seed=4242 --after-fade --shot=$shot --out="$TMP/$name.png" ${flags//+/ } >/dev/null 2>&1
  [ -s "$TMP/$name.png" ] || { echo "no hud shot for $name"; exit 1; }
done
HUD_NAMES=$(for e in $HUD_SHOTS; do echo -n "${e%%:*} "; done)
# Low-tier gap fix: the 246 cap now runs on every tier, so check it on full, mobile AND low. TIERS overrides; TIERS="" skips.
# TIER_SHOTS entries are name:shot:flags (flags +-joined), clean shots, STRICT: no flame / emissive allowance at all.
TIERS=${TIERS-"full mobile low"}
TIER_SHOTS=${TIER_SHOTS:-"torch_cave:torch_cave: torch_room:torch_room: daylight_cave:dig_ashwood:--solid+--torches+--bright forest:forest: m1_shrine:m1_poi:--poi=shrine m1_vault:m1_poi:--poi=vault+--arm m1_rescue:m1_poi:--poi=rescue m1_bridge:m1_utility:--card=stone_bridge"}
TIER_NAMES=""
for t in $TIERS; do
  for e in $TIER_SHOTS; do
    IFS=: read -r name shot flags <<< "$e"
    xvfb-run -a -s "-screen 0 1280x720x24" timeout 120 godot --path . res://scenes/main.tscn --rendering-driver opengl3 \
      -- --seed=4242 --after-fade --shot=$shot --out="$TMP/tier_${t}_$name.png" --clean ${flags//+/ } --gfx=$t >/dev/null 2>&1
    [ -s "$TMP/tier_${t}_$name.png" ] || { echo "no clean $t shot for $name"; exit 1; }
    TIER_NAMES="$TIER_NAMES tier_${t}_$name"
  done
  for e in $HUD_SHOTS; do   # HUD on, every tier
    IFS=: read -r name shot flags <<< "$e"
    xvfb-run -a -s "-screen 0 1280x720x24" timeout 120 godot --path . res://scenes/main.tscn --rendering-driver opengl3 \
      -- --seed=4242 --after-fade --shot=$shot --out="$TMP/tier_${t}_$name.png" ${flags//+/ } --gfx=$t >/dev/null 2>&1
    [ -s "$TMP/tier_${t}_$name.png" ] || { echo "no $t hud shot for $name"; exit 1; }
    TIER_NAMES="$TIER_NAMES tier_${t}_$name"
  done
done
export TIER_NAMES
python3 - "$TMP" "$HUD_NAMES" $SHOTS <<'PY'
import json, os, sys
from PIL import Image
tmp, hud_names, shots = sys.argv[1], sys.argv[2].split(), sys.argv[3:]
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
res["hud"] = {}
for s in hud_names:   # HUD on: every pixel counts, text included; no flame / emissive allowance
    im = Image.open(f"{tmp}/{s}.png").convert("RGB"); px = im.load(); W, H = im.size
    over = [(x, y) for y in range(H) for x in range(W) if max(px[x, y]) > CAP]
    mx = max(max(px[x, y]) for y in range(H) for x in range(W))
    res["hud"][s] = {"over": len(over), "max": mx, "first_bad": over[:5]}
    ok = ok and not over
    print(f"{s:11s} HUD on: max {mx:3d}  px > {CAP}: {len(over):5d}" + (f"  e.g. {over[:3]}" if over else ""))
res["tiers"] = {}
tier_names = os.environ.get("TIER_NAMES", "").split()
for s in tier_names:   # strict: every displayed pixel counts
    im = Image.open(f"{tmp}/{s}.png").convert("RGB")
    hist = [0] * 256
    for cnt, (r, g, b) in im.getcolors(1 << 24):
        hist[max(r, g, b)] += cnt
    mx = max(i for i in range(256) if hist[i])
    over = sum(hist[CAP + 1:])
    res["tiers"][s] = {"max": mx, "over": over}
    ok = ok and over == 0
    print(f"{s:26s} strict: max {mx:3d}  px > {CAP}: {over:5d}")
res["ok"] = ok
# The committed record (read by the smoke test) only comes from the default shot set; a custom SHOTS run writes
# <tmp>/highlights.json instead, so checking extra scenes can't drop forest / frost_cave / torch_room from the record.
default = shots == "forest frost_cave torch_room lineup lineup_night chars_cave".split()
json.dump(res, open("docs/shots/render/highlights.json" if default else f"{tmp}/highlights.json", "w"), indent=1)
print("HIGHLIGHTS OK" if ok else "HIGHLIGHTS FAIL")
sys.exit(0 if ok else 1)
PY
