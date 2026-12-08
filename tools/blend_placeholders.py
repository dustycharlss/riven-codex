#!/usr/bin/env python3
"""Batch 10: placeholder merge-edge overlay sheets, made from our own tiles (no Squid file is read or written).
Same layout as Squid's blend drop (riven-2x/blend/overlays/overlay_<type>_64.png): 12 pieces x 3 variants,
  columns  edge_n edge_e edge_s edge_w outer_nw outer_ne outer_se outer_sw inner_nw inner_ne inner_se inner_sw
  rows     variant a, b, c
A piece is drawn ON the lower-priority cell in the higher tile's colours; it covers the side(s) / corner whose neighbour is
the higher tile. Clean style: flat base colour taken from the tile's own fill (its most common colour), a 1 px (1x) / 2 px
(2x) dark inner outline, ragged lip from chunky steps (no dither, no noise), every channel <= 246.
Writes assets/tiles/blend/overlay_<type>_32.png (1x) and, unless Squid's 2x sheet is installed (assets/hd/SQUID_FILES.txt),
assets/hd/tiles/blend/overlay_<type>_32.png (2x), plus assets/tiles/blend/placeholder_manifest.json (the engine's layout +
priority when Squid's blend_manifest.json is not installed).
Transitions (mixed tiles): when Squid's blend_manifest.json exists it is READ (never written) for its layout only: the same
sets, cell ids (2000+), sheet coords, base ids / base_atlas_coords and peering. Each placeholder cell is OUR base cell (2x sheet
assets/hd/tiles/riven_tiles_32.png) with flat rounded teeth of the mix-in material's base tone entering from the side the
manifest names (upper_with_lower: from below; lower_with_upper: from above), a 1 px (2 px at 2x) mid-tone soft band, 0 at both
cell sides. Written as assets/hd/tiles/blend/transitions_<biome>_32.png (2x) and assets/tiles/blend/transitions_<biome>_32.png
(1x, every other pixel). So Squid's art is a drop-in later: same file names after the 64 -> 32 rename, same coords.
Usage: blend_placeholders.py <codex>"""
import os, sys, json, zlib
import numpy as np
from PIL import Image
MAXC = 246
SQUID_MAN = '/workspace/assets-incoming/riven-2x/blend/blend_manifest.json'
PIECES = ['edge_n', 'edge_e', 'edge_s', 'edge_w', 'outer_nw', 'outer_ne', 'outer_se', 'outer_sw',
          'inner_nw', 'inner_ne', 'inner_se', 'inner_sw']
PEER = {'edge_n': ['top_side'], 'edge_e': ['right_side'], 'edge_s': ['bottom_side'], 'edge_w': ['left_side'],
        'outer_nw': ['top_left_corner'], 'outer_ne': ['top_right_corner'], 'outer_se': ['bottom_right_corner'], 'outer_sw': ['bottom_left_corner'],
        'inner_nw': ['top_side', 'left_side', 'top_left_corner'], 'inner_ne': ['top_side', 'right_side', 'top_right_corner'],
        'inner_se': ['bottom_side', 'right_side', 'bottom_right_corner'], 'inner_sw': ['bottom_side', 'left_side', 'bottom_left_corner']}
VARS = 'abc'
# type -> (rank, colour source: sheet, cell col, row, rows of that cell to sample (grass caps: the top band only), block ids)
# Ranks follow Fern's order (grass > snow > dirt > sand/mud > clay > stone > biome stones > ores; lower rank = higher priority).
TYPES = {
    'ash_grass': (1, 't', 2, 0, (0, 9), [2]),
    'fen_grass': (1, 'p', 2, 0, (0, 9), [18]),
    'snow':      (2, 't', 2, 20, (0, 9), []),
    'dirt':      (3, 't', 0, 0, None, [1]),
    'snow_dirt': (3, 't', 0, 23, None, []),
    'ash_soil':  (4, 't', 0, 11, None, [11]),
    'fen_peat':  (4, 'p', 0, 1, None, [19]),
    'stone':     (6, 't', 0, 3, None, [3, 8]),
    'cutstone':  (7, 't', 7, 6, None, [4]),
    'fen_stone': (8, 't', 0, 46, None, []),
    'ice':       (9, 't', 0, 17, None, [9]),
}
ORE_RANK = 10   # ember_ore / palegleam: never overlay, receive only

def tones(cell):
    a = cell.reshape(-1, 4); a = a[a[:, 3] > 200][:, :3]
    if len(a) == 0:
        return (90, 80, 70), (40, 34, 38)
    keys, cnt = np.unique(a, axis=0, return_counts=True)
    base = keys[np.argmax(cnt)]
    shadow = np.clip(base.astype(float) * 0.52, 0, MAXC)
    return tuple(int(min(v, MAXC)) for v in base), tuple(int(v) for v in shadow)

def profile(key, v, T, u):
    rng = np.random.default_rng(zlib.crc32(f'{key}/{v}'.encode()))
    C = 8 * u
    d = np.full(T, C, int)
    step = 4 * u
    for s in range(step, T - step, step):   # chunky steps; both ends stay at C so neighbouring lips line up
        d[s:s + step] = C + int(rng.integers(-2, 3)) * u
    for _ in range(int(rng.integers(1, 3))):  # one or two rounded tongues
        c0 = int(rng.integers(T // 4, 3 * T // 4)); w = 3 * u; L = int(rng.integers(2, 4)) * u
        for t in range(max(0, c0 - w), min(T, c0 + w)):
            d[t] = max(d[t], C + L - abs(t - c0) // max(1, u) * u // 2)
    return np.clip(d, 4 * u, 14 * u)

def masks(key, v, T, u):
    d = profile(key, v, T, u)
    Y, X = np.mgrid[0:T, 0:T]
    en = Y < d[X]; ew = X < d[::-1][Y]
    M = {'edge_n': en, 'edge_s': np.flipud(en), 'edge_w': ew, 'edge_e': np.fliplr(ew)}
    r = 6 * u
    inw = en | ew | ((X - 0) ** 2 + (Y - 0) ** 2 < (r + 2 * u) ** 2)
    M.update(inner_nw=inw, inner_ne=np.fliplr(inw), inner_sw=np.flipud(inw), inner_se=np.flipud(np.fliplr(inw)))
    onw = (X + 0.5) ** 2 + (Y + 0.5) ** 2 < r ** 2
    M.update(outer_nw=onw, outer_ne=np.fliplr(onw), outer_sw=np.flipud(onw), outer_se=np.flipud(np.fliplr(onw)))
    return M

def paint(m, base, shadow, u):
    """Soft lip, no outline (Dustin: "keep the blend edges soft, no outline"): the lip is the higher tile's flat base colour; its
    free edge fades out over 3 px (6 px at 2x) in even alpha steps (no dither, no noise). Cell sides where the lip continues into
    the neighbouring cell stay fully opaque (the mask is edge-padded), so pieces join without a seam."""
    T = m.shape[0]
    steps = 3 * u
    p = np.pad(m, 1, mode='edge')
    level = np.zeros((T, T), np.int32)     # erosion depth: 0 = free edge pixel ... steps = solid interior
    cur = m.copy()
    for k in range(1, steps + 1):
        q = np.pad(cur, 1, mode='edge')
        er = cur & q[:-2, 1:-1] & q[2:, 1:-1] & q[1:-1, :-2] & q[1:-1, 2:]
        level[cur & ~er] = k - 1
        cur = er
    level[cur] = steps
    alpha = np.where(m, np.round(255 * (level + 1) / (steps + 1)), 0).astype(np.uint8)
    out = np.zeros((T, T, 4), np.uint8)
    out[..., :3] = np.minimum(np.array(base, np.uint8), MAXC)
    out[..., 3] = alpha
    out[~m, :3] = 0
    return out

def sheet(codex, k, kind):
    p = {'t': 'tiles/riven_tiles_32.png', 'p': 'tiles/palefen_32.png'}[kind]
    p = os.path.join(codex, 'assets', 'hd' if k == 2 else '', p)
    return np.array(Image.open(p).convert('RGBA'))

def main():
    codex = sys.argv[1]
    squid = set()
    sf = os.path.join(codex, 'assets/hd/SQUID_FILES.txt')
    if os.path.exists(sf):
        squid = set(l.strip() for l in open(sf) if l.strip())
    man = {'version': 1, 'source': 'placeholder (tools/blend_placeholders.py)', 'tile_size': 32, 'columns': 12, 'rows': 3,
           'pieces': PIECES, 'peering': PEER, 'variants': list(VARS), 'ore_rank': ORE_RANK, 'overlays': []}
    squid_over = {}
    if os.path.exists(SQUID_MAN):
        for o in json.load(open(SQUID_MAN)).get('overlays', []):
            squid_over[o['type']] = list(o.get('draws_over', []))
    for k in (1, 2):
        u, T = k, 32 * k
        sh = {'t': sheet(codex, k, 't'), 'p': sheet(codex, k, 'p')}
        for key, (rank, kind, cx, cy, rows, ids) in TYPES.items():
            cell = sh[kind][cy * T:(cy + 1) * T, cx * T:(cx + 1) * T]
            if rows:
                cell = cell[rows[0] * u:rows[1] * u]
            base, shadow = tones(cell)
            img = np.zeros((3 * T, 12 * T, 4), np.uint8)
            for vi, v in enumerate(VARS):
                M = masks(key, v, T, u)
                for pi, pn in enumerate(PIECES):
                    img[vi * T:(vi + 1) * T, pi * T:(pi + 1) * T] = paint(M[pn], base, shadow, u)
            rel = f'tiles/blend/overlay_{key}_32.png'
            if k == 2 and rel in squid:
                continue
            dst = os.path.join(codex, 'assets', 'hd' if k == 2 else '', rel)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            Image.fromarray(img).save(dst, optimize=True)
            if k == 1:
                man['overlays'].append({'type': key, 'rank': rank, 'source_block_ids': ids, 'file': rel,
                                        'draws_over': squid_over.get(key, []),
                                        'tones': ['#%02x%02x%02x' % base, '#%02x%02x%02x' % shadow]})
    # Squid's overlay ids: 1000 + type index * 36 + variant * 12 + piece (same type order as the drop)
    for ti, o in enumerate(man['overlays']):
        o['cells'] = [{'id': 1000 + ti * 36 + vi * 12 + pi, 'name': f"overlay/{o['type']}/{pn}_{v}", 'atlas_coords': [pi, vi],
                       'piece': pn, 'variant': v, 'peering': PEER[pn]} for vi, v in enumerate(VARS) for pi, pn in enumerate(PIECES)]
    tones_by = {o['type']: o['tones'] for o in man['overlays']}
    man['transitions'] = transitions(codex, squid, tones_by)
    json.dump(man, open(os.path.join(codex, 'assets/tiles/blend/placeholder_manifest.json'), 'w'), indent=1)
    print('placeholders written:', len(man['overlays']), 'types x (1x, 2x)')

MIX_TYPE = {'dirt': 'dirt', 'stone': 'stone', 'ash_soil': 'ash_soil', 'frost_dirt': 'snow_dirt', 'ice': 'ice',
            'fen_peat': 'fen_peat', 'fen_stone': 'fen_stone', 'cutstone': 'cutstone'}

def teeth(variant, T, u, flip):
    """Rounded teeth depth per column (0 at both cell sides); variant b is shifted half a tooth."""
    x = np.arange(T) + 0.5
    n = 3 if variant == 'a' else 2
    ph = 0.0 if variant == 'a' else 0.5
    d = np.zeros(T)
    for i in range(n):
        c = (i + 0.5 + (ph if not flip else -ph) * 0) / n * T
        w = T / n * 0.42
        d = np.maximum(d, np.clip(1 - ((x - c) / w) ** 2, 0, 1) ** 0.5 * (9 * u if not flip else 7 * u))
    d = np.round(d / u) * u
    edge = np.minimum(x, T - x) / (3 * u)
    return (d * np.clip(edge, 0, 1)).astype(int)

def transitions(codex, squid, tones_by):
    if not os.path.exists(SQUID_MAN):
        return []
    sm = json.load(open(SQUID_MAN))   # read-only: layout table
    base2 = sheet(codex, 2, 't')
    out = []
    for tr in sm.get('transitions', []):
        W, H = tr['sheet']
        img2 = np.zeros((H, W, 4), np.uint8)
        u, T = 2, 64
        for sn, st in tr['sets'].items():
            mix = MIX_TYPE.get(st['mixin'], st['mixin'])
            tb = tones_by.get(mix)
            if not tb:
                continue
            mixc = np.array([int(tb[0][i:i + 2], 16) for i in (1, 3, 5)])
            from_below = st['mixin_enters_from'] == 'below'
            for cell in st['cells']:
                bx, by = cell['base_atlas_coords']; cx, cy = cell['atlas_coords']
                b = base2[by * T:(by + 1) * T, bx * T:(bx + 1) * T].copy()
                d = teeth(cell.get('variant', 'a'), T, u, not from_below)
                Y = np.arange(T)[:, None]
                reg = (Y >= T - d[None, :]) if from_below else (Y < d[None, :])
                if from_below:
                    band1 = (Y >= T - d[None, :] - u) & ~reg; band2 = (Y >= T - d[None, :] - 2 * u) & ~reg & ~band1
                else:
                    band1 = (Y < d[None, :] + u) & ~reg; band2 = (Y < d[None, :] + 2 * u) & ~reg & ~band1
                lum = 0.299 * b[..., 0] + 0.587 * b[..., 1] + 0.114 * b[..., 2]
                body = (b[..., 3] > 200) & (lum > 34)   # keep the outline / ink and the open (transparent) side
                bc = b[..., :3].astype(int)
                b[..., :3] = np.where((reg & body)[..., None], mixc[None, None, :], b[..., :3])
                m1 = ((bc + 2 * mixc[None, None, :]) // 3).astype(np.uint8)   # soft edge: two even mix steps, no outline
                m2 = ((2 * bc + mixc[None, None, :]) // 3).astype(np.uint8)
                live = (body & (d[None, :] > 0))[..., None]
                b[..., :3] = np.where((band1[..., None]) & live, m1, b[..., :3])
                b[..., :3] = np.where((band2[..., None]) & live, m2, b[..., :3])
                b[..., :3] = np.minimum(b[..., :3], MAXC)
                img2[cy * T:(cy + 1) * T, cx * T:(cx + 1) * T] = b
        rel = f"tiles/blend/transitions_{tr['biome']}_32.png"
        if rel not in squid:
            Image.fromarray(img2).save(os.path.join(codex, 'assets/hd', rel), optimize=True)
        Image.fromarray(img2[::2, ::2].copy()).save(os.path.join(codex, 'assets', rel), optimize=True)
        tr2 = {k: v for k, v in tr.items() if k not in ('file', 'normal')}
        tr2['file'] = rel
        out.append(tr2)
    return out

if __name__ == '__main__':
    main()
