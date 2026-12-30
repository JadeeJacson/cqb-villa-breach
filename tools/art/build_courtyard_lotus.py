"""Original lotus leaf, petal and pod detail; bake a single padded art atlas."""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image
OUT=Path(__file__).resolve().parents[2]/"assets/environment/courtyard_lotus"

def make():
    # Square left chart: radial, blue-green shield leaf. The upper-right chart
    # follows the petal's own width/length coordinates; gold pod is below it.
    y,x=(np.indices((256,512),dtype=float)+.5)
    rng=np.random.default_rng(8103);grain=rng.normal(0,.9,x.shape)
    u=(x-128)/117;v=(y-128)/117;r=np.sqrt(u*u+v*v);a=np.arctan2(v,u)
    drift=.09*r*np.sin(3*a+.5)+.046*r*r*np.sin(7*a)
    angle=a+drift
    # Thin, tapered spokes from the central attachment and narrower branching
    # arcs. A soft axial color gradient remains visible at a distance.
    distance=np.abs(np.sin(6*angle))*np.maximum(r,.04)
    main=np.exp(-(distance/(.051-.020*np.minimum(r,1)))**2)
    sides=np.exp(-(np.sin(6*(angle+.24*np.sin(5*r+2.5*np.sin(3*a))))*np.maximum(r,.16)/.019)**2)
    hub=np.exp(-(r/.078)**2);marg=np.exp(-((r-.94)/.024)**2)
    tone=8*np.sin(3*a+.2)*r+4*np.sin(9*angle)*r+grain+4*np.cos(r*15+.5*np.sin(3*a))
    leaf=np.stack([46+tone+48*main+13*sides+37*hub+4*marg,100+tone+39*main+11*sides+29*hub-5*marg,
                   72+tone+21*main+7*sides+14*hub-10*marg],axis=2)
    rough=.69+.038*np.cos(4*a)*r-.09*main-.04*hub+grain*.003
    # Petal chart x=270..496,y=8..175. Base ivory to distal rose, a few
    # soft longitudinal veins; lateral surfaces remain pink, not leaf green.
    w=np.clip((x-270)/(496-270),0,1)*2-1;t=np.clip((y-9)/(174-9),0,1)
    tip=t**1.85;rim=np.abs(w)**2.5;streak=np.exp(-(np.sin(np.pi*(w*5+.22*np.sin(t*5)))/.19)**2)
    pink=tip*(.72+.28*rim)+.16*rim*t
    petal=np.stack([235+6*(1-tip)-6*rim-7*streak*t+grain,
                    200-108*pink-21*streak*t+grain,175-27*pink+10*(1-rim)*t-9*streak+grain],axis=2)
    right=x>=256
    leaf[right]=petal[right];rough[right]=(.58+.11*t+.035*streak)[right]
    # Golden central seed head, no emission. The face is charted separately
    # from the surrounding collar, using the same dielectric material.
    px=(x-382)/51;py=(y-216)/30;rr=np.sqrt(px*px+py*py)
    pores=np.zeros_like(x)
    spots=[(0,0)]+[(.57*np.cos(a),.57*np.sin(a)) for a in np.arange(7)*2*np.pi/7]
    for cx,cy in spots: pores+=np.exp(-((px-cx)**2+(py-cy)**2)/.013)
    pod=np.stack([200-57*pores-14*rr+grain,154-54*pores-16*rr+grain,69-23*pores-10*rr+grain],axis=2)
    use=right&(y>=184);leaf[use]=pod[use];rough[use]=(.65+.13*np.minimum(pores,1))[use]
    # Continuous collar underneath the seed head: lighter at the rim and
    # green at the socket where the petals attach, on its own padded chart.
    use=right&(x>450)&(y>=184)
    z=np.clip((y-198)/46,0,1)
    neck=np.stack([185-95*z+grain,146-45*z+grain,66-17*z+grain],axis=2)
    leaf[use]=neck[use];rough[use]=.72
    return Image.fromarray(np.uint8(np.clip(np.rint(leaf),0,255))),Image.fromarray(np.uint8(np.clip(np.rint(255*rough),0,255)))
def build(out):
    out.mkdir(exist_ok=True,parents=True);c,r=make();c.save(out/"lotus_color.png",optimize=True)
    r.resize((256,128),Image.Resampling.BOX).save(out/"lotus_roughness.png",optimize=True)
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("--output",type=Path,default=OUT);build(p.parse_args().output)
