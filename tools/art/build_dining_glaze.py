"""Paint original kiln-glazed stripes in the height-UV space of the villa plate.
No downloaded assets. Authoring dependencies: Python, numpy, Pillow.
"""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets/environment/villa_tableware"

def build(out):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    size = (512, 256)
    y, x = np.mgrid[0:size[1], 0:size[0]].astype(np.float64)
    u = (x + .5) / size[0]
    v = (y + .5) / size[1]
    t = np.pi * 2 * u
    # The source mapping is V=1-height_m. The material maps the entire
    # 0..26 mm profile into [0.95,0.1375], leaving safe filter margins.
    h = (.95-v)*32
    wobble = .115*np.sin(2*t+.2)+.073*np.sin(5*t+.85)+.036*np.sin(11*t-.7)
    def ring(at, width, feather):
        distance = np.abs(h - at - wobble)
        w = np.clip((width*.5 + feather*.5-distance)/feather, 0, 1)
        return w*w*(3-2*w)
    rng = np.random.default_rng(8739)
    grain = rng.normal(0,.70,x.shape)
    tint = np.cos(t-1)*.8 + np.sin(2*t+.13*h)*.6
    warm = np.array([225.,216.,195.]) + (tint+grain)[...,None]
    # A broad slate-teal rim with a quieter inner companion and bisque edge.
    wide, fine, edge = ring(24.0, 2.7,.44), ring(18.0,.65,.29), ring(13.9,.43,.35)
    wash = (.5+.5*np.sin(t*3+.17*h))*(.5+.5*np.cos(t*7-.35*h))
    blue = np.array([47.,82.,81.]) + (8*wash+grain)[...,None]
    line = np.array([80.,105.,98.]) + (4*wash+grain)[...,None]
    bisque = np.array([186.,159.,124.]) + (3*wash+grain)[...,None]
    mix = lambda a,b,f: a*(1-f[...,None])+b*f[...,None]
    color = mix(mix(mix(warm,bisque,edge),line,fine),blue,wide)
    # Tiny iron flecks in the light ground; sparse enough not to read as dirt.
    flecks = rng.uniform(size=x.shape)>.997
    color -= (flecks*(1-.62*wide)*rng.uniform(14,33,size=x.shape))[...,None]
    rough = .36 - .12*wide - .065*fine + .013*np.sin(.33*h+2*t) + .006*grain + .028*flecks
    Image.fromarray(np.rint(np.clip(color,0,255)).astype(np.uint8)).save(out/'shoreline_glaze.png',optimize=True)
    Image.fromarray(np.rint(255*np.clip(rough,0,1)).astype(np.uint8)).save(out/'shoreline_roughness.png',optimize=True)
if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output',nargs='?',type=Path,default=OUT)
    build(parser.parse_args().output)
