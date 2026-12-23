"""Reproducible periodic scalar roughness and tangent normals for a turned brass lampshade.
Values describe surface response only. No paint colour, lights, AO, highlights or shadows are baked.
"""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]/'assets/environment/villa_spun_brass'


def field(u,v):
    tau=2*np.pi
    # Small radial feed variation, with mostly continuous circumferential
    # tooling. Three longer polishing passes break uniform roughness without
    # drawing a fake photographic light streak.
    wobble=.042*np.sin(tau*(3*u+v))+.022*np.sin(tau*(7*u-2*v))
    groove=tau*(123*v+wobble+.10*np.sin(tau*7*v))
    fine=tau*(179*v+.035*np.sin(tau*(4*u+3*v)))
    broad=.047*np.cos(tau*(3*v+.07*np.sin(tau*u)))+.030*np.sin(tau*(7*v+.13*np.cos(tau*u)))
    # Subtle irregular rubbing orthogonal to otherwise ring-like structure.
    rub=.014*np.sin(tau*(9*u+2*v))*np.cos(tau*(4*u-7*v))
    rough=.365+broad+rub+.019*np.sin(groove)+.012*np.sin(fine)
    rough=np.clip(rough,.22,.55)
    sx=.014*np.sin(tau*(4*u+3*v))+.005*np.sin(tau*(12*u-7*v))
    sy=.21*np.cos(groove)+.065*np.cos(fine)+.025*np.cos(2*groove)
    normals=np.stack((-sx,-sy,np.ones_like(sx)),axis=2)
    normals/=np.linalg.norm(normals,axis=2)[:,:,None]
    return rough,normals


def build(out):
    out.mkdir(exist_ok=True,parents=True)
    size=512
    # Center-sampled and periodic: samplers can wrap U without a discontinuity.
    v,u=np.mgrid[0:size,0:size]/size+.5/size
    rough,normal=field(u,v)
    Image.fromarray(np.rint(rough*255).astype('uint8')).save(out/'turned_roughness.png',optimize=True)
    Image.fromarray(np.rint((normal*.5+.5)*255).astype('uint8')).save(out/'turned_normal.png',optimize=True)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--output',type=Path,default=ROOT)
    build(p.parse_args().output)
