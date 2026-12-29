"""Draw the original N°07 clock face. No source scans, brands, or remote assets."""
import argparse
from math import sin, cos, tau, pi
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SIZE = 512

def build():
    # Artwork and lettering at 3x; preserve thin minute marks in the first mip.
    s = 3
    n = SIZE*s
    axis = (np.arange(n,dtype=np.float32)+.5)/s-256
    x,y = np.meshgrid(axis,axis)
    radial = np.hypot(x,y)/254
    rng = np.random.default_rng(7047)
    grain = rng.normal(0,1.3,(n,n)).astype(np.float32)
    wash = .7*np.sin(x*.06+y*.013)+.35*np.cos(x*.037-y*.102)
    field = .7*np.maximum(0,radial-.38)**2*22
    base = np.array([229.,221.,196.],dtype=np.float32)
    im=Image.fromarray(np.clip(base[None,None,:]+(grain+wash-field)[:,:,None],0,255).astype("uint8"))
    draw=ImageDraw.Draw(im)
    ink=(36,50,49);brass=(128,112,73);rust=(139,67,43)
    def f(size,condensed=True):
        filename="BarlowCondensed-SemiBold.ttf" if condensed else "NotoSansSC-Regular.ttf"
        return ImageFont.truetype(str(ROOT/"fonts"/filename),round(size*s))
    def pt(r,a):return ((256+r*sin(a))*s,(256-r*cos(a))*s)
    def ring(r,col,w):draw.ellipse(((256-r)*s,(256-r)*s,(256+r)*s,(256+r)*s),outline=col,width=round(w*s))
    def label(pos,text,size,fill,cond=True):
        draw.text(tuple(v*s for v in pos),text,font=f(size,cond),anchor="mm",fill=fill)
    for r,col,w in [(250,brass,2),(234,ink,1.2),(200,brass,.9),(191,brass,.55)]:
        ring(r,col,w)
    for i in range(60):
        a=i*tau/60
        if i%5:
            draw.line((pt(220.5,a),pt(232.,a)),fill=ink,width=round(2*s))
        else:
            draw.line((pt(208.,a),pt(232.,a)),fill=ink,width=round(5*s))
            draw.line((pt(206.,a),pt(212.,a)),fill=rust,width=round(2*s))
    for i in range(1,13):
        a=i*tau/12
        label((256+164*sin(a),256-164*cos(a)-1),str(i),53 if i%3==0 else 43,ink)
    # Original printer's mark, intentionally subordinate to the chapter ring.
    label((256,187),"A T E L I E R",16,ink)
    label((256,204),"D E S   H E U R E S",8,brass,False)
    for sign in [-1,1]:
        draw.line(((256+sign*16)*s,315*s,(256+sign*56)*s,315*s),fill=brass,width=s)
        draw.ellipse(((256+sign*61-2)*s,313*s,(256+sign*61+2)*s,317*s),fill=rust)
    label((256,315),"07",18,rust)
    label((256,337),"ARCHIVE SERIES",10,ink,False)
    return im.resize((SIZE,SIZE),Image.Resampling.LANCZOS)

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("output",type=Path);a=p.parse_args()
    a.output.parent.mkdir(parents=True,exist_ok=True)
    build().save(a.output,format="PNG",optimize=True)
