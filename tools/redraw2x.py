#!/usr/bin/env python3
"""Batch 9 full: clean 2x redraw of every 1x png under assets/ into assets/hd/ (same relative path, exactly 2x pixels).
Original code (no Squid tool used). Run with /workspace/riven-tools-venv/bin/python (scipy).

Per file, by path rule (see RULES):
  1. calm: 4-connected single-colour regions smaller than `minsz` (1x px) take the colour they share the longest border with
     -> no dithering, no speckle noise. Dark ink (luma < INK_L) is never merged and never absorbs.
  2. colours: near colours merged into the more common one (RGB distance < `merge`), then greedy nearest-pair merges down
     to `cap` colours (fewer colours, flatter shading). Skipped for palette-index art (hero layers: the greys are indices).
  3. Scale2x edge rule (EPX): every 1x pixel -> 2x2, corners take a neighbour's colour along clean diagonals. Same shapes and
     silhouettes, smoother stair-steps, only existing colours. Runs per `cell` (edge-clamped) on tile sheets so cells never
     bleed. The _n / _e companions reuse the diffuse's choices, so they stay pixel-aligned.
  4. outline (sprites / items only): opaque 2x pixels on the silhouette edge that are not already dark get pulled toward the
     ink #120c18 (1 px at 2x = a crisp 1/2 old px line).
  5. every channel <= 246 (comfort cap).
Never overwrites Squid's files (assets/hd/SQUID_FILES.txt) and never reads or writes /workspace/assets-incoming.
Usage: redraw2x.py <codex> [--only <prefix>] [--force] [--jobs N]"""
import os, sys, json, hashlib
import numpy as np
from PIL import Image
from scipy import ndimage

INK = np.array([0x12, 0x0c, 0x18], np.int32)
INK_L = 46
MAXC = 246
# (prefix, mode, params); first match wins
RULES = [
    ("player/palettes/", "skip", {}),
    # kept 1x on purpose: soft light gradients and sky bands (banding), the user's own pickaxe Use button (pixel-for-pixel)
    ("house/lights/", "capnearest", {}), ("sky/sky_", "skip", {}), ("touch/single/btn_use_", "skip", {}), ("touch/user_pickaxe/", "skip", {}), ("luts/", "skip", {}), ("tiles/pre_user_swap", "skip", {}), ("tiles/ref_", "skip", {}),
    ("player/layers/", "indexed", dict(minsz=3)),
    ("tiles/", "tile", dict(minsz=4, merge=14, cap=96, cell=32)),
    ("stone/", "tile", dict(minsz=4, merge=14, cap=64, cell=32)),
    ("house/sprites/", "sprite", dict(minsz=3, merge=12, cap=40, outline=True)),
    ("house/lights/", "flat", dict(minsz=2, merge=10, cap=32)),
    ("house/", "tile", dict(minsz=4, merge=14, cap=72, cell=32)),
    ("bg/", "bg", dict(minsz=10, merge=20, cap=14)),
    ("sky/", "bg", dict(minsz=6, merge=16, cap=16)),
    ("ui/", "flat", dict(minsz=2, merge=8, cap=48)), ("cards/", "flat", dict(minsz=2, merge=10, cap=40)),
    ("touch/", "flat", dict(minsz=2, merge=10, cap=32)), ("weather/", "flat", dict(minsz=2, merge=10, cap=24)),
    ("fx/", "flat", dict(minsz=1, merge=8, cap=24)),
    ("icons/", "sprite", dict(minsz=2, merge=12, cap=24, outline=True)),
    ("", "sprite", dict(minsz=3, merge=12, cap=40, outline=True)),   # enemies, boss, npc, minions, ghost, gulth, defences
]

def rule(rel):
    for pre, mode, prm in RULES:
        if rel.startswith(pre):
            return mode, prm
    return "skip", {}

def key(a):   # RGBA -> int key; all transparent pixels share key -1
    k = (a[..., 0].astype(np.int64) << 24) | (a[..., 1].astype(np.int64) << 16) | (a[..., 2].astype(np.int64) << 8) | a[..., 3]
    k[a[..., 3] == 0] = -1
    return k

def luma(rgb):
    return 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]

def calm(a, minsz, rounds=3):
    """Merge small single-colour regions (4-conn) into their dominant neighbour. Alpha / silhouette never change."""
    if minsz <= 1:
        return a
    a = a.copy(); H, W = a.shape[:2]
    for _ in range(rounds):
        k = key(a); changed = 0
        dark = (luma(a[..., :3].astype(np.float32)) < INK_L) & (a[..., 3] > 0)
        cols, inv, counts = np.unique(k, return_inverse=True, return_counts=True)
        inv = inv.reshape(H, W)
        for ci, c in enumerate(cols):
            if c == -1 or counts[ci] == 0:
                continue
            m = inv == ci
            if dark[m].any() and dark[m].all():
                continue
            lab, n = ndimage.label(m)
            if n == 0:
                continue
            sizes = ndimage.sum(m, lab, index=np.arange(1, n + 1))
            small = np.nonzero(sizes < minsz)[0] + 1
            if len(small) == 0:
                continue
            for li in small:
                ys, xs = np.nonzero(lab == li)
                nb = []
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    yy, xx = ys + dy, xs + dx
                    ok = (yy >= 0) & (yy < H) & (xx >= 0) & (xx < W)
                    yy, xx = yy[ok], xx[ok]
                    kk = k[yy, xx]; good = (kk != c) & (kk != -1) & ~dark[yy, xx]
                    # same alpha only: never change a pixel's opacity
                    good &= a[yy, xx, 3] == a[ys[0], xs[0], 3]
                    nb.extend(zip(yy[good], xx[good]))
                if not nb:
                    continue
                nk = [k[y, x] for y, x in nb]
                vals, cnt = np.unique(nk, return_counts=True)
                best = vals[np.argmax(cnt)]
                y0, x0 = next((y, x) for (y, x), kk in zip(nb, nk) if kk == best)
                a[ys, xs] = a[y0, x0]; changed += 1
        if not changed:
            break
    return a

def reduce_colours(a, merge, cap):
    """Merge near colours (same alpha) into the more common one; then nearest pairs until <= cap colours."""
    op = a[..., 3] > 0
    if not op.any():
        return a
    px = a[op]
    cols, inv, cnt = np.unique(px.view(np.uint32).ravel(), return_inverse=True, return_counts=True)
    rgba = cols.view(np.uint8).reshape(-1, 4).astype(np.int32)
    target = np.arange(len(cols))
    order = np.argsort(-cnt)
    rgb = rgba[:, :3]; al = rgba[:, 3]
    lum = luma(rgb.astype(np.float32))
    alive = np.ones(len(cols), bool)
    def root(i):
        while target[i] != i:
            i = target[i]
        return i
    # pass 1: threshold merge, frequent colours absorb close rare ones (ink protected)
    for oi, i in enumerate(order):
        if not alive[i]:
            continue
        d = np.sqrt(((rgb - rgb[i]) ** 2).sum(1))
        cand = np.nonzero(alive & (d < merge) & (al == al[i]) & (cnt <= cnt[i]) & (np.arange(len(cols)) != i) & (lum >= INK_L))[0]
        for j in cand:
            target[j] = i; alive[j] = False
    # pass 2: down to cap
    while alive.sum() > cap:
        ids = np.nonzero(alive)[0]
        sub = rgb[ids]
        d = np.sqrt(((sub[:, None, :] - sub[None, :, :]) ** 2).sum(2)).astype(np.float64)
        d[al[ids][:, None] != al[ids][None, :]] = 1e9
        np.fill_diagonal(d, 1e9)
        i, j = np.unravel_index(np.argmin(d), d.shape)
        if d[i, j] >= 1e9:
            break
        a_, b_ = ids[i], ids[j]
        if cnt[a_] < cnt[b_]:
            a_, b_ = b_, a_
        if lum[b_] < INK_L and lum[a_] >= INK_L:
            a_, b_ = b_, a_
        target[b_] = a_; alive[b_] = False; cnt[a_] += cnt[b_]
    final = np.array([root(i) for i in range(len(cols))])
    out = a.copy()
    out[op] = rgba[final[inv]].astype(np.uint8)
    return out

def scale2x_choice(a):
    """EPX on an RGBA array (edge-clamped). Returns (H*2, W*2) int8 choice map: 0 = self, 1 = up, 2 = right, 3 = left, 4 = down."""
    k = key(a)
    p = np.pad(k, 1, mode="edge")
    A = p[:-2, 1:-1]; B = p[1:-1, 2:]; C = p[1:-1, :-2]; D = p[2:, 1:-1]
    H, W = k.shape
    ch = np.zeros((H * 2, W * 2), np.int8)
    c1 = (C == A) & (C != D) & (A != B)
    c2 = (A == B) & (A != C) & (B != D)
    c3 = (D == C) & (D != B) & (C != A)
    c4 = (B == D) & (B != A) & (D != C)
    ch[0::2, 0::2] = np.where(c1, 1, 0)
    ch[0::2, 1::2] = np.where(c2, 2, 0)
    ch[1::2, 0::2] = np.where(c3, 3, 0)
    ch[1::2, 1::2] = np.where(c4, 4, 0)
    return ch

def apply_choice(img, ch):
    """Gather a 2x image from any same-size array using the choice map."""
    H, W = img.shape[:2]
    p = np.pad(img, ((1, 1), (1, 1), (0, 0)), mode="edge")
    src = {0: p[1:-1, 1:-1], 1: p[:-2, 1:-1], 2: p[1:-1, 2:], 3: p[1:-1, :-2], 4: p[2:, 1:-1]}
    big = np.repeat(np.repeat(src[0], 2, 0), 2, 1).copy()
    for c in (1, 2, 3, 4):
        up = np.repeat(np.repeat(src[c], 2, 0), 2, 1)
        m = ch == c
        big[m] = up[m]
    return big

def scale2x(a, companions, cell=0):
    H, W = a.shape[:2]
    if cell and H % cell == 0 and W % cell == 0:
        ch = np.zeros((H * 2, W * 2), np.int8)
        for y in range(0, H, cell):
            for x in range(0, W, cell):
                ch[y * 2:(y + cell) * 2, x * 2:(x + cell) * 2] = scale2x_choice(a[y:y + cell, x:x + cell])
        def gather(img):
            out = np.zeros((H * 2, W * 2, img.shape[2]), img.dtype)
            for y in range(0, H, cell):
                for x in range(0, W, cell):
                    out[y * 2:(y + cell) * 2, x * 2:(x + cell) * 2] = apply_choice(img[y:y + cell, x:x + cell], ch[y * 2:(y + cell) * 2, x * 2:(x + cell) * 2])
            return out
    else:
        ch = scale2x_choice(a)
        gather = lambda img: apply_choice(img, ch)
    return gather(a), [gather(c) if c is not None else None for c in companions]

def outline(b):
    """Silhouette edge (opaque with a transparent 4-neighbour) -> toward ink, unless already dark."""
    op = b[..., 3] > 0
    p = np.pad(op, 1)
    edge = op & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:])
    rgb = b[..., :3].astype(np.float32)
    light = edge & (luma(rgb) >= INK_L + 10)
    mixed = rgb * 0.35 + INK * 0.65
    out = b.copy()
    out[light, :3] = mixed[light].astype(np.uint8)
    return out

def cap246(b):
    b = b.copy(); b[..., :3] = np.minimum(b[..., :3], MAXC); return b

def load(path):
    im = Image.open(path)
    return np.array(im.convert("RGBA"))

def redraw(src, mode, prm, comps):
    a = load(src)
    if mode == "capnearest":   # Light2D gradients: no calm / Scale2x (banding), just 2x nearest + the 246 cap (live peaks 253)
        b = cap246(np.repeat(np.repeat(a, 2, 0), 2, 1))
        return b, [None for _ in comps]
    if mode != "indexed" or True:
        a = calm(a, prm.get("minsz", 1))
    if mode not in ("indexed",) and prm.get("cap"):
        a = reduce_colours(a, prm.get("merge", 0), prm["cap"])
    cs = [load(c) if c and os.path.exists(c) and Image.open(c).size == Image.open(src).size else None for c in comps]
    b, cb = scale2x(a, cs, prm.get("cell", 0))
    if prm.get("outline"):
        b = outline(b)
    if mode != "indexed":
        b = cap246(b)
    return b, cb

def sha(p):
    return hashlib.sha1(open(p, "rb").read()).hexdigest()

def main():
    codex = sys.argv[1]
    only = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else ""
    force = "--force" in sys.argv
    A = os.path.join(codex, "assets"); HDR = os.path.join(A, "hd")
    sq = set()
    sp = os.path.join(HDR, "SQUID_FILES.txt")
    if os.path.exists(sp):
        sq = {l.strip() for l in open(sp) if l.strip()}
    manp = os.path.join(HDR, "REDRAW_MANIFEST.json")
    man = json.load(open(manp)) if os.path.exists(manp) else {}
    done = skipped = 0
    for root, dirs, files in os.walk(A):
        if os.path.relpath(root, A).split(os.sep)[0] == "hd":
            continue
        for f in sorted(files):
            if not f.endswith(".png") or f.endswith(("_n.png", "_e.png")):
                continue
            rel = os.path.relpath(os.path.join(root, f), A)
            if only and not rel.startswith(only):
                continue
            mode, prm = rule(rel)
            if mode == "skip":
                continue
            comp_rel = [rel[:-4] + "_n.png", rel[:-4] + "_e.png"]
            outs = [rel] + comp_rel
            if any(o in sq for o in outs):
                skipped += 1; continue   # Squid's art wins
            src = os.path.join(A, rel)
            srch = sha(src)
            dst = os.path.join(HDR, rel)
            if not force and man.get(rel, {}).get("src") == srch and os.path.exists(dst) and man[rel].get("out") == sha(dst):
                continue
            if os.path.exists(dst) and rel not in man and not force:
                skipped += 1; continue   # someone else's 2x file
            b, cb = redraw(src, mode, prm, [os.path.join(A, c) for c in comp_rel])
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            Image.fromarray(b).save(dst)
            for c, img in zip(comp_rel, cb):
                if img is not None:
                    Image.fromarray(img).save(os.path.join(HDR, c))
            man[rel] = {"src": srch, "out": sha(dst), "mode": mode}
            done += 1
            if done % 200 == 0:
                json.dump(man, open(manp, "w"), indent=0, sort_keys=True); print("..", done, flush=True)
    json.dump(man, open(manp, "w"), indent=0, sort_keys=True)
    print(f"redrawn {done}, skipped (Squid / foreign) {skipped}")

if __name__ == "__main__":
    main()
