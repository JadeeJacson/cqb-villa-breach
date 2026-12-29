"""Bake original pigments and hair-strand coverage; no photographs or downloads.
Usage: python3 bake_neutral_face_finish.py [output_directory]
Numpy, SciPy and Pillow are authoring dependencies only.
"""
import argparse
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

OUT = Path(__file__).resolve().parents[4] / "assets/characters/v2/neutral_detail"


def eyes(out):
    size=512
    y,x=np.mgrid[0:size,0:size].astype(np.float32)
    x=(x+.5)/size*2.-1.;y=(y+.5)/size*2.-1.
    r=np.sqrt(x*x+y*y); angle=np.arctan2(y,x)
    rng=np.random.default_rng(23814)
    # Several scales of radial fibres; deterministic irregular rather than evenly spaced rays.
    warp=angle+.018*np.sin(11*angle+6*r)+.011*np.cos(23*angle-9*r)
    fibers=(.36*np.sin(79*warp+7*r)+.23*np.sin(123*warp-15*r)+.19*np.sin(41*warp+18*r)+.13*np.cos(19*warp-9*r))
    variation=gaussian_filter(rng.normal(size=(size,size)),1.1)
    variation/=max(variation.std(),1e-6)
    collarette=np.exp(-((r-(.52+.022*np.sin(angle*18)))/.07)**2)
    middle=np.exp(-((r-.69)/.24)**2)
    outer=np.clip((r-.86)/.13,0,1)
    inside=np.clip((.48-r)/.12,0,1)
    # Base pigment similar to original warm brown, with a subtle amber collarette.
    rgb=np.zeros((size,size,3),np.float32);rgb[:]=[100,76,50]
    rgb+=middle[...,None]*np.array([18,14,7])
    rgb+=collarette[...,None]*np.array([25,18,6])
    rgb+=fibers[...,None]*middle[...,None]*np.array([25,20,13])
    rgb+=variation[...,None]*np.array([2.7,2.3,1.9])
    rgb*=1.-.51*outer[...,None]
    rgb*=1.-.44*inside[...,None]
    Image.fromarray(np.uint8(np.clip(rgb,0,255)),).save(out/'neutral_iris_color.png',optimize=True)
    # Sclera is gently cool near its centre, warming toward the peripheral globe.
    edge=np.clip((r-.63)/.37,0,1)**1.8
    rgb=np.zeros((size,size,3),np.float32);rgb[:]=[231,225,216]
    rgb+=edge[...,None]*np.array([-10,-25,-25])
    slow=gaussian_filter(rng.normal(size=(size,size)),7.5);slow/=max(slow.std(),1e-6)
    rgb+=slow[...,None]*np.array([1.9,2.2,2.2])*(.3+edge[...,None])
    Image.fromarray(np.uint8(np.clip(rgb,0,255)),).resize((256,256),Image.Resampling.LANCZOS).save(out/'neutral_sclera_color.png',optimize=True)


def brows(out):
    rng=random.Random(6271)
    # Hair flows upward near the head of the brow, then becomes more lateral.
    w,h=1024,128
    im=Image.new('RGBA',(w,h),(76,56,43,0));d=ImageDraw.Draw(im)
    for n in range(1520):
     u=rng.uniform(.005,1.0);v=rng.random()
     # Leave the top and bottom translucent/irregular; taper alpha at the ends.
     dens=(min(1,u/.10)**.75)*(min(1,(1-u)/.135)**.55)
     if rng.random() > dens * math.sin(math.pi*v)**.52: continue
     run=rng.uniform(.016,.049)*(.34+.97*u); rise=rng.uniform(.15,.33)*(1.12-.65*u)
     base=rng.randrange(39,84);col=(base+13,base-3,base-12,rng.randint(206,255));thick=rng.uniform(1.5,4.2)
     x0,y0=u*w,v*h;curve=rng.uniform(-.07,.07)
     pts=[((u + run*(t*(1+u*.23)))*w,(v-rise*t + (.08+curve)*t*t)*h) for t in [0,.25,.5,.75,1]]
     for i in range(4):
      d.line(pts[i:i+2],fill=col,width=max(1,round(thick*(1-i*.21))))
    im.resize((512,64),Image.Resampling.LANCZOS).save(out/'neutral_brow_fibres.png',optimize=True)


def build(out):
    out.mkdir(exist_ok=True, parents=True)
    eyes(out)
    brows(out)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, nargs="?", default=OUT)
    build(parser.parse_args().output)
