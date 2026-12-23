"""Original kiln-clay and painted reed-slip maps; U wraps, V separates outside and inside."""
import argparse
import math
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw

OUT=Path(__file__).resolve().parents[2]/'assets/environment/museum_amphora'
W,H,S=1024,512,2


def paint_masks():
    dark=Image.new('L',(W*S,H*S));buff=Image.new('L',dark.size)
    D,B=ImageDraw.Draw(dark),ImageDraw.Draw(buff)
    def point(x,y):return (round(x*W*S),round((.035+.735*y)*H*S))
    def band(draw,lo,hi):
        draw.rectangle([point(-.01,lo),point(1.01,hi)],fill=255)
    def poly(draw,vertices):draw.polygon([point(x,y) for x,y in vertices],fill=255)
    def line(draw,pts,width):draw.line([point(x,y) for x,y in pts],fill=255,width=max(1,round(width*S)),joint='curve')
    # Slip and reserved clay are deliberately on the exterior chart only.
    for lo,hi in [(.042,.075),(.217,.230),(.248,.457),(.481,.491),(.688,.701),(.721,.766),(.928,.970)]:
        band(D,lo,hi)
    for lo,hi in [(.229,.236),(.253,.259),(.445,.450),(.469,.475),(.710,.716),(.775,.781),(.973,.981)]:
        band(B,lo,hi)
    # Eight symmetrical hand-cut reed fans. Draw into a wrapped margin so
    # the seam has exactly the same motif spacing as every other meridian.
    for i in range(-1,9):
        cx=(i+.5)/8
        for lean,height in [(-.39,.095),(-.22,.136),(0,.172),(.22,.136),(.39,.095)]:
            base_y=.268;tip_x=cx+lean/8
            pts=[]
            for t in np.linspace(0,1,15):
                mid=cx+(tip_x-cx)*t**1.5;wid=.009*math.sin(math.pi*t)**.80
                pts.append((mid+wid,base_y+height*t))
            for t in np.linspace(1,0,15):
                mid=cx+(tip_x-cx)*t**1.5;wid=.009*math.sin(math.pi*t)**.80
                pts.append((mid-wid,base_y+height*t))
            poly(B,pts)
        # Small base under the fan, lifted off the horizontal border.
        poly(B,[(cx-.020,.267),(cx,.283),(cx+.020,.267)])
        for off in [-.052,.052]:
            poly(B,[(cx+off-.004,.341),(cx+off,.352),(cx+off+.004,.341),(cx+off,.330)])
    for i in range(-1,25):
        x=i/24
        line(B,[(x,.731),(x+.010,.755),(x+.021,.731)],1.9)
    return tuple(np.array(im.resize((W,H),Image.Resampling.LANCZOS),dtype=float)/255 for im in (dark,buff))


def build(out):
    out.mkdir(parents=True,exist_ok=True)
    dark,buff=paint_masks()
    v,u=np.mgrid[0:H,0:W]
    v=(v+.5)/H;u=(u+.5)/W;theta=2*np.pi
    rng=np.random.default_rng(934)
    broad=2.8*np.sin(theta*(4*u+2*v))+.9*np.cos(theta*(13*u-8*v))+1.6*np.sin(theta*(2*u-5*v))
    grain=rng.normal(0,1.8,(H,W))
    base=np.array([135,80,54]);slip=np.array([55,40,34]);reserve=np.array([202,150,94])
    rgb=base+(slip-base)*dark[:,:,None]
    rgb=rgb*(1-buff[:,:,None])+reserve*buff[:,:,None]
    rgb+=(broad+grain)[:,:,None]*np.array([1,.82,.60])
    rough=.69-.16*dark+.025*buff+.018*np.sin(theta*(3*u+9*v))+.016*rng.normal(size=(H,W))
    Image.fromarray(np.rint(np.clip(rgb,0,255)).astype('uint8')).save(out/'reed_slip_color.jpg',quality=92,optimize=True,subsampling=0)
    Image.fromarray(np.rint(np.clip(rough,0,1)*255).astype('uint8')).resize((512,256),Image.Resampling.LANCZOS).save(out/'reed_slip_roughness.png',optimize=True)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--output',type=Path,default=OUT)
    build(p.parse_args().output)
