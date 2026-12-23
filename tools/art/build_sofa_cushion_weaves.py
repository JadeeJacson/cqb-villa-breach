"""Two original woven pillow covers over the existing CC0 project linen."""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image
from build_villa_rug_finish import linen_maps
ROOT=Path(__file__).resolve().parents[2]
def make(out):
    out.mkdir(exist_ok=True,parents=True);size=512
    raw=np.asarray(linen_maps()['color'].resize((size,size),Image.Resampling.LANCZOS))/255.
    lin=np.where(raw<=.04045,raw/12.92,((raw+.055)/1.055)**2.4)
    def linear(s):
        s=np.array(s);return np.where(s<=.04045,s/12.92,((s+.055)/1.055)**2.4)
    y,x=np.mgrid[0:size,0:size];u=((x+.5)/size+.5)%1-.5;v=((y+.5)/size+.5)%1-.5
    x=u*.65;y=-v*.65
    def paint(color,mask,thread,opacity=1):
        a=np.clip(mask,0,1)*opacity
        # Original linen fibre remains visible through the warp and weft.
        return color*(1-a[...,None])+lin*linear(thread)*a[...,None]
    def edge(distance,width):
        return np.clip((width+.0009-np.abs(distance))/.0018,0,1)
    for name,tint in [('olive',(.51,.58,.36)),('rust',(.62,.31,.20))]:
        c=lin*linear(tint)
        if name=='olive':
            # Tapering paired fern fronds, alternating blade lengths. Repeat
            # just once across this 43cm cushion, not as a whole-room decal.
            def stroke(ax,ay,bx,by,r):
                dx=bx-ax;dy=by-ay;t=np.clip(((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy),0,1)
                return edge(np.hypot(x-ax-t*dx,y-ay-t*dy),r)
            stem=stroke(-.094,-.13,.102,.122,.0021)
            c=paint(c,stem,(.79,.70,.48),.97)
            for side in (-1,1):
                for k in range(8):
                    t=.11+k*.095+(.035 if side>0 else 0)
                    ax=-.094+.196*t;ay=-.13+.252*t
                    L=(.025+.035*np.sin(np.pi*t))*(1.03 if side<0 else .95)
                    dx=.53*L+side*.75*L;dy=.72*L-side*.54*L
                    norm=np.hypot(dx,dy);lx=(x-ax)*dx/norm+(y-ay)*dy/norm;ly=(-(x-ax)*dy+(y-ay)*dx)/norm
                    f=np.clip(lx/norm,0,1)
                    width=.0084*np.sin(np.pi*f)**.85
                    mask=np.clip((width-np.abs(ly)+.0007)/.0014,0,1)*(lx>=0)*(lx<=norm)
                    c=paint(c,mask,(.81,.76,.53) if side<0 else (.72,.71,.42),.90)
                    c=paint(c,stroke(ax,ay,ax+.84*dx,ay+.84*dy,.0007)*mask,(.55,.56,.34),.7)
        else:
            # Three rhythmically spaced stepped lozenges and extremely fine
            # broken stitch lines, woven into the fired-clay colored cover.
            for cx,sz in [(-.098,.028),(0,.041),(.098,.028)]:
                band=np.abs(x-cx)/sz+np.abs(y+.035)/(sz*1.12)
                c=paint(c,edge((band-1)*sz,.0027),(.87,.69,.45),.95)
                c=paint(c,edge((band-.59)*sz,.0015),(.82,.55,.32),.9)
            for yb in [-.103,.033]:
                line=edge(y-yb,.0014)*(.38+.62*(np.cos(2*np.pi*x/.008)>.15))*(np.abs(x)<.15)
                c=paint(c,line,(.84,.65,.40),.92)
        srgb=np.where(c<=.0031308,12.92*c,1.055*np.maximum(0,c)**(1/2.4)-.055)
        pixels=np.uint8(np.clip(srgb*255+.5,0,255))
        Image.fromarray(pixels,'RGB').save(out/(name+'_woven.jpg'),quality=94,subsampling=0,optimize=True)
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--output',type=Path,default=ROOT/'assets/environment/villa_cushions')
    make(p.parse_args().output)
