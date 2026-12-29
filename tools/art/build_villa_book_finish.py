"""Deterministic, original clothbound editions. No photographs or font files."""
from pathlib import Path
import argparse,math
import numpy as np
from PIL import Image,ImageDraw,ImageOps
from villa_book_layout import CHARTS
ROOT=Path(__file__).resolve().parents[2]/"assets/environment/villa_books"
COLORS=[(176,158,127),(55,80,68),(144,93,54),(53,75,93)]
INKS=[(50,59,53),(216,205,157),(243,221,172),(199,216,208)]
NAMES=["ATLAS","FORMS","TIDES","LINES"]
# Single-line drafting capitals, original outlines in a 4 x 6 unit grid.
LETTERS={"A":["06 20 46","14 34"],"T":["00 40","20 26"],"L":["00 06 46"],
"S":["40 10 01 02 13 33 44 45 36 06"],"F":["06 00 40","03 33"],
"O":["10 30 41 45 36 16 05 01 10"],"R":["06 00 30 41 42 33 03","23 46"],
"M":["06 00 23 40 46"],"I":["00 40","20 26","06 46"],"D":["06 00 20 42 44 26 06"],
"E":["40 00 06 46","03 33"],"N":["06 00 46 40"],"V":["00 26 40"]}
def letters(draw,word,x,y,scale,width):
    for c in word:
        for seg in LETTERS[c]:
            draw.line([(round(x+int(p[0])*scale),round(y+int(p[1])*scale)) for p in seg.split()],fill=255,width=width)
        x+=scale*6
def draw_tile(series):
    base=np.array(COLORS[series]);ink=np.array(INKS[series]);cloth=np.empty((512,512,3),np.uint8);finish=np.zeros((512,512,3),np.uint8)
    yy,xx=np.indices((512,512));grain=np.random.default_rng(320+series).normal(0,.9,(512,512))
    weave=(np.cos(xx*np.pi*.5)*1.7+np.cos(yy*np.pi*2/5)*1.4+grain)
    cloth[:]=np.clip(base+weave[...,None],0,255);finish[:,:,0]=255;finish[:,:,1]=np.clip(214+weave,0,255)
    for face,(l,t,r,b) in CHARTS.items():
        w,h=r-l,b-t; tile=Image.fromarray(cloth[t:b,l:r].copy()); f=Image.fromarray(finish[t:b,l:r].copy())
        paper=face in ("ends","fore")
        if paper:
            # The cover boards at each side bind a pale block of pages. Page
            # bands run along individual sheets instead of across the spine.
            gy,gx=np.indices((h,w));edge=4
            wav=.22*np.sin(gy*2*np.pi/h*1.7 +series)
            bands=3.8*np.sin((gx+wav)*1.8)+2.1*np.sin((gx+wav)*.82)+grain[:h,:w]
            tone=np.clip(np.array((213,202,178))[None,None,:]+bands[...,None],0,255).astype(np.uint8)
            pix=np.asarray(tile).copy();pix[1:-1,edge:-edge]=tone[1:-1,edge:-edge];tile=Image.fromarray(pix)
            fs=np.asarray(f).copy();fs[1:-1,edge:-edge,1]=232;f=Image.fromarray(fs)
        else:
            mark=Image.new("L",(w,h));dr=ImageDraw.Draw(mark)
            if face=="spine":
                dr.line((6,17,w-7,17),255,2);dr.line((6,22,w-7,22),255,1)
                # A vertical word reading up the spine, plus an edition mark.
                strip=Image.new("L",(148,31));letters(ImageDraw.Draw(strip),NAMES[series],2,2,4,3)
                strip=strip.transpose(Image.Transpose.ROTATE_90);mark.paste(strip,(w//2-15,95))
                cx=w//2
                if series==0:dr.polygon([(cx,268),(cx+9,280),(cx,292),(cx-9,280)],outline=255,width=2)
                elif series==1:dr.ellipse((cx-9,270,cx+9,288),outline=255,width=2)
                elif series==2:
                    for j in range(3):dr.arc((cx-10,267+j*6,cx+10,280+j*6),0,170,fill=255,width=2)
                else:
                    for j in range(4):dr.line((cx-10+j*5,286,cx-1+j*5,269),255,2)
                for j in range(series+1):dr.line((cx-(series*3)+j*6,313,cx-(series*3)+j*6,322),255,2)
                dr.line((6,h-18,w-7,h-18),255,2)
            else:
                dr.rectangle((12,12,w-13,h-13),outline=255,width=1)
                letters(dr,NAMES[series],24,34,4,3)
                dr.line((24,73,98,73),255,2)
                # Four small family emblems share typography but not a stock logo.
                for j in range(6):
                    if series==0: dr.arc((29+j*7,125+j*6,w-29-j*7,265-j*6),190,510,255,2)
                    elif series==1: dr.rectangle((32+j*7,120+j*8,w-34-j*7,270-j*8),outline=255,width=2)
                    elif series==2:
                        pts=[(x,round(155+j*15+14*math.sin((x-25)*.039+j*.23))) for x in range(25,w-25)]
                        dr.line(pts,255,2)
                    else:dr.line((33+j*17,252,73+j*17,128),255,3)
                letters(dr,["I","II","III","IV"][series],24,h-49,2,2);dr.line((22,h-23,w-25,h-23),255,1)
            tile.paste(tuple(map(int,ink)),(0,0,w,h),mark)
            f.paste((255,136 if series else 171,108 if series else 0),(0,0,w,h),mark)
        # Extend each isolated island 7 pixels; avoid neighboring colors in mips.
        for dest,im in ((cloth,tile),(finish,f)):
            dest[t-7:b+7,l-7:r+7]=np.pad(np.asarray(im),((7,7),(7,7),(0,0)),mode="edge")
    return cloth,finish
def build(root):
    root.mkdir(parents=True,exist_ok=True); pairs=[draw_tile(k) for k in range(4)]
    for i,name in enumerate(["bindings_color.jpg","bindings_orm.png"]):
        atlas=np.concatenate([np.concatenate([pairs[k][i] for k in row],axis=1) for row in ((0,1),(2,3))],axis=0)
        im=Image.fromarray(atlas)
        if i:im.resize((512,512),Image.Resampling.BOX).save(root/name,optimize=True)
        else:im.save(root/name,quality=94,subsampling=0,optimize=True)
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("--output",type=Path,default=ROOT);build(p.parse_args().output)
