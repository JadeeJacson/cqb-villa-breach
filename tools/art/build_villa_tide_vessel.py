"""Deterministic wheel-and-brush palette for the original Tide Vessel.
No external image, brand, or generated stock asset. The x chart is periodic.
"""
from pathlib import Path
import numpy as np
from PIL import Image

DEST = Path(__file__).resolve().parents[2] / "assets/environment/villa_tide_vessel"
W,H=768,384
u=(np.arange(W)+.5)/W
v=(np.arange(H)+.5)/H
theta=2*np.pi*u[None,:]
V=v[:,None]
rings=v*16
# From unglazed stoneware foot through muted sea-glaze to cream edge and the
# luminous interior. The glaze pools along the interior; outer clay remains.
stops=np.array([
    [0,119,91,74,.81],[2,127,99,79,.78],[3,72,92,90,.54],
    [4,45,91,97,.39],[6,42,112,123,.29],[7.6,96,157,155,.31],
    [8.65,199,178,132,.38],[9.1,223,203,165,.43],[10,164,186,171,.33],
    [11,84,146,147,.24],[12,50,118,133,.22],[13.5,30,86,110,.25],
    [15,47,111,129,.25],[16,57,129,139,.29],
])
rgb=np.stack([np.interp(rings,stops[:,0],stops[:,i]) for i in [1,2,3]],axis=-1)[:,None,:]+np.zeros((H,W,3))
rough=np.interp(rings,stops[:,0],stops[:,4])[:,None]+np.zeros((H,W))
# Thin nested brush strokes follow the rim but are deliberately not a uniform
# repeating pattern. Fade all angular detail out at the central poles.
envelope=np.sin(np.pi*V)**.85
wave=(.38*np.sin(3*theta+V*11)+.16*np.sin(7*theta-V*9)+.09*np.cos(11*theta+V*17))
drip=np.sin(theta*13+V*65+wave*2)+.35*np.cos(theta*29-V*29)
stroke=np.cos(2*np.pi*(V*12+wave*.55)+.2*np.cos(theta*4))
brush=8*stroke*envelope+5*drip*envelope
grain=(np.sin(theta*97+V*631)*np.sin(theta*113-V*319)+np.cos(theta*211+V*609))*.85
rgb+=brush[:,:,None]*np.array([.50,.85,1.0])+grain[:,:,None]
rough+=.022*stroke*envelope+.018*grain
# Scattered little spots are in the clay matrix, not overlaid alpha.
rng=np.random.default_rng(52142)
noise=rng.normal(.0,.65,(H,W))
rgb+=noise[:,:,None]
rendered=np.clip(np.rint(rgb),0,255).astype(np.uint8)
DEST.mkdir(parents=True,exist_ok=True)
Image.fromarray(rendered,"RGB").save(DEST/"tide_color.png",optimize=True)
gray=np.clip(np.rint(rough*255),0,255).astype(np.uint8)
Image.fromarray(gray,"L").save(DEST/"tide_roughness.png",optimize=True)
