#!/usr/bin/env python3
"""Layer 2: seamless, flat-shaded cloud atlas. Body rows and separate rim rows share one palette-neutral atlas."""
import os
import sys
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W = 640
TAU = 2.0*np.pi
BANDS = [("high", 0, 72), ("low", 72, 96), ("storm", 168, 120)]
HALF = 288


def shifted(a, dx, dy):
    """Shift a mask horizontally with wrapping; vertical edges stay empty."""
    b = np.roll(a, dx, axis=1)
    if dy == 0:
        return b.copy()
    out = np.zeros_like(b)
    if dy > 0:
        out[dy:] = b[:-dy]
    else:
        out[:dy] = b[-dy:]
    return out

def wisps():
    m = np.zeros((72, W), bool)
    specs = [
        (8, 17, 150, 5), (191, 39, 112, 4), (326, 15, 176, 6),
        (526, 43, 137, 5), (93, 59, 132, 3), (365, 59, 148, 3),
    ]
    for idx, (x0, cy, length, thick) in enumerate(specs):
        for k in range(length):
            t = k / (length - 1)
            env = np.sin(np.pi * t) ** 0.8
            center = cy + round(2.0 * np.sin(t * np.pi * 1.3 + idx))
            half = int(round(thick * env * (0.72 + 0.28 * np.sin(t * np.pi * 2.0 + 0.6) ** 2)))
            x = (x0 + k) % W
            m[center-half:center+max(1, int(round(half*.45)))+1, x] = env > .08
        # A clean separated trailing stroke.
        start = x0 + int(length * .22)
        end = x0 + int(length * .82)
        for k in range(start, end):
            t = (k-start)/max(1, end-start)
            y = cy + 6 - int(3*t)
            m[y:y+(2 if .2<t<.8 else 1), k % W] = True
    return m

def wisps_art():
    m = wisps()
    body = np.zeros((*m.shape, 4), np.uint8)
    rim = np.zeros_like(body)
    body[m] = (210, 210, 210, 255)
    body[m & ~shifted(m, 0, -2)] = (158, 158, 158, 255)
    top = m & ~shifted(m, 0, 1)
    # Remove one-pixel rim fragments and leave clean gaps between highlight strokes.
    for y, x in zip(*np.where(top)):
        if (x // 48) % 4 != 2:
            rim[y, x] = (255, 255, 255, 255)
    return body, rim

def cloud(h, idx, cx, base, width, height):
    yy, xx = np.mgrid[0:h, 0:W]
    # Signed wrapped distance from the cloud centre.
    dx = (xx - cx + W / 2) % W - W / 2
    lobes = [
        (-.35, -.21, .14, .21), (-.23, -.32, .16, .33),
        (.34, -.19, .14, .19), (.22, -.34, .17, .34),
        (-.09, -.47, .17, .46), (.07, -.52, .18, .50),
    ]
    def ell(ox, oy, rx, ry):
        return ((dx-ox*width)/(rx*width))**2 + ((yy-(base+oy*height))/(ry*height))**2 <= 1.0

    # Each cloud is clipped independently before being composited.
    u = np.abs(dx) / (width*.5)
    bottom = base - np.where(u > .68, np.rint((u-.68)*16), 0)
    masks = []
    for j, (ox, oy, rx, ry) in enumerate(lobes):
        v = 1.0 + .06*np.sin(idx*1.7+j*1.9)
        masks.append(ell(ox, oy, rx, ry*v) & (yy <= bottom))
    foundation = ell(0, -.16, .43, .17) & (yy <= bottom)
    m = foundation.copy()
    for e in masks:
        m |= e

    val = np.full((h, W), 178, np.uint8)
    for j, (ox, oy, rx, ry) in enumerate(lobes):
        e = masks[j]
        val[e] = 180
        # Broad upper lobe highlight, with a stepped pixel edge.
        lit = ell(ox-.012, oy-.11, rx*.94, ry*.76)
        val[e & lit] = 225
        low = yy > base - height*.34 + np.rint(2*np.sin(TAU*(dx/width)+idx))
        val[e & low] = 178

    # Broad flat underside.
    underside = base - np.maximum(3, np.rint(height*.17)) + np.rint(1.5*np.cos(TAU*dx/width*1.5+idx))
    val[m & (yy >= underside)] = 137

    top = m & ~shifted(m, 0, 1)
    rim_m = np.zeros_like(m)
    for y, x in zip(*np.where(top)):
        rel = dx[y, x] / width
        # The upper-left portion catches light; leave the lower side tips unlit.
        if y < base-height*.35 and -.43 < rel < .29:
            rim_m[y, x] = True
    second = shifted(rim_m, 0, 1) & m & ~top
    upper_tops = yy < base-height*.78
    rim_m |= second & upper_tops

    body = np.zeros((h, W, 4), np.uint8)
    body[m, 0] = val[m]
    body[m, 1] = val[m]
    body[m, 2] = val[m]
    body[m, 3] = 255
    rim = np.zeros_like(body)
    rim[rim_m] = 255
    return body, rim

def band(h, groups):
    body = np.zeros((h, W, 4), np.uint8)
    rim = np.zeros_like(body)
    for idx, g in enumerate(groups):
        b, r = cloud(h, idx, *g)
        m = b[:, :, 3] > 0
        body[m] = b[m]
        rim[m] = r[m]
    return body, rim

def sparse_rects(mask, cw=16, ch=8):
    """Cover every visible pixel with non-overlapping rectangles, skipping empty grid cells."""
    h, w = mask.shape
    out = []
    active = {}
    for y in range(0, h, ch):
        y1 = min(h, y + ch)
        cols = []
        for x in range(0, w, cw):
            cols.append(bool(mask[y:y1, x:min(w, x+cw)].any()))
        runs = []
        start = None
        for i, occupied in enumerate(cols + [False]):
            if occupied and start is None:
                start = i
            elif not occupied and start is not None:
                runs.append((start*cw, min(w, i*cw)))
                start = None
        new = {}
        for run in runs:
            if run in active:
                r = active.pop(run)
                r[3] = y1-r[1]
                new[run] = r
            else:
                new[run] = [run[0], y, run[1]-run[0], y1-y]
        out.extend(active.values())
        active = new
    out.extend(active.values())
    result = []
    for x, y, ww, hh in out:
        sub = mask[y:y+hh, x:x+ww]
        ys, xs = np.where(sub)
        result.append((x+int(xs.min()), y+int(ys.min()), int(xs.max()-xs.min()+1), int(ys.max()-ys.min()+1)))
    return sorted(result, key=lambda r: (r[1], r[0]))

def main():
    high = wisps_art()
    # Positions are chosen so the locked reference view shows both depth bands.
    # Each strip is seamless; dragging the camera reveals the remaining clouds.
    start = round((7936 * 0.110) % W)
    def at(screen_x):
        return (screen_x + start) % W
    low = band(96, [
        (at(72), 63, 116, 36),
        (at(251), 61, 78, 27),
        (at(330), 76, 118, 43),
        (at(449), 62, 98, 35),
        (at(620), 76, 94, 35),
    ])
    storm = band(120, [
        (40, 48, 190, 45), (180, 44, 210, 42), (320, 49, 200, 46),
        (460, 43, 210, 41), (590, 48, 190, 45),
        (-10, 78, 190, 55), (125, 84, 176, 58), (255, 75, 190, 54),
        (385, 86, 190, 60), (520, 78, 190, 55),
        (70, 111, 150, 35), (320, 114, 174, 38), (545, 110, 145, 34),
    ])
    atlas = np.zeros((HALF*2, W, 4), np.uint8)
    for (name, y, h), (b, r) in zip(BANDS, [high, low, storm]):
        atlas[y:y+h] = b
        atlas[HALF+y:HALF+y+h] = r
    # One texel per art pixel: nearest filtering and the 2x canvas render clean 2x2 screen pixels
    # while using a quarter of the memory of a doubled texture.
    out = os.path.join(ROOT, "assets/sky/clouds_layer2.png")
    Image.fromarray(atlas, "RGBA").save(out, optimize=True)
    print(out, atlas.shape)

    # Skip transparent parts of the atlas at runtime. Rectangles never overlap.
    lines = [
        "## Generated by tools/visual_layer2_art.py. Non-overlapping visible regions of each cloud band.",
        "class_name SkyCloudRects",
        "extends RefCounted",
        "",
        "## [band][0 = body, 1 = rim], coordinates relative to the band.",
        "const RECTS := [",
    ]
    for _, y, h in BANDS:
        lines.append("\t[")
        for off in (0, HALF):
            rs = sparse_rects(atlas[y+off:y+off+h, :, 3] > 0, 32, 16)
            lines.append("\t\t[" + ", ".join(f"Rect2({x}, {yy}, {w}, {hh})" for x, yy, w, hh in rs) + "],")
        lines.append("\t],")
    lines.append("]")
    with open(os.path.join(ROOT, "scripts/render/sky_cloud_rects.gd"), "w") as f:
        f.write("\n".join(lines) + "\n")
    preview = Image.new("RGBA", (W, HALF), (48, 46, 78, 255))
    for (name, y, h) in BANDS:
        b = np.array(atlas[y:y+h]).astype(float)
        b[:, :, :3] *= np.array([.47, .41, .53])
        preview.alpha_composite(Image.fromarray(b.astype(np.uint8)), (0, y))
        r = np.array(atlas[HALF+y:HALF+y+h]).copy()
        r[:, :, :3] = (239, 182, 141)
        preview.alpha_composite(Image.fromarray(r), (0, y))
    if "--preview" in sys.argv:
        preview.save(sys.argv[sys.argv.index("--preview")+1])

if __name__ == "__main__":
    main()
