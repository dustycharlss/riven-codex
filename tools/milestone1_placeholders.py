#!/usr/bin/env python3
"""Milestone 1 placeholder art (hd-preview). Drawn at 2x, then nearest-downsampled to the 1x file HD.tex needs.
Squid replaces these in place: same paths, same sizes. Every channel stays <= 240."""
import os
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")

def save(rel, im2):
    hd = os.path.join(ROOT, "hd", rel)
    lo = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(hd), exist_ok=True)
    os.makedirs(os.path.dirname(lo), exist_ok=True)
    im2.save(hd)
    im2.resize((im2.width // 2, im2.height // 2), Image.NEAREST).save(lo)

INK = (22, 16, 28, 255)

def ore(d, w, h):
    d.rectangle([0, 0, w, h], fill=(40, 34, 48, 255))
    cx, cy = w // 2, h // 2
    for r, c in ((int(h * .42), (92, 78, 70, 255)), (int(h * .30), (140, 116, 78, 255))):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=c, width=4)
    for ox, oy in ((-int(w*.28), int(h*.12)), (int(w*.26), -int(h*.14)), (0, 0)):
        x, y = cx + ox, cy + oy
        d.polygon([(x, y - 12), (x + 10, y), (x, y + 12), (x - 10, y)], fill=(200, 150, 80, 255), outline=INK)

def bridge(d, w, h):
    d.rectangle([0, 0, w, h], fill=(34, 30, 42, 255))
    y = int(h * .55)
    d.rectangle([0, y, int(w*.16), h], fill=(86, 74, 70, 255))
    d.rectangle([int(w*.84), y, w, h], fill=(86, 74, 70, 255))
    x0, x1 = int(w*.18), int(w*.82)
    n = 4
    step = (x1 - x0) // n
    for i in range(n):
        x = x0 + i * step
        d.rectangle([x + 2, y, x + step - 2, y + int(h*.18)], fill=(150, 140, 128, 255), outline=INK, width=2)
    d.line([x0, y - 14, x1, y - 14], fill=(190, 170, 130, 255), width=4)
    d.polygon([(x1, y - 22), (x1 + 10, y - 14), (x1, y - 6)], fill=(190, 170, 130, 255))

def blink(d, w, h):
    d.rectangle([0, 0, w, h], fill=(28, 40, 40, 255))
    cy = h // 2
    for i, c in enumerate(((60, 90, 84, 255), (96, 140, 124, 255), (142, 200, 176, 255))):
        x = int(w * (.22 + i * .24))
        d.polygon([(x, cy - 24), (x + 14, cy - 24), (x + 30, cy), (x + 14, cy + 24), (x, cy + 24), (x + 16, cy)], fill=c, outline=INK)

for cid, fn in (("ore_pulse", ore), ("stone_bridge", bridge), ("short_blink", blink)):
    art = Image.new("RGBA", (136, 104))
    fn(ImageDraw.Draw(art), 136, 104)
    save(f"cards/art/art_{cid}.png", art)
    chip = Image.new("RGBA", (128, 80), (30, 22, 36, 255))
    inner = Image.new("RGBA", (128, 54))
    fn(ImageDraw.Draw(inner), 128, 54)
    chip.paste(inner, (0, 26))
    save(f"cards/chips/chip_{cid}.png", chip)
    icon = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    ic = Image.new("RGBA", (64, 64))
    fn(ImageDraw.Draw(ic), 64, 64)
    mask = Image.new("L", (64, 64), 0)
    ImageDraw.Draw(mask).rounded_rectangle([4, 4, 59, 59], 8, fill=255)
    icon.paste(ic, (0, 0), mask)
    save(f"icons/{cid}.png", icon)

def toggle(on, pressed):
    # Reuse the round touch-button frame (btn_inspect) and swap its glyph for the smart-cursor brackets.
    src = "btn_inspect_pressed.png" if (on or pressed) else "btn_inspect_normal.png"
    im = Image.open(os.path.join(ROOT, "hd", "touch", "single", src)).convert("RGBA")
    fill = im.getpixel((20, 60))
    d = ImageDraw.Draw(im)
    d.ellipse([12, 12, 67, 67], fill=fill)
    g = (240, 210, 126, 255) if on else (200, 180, 142, 255)
    c = 42 if pressed else 40
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = 40 + sx * 15, c + sy * 15
            d.line([x, y, x - sx * 9, y], fill=g, width=4)
            d.line([x, y, x, y - sy * 9], fill=g, width=4)
    if on:
        d.rectangle([35, c - 5, 44, c + 4], fill=g)
    else:
        d.rectangle([35, c - 5, 44, c + 4], outline=g, width=2)
    r, gg, bb, al = im.split()
    cap = lambda v: min(v, 240)
    return Image.merge("RGBA", (r.point(cap), gg.point(cap), bb.point(cap), al))
save("touch/single/btn_smart_normal.png", toggle(False, False))
save("touch/single/btn_smart_pressed.png", toggle(False, True))
save("touch/single/btn_smart_on_normal.png", toggle(True, False))
save("touch/single/btn_smart_on_pressed.png", toggle(True, True))

def reticle(col):
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for x, y, sx, sy in ((2, 2, 1, 1), (61, 2, -1, 1), (2, 61, 1, -1), (61, 61, -1, -1)):
        d.line([x, y, x + sx * 16, y], fill=col, width=4)
        d.line([x, y, x, y + sy * 16], fill=col, width=4)
    d.polygon([(32, 24), (40, 32), (32, 40), (24, 32)], outline=col, width=3)
    return im
save("ui/cursor_smart_mine_32.png", reticle((214, 186, 120, 255)))
save("ui/cursor_smart_torch_32.png", reticle((150, 196, 176, 255)))

def shrine(used):
    im = Image.new("RGBA", (64, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([8, 108, 55, 127], fill=(96, 90, 104, 255), outline=INK, width=2)
    d.rectangle([18, 56, 45, 108], fill=(120, 112, 128, 255), outline=INK, width=2)
    d.rectangle([10, 48, 53, 60], fill=(140, 130, 146, 255), outline=INK, width=2)
    if not used:
        d.rectangle([20, 12, 43, 44], fill=(176, 150, 214, 255), outline=INK, width=2)
        d.rectangle([26, 20, 37, 32], fill=(110, 86, 150, 255))
    else:
        d.rectangle([26, 40, 37, 48], fill=(70, 64, 80, 255))
    return im
save("poi/shrine.png", shrine(False))
save("poi/shrine_used.png", shrine(True))

def trap(armed):
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([2, 54, 61, 63], fill=(90, 70, 70, 255), outline=INK, width=2)
    col = (214, 120, 96, 255) if armed else (170, 96, 84, 255)
    for i in range(4):
        x = 6 + i * 14
        top = 34 if armed else 42
        d.polygon([(x, 54), (x + 6, top), (x + 12, 54)], fill=col, outline=INK)
    return im
save("poi/trap_telegraph.png", trap(False))
save("poi/trap_armed.png", trap(True))

im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
d.rectangle([10, 24, 53, 63], fill=(110, 80, 52, 255), outline=INK, width=2)
d.line([10, 40, 53, 40], fill=INK, width=2)
d.line([10, 24, 53, 63], fill=(80, 58, 40, 255), width=3)
save("poi/cabin_crate.png", im)

im = Image.new("RGBA", (64, 128), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
for i in range(4):
    x = 8 + i * 14
    d.rectangle([x, 20, x + 5, 127], fill=(110, 104, 112, 255), outline=INK)
d.rectangle([4, 20, 59, 28], fill=(130, 120, 128, 255), outline=INK, width=2)
save("poi/rescue_cage.png", im)

im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
d.rectangle([18, 10, 45, 50], fill=(200, 170, 110, 255), outline=INK, width=2)
d.rectangle([24, 18, 39, 32], fill=(150, 80, 50, 255))
save("poi/card_pickup.png", im)
print("milestone1 placeholders written")
