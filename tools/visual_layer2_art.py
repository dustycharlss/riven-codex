#!/usr/bin/env python3
"""Layer 2 v3: seamless organic cloud atlas. Red channel encodes shadow, midtone and lit areas."""
import os
import sys
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W = 640
BANDS = [("distant", 0, 72), ("closer", 72, 96), ("storm", 168, 120)]
TOTAL = 288
SHADOW, MID, LIGHT = 0, 128, 255

# Asymmetric billows: horizontal centre, height of centre, horizontal radius, vertical radius.
TEMPLATES = [
    [(-.40,.10,.11,.10), (-.30,.22,.13,.20), (-.19,.36,.14,.29),
     (-.06,.55,.17,.45), (.07,.43,.16,.36), (.20,.29,.16,.27),
     (.33,.17,.13,.16), (.44,.08,.08,.07), (-.01,.16,.40,.16)],
    [(-.44,.08,.08,.07), (-.34,.15,.13,.14), (-.22,.25,.16,.23),
     (-.08,.31,.15,.27), (.08,.48,.15,.38), (.15,.62,.12,.36),
     (.27,.40,.14,.35), (.38,.20,.11,.18), (.01,.15,.41,.15)],
    [(-.43,.09,.09,.08), (-.32,.20,.14,.18), (-.18,.43,.13,.32),
     (-.09,.49,.14,.34), (.04,.35,.15,.30), (.18,.39,.13,.34),
     (.29,.25,.15,.23), (.42,.12,.10,.11), (.00,.15,.42,.15)],
    [(-.41,.11,.11,.10), (-.27,.27,.17,.25), (-.13,.34,.14,.31),
     (.00,.46,.16,.43), (.12,.53,.12,.42), (.22,.34,.16,.31),
     (.35,.22,.12,.19), (.44,.09,.08,.08), (.00,.15,.41,.15)],
]

def cloud(h, idx, cx, base, width, height, mirror=False):
    yy, xx = np.mgrid[0:h, 0:W]
    dx = (xx-cx+W/2) % W-W/2
    if mirror:
        dx = -dx
    lobes = [list(l) for l in TEMPLATES[idx % len(TEMPLATES)]]
    # Small variations keep neighbouring clouds from repeating exactly.
    for j, l in enumerate(lobes[:-1]):
        l[3] *= 1.0 + .055*np.sin(idx*2.1+j*1.4)
        l[2] *= 1.0 + .06*np.cos(idx*1.3+j*1.7)

    def ell(ox, oy, rx, ry):
        return ((dx-ox*width)/(rx*width))**2 + ((yy-(base-oy*height))/(ry*height))**2 <= 1

    u = dx/width
    bottom = base + np.rint(.9*np.sin(u*9+idx) + .6*np.sin(u*17+idx*.7))
    bottom -= np.rint(np.clip((np.abs(u)-.34)/.16, 0, 1)**1.5 * max(2, height*.12))
    masks = [ell(*l) & (yy <= bottom) for l in lobes]
    union = np.zeros((h,W), bool)
    for m in masks:
        union |= m

    # Sunlit caps: a broad upper region measured down from the smoothed cloud silhouette.
    val=np.full((h,W),MID,np.uint8)
    active=union.any(axis=0)
    tops=np.full(W,float(base))
    for x in np.flatnonzero(active):
        tops[x]=np.flatnonzero(union[:,x])[0]

    radius=max(3,int(width*.07))
    smooth=tops.copy()
    for x in np.flatnonzero(active):
        total=weight=0.0
        for k in range(-radius,radius+1):
            xx=(x+k)%W
            if active[xx]:
                wgt=radius+1-abs(k)
                total+=tops[xx]*wgt
                weight+=wgt
        smooth[x]=total/weight

    contour=.35*tops+.65*smooth
    thickness=height*(.25+.055*np.sin(u*7+idx)+.035*np.cos(u*13-idx))
    light_end=contour+thickness
    # Keep low trailing shoulders in the midtone.
    val[union & (yy<light_end) & (yy<base-height*.27)] = LIGHT

    # Broad, gently scalloped underside.
    u=dx/width
    boundary=base-height*.24
    for k in range(4):
        centre=-.31+k*.205+.02*np.sin(idx+k*1.7)
        boundary=boundary-height*(.06+.02*((k+idx)%2))*np.exp(-((u-centre)/.115)**2)
    boundary += height*.035*np.sin(u*6+idx)
    val[union & (yy>=boundary)] = SHADOW

    # Remove isolated single-pixel specks from the shading while preserving crisp clusters.
    for _ in range(2):
        cur=val.copy()
        for y in range(1,h-1):
            for x in np.flatnonzero(union[y]):
                ns=[cur[y,(x-1)%W],cur[y,(x+1)%W],cur[y-1,x],cur[y+1,x]]
                for c in (SHADOW,MID,LIGHT):
                    if c!=cur[y,x] and ns.count(c)>=3 and union[y-1,x] and union[y+1,x]:
                        val[y,x]=c
                        break

    out=np.zeros((h,W,4),np.uint8)
    out[union,0]=val[union]
    out[union,1]=val[union]
    out[union,2]=val[union]
    out[union,3]=255
    return out

def band(h, groups):
    out=np.zeros((h,W,4),np.uint8)
    for idx,g in enumerate(groups):
        im=cloud(h,idx,*g,mirror=(idx%3==2))
        m=im[:,:,3]>0
        out[m]=im[m]
    return out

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
    far_p, near_p = .035, .130
    def fat(screen_x):
        return (screen_x + int(round((7936*far_p) % W))) % W
    def nat(screen_x):
        return (screen_x + int(round((7936*near_p) % W))) % W

    # Small, lower banks near the horizon; the mountain ridges cover their bases.
    distant=band(72,[
        (fat(23),62,68,27), (fat(103),58,58,22), (fat(153),66,72,27),
        (fat(215),57,60,24), (fat(275),65,72,28), (fat(337),61,66,26),
        (fat(397),67,76,28), (fat(466),58,70,27), (fat(526),65,64,24),
        (fat(588),57,56,22), (fat(635),68,50,21),
    ])
    # Larger clouds higher in the sky, separated by open sky.
    closer=band(96,[
        (nat(88),72,116,54),
        (nat(294),78,132,61),
        (nat(431),57,86,38),
        (nat(565),79,116,52),
    ])
    storm=band(120,[
        (35,51,143,48), (153,45,155,43), (280,53,165,50),
        (414,46,150,44), (548,52,170,49),
        (-4,84,170,61), (139,91,188,68), (300,82,174,64),
        (453,93,190,70), (585,86,155,62),
        (66,114,133,37), (235,116,151,40), (407,113,126,36), (555,116,139,38),
    ])

    atlas=np.zeros((TOTAL,W,4),np.uint8)
    for (_,y,h),im in zip(BANDS,[distant,closer,storm]):
        atlas[y:y+h]=im
    out=os.path.join(ROOT,"assets/sky/clouds_layer2.png")
    Image.fromarray(atlas).save(out,optimize=True)
    print(out,atlas.shape)

    lines=[
        "## Generated by tools/visual_layer2_art.py. Non-overlapping visible regions of each cloud band.",
        "class_name SkyCloudRects",
        "extends RefCounted",
        "",
        "## One list per band; coordinates relative to the band.",
        "const RECTS := [",
    ]
    for _,y,h in BANDS:
        rs=sparse_rects(atlas[y:y+h,:,3]>0,32,16)
        lines.append("\t["+", ".join(f"Rect2({x}, {yy}, {w}, {hh})" for x,yy,w,hh in rs)+"],")
    lines.append("]")
    with open(os.path.join(ROOT,"scripts/render/sky_cloud_rects.gd"),"w") as f:
        f.write("\n".join(lines)+"\n")

    if "--preview" in sys.argv:
        preview=np.zeros((TOTAL,W,4),np.uint8)
        preview[:]=(92,73,112,255)
        colors={SHADOW:(116,100,139),MID:(177,132,151),LIGHT:(239,190,151)}
        for v,c in colors.items():
            m=(atlas[:,:,3]>0)&(atlas[:,:,0]==v)
            preview[m,:3]=c
        Image.fromarray(preview).resize((1280,576),Image.Resampling.NEAREST).save(sys.argv[sys.argv.index("--preview")+1])

if __name__=="__main__":
    main()
