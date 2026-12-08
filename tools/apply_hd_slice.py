#!/usr/bin/env python3
"""Batch 9: copy Squid's 2x slice (/workspace/assets-incoming/riven-2x, read only) into assets/hd/ of the codex.
Mapping: foes/<id>/ -> assets/hd/enemies/<id>/, townsfolk/<id>/ -> assets/hd/npc/<id>/, hero/layers/ -> assets/hd/player/layers/,
tiles/ -> assets/hd/tiles/, bg/ -> assets/hd/bg/, ui/ -> assets/hd/ui/. Only .png files whose 1x twin exists and is exactly half
the size are copied (json meta stays 1x; palettes are shared and must match). Refuses the live repo on master.
Usage: apply_hd_slice.py <codex> [--dry]"""
import os, shutil, subprocess, sys
from PIL import Image
SRC = "/workspace/assets-incoming/riven-2x"
MAP = [("foes/", "enemies/"), ("townsfolk/", "npc/"), ("hero/layers/", "player/layers/"), ("tiles/", "tiles/"), ("bg/", "bg/"), ("ui/", "ui/")]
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
        if not f.endswith(".png"):
            continue
        tgt = None
        for a, b in MAP:
            if rel.startswith(a):
                tgt = b + rel[len(a):]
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
print(f"{'would copy' if dry else 'copied'} {copied} files; skipped {len(skipped)}")
for s in skipped[:40]:
    print("  skip", *s)
