#!/usr/bin/env python3
"""Layer 2 v2: seamless, clean pixel-art landscape atlases, one per surface biome."""
import os, sys
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W = 640
H = 400
TAU = 2 * np.pi
# name, vertical start, height. Stored at logical resolution and rendered with nearest filtering.
LAYERS = [("far", 84, 316), ("mid", 132, 268), ("near", 216, 184)]
OFFSETS = {"far": int(7936 * .08) % W, "mid": int(7936 * .20) % W, "near": int(7936 * .30) % W}

def g(v):
    v = int(v)
    return (v, v, v, 255)

class Art:
    def __init__(self):
        self.im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def poly(self, pts, v):
        for w in (-W, 0, W):
            self.d.polygon([(int(round(x+w)), int(round(y))) for x, y in pts], fill=g(v))

    def rect(self, x0, y0, x1, y1, v):
        self.poly([(x0,y0),(x1,y0),(x1,y1),(x0,y1)], v)

    def ell(self, x0, y0, x1, y1, v=255, draw=None):
        d = draw or self.d
        for w in (-W, 0, W):
            d.ellipse((int(x0+w), int(y0), int(x1+w), int(y1)), fill=g(v) if draw is None else 255)

    def line(self, pts, v, width=1):
        for w in (-W, 0, W):
            self.d.line([(int(round(x+w)), int(round(y))) for x,y in pts], fill=g(v), width=width)

    def arch(self, cx, top, width, bottom, wall, v, light):
        # Weathered round arch with a slightly broken right-hand crown.
        r = width / 2
        spring = top + r
        mask = Image.new("L", (W,H), 0)
        md = ImageDraw.Draw(mask)
        outer = [(cx-r,bottom),(cx-r,spring)]
        for a in np.linspace(np.pi, TAU, 25):
            outer.append((cx+r*np.cos(a), spring+r*np.sin(a)))
        outer += [(cx+r,bottom)]
        inner_r = r-wall
        inner = [(cx-inner_r,bottom+2),(cx-inner_r,spring)]
        for a in np.linspace(np.pi, TAU, 25):
            inner.append((cx+inner_r*np.cos(a), spring+inner_r*np.sin(a)))
        inner += [(cx+inner_r,bottom+2)]
        for w in (-W,0,W):
            md.polygon([(int(round(x+w)),int(round(y))) for x,y in outer], fill=255)
            md.polygon([(int(round(x+w)),int(round(y))) for x,y in inner], fill=0)
            # Chipped crown keeps the ruin weathered rather than perfectly geometric.
            md.polygon([(int(cx+w+3),int(top-2)),(int(cx+w+12),int(top-2)),
                        (int(cx+w+11),int(top+3)),(int(cx+w+6),int(top+4)),(int(cx+w+5),int(top+1))], fill=0)
        arr = np.array(self.im)
        m = np.array(mask)>0
        arr[m] = g(v)
        self.im = Image.fromarray(arr)
        self.d = ImageDraw.Draw(self.im)
        self.rect(cx-r, spring, cx-r+1, bottom, light)
        self.rect(cx-r-2, spring, cx-inner_r+1, spring+2, light)
        self.rect(cx+inner_r-1, spring, cx+r+2, spring+2, v)
        self.rect(cx-r-2, bottom-4, cx-inner_r+2, bottom, v)
        self.rect(cx+inner_r-2, bottom-4, cx+r+2, bottom, v)

def periodic(points):
    """Linear interpolation through periodic (x, y) control points."""
    pts = sorted((x % W, y) for x,y in points)
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    x = np.arange(W)
    return np.interp(x, [xs[-1]-W]+xs+[xs[0]+W], [ys[-1]]+ys+[ys[0]])

def ridge_fill(a, ys, v):
    arr=np.array(a.im)
    yy=np.arange(H)[:,None]
    arr[yy >= np.rint(ys)[None,:]] = g(v)
    a.im=Image.fromarray(arr)
    a.d=ImageDraw.Draw(a.im)

def far(biome):
    a=Art()
    x=np.arange(W)
    phase={"ashwood":.4,"cutstone":0.0,"frost":1.1,"palefen":2.0}[biome]
    back=[(0,158),(45,143),(88,130),(116,139),(153,119),(190,137),(224,145),
          (267,132),(309,112),(337,128),(359,124),(397,150),(446,139),
          (480,121),(512,132),(548,116),(590,139),(620,147)]
    if biome=="frost":
        back=[(px,py-5 if py<140 else py) for px,py in back]
    elif biome=="palefen":
        back=[(px,151+(py-112)*.38) for px,py in back]
    elif biome=="ashwood":
        back=[(px,126+(py-112)*.72) for px,py in back]
    b=periodic(back)-15
    ridge_fill(a,b,255)

    front=[(0,174),(28,158),(57,166),(91,151),(127,160),(168,145),(202,158),
           (238,166),(275,148),(300,139),(326,151),(350,147),(383,166),
           (419,158),(454,169),(489,145),(522,153),(558,143),(596,162),(621,158)]
    if biome=="frost":
        front=[(px,py-4 if (i%2==0) else py) for i,(px,py) in enumerate(front)]
    elif biome=="palefen":
        front=[(px,170+(py-139)*.45) for px,py in front]
    f=periodic(front)-17
    ridge_fill(a,f,224)
    arr=np.array(a.im)
    # Broad, low-contrast facets on the shaded sides of the peaks.
    peaks=[]
    for i,p in enumerate(front):
        if p[1] < front[i-1][1] and p[1] <= front[(i+1)%len(front)][1]:
            peaks.append(p)
    for px,py in peaks:
        py -= 17
        endx=px+29
        a.poly([(px,py),(px+13,py+7),(endx,py+18),(px+18,py+31),
                (px+8,py+24),(px+4,py+14)],213)

    # Subtle lit rim along upper-left mountain slopes.
    arr=np.array(a.im)
    for xx in range(W):
        y=int(round(f[xx]))
        if f[(xx+1)%W] <= f[xx] and f[xx] < f[(xx-3)%W]:
            arr[y,xx]=g(248 if biome!="frost" else 255)
    # Snow caps on frost peaks.
    if biome=="frost":
        yy=np.arange(H)[:,None]
        cap=(yy>=np.rint(b)[None,:]) & (yy<np.rint(b)[None,:]+7) & (b[None,:]<115) & (yy<np.rint(f)[None,:])
        arr[cap]=g(255)
    a.im=Image.fromarray(arr)
    return a.im

def pine(a,x,base,h,v=235,light=255):
    w=h*.30
    a.rect(x-1,base-h*.35,x+1,base+3,v)
    pts=[(x,base-h)]
    right=[]
    tiers=4
    for i in range(tiers):
        t=(i+1)/tiers
        yy=base-h+h*.88*t
        ww=w*(.35+.65*t)
        right.extend([(x+ww,yy),(x+ww*.46,yy-2)])
    right[-1]=(x+w,base-h*.10)
    left=[(2*x-px,py) for px,py in reversed(right)]
    a.poly(pts+right+left,v)
    a.line([(x,base-h+1),(x-w*.36,base-h*.63)],light,1)

def broadleaf(a,x,base,h,v=235,light=255,variant=0):
    w=h*(.30 if variant%2==0 else .25)
    a.poly([(x-2,base+3),(x-1,base-h*.65),(x+1,base-h*.65),(x+3,base+3)],v)
    a.line([(x,base-h*.45),(x-w*.55,base-h*.72)],v,2)
    a.line([(x,base-h*.50),(x+w*.55,base-h*.75)],v,2)
    lobes=[
        (-.48,-.64,.48,.24),(.45,-.66,.48,.25),
        (-.22,-.82,.49,.23),(.20,-.84,.46,.22),
        (0,-.62,.65,.24)]
    for ox,oy,rx,ry in lobes:
        cx=x+ox*w; cy=base+oy*h
        a.ell(cx-rx*w,cy-ry*h,cx+rx*w,cy+ry*h,v)
    # A few broad connected highlights, not scattered detail.
    a.line([(x-w*.65,base-h*.81),(x-w*.35,base-h*.96),(x-w*.05,base-h*.98)],light,1)

def palm_willow(a,x,base,h,v=235,light=255):
    a.poly([(x-3,base+3),(x-1,base-h*.7),(x-5,base-h*.94),(x,base-h*.86),(x+4,base+3)],v)
    top=base-h
    for s in (-1,1):
        a.line([(x,base-h*.65),(x+s*h*.22,top+h*.16),(x+s*h*.38,top+h*.22)],v,2)
        for j in range(4):
            xx=x+s*h*(.12+j*.08)
            a.line([(xx,top+h*.13),(xx+s*2,top+h*(.35+.04*(j%2)))],v,2)
    a.ell(x-h*.32,top+h*.02,x+h*.32,top+h*.23,v)

def column(a,x,base,h,v=235,light=255,broken=False):
    a.rect(x-4,base-h,x+4,base,v)
    a.rect(x-4,base-h,x-3,base,light)
    a.rect(x-6,base-4,x+6,base+1,v)
    if broken:
        # Cover the top with sky cannot restore underlying pixels; draw broken cap before filling instead.
        pass
    else:
        a.rect(x-6,base-h-3,x+6,base-h,v)
        a.rect(x-6,base-h-3,x+5,base-h-2,light)

def mid(biome):
    a=Art()
    x=np.arange(W)
    hill=211 + 6*np.sin(TAU*x/W*2+.6)+4*np.sin(TAU*x/W*3+1.4)+3*np.sin(TAU*x/W*5)
    # A slightly lower valley opens the right-hand view between the foreground house and tree.
    def dist(c):
        return (x-c+W/2)%W-W/2
    hill += 9*np.exp(-(dist(310)/40)**2)
    ridge_fill(a,hill,220)

    def tree(tx,h,typ=None,variant=0,back=False):
        base=float(hill[int(tx)%W])+8
        v=228 if back else 242
        light=239 if back else 255
        if typ is None:
            if biome=="frost": typ="pine"
            elif biome=="palefen": typ="willow"
            elif biome=="ashwood": typ="pine" if variant%3==0 else "broad"
            else: typ="pine" if variant%2==0 else "broad"
        if typ=="pine": pine(a,tx,base,h,v,light)
        elif typ=="willow": palm_willow(a,tx,base,h,v,light)
        else: broadleaf(a,tx,base,h,v,light,variant)

    # Grouped treeline with open gaps that keep the weathered ruins readable.
    rear=[(4,53),(20,65),(35,43),
          (111,58),(127,72),(141,51),(222,61),(239,76),(256,55),(273,44),
          (355,54),(373,69),(391,58),(410,47),(434,63),(453,51),
          (548,57),(564,72),(579,52),(630,59)]
    for i,(tx,h) in enumerate(rear):
        tree(tx,h,variant=i,back=True)

    def ruin(cx,scale=1.0):
        base=float(hill[int(cx)%W])+10
        v=242; light=255
        a.arch(cx,base-62*scale,42*scale,base,7*scale,v,light)
        a.arch(cx+40*scale,base-49*scale,34*scale,base,6*scale,v,light)
        column(a,cx-34*scale,base,26*scale,v,light,broken=True)
        a.poly([(cx+58*scale,base),(cx+58*scale,base-15),(cx+66*scale,base-15),
                (cx+66*scale,base-10),(cx+73*scale,base-8),(cx+75*scale,base)],v)
        a.rect(cx-42*scale,base-2,cx+77*scale,base+3,v)

    ruin(337,.98)
    ruin(65,1.0)
    ruin(153,.85)
    ruin(493,.88)
    ruin(609,.78)

    front=[(13,37),(29,46),(120,46),(134,35),(231,46),(249,57),(267,40),
           (289,37),(365,44),(383,57),(402,39),(432,50),(558,44),(574,54),(635,39)]
    for i,(tx,h) in enumerate(front):
        tree(tx,h,variant=i+1)
    # Re-cover tree and ruin bases with a continuous rolling foreground hill.
    lower=hill+13+2*np.sin(TAU*x/W*4)
    ridge_fill(a,lower,232)
    return a.im

def near(biome):
    a=Art()
    x=np.arange(W)
    hill=239+4*np.sin(TAU*x/W*3+.2)+3*np.sin(TAU*x/W*5+2)
    ridge_fill(a,hill,255)
    for i in range(20):
        cx=(i*32+9*(i%3))%W
        base=float(hill[cx])+3
        if biome=="cutstone" and i%3==0:
            a.poly([(cx-15,base+4),(cx-10,base-8),(cx-3,base-13),(cx+8,base-10),(cx+15,base+4)],255)
        else:
            for dx,rx,ry in [(-9,10,7),(0,13,11),(11,10,7)]:
                a.ell(cx+dx-rx,base-ry,cx+dx+rx,base+7,255)
    return a.im

def main():
    outdir=os.path.join(ROOT,"assets/bg/depth")
    os.makedirs(outdir,exist_ok=True)
    previews=[]
    for biome in ["ashwood","cutstone","frost","palefen"]:
        total=sum(h for _,_,h in LAYERS)
        atlas=np.zeros((total,W,4),np.uint8)
        row=0
        preview=Image.new("RGBA",(W,360))
        pa=np.zeros((360,W,4),np.uint8)
        for y in range(360):
            t=np.clip(y/220,0,1);t=t*t*(3-2*t)
            pa[y,:,:3]=(np.array([42,43,85])*(1-t)+np.array([219,151,119])*t).astype(np.uint8)
            pa[y,:,3]=255
        preview=Image.fromarray(pa)
        colors={"far":(158,113,137),"mid":(99,70,101),"near":(66,48,76)}
        for name,start,h in LAYERS:
            im={"far":far,"mid":mid,"near":near}[name](biome)
            arr=np.array(im)
            assert not arr[:start,:,3].any(),(biome,name,"cropped")
            stored=np.roll(arr,OFFSETS[name],axis=1)
            atlas[row:row+h]=stored[start:start+h]
            row+=h
            tint=arr.astype(float)
            tint[:,:,:3]*=np.array(colors[name])/255
            preview.alpha_composite(Image.fromarray(tint.astype(np.uint8)).crop((0,0,W,360)))
        path=os.path.join(outdir,biome+".png")
        Image.fromarray(atlas).save(path,optimize=True)
        print(path,atlas.shape)
        previews.append(preview.convert("RGB"))
    if "--preview" in sys.argv:
        sheet=Image.new("RGB",(1280,720))
        for i,p in enumerate(previews):
            sheet.paste(p,((i%2)*640,(i//2)*360))
        sheet.save(sys.argv[sys.argv.index("--preview")+1])

if __name__=="__main__":
    main()
