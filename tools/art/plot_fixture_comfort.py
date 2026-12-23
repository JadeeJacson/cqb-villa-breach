"""Make a static comparison of normalized Light3D output; no flashing media."""
import argparse,json
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont

def plot(src,dest):
    data=json.loads(src.read_bytes())
    canvas=Image.new("RGB",(1000,620),"#17212a"); d=ImageDraw.Draw(canvas)
    def font(size):
        try:return ImageFont.truetype("DejaVuSans.ttf",size)
        except OSError:return ImageFont.load_default()
    d.text((40,23),"STEADY FIXTURES",fill="#e8e5dc",font=font(29))
    d.text((40,62),"Native Godot Light3D energy / rated energy. Static sampled traces.",fill="#c4cbbf",font=font(17))
    for i,(prefix,title,rate,count) in enumerate([("tube","Fluorescent tube  /  cold power-on",120,72),
                                                  ("faulty","Decorative faulty lamp  /  switch from a dark interval",30,210)]):
        top=114+242*i;left=86;right=941;bottom=top+147
        d.text((40,top-9),title,fill="#ece5d8",font=font(19));y0=top+34
        for frac in (0,.5,1):
            y=bottom-frac*(bottom-y0)
            d.line((left,y,right,y),fill="#405360",width=1)
            d.text((41,y-8),f"{frac:g}",fill="#afbcc1",font=font(14))
        for a in (0,.25,.5,.75,1):
            x=left+a*(right-left)
            d.line((x,y0,x,bottom),fill="#364753",width=1)
            d.text((x-9,bottom+8),f"{a*count/rate:g}s",fill="#abb7ba",font=font(13))
        for suffix,color in (("standard","#ed9d6d"),("steady","#77d6bb")):
            seq=data[prefix+"_"+suffix]
            assert len(seq)==count and all(0<=q<=1.001 for q in seq)
            pts=[(left+(j+1)/count*(right-left),bottom-q*(bottom-y0)) for j,q in enumerate(seq)]
            d.line(pts,fill=color,width=3)
        d.line((left,top+195,left+31,top+195),fill="#ed9d6d",width=3)
        d.text((left+40,top+184),"Standard",fill="#edc5ae",font=font(16))
        d.line((left+151,top+195,left+182,top+195),fill="#77d6bb",width=3)
        d.text((left+191,top+184),"Steady",fill="#b0e0d2",font=font(16))
    d.text((40,586),"Fixture intensity, not display luminance or a whole-game flash measurement.",fill="#a6b6be",font=font(15))
    canvas.save(dest,optimize=True)
if __name__=="__main__":
    a=argparse.ArgumentParser(description=__doc__);a.add_argument("traces",type=Path);a.add_argument("output",type=Path)
    opts=a.parse_args();plot(opts.traces,opts.output)
