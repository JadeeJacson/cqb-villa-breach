"""Bake an original, non-species-specific leaf midrib/branch vein finish.

A green albedo multiplier preserves the existing per-material green tints.
The texture is opaque; the authored geometrical lanceolate shape defines its
silhouette. No external photos or source assets.
"""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/"assets/environment/villa_leaf_finish"
W,H=256,512

def noise(seed,width,height):
    rng=np.random.default_rng(seed)
    coarse=Image.fromarray(np.round(rng.random((height,width))*255).astype(np.uint8))
    return np.asarray(coarse.resize((W,H),Image.Resampling.BICUBIC),dtype=np.float64)/255-.5

def bake():
    x=(np.arange(W)+.5)/W
    t=1-(np.arange(H)+.5)/H
    u,v=np.meshgrid(x,t)
    edge=np.abs(u-.5)*2
    low=noise(631,10,18)
    grain=noise(632,104,185)
    # Midrib narrows toward tip; secondary veins branch toward the tip with
    # gentle curves and soften at the margins, avoiding a rigid grid pattern.
    mid=np.exp(-((u-.5)/(.011+.006*(1-v)))**2)*np.sin(np.pi*np.clip(v,.01,.99))**.30
    secondary=np.zeros((H,W),dtype=np.float64)
    for i in range(8):
        base=.105+i*.097
        curve=base+(.065+.012*np.sin(i*1.9))*edge+.063*edge**2+.007*low
        distance=v-curve
        stripe=np.exp(-(distance/(.0058+.0015*(1-v)))**2)
        fade=np.clip((1-edge)*5,0,1)*np.clip((.98-v)*12,0,1)*(.65+.35*edge)
        secondary=np.maximum(secondary,stripe*fade)
    veins=np.maximum(mid,secondary*.76)
    mottling=.054*low+.022*grain
    tone=np.clip(.86 + mottling -.045*edge**3,.75,.92)
    # Enrich the original two green tints with a darker lamina and warmer,
    # lighter veins. Keep fine variation broad enough to survive mip filtering.
    lamina=np.stack((tone*.79,tone,tone*.83),axis=-1)
    vein_color=np.array((.95,.99,.78))
    mix=np.clip(veins*.82,0,1)[...,None]
    rgb=np.clip(lamina*(1-mix)+vein_color*mix,0,1)
    rough=np.clip(.57+.065*edge+.10*veins+.065*low+.025*grain,.48,.72)
    # Millimetre-scale ridges evaluated against an approximately 8 x 20 cm leaf.
    height=.00016*mid+.000055*secondary+.000018*grain
    dy,dx=np.gradient(height,.20/H,.079/W)
    normal=np.stack((-dx,dy,np.ones_like(dx)),axis=-1)
    normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
    return {
        "leaf_albedo.png": Image.fromarray(np.rint(rgb*255).astype(np.uint8),"RGB"),
        "leaf_roughness.png":Image.fromarray(np.rint(rough*255).astype(np.uint8),"L"),
        "leaf_normal.png":Image.fromarray(np.rint((normal*.5+.5)*255).astype(np.uint8),"RGB"),
    }

if __name__=="__main__":
    OUT.mkdir(parents=True,exist_ok=True)
    for name,image in bake().items():
        path=OUT/name
        image.save(path,optimize=True)
        print(name,image.size,path.stat().st_size)
