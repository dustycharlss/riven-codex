#!/usr/bin/env python3
"""Batch 9: copy Squid's 2x slice (/workspace/assets-incoming/riven-2x, read only) into assets/hd/ of the codex.
Mapping: foes/<id>/ -> assets/hd/enemies/<id>/, townsfolk/<id>/ -> assets/hd/npc/<id>/, hero/layers/ -> assets/hd/player/layers/,
tiles/ -> assets/hd/tiles/, bg/ -> assets/hd/bg/, ui/ -> assets/hd/ui/. Only .png files whose 1x twin exists and is exactly half
the size are copied (json meta stays 1x; palettes are shared and must match). Refuses the live repo on master.
Usage: apply_hd_slice.py <codex> [--dry]"""
import os, shutil, subprocess, sys
from PIL import Image
SRC = "/workspace/assets-incoming/riven-2x"
MAP = [("foes/", "enemies/"), ("townsfolk/", "npc/"), ("hero/layers/", "player/layers/"), ("bg/", "bg/"), ("hud/ui/", "ui/"),
       ("hud/icons/", "icons/"), ("hud/cards/", "cards/")]
import re, json
def half_names(rel):
    """Squid names 2x HUD files with doubled sizes (hud_hp_frame_208x16): map back to the 1x name (hud_hp_frame_104x8)."""
    if not rel.startswith("hud/ui/"):
        return rel
    d, f = os.path.split(rel)
    f = re.sub(r"(\d+)", lambda m: str(int(m.group(1)) // 2) if int(m.group(1)) % 2 == 0 else m.group(1), f)
    return os.path.join(d, f)
codex = sys.argv[1]; dry = "--dry" in sys.argv
br = subprocess.run(["git", "-C", codex, "rev-parse", "--abbrev-ref", "HEAD"], capture_output=True, text=True).stdout.strip()
if br != "hd-preview":
    sys.exit(f"refusing: {codex} is on '{br}', not hd-preview")
copied, skipped = 0, []
for root, _, files in os.walk(SRC):
    rel_dir = os.path.relpath(root, SRC)
    if rel_dir.startswith("tools"):
        continue
    for f in files:
        rel = os.path.join(rel_dir, f)
        if not f.endswith(".png") or rel.startswith(("tiles/", "previews/", "PALETTE")):
            continue
        tgt = None
        rel2 = half_names(rel)
        for a, b in MAP:
            if rel2.startswith(a):
                tgt = b + rel2[len(a):]
        if tgt is None:
            continue
        one = os.path.join(codex, "assets", tgt)
        if not os.path.exists(one):
            skipped.append((rel, "no 1x twin")); continue
        a, b = Image.open(os.path.join(SRC, rel)).size, Image.open(one).size
        if a != (b[0] * 2, b[1] * 2):
            skipped.append((rel, f"{a} is not 2x {b}")); continue
        dst = os.path.join(codex, "assets", "hd", tgt)
        if not dry:
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copyfile(os.path.join(SRC, rel), dst)
        copied += 1
# Tiles: Squid packs the 97 forest-family cells into a new 8x13 atlas with live_atlas_coords. The engine keeps the live
# layout, so the 2x terrain sheet = the 1x sheet upscaled 2x nearest, with each of Squid's cells pasted at 2 * live coords.
tj = os.path.join(SRC, "tiles/riven_tiles_64_ashwood.json")
if os.path.exists(tj):
    meta = json.load(open(tj))
    T2 = int(meta["tile_size"])
    for suf in ["", "_n"]:
        one = os.path.join(codex, f"assets/tiles/riven_tiles_32{suf}.png")
        two = os.path.join(SRC, f"tiles/riven_tiles_64_ashwood{suf}.png")
        if not (os.path.exists(one) and os.path.exists(two)):
            skipped.append((f"tiles{suf}", "missing")); continue
        base = Image.open(one).convert("RGBA")
        big = base.resize((base.width * 2, base.height * 2), Image.NEAREST)
        sq = Image.open(two).convert("RGBA")
        for t in meta["tiles"]:
            ax, ay = t["atlas_coords"]; lx, ly = t["live_atlas_coords"]
            cell = sq.crop((ax * T2, ay * T2, ax * T2 + T2, ay * T2 + T2))
            big.paste(cell, (lx * T2, ly * T2))
        dst = os.path.join(codex, f"assets/hd/tiles/riven_tiles_32{suf}.png")
        if not dry:
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            big.save(dst)
        copied += 1
    print(f"tiles: {len(meta['tiles'])} cells remapped into the live layout at 2x")
print(f"{'would copy' if dry else 'copied'} {copied} files; skipped {len(skipped)}")
for s in skipped[:40]:
    print("  skip", *s)
