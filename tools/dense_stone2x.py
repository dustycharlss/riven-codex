#!/usr/bin/env python3
"""Batch 11: dense 2x underground rock, from the OLD 1x art (Dustin: "I like the density of the rock underground").
Squid's 2x stone is flat grey with a few oval pits; the 1x cobbles (grey-green moss cobble + the purple fill_c / fill_d
patches, as the live game draws them) are what he wants back. For every stone-family cell of the terrain sheet and the Pale
Fen sheet:
    cave/*  (fills, edges, corners, col_ / row_ / single, slopes, foot cells)   fen_stone/*   ore/*   bg/cave_rock_*
the 1x cell is cleaned with the same steps as tools/redraw2x.py (calm: no speckle, no dithering; near colours merged and
capped at CAP per cell; Scale2x edges; every channel <= 246) and pasted at 2x into assets/hd/tiles/riven_tiles_32.png /
palefen_32.png (and their _n companions, which reuse the diffuse's Scale2x choices so they stay pixel aligned).
Same cells, same coords, same silhouettes: atlas ids, peering and collision are untouched (only pixels in existing cells change).
Idempotent: always rebuilt from the 1x sheets, so it can be re-run after tools/apply_hd_slice.py re-pastes Squid's cells
(apply_hd_slice.py calls this at the end). Run with /workspace/riven-tools-venv/bin/python (scipy).
Usage: dense_stone2x.py <codex>"""
import os, sys, json, importlib.util
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("redraw2x", os.path.join(HERE, "redraw2x.py"))
R = importlib.util.module_from_spec(spec); spec.loader.exec_module(R)
T = 32
CAP = 20       # colours per cell (the 1x cell has ~30-50): a calm palette that keeps both the moss-grey and the purple patches
MINSZ = 3      # merge single-colour specks smaller than this (1x px)
MERGE = 12
PREFIX = ("cave/", "fen_stone/", "ore/", "bg/cave_rock")
SHEETS = [("tiles/riven_tiles_32", "riven_tiles_32"), ("tiles/palefen_32", "palefen_32")]

def cells(jpath):
    d = json.load(open(jpath))
    return [(t["name"], tuple(t["atlas_coords"])) for t in d["tiles"] if t["name"].startswith(PREFIX)]

def clean_cell(a, an):
    """1x RGBA cell (+ its normal cell) -> 2x RGBA (+ 2x normal)."""
    a = R.calm(a, MINSZ)
    a = R.reduce_colours(a, MERGE, CAP)
    b, (bn,) = R.scale2x(a, [an])
    return R.cap246(b), bn

def main():
    codex = sys.argv[1]
    A = os.path.join(codex, "assets")
    total = 0
    for rel, base in SHEETS:
        one = os.path.join(A, rel + ".png"); one_n = os.path.join(A, rel + "_n.png")
        two = os.path.join(A, "hd", rel + ".png"); two_n = os.path.join(A, "hd", rel + "_n.png")
        if not (os.path.exists(one) and os.path.exists(two)):
            continue
        a1 = np.array(Image.open(one).convert("RGBA"))
        n1 = np.array(Image.open(one_n).convert("RGBA")) if os.path.exists(one_n) else None
        a2 = np.array(Image.open(two).convert("RGBA"))
        n2 = np.array(Image.open(two_n).convert("RGBA")) if os.path.exists(two_n) else None
        assert a2.shape[:2] == (a1.shape[0] * 2, a1.shape[1] * 2), (rel, a1.shape, a2.shape)
        for name, (cx, cy) in cells(os.path.join(A, rel + ".json")):
            s1 = (slice(cy * T, cy * T + T), slice(cx * T, cx * T + T))
            s2 = (slice(cy * T * 2, cy * T * 2 + T * 2), slice(cx * T * 2, cx * T * 2 + T * 2))
            cell = a1[s1]
            if (cell[..., 3] > 0).sum() == 0:
                continue
            ncell = n1[s1] if n1 is not None else None
            b, bn = clean_cell(cell, ncell if ncell is not None else cell)
            a2[s2] = b
            if n2 is not None and n1 is not None:
                n2[s2] = bn
            total += 1
        Image.fromarray(a2).save(two)
        if n2 is not None:
            Image.fromarray(n2).save(two_n)
    print("dense stone: %d cells rebuilt from the 1x art" % total)

if __name__ == "__main__":
    main()
