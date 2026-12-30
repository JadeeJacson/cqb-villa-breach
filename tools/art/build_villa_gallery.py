"""Four original, reproducible screen-print designs for one Villa paper atlas.
Use existing OFL Barlow Condensed and Noto Sans in this repository. No downloads.
"""
import argparse
import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
W, H, S = 768, 452, 2
OUT = ROOT / "assets/environment/villa_gallery/editions.jpg"


class Paper:
    def __init__(self, bg):
        self.image = Image.new("RGB", (W*S, H*S), bg)
        self.d = ImageDraw.Draw(self.image)

    @staticmethod
    def points(pts): return [(round(x*S), round(y*S)) for x, y in pts]
    @staticmethod
    def bounds(vals): return tuple(round(v*S) for v in vals)
    def box(self, bounds, col): self.d.rectangle(self.bounds(bounds), fill=col)
    def oval(self, bounds, col): self.d.ellipse(self.bounds(bounds), fill=col)
    def poly(self, pts, col): self.d.polygon(self.points(pts), fill=col)
    def line(self, pts, col, width=2): self.d.line(self.points(pts), fill=col, width=max(1, round(width*S)), joint="curve")
    def arc(self, bounds, start, end, col, width): self.d.arc(self.bounds(bounds), start, end, fill=col, width=round(width*S))
    def text(self, x, y, text, size, col, body=False, anchor="la"):
        font = ImageFont.truetype(str(ROOT/"fonts"/("NotoSansSC-Regular.ttf" if body else "BarlowCondensed-SemiBold.ttf")), size*S)
        self.d.text((x*S,y*S), text, fill=col, font=font, anchor=anchor, stroke_width=0)

    def finish(self, seed):
        # Fine paper/ink tooth. Resolution-aware and subordinate to the art:
        # no hard glints, forced metallic or fake line normals on paper.
        base = np.array(self.image.resize((W,H),Image.Resampling.LANCZOS), dtype=float)
        rng = np.random.default_rng(1700+seed)
        broad = Image.fromarray(rng.integers(99,157,(19,29),dtype=np.uint8)).resize((W,H),Image.Resampling.BICUBIC)
        fibre = (np.array(broad,dtype=float)-128)*.085 + rng.normal(0,1.45,(H,W))
        return Image.fromarray(np.uint8(np.clip(np.rint(base+fibre[:,:,None]),0,255)))


def imprint(p, no, name, subtitle, ink, secondary):
    p.line([(35,363),(733,363)],ink,1.2)
    p.text(35,369,name,46,ink)
    p.text(730,375,"FIELD EDITIONS   /   "+no,15,ink,anchor="ra")
    p.text(730,401,subtitle,11,secondary,True,anchor="ra")


def tide():
    p=Paper("#e7ddbe"); teal="#175e60"; dark="#173e45"; foam="#d3dcbf"
    p.box([35,28,733,342],"#a8c1b0")
    p.oval([488,44,634,190],"#d36f4e")
    # Lines follow separate level sets; never cross the blank print borders.
    waves=[("#7caa9c",182,16),("#498e85",205,14),(teal,237,12),(dark,275,10)]
    x=np.linspace(35,733,320)
    for k,(tone,h,amp) in enumerate(waves):
        y=h+amp*np.sin((x-35)/97+.55*k)+6*np.sin(x/42+.9*k)-.025*(x-380)
        p.poly([(35,342),*zip(x,y),(733,342)],tone)
        for j in range(1,4):
            yy=y+j*6
            p.line(list(zip(x[3:-3],yy[3:-3])),foam if k<2 else "#87aea0",1.3 if j==1 else .8)
    for j in range(5):
        p.line([(61,53+j*4),(96-j*5,53+j*4)],dark,1)
    imprint(p,"01","TIDAL LINES","ESTUARY   /   WATER & SILT",dark,"#425955")
    return p.finish(0)


def fern():
    p=Paper("#e8e4cd"); ink="#203f35"; sage="#789276"; light="#b7c3a0"
    p.box([35,28,733,342],"#d7d8b9")
    p.oval([346,43,611,308],"#efe6c9")
    # Individually tapered, offset leaflets form the silhouette; never a stock botanical image.
    def frond(base,tip,curve,gain,col):
        bx,by=base;tx,ty=tip
        def pos(t):return np.array([bx+(tx-bx)*t+curve*math.sin(math.pi*t),by+(ty-by)*t])
        pts=[pos(t) for t in np.linspace(0,1,70)]
        p.line(pts,col,2.9*gain)
        for t in np.linspace(.12,.95,15):
            start=pos(t);tan=pos(min(1,t+.016))-pos(t-.016);tan/=np.linalg.norm(tan)
            normal=np.array([-tan[1],tan[0]])
            length=gain*(8+65*math.sin(math.pi*t)**.67)
            for side in (-1,1):
                end=start+length*(side*.83*normal+.48*tan)
                middle=(start+end)/2+tan*4*gain
                width=(5.7+3.2*math.sin(math.pi*t))*gain
                p.poly([start,middle+tan*width,end,middle-tan*width*.64],col)
                if length>27:p.line([start+(end-start)*.1,end-(end-start)*.23],light,.65)
    frond((137,337),(337,54),-25,.8,sage)
    frond((294,338),(467,42),-36,1.13,ink)
    frond((465,338),(657,105),-20,.77,"#476c52")
    imprint(p,"02","COURTYARD FERN","HERBARIUM   /   THREE FRONDS",ink,"#516356")
    return p.finish(1)


def rain():
    p=Paper("#243343"); blue="#78959e"; glow="#e7b57c"
    p.box([35,28,733,342],"#374958")
    # Stacked, irregular roof lines and quiet illuminated windows, no stock scene.
    p.oval([547,41,621,115],"#b9bfa9")
    p.poly([(35,245),(35,183),(115,177),(115,149),(214,145),(214,203),(286,195),(286,123),(371,118),
            (371,218),(432,219),(432,160),(522,154),(522,188),(584,187),(584,136),(664,130),(664,177),(733,175),(733,342),(35,342)],"#263b49")
    rng=np.random.default_rng(44)
    for i in range(82):
        x=int(rng.integers(43,727));y=int(rng.integers(40,280));l=int(rng.integers(3,13))
        p.line([(x,y),(x-3,y+l)],"#697e88" if i%3 else blue,.7)
    footprints=[(66,200,95,3),(202,225,57,2),(310,166,48,3),(463,190,57,3),(600,178,52,3)]
    for x,y,width,rows in footprints:
        for row in range(rows):
            for j in range(4):
                lit=rng.random()>.52
                p.box([x+j*width/4,y+row*19,x+j*width/4+7,y+row*19+10],glow if lit else "#536773")
    p.box([35,285,733,342],"#2b434c")
    for k in range(75):
        y=rng.uniform(290,338);x=rng.uniform(48,696);length=rng.uniform(3,29)
        p.line([(x,y),(min(x+length,724),y-.8)],"#9a9580" if k%6==0 else "#567582",1.5 if k%3==0 else .9)
    imprint(p,"03","AFTER RAIN","EVENING   /   WINDOW LIGHT","#e4ddc6","#bfcdca")
    return p.finish(2)


def arches():
    p=Paper("#efe2c3");dark="#493b33";rust="#a94836"
    p.box([35,28,733,342],"#dcbb89")
    # Offset screen-print blocks, a hollow arc and a strong vertical edge.
    p.box([35,28,223,342],"#d89663");p.box([498,28,733,342],"#c27953")
    p.oval([113,93,266,246],"#e9d2a1")
    for i,col in enumerate([rust,"#c66b43","#e1a769","#85453b","#e7ca91"]):
        r=144-i*17
        p.arc([421-r,230-r,421+r,230+r],180,360,col,15)
        for x in (421-r,421+r-14):p.box([x,230,x+14,341],col)
    p.box([452,179,535,342],"#eee0bb");p.box([536,116,604,342],"#573e37")
    for i in range(10):p.line([(550+i*5.1,129),(550+i*5.1,328)],"#997253",1.2)
    imprint(p,"04","WARM ARC","STUDY   /   EARTH PIGMENTS",dark,"#685547")
    return p.finish(3)


def build(out):
    out.parent.mkdir(exist_ok=True,parents=True)
    atlas=Image.new("RGB",(W*2,H*2))
    for i,fn in enumerate([tide,fern,rain,arches]):atlas.paste(fn(),((i%2)*W,(i//2)*H))
    atlas.save(out,"JPEG",quality=91,optimize=True,subsampling=0)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument("--output",type=Path,default=OUT)
    build(parser.parse_args().output)
