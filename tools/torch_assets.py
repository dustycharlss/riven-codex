#!/usr/bin/env python3
"""Batch 12: install Squid's torch drop (copy only; /workspace/assets-incoming is never modified) and make the 1x fallback.
  src/world/*.png (+ _n)  -> assets/hd/torch/world/      2x art as drawn
  src/light/torch_glow_512.png -> assets/hd/torch/light/
  src/icon/torch_64.png   -> assets/hd/icons/torch.png
  src/torch.json          -> assets/hd/torch/torch.json
  1x fallback (art_scale 1): the same files at half size (2x2 box average) in assets/torch/world, assets/torch/light, assets/icons/torch.png
Idempotent. Run: riven-tools-venv/bin/python tools/torch_assets.py [src_dir]"""
import os, shutil, sys
from PIL import Image

SRC = sys.argv[1] if len(sys.argv) > 1 else "/workspace/assets-incoming/riven-2x/torch"
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
WORLD = ["torch_floor", "torch_wall_side_left", "torch_wall_side_right", "torch_back_wall"]

def cp(src, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst)

def half(src, dst):
    im = Image.open(src).convert("RGBA")
    w, h = im.size
    # premultiply so transparent edge pixels do not bleed their colour into the box average
    px = im.load()
    out = Image.new("RGBA", (w // 2, h // 2))
    po = out.load()
    for y in range(h // 2):
        for x in range(w // 2):
            a_sum = 0; r = g = b = 0
            for dy in (0, 1):
                for dx in (0, 1):
                    R, G, B, A = px[2 * x + dx, 2 * y + dy]
                    a_sum += A; r += R * A; g += G * A; b += B * A
            if a_sum == 0:
                po[x, y] = (0, 0, 0, 0)
            else:
                po[x, y] = (round(r / a_sum), round(g / a_sum), round(b / a_sum), round(a_sum / 4))
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    out.save(dst)

def main():
    for n in WORLD:
        for suf in ("", "_n"):
            f = f"world/{n}{suf}.png"
            cp(f"{SRC}/{f}", f"{ROOT}/assets/hd/torch/{f}")
            half(f"{SRC}/{f}", f"{ROOT}/assets/torch/{f}")
    cp(f"{SRC}/light/torch_glow_512.png", f"{ROOT}/assets/hd/torch/light/torch_glow_512.png")
    half(f"{SRC}/light/torch_glow_512.png", f"{ROOT}/assets/torch/light/torch_glow_512.png")
    cp(f"{SRC}/icon/torch_64.png", f"{ROOT}/assets/hd/icons/torch.png")
    half(f"{SRC}/icon/torch_64.png", f"{ROOT}/assets/icons/torch.png")
    cp(f"{SRC}/torch.json", f"{ROOT}/assets/hd/torch/torch.json")
    # every channel of every shown pixel stays <= 246
    bad = 0
    for dp, _, fs in os.walk(f"{ROOT}/assets/hd/torch"):
        for f in fs:
            if f.endswith(".png") and not f.endswith("_n.png"):   # normal maps are not displayed
                im = Image.open(os.path.join(dp, f)).convert("RGBA")
                bad += sum(1 for p in im.get_flattened_data() if p[3] > 0 and max(p[:3]) > 246)
    print("torch assets installed; pixels over 246:", bad)

main()
