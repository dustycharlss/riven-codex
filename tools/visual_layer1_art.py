#!/usr/bin/env python3
"""Layer 1: clean silhouette/tile polish and 2x-aligned normal maps for the HD world art.

Reads the approved pre-Layer-1 sheets from git so repeated runs never compound edits.
Usage: tools/visual_layer1_art.py [--base f43b6abb]
Only HD art changes; atlas coordinates, collision and the legacy 1x sheets stay as they are.
"""
import argparse, io, json, os, subprocess
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def C(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i+2], 16) for i in (0, 2, 4)] + [255], dtype=np.uint8)

INK = C('1c1422')
W_INK, W_DARK, W_MID, W_LIGHT, W_HI = map(C, ['1c161e', '38282e', '5c3d34', '7f553b', 'a87a4e'])
B_INK = C('18121f')
FRONT = list(map(C, ['18121f', '443a4a', '5d5466', '7a7180', '9a8f94']))
BACK = list(map(C, ['1b1422', '30272e', '3b303b', '4d4050', '57495a']))

MASKS = {15: 'fill_a', 14: 'edge_n', 11: 'edge_s', 7: 'edge_w', 13: 'edge_e',
         6: 'outer_nw', 12: 'outer_ne', 3: 'outer_sw', 9: 'outer_se',
         4: 'col_top', 5: 'col_mid', 1: 'col_bot', 2: 'row_l', 10: 'row_mid',
         8: 'row_r', 0: 'single'}
PIECES = {v: k for k, v in MASKS.items()}

def exposed(name):
    p = name.split('/')[-1]
    for suffix in ['_b', '_c']:
        if p.endswith(suffix) and p[:-2] in PIECES:
            p = p[:-2]
    if p.startswith('frame_'):
        p = 'outer_' + p[6:]
    if p == 'lintel':
        return {'s'}
    if p not in PIECES:
        return set()
    m = PIECES[p]
    return {d for d, bit in [('n', 1), ('e', 2), ('s', 4), ('w', 8)] if not m & bit}

def canvas(col):
    a = np.zeros((32, 32, 4), np.uint8)
    a[:] = col
    return a

def up(a):
    return np.repeat(np.repeat(a, 2, axis=0), 2, axis=1)

def bricks(pal, top=0, height=8, variant=0):
    mortar, shade, base, mid, light = pal
    a = canvas(mortar)
    courses = [(y, min(y + height, 32)) for y in range(top, 32, height)]
    for row, (y0, y1) in enumerate(courses):
        off = (row + variant) % 2 * 8
        for y in range(y0, y1):
            for x in range(32):
                xx = (x + off) % 16
                yy = y - y0
                last = y1 - y0 - 1
                if yy == last or xx == 15:
                    col = mortar
                elif yy == 0:
                    col = light if xx < 14 else mid
                elif yy == last - 1 or xx == 14:
                    col = shade
                elif xx == 0:
                    col = mid
                else:
                    col = base
                # Chipped corner pixels soften each brick without adding texture noise.
                if xx in (0, 14) and yy in (0, last - 1):
                    col = shade
                a[y, x] = col
    return a

def back_wood(variant=0, dark=False):
    ink = C('211823')
    base = C('38282e') if not dark else C('2b2029')
    hi = C('4b302f') if not dark else C('38282e')
    shade = C('30232a') if not dark else C('241b25')
    a = canvas(base)
    # Two clean vertical boards per tile; joints are staggered and continue across neighbouring tiles.
    joints = [(9, 23), (21, 5), (15, 28)][variant % 3]
    for b in range(2):
        x0 = b * 16
        a[:, x0] = ink
        a[:, x0 + 1] = hi
        a[:, x0 + 15] = shade
        j = joints[b]
        a[j, x0:x0+16] = ink
        a[(j + 1) % 32, x0+1:x0+15] = hi
        # One long, straight grain line per board.
        g0 = (j + 5) % 32
        for k in range(10 if b == 0 else 7):
            y = g0 + k
            if y < 32:
                a[y, x0 + (6 if b == 0 else 10)] = C('43302f') if not dark else C('30232a')
    return a

def wainscot(dark=False):
    a = back_wood(0, dark)
    a[12:] = C('30242c') if dark else C('43302f')
    a[12] = W_INK
    a[13] = C('7f553b')
    a[14] = C('6b4838')
    a[15] = C('5c3d34')
    a[16] = W_INK
    for x0 in (0, 16):
        a[19:29, x0+2:x0+14] = C('2b2029')
        a[20:28, x0+3:x0+13] = C('38282e') if not dark else C('30242c')
        a[28, x0+3:x0+14] = C('5c3d34')
        a[20:29, x0+13] = C('5c3d34')
    a[30] = C('5c3d34')
    a[31] = W_INK
    return a

def wood_wall(variant=0):
    a = canvas(W_DARK)
    for row in range(4):
        y = row * 8
        a[y] = W_INK
        a[y+1] = W_MID
        a[y+2:y+7] = C('52382f')
        a[y+7] = W_DARK
        j = [6, 22, 13, 28][(row + variant) % 4]
        a[y:y+8, j] = W_INK
        a[y+1:y+7, (j+1) % 32] = W_MID
        for k in range(7):
            a[y+4, (j + 5 + k) % 32] = W_MID
    return a

def roof(piece):
    a = canvas(W_INK)
    a[0] = W_INK
    a[1] = C('b98556')
    a[2] = W_HI
    a[3] = W_LIGHT
    a[4] = W_INK
    # Two courses of broad, staggered shingles with cut lower corners.
    for row, (y0, y1, off) in enumerate([(5, 15, 0), (15, 25, 8)]):
        for y in range(y0, y1):
            for x in range(32):
                xx = (x + off) % 16
                yy = y - y0
                col = W_MID
                if xx in (0, 15):
                    col = W_INK if xx == 0 else W_DARK
                elif yy == 0:
                    col = W_DARK
                elif yy == 1:
                    col = W_LIGHT
                elif yy in (7, 8):
                    col = C('6b4838')
                elif yy == 9:
                    col = W_INK
                if yy >= 8 and xx in (1, 14):
                    col = W_INK if yy == 9 else W_DARK
                if yy == 8 and xx in (0, 15):
                    col = W_INK
                a[y, x] = col
    # Eave board and its dark underside.
    a[25] = W_HI
    a[26] = W_LIGHT
    a[27] = W_LIGHT
    a[28] = W_MID
    a[29] = W_DARK
    a[30] = W_INK
    a[31] = W_INK
    for x in range(32):
        if x % 16 in (0, 15):
            a[31, x] = (0, 0, 0, 0)
    if piece in ('row_l', 'row_r'):
        end = a.copy() if piece == 'row_l' else a[:, ::-1].copy()
        # Stepped wooden end cap, cut back underneath to read as an overhanging eave.
        for y in range(1, 30):
            end[y, 0] = W_INK
            end[y, 1] = W_LIGHT if y < 25 else W_HI
            end[y, 2] = W_HI if y < 5 or y == 25 else W_MID
            end[y, 3] = W_MID
            end[y, 4] = W_INK
        for y in range(28, 32):
            for x in range(32 - y + 1):
                end[y, x] = (0, 0, 0, 0)
        end[29, 4:7] = W_INK
        a = end if piece == 'row_l' else end[:, ::-1].copy()
    return a

def frame(a, op, kind):
    if kind == 'wood':
        ink, hi, mid, sh = W_INK, W_HI, W_LIGHT, W_MID
    else:
        ink, hi, mid, sh = B_INK, C('b0a29c'), C('8d8189'), C('5d5466')
    a = a.copy()
    for d in op:
        if d == 'n':
            lines = [ink, hi, mid, sh, ink]
            for i, col in enumerate(lines): a[i, :] = col
        elif d == 's':
            lines = [ink, sh, mid, ink]
            for i, col in enumerate(lines): a[31-i, :] = col
        elif d == 'w':
            lines = [ink, hi, mid, sh, ink]
            for i, col in enumerate(lines): a[:, i] = col
        elif d == 'e':
            lines = [ink, mid, sh, sh, ink]
            for i, col in enumerate(lines): a[:, 31-i] = col
    return a

def floor(piece, variant=0):
    pal = list(map(C, ['211925', '382c39', '473746', '594556', '665064']))
    a = bricks(pal, top=8, height=8, variant=variant)
    a[0:2] = W_HI
    a[2:4] = W_LIGHT
    a[4:6] = W_MID
    a[6:8] = W_INK
    a[2:6, 23] = W_INK
    if piece in ('floor_l', 'floor_r'):
        b = a if piece == 'floor_l' else a[:, ::-1]
        b = b.copy()
        b[:, 0] = W_INK
        b[0:6, 1:4] = C('9a8f94')
        b[6:8, 1:4] = C('5d5466')
        b[8:31, 1] = C('7a7180')
        b[8:31, 2:4] = C('5d5466')
        b[8:, 4] = W_INK
        a = b if piece == 'floor_l' else b[:, ::-1].copy()
    return a

def corner_list(name):
    p = name.split('/')[-1]
    op = exposed(name)
    out = []
    for v in 'ns':
        for h in 'we':
            if v in op and h in op:
                out.append(v+h)
    if p in ('row_l', 'row_r'):
        # Keep the underside joined to the wall beneath a roof end.
        out = [c for c in out if c[0] == 'n']
    return out

def cut_corners(hd, corners, size, ink):
    """Cut small stepped outer corners; collision remains the original full square."""
    a = hd
    for c in corners:
        b = a
        if c[0] == 's': b = b[::-1]
        if c[1] == 'e': b = b[:, ::-1]
        for y in range(size + 2):
            for x in range(size + 2):
                # Chunky 2 px steps.
                xx, yy = x // 2, y // 2
                d = xx + yy
                s = size // 2
                if d < s:
                    b[y, x] = (0, 0, 0, 0)
                elif d == s and b[y, x, 3] > 0:
                    b[y, x] = ink
    return a

def rgba_lum(a):
    return a[..., :3].astype(np.float32) @ np.array([.299, .587, .114], dtype=np.float32)

def shift(h, dx, dy, outside):
    """Value at x+dx, y+dy. outside maps direction -> value for exposed edges."""
    out = np.roll(np.roll(h, -dx, axis=1), -dy, axis=0)
    if dx < 0 and 'w' in outside:
        out[:, :min(-dx, 32)] = outside['w']
    if dx > 0 and 'e' in outside:
        out[:, -dx:] = outside['e']
    if dy < 0 and 'n' in outside:
        out[:min(-dy, 32), :] = outside['n']
    if dy > 0 and 's' in outside:
        out[-dy:, :] = outside['s']
    return out

def normals(h, alpha, op=(), strength=1.0):
    outside = {d: -0.65 for d in op}
    gx = np.zeros_like(h, dtype=np.float32)
    gy = np.zeros_like(h, dtype=np.float32)
    for dist, w in [(1, .72), (2, .30)]:
        gx += w * (shift(h, dist, 0, outside) - shift(h, -dist, 0, outside))
        gy += w * (shift(h, 0, dist, outside) - shift(h, 0, -dist, outside))
    # Quantise slope into clean, flat bevel steps.
    gx = np.clip(gx * strength, -1.5, 1.5)
    gy = np.clip(gy * strength, -1.5, 1.5)
    gx = np.round(gx * 4) / 4
    gy = np.round(gy * 4) / 4
    nx, ny, nz = -gx, gy, np.ones_like(gx)  # Godot: +red faces right, +green faces up
    length = np.sqrt(nx*nx + ny*ny + nz*nz)
    n = np.stack([nx/length, ny/length, nz/length], axis=-1)
    out = np.zeros(h.shape + (4,), np.uint8)
    out[..., :3] = np.clip(np.round((n * .5 + .5) * 255), 0, 255).astype(np.uint8)
    out[..., 3] = 255
    out[alpha == 0] = (128, 128, 255, 255)
    return out

def ore_mask(a):
    r, g, b = [a[..., i].astype(int) for i in range(3)]
    ember = (r > 130) & (r > g * 1.15) & (r > b * 1.25)
    pale = (g > 125) & (b > 105) & (g > r * 1.15)
    blue = (b > 140) & (b > r * 1.3) & (b > g * 1.05)
    return (ember | pale | blue) & (a[..., 3] > 0)

def height(a, material):
    lum = rgba_lum(a)
    alpha = a[..., 3] > 0
    if not alpha.any():
        return np.zeros(lum.shape, np.float32)
    vals = lum[alpha]
    if material == 'wood':
        # Only plank seams are grooves; broad faces and grain remain flat.
        threshold = 33.0
        if np.mean(vals < threshold) < .04:
            threshold = float(np.percentile(vals, 12))
    elif material in ('brick', 'brickback'):
        threshold = 29.0
    else:
        threshold = float(np.percentile(vals, 24))
        # Keep natural moss and light stone as raised faces.
        threshold = min(threshold, 58.0)
    h = np.where(lum <= threshold, 0.0, 1.0).astype(np.float32)
    if material == 'ore':
        om = ore_mask(a)
        h[om] = 1.0
        if om.any():
            ol = lum[om]
            mid = float(np.median(ol))
            h[om & (lum > mid + 8)] = 1.35
            h[om & (lum < mid - 8)] = .65
    h[~alpha] = -.25
    return h

def classify(sheet, name):
    prefix = name.split('/')[0]
    if sheet == 'house/house_32':
        if prefix == 'backwall': return 'woodback'
        if prefix in ('wall', 'wall_hole'):
            return 'foundation' if '/floor_' in name else 'wood'
    elif sheet == 'stone/stone_32':
        if prefix == 'backwall': return 'brickback'
        if prefix in ('stone_wall', 'stone_hole'): return 'brick'
    else:
        if prefix == 'ore': return 'ore'
        if prefix in ('cave', 'fen_stone', 'ruin'): return 'stone'
        if prefix == 'trunk': return 'wood'
        if prefix == 'block' and name == 'block/cut_plain': return 'brick'
        if prefix == 'bg' and ('cave_rock' in name or 'cave_ruin' in name or 'fen_stone' in name): return 'stoneback'
        if sheet == 'tiles/riven_tiles_32' and prefix in ('forest', 'ash_soil'): return 'ground'
    return None

def polish_edges(hd, name, material):
    op = exposed(name)
    if not op:
        return hd
    a = hd.copy()
    # Edit on the coarse pixel grid, leaving every other native pixel untouched.
    for y in range(32):
        for x in range(32):
            ds = []
            if 'n' in op: ds.append(('n', y))
            if 's' in op: ds.append(('s', 31-y))
            if 'w' in op: ds.append(('w', x))
            if 'e' in op: ds.append(('e', 31-x))
            d, dist = min(ds, key=lambda q: q[1])
            if dist > 1: continue
            block = a[y*2:y*2+2, x*2:x*2+2]
            if np.any(block[..., 3] < 255): continue
            if dist == 0:
                block[:] = C('211b27')
            else:
                col = block[0, 0, :3].astype(float)
                if d in ('n', 'w'):
                    target = np.array([150, 139, 128] if material == 'stone' else [143, 124, 99], float)
                    col = col * .45 + target * .55
                else:
                    col = col * .7 + np.array([39, 30, 45]) * .3
                block[..., :3] = np.clip(col, 0, 246).astype(np.uint8)
    corners = corner_list(name)
    cut_corners(a, corners, 8 if material == 'stone' else 6, C('211b27'))
    return a

def dilate(m):
    p = np.pad(m, 1, constant_values=False)
    out = m.copy()
    for dy in range(3):
        for dx in range(3):
            if dx == 1 and dy == 1: continue
            out |= p[dy:dy+m.shape[0], dx:dx+m.shape[1]]
    return out

def ore_sprites():
    """Faceted ore overlay. Two 32 px cells, drawn on the same 2x grid as the world."""
    ember = [
        [(4,13),(8,7),(15,5),(20,9),(20,16),(15,20),(7,19),(3,16)],
        [(19,23),(22,17),(27,16),(30,20),(29,27),(23,29),(18,27)],
        [(4,25),(7,21),(12,21),(15,25),(13,29),(6,29)],
    ]
    pale = [
        [(4,26),(3,15),(7,9),(11,14),(12,27)],
        [(24,27),(25,17),(28,14),(30,18),(29,27)],
        [(11,28),(12,12),(18,3),(24,11),(24,27),(20,29)],
    ]
    atlas = np.zeros((32,64,4),np.uint8)
    normal = np.zeros((32,64,4),np.uint8)
    normal[:] = (128,128,255,255)
    yy, xx = np.mgrid[0:32,0:32]
    for idx, shapes in enumerate([ember,pale]):
        cols = ([(166,53,35,255),(218,99,39,255),(255,190,88,255),(240,139,53,255)] if idx == 0 else
                [(29,112,134,255),(54,169,174,255),(166,239,216,255),(83,204,192,255)])
        arr = np.zeros((32,32,4),np.uint8)
        nv = np.zeros((32,32,3),np.float32)
        nv[...,2] = 1
        for pts in shapes:
            mask = Image.new('L',(32,32),0)
            ImageDraw.Draw(mask).polygon(pts,fill=255)
            m = np.array(mask)>0
            ring = dilate(m) & ~m
            arr[ring] = C('1b1222')
            nv[ring] = (0,0,1)
            cx = sum(p[0] for p in pts)/len(pts)
            cy = sum(p[1] for p in pts)/len(pts)
            # Crystal faces have a central ridge; mineral nuggets converge on a raised centre.
            ctr = (round(cx),round(cy-2))
            for i,p in enumerate(pts):
                q=pts[(i+1)%len(pts)]
                f=Image.new('L',(32,32),0)
                ImageDraw.Draw(f).polygon([p,q,ctr],fill=255)
                fm=(np.array(f)>0)&m
                vx=(p[0]+q[0])*.5-ctr[0]
                vy=(p[1]+q[1])*.5-ctr[1]
                ln=max(1.,np.hypot(vx,vy))
                vx,vy=vx/ln,vy/ln
                score=-vx*.65-vy*.75
                ci=2 if score>.55 else 3 if score>.05 else 1 if score>-.6 else 0
                arr[fm]=cols[ci]
                v=np.array([vx*.72,-vy*.72,.70])
                nv[fm]=v/np.linalg.norm(v)
        atlas[:,idx*32:(idx+1)*32]=arr
        normal[:,idx*32:(idx+1)*32,:3]=np.round((nv*.5+.5)*255).astype(np.uint8)
    return up(atlas),up(normal)

def save(path, a):
    full=os.path.join(ROOT,path)
    Image.fromarray(a.astype(np.uint8),'RGBA').save(full,optimize=True)

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--base',default='f43b6abb')
    args=ap.parse_args()

    def read(path):
        data=subprocess.check_output(['git','show',f'{args.base}:{path}'],cwd=ROOT)
        return np.array(Image.open(io.BytesIO(data)).convert('RGBA'))

    for sheet in ['house/house_32','stone/stone_32','tiles/riven_tiles_32','tiles/palefen_32']:
        dp=f'assets/hd/{sheet}.png'
        npth=f'assets/hd/{sheet}_n.png'
        diffuse=read(dp)
        normal=read(npth)
        info=json.load(open(os.path.join(ROOT,f'assets/{sheet}.json')))
        count=0
        for t in info['tiles']:
            name=t['name']
            mat=classify(sheet,name)
            if mat is None: continue
            x,y=t['atlas_coords']
            sl=(slice(y*64,(y+1)*64),slice(x*64,(x+1)*64))
            a=diffuse[sl].copy()
            p=name.split('/')[-1]
            variant={'a':0,'b':1,'c':2,'d':1}.get(p[-1],0)
            op=exposed(name)
            new=None

            if sheet=='house/house_32' and name.startswith('backwall/'):
                if 'wainscot' in p:
                    new=wainscot(p.startswith('wood_'))
                else:
                    new=back_wood(variant,p.startswith('wood_'))
            elif sheet=='house/house_32' and name.startswith('wall/'):
                if p.startswith('floor_'):
                    new=floor(p,variant)
                elif p in ('row_l','row_mid','row_r'):
                    new=roof(p)
                elif p.startswith('lintel'):
                    new=roof('row_mid')
                else:
                    new=frame(wood_wall(variant),op,'wood')
            elif sheet=='stone/stone_32' and name.startswith('stone_wall/'):
                new=frame(bricks(FRONT,variant=variant if p=='fill_c' else 0),op,'brick')
            elif sheet=='stone/stone_32' and name.startswith('backwall/'):
                new=bricks(BACK)
                if p=='b':
                    # Preserve one chipped variant, made of a few clean pixels.
                    new[8,5:9]=BACK[1]
                    new[9,6:8]=BACK[0]
                elif p=='c':
                    new[16:19,20]=BACK[0]
                    new[18,19:22]=BACK[0]
                elif p=='d':
                    new[17:23,17:31]=BACK[0]
                    new[22,18:30]=BACK[1]
                elif p=='wainscot':
                    new[12]=B_INK
                    new[13]=W_LIGHT
                    new[14]=W_MID
                    new[15]=W_INK
                    new[16:]=bricks(list(map(C,['1b1422','29212c','322834','3e3241','493b4b'])),top=16)[16:]
            elif name=='block/cut_plain':
                new=frame(bricks(FRONT),{'n','e','s','w'},'brick')

            if new is not None:
                a=up(new)
                if sheet in ('house/house_32','stone/stone_32') and not name.startswith('backwall/'):
                    ink=W_INK if mat in ('wood',) else B_INK
                    cut_corners(a,corner_list(name),8,ink)
                    if p=='floor_l': cut_corners(a,['sw'],6,ink)
                    if p=='floor_r': cut_corners(a,['se'],6,ink)
            elif mat in ('stone','ground') and not any(k in p for k in ('slope','foot')):
                a=polish_edges(a,name,mat)

            diffuse[sl]=a
            small=a[1::2,1::2]
            h=height(small,'wood' if mat=='woodback' else 'stone' if mat in ('stoneback','ground') else mat)
            if mat=='foundation':
                lum=rgba_lum(small)
                h=np.where(lum<36,0.,1.).astype(np.float32)
                h[small[...,3]==0]=-.25
            if name.split('/')[-1].startswith('floor_'):
                if p=='floor_l': op=op|{'n','w'}
                elif p=='floor_r': op=op|{'n','e'}
                else: op=op|{'n'}
            strength={'woodback':.95,'brickback':1.05,'stoneback':.85,'ground':.65,'wood':1.1,
                      'brick':1.1,'foundation':1.0,'stone':1.05,'ore':1.2}[mat]
            n=up(normals(h,small[...,3],op,strength))
            normal[sl]=n
            count+=1
        save(dp,diffuse)
        save(npth,normal)
        print(sheet,count,'tiles')

    a,n=ore_sprites()
    os.makedirs(os.path.join(ROOT,'assets/hd/ore'),exist_ok=True)
    save('assets/hd/ore/ore_64.png',a)
    save('assets/hd/ore/ore_64_n.png',n)

if __name__=='__main__':
    main()
