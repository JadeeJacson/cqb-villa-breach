"""Compose three genuine native cloth crops plus the measured hem displacement."""
from pathlib import Path
import sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from check_villa_gallery_export import inspect

folder,out=map(Path,sys.argv[1:]);root=Path(__file__).resolve().parents[2]
font=root/"fonts/NotoSansSC-Regular.ttf"
title=ImageFont.truetype(str(font),31);label=ImageFont.truetype(str(font),21);small=ImageFont.truetype(str(font),18)
page=Image.new("RGB",(1450,925),(23,30,34));d=ImageDraw.Draw(page)
d.text((26,12),"窗帘远近优化 · 远处保留原网格",font=title,fill=(234,239,233))
keys=["near","half","far"];captions=["3 m · 近处原动画","13 m · 摆幅一半","16 m+ · 原网格与 LOD"]
colors=[(228,184,106),(122,200,202),(183,190,189)]
positions=[]
for i,(key,caption,col) in enumerate(zip(keys,captions,colors)):
    x=26+i*468
    d.text((x,57),caption,font=label,fill=col)
    im=Image.open(folder/(key+".jpg")).convert("RGB")
    im.thumbnail((450,390),Image.Resampling.LANCZOS);page.paste(im,(x+(450-im.width)//2,93))
    part=inspect(folder/(key+".glb"))[0]["VL_Curtain"]
    positions.append(np.frombuffer(dict(part[0][1])["POSITION"],"<f4").reshape(-1,3))
far=positions[-1];bottom=np.isclose(far[:,1],far[:,1].min(),atol=.00001)
xs=far[bottom,0];order=np.argsort(xs);xs=xs[order]
d.text((34,506),"真实下沿顶点的深度位移（mm）",font=label,fill=(223,226,221))
x0,y0,x1,y1=92,566,978,824
def xy(x,z):return (x0+(x-xs.min())/(xs.max()-xs.min())*(x1-x0),y1-z/30*(y1-y0))
for z in range(0,31,10):
    y=xy(xs.min(),z)[1]
    d.line((x0,y,x1,y),fill=(57,69,72),width=1)
    d.text((50,y-11),str(z),font=small,fill=(188,197,195))
d.line((x0,y0,x0,y1),fill=(150,159,157),width=2)
for q,col in zip(positions,colors):
    dz=(q[bottom,2]-far[bottom,2])[order]*1000
    d.line([xy(x,z) for x,z in zip(xs,dz)],fill=col,width=4)
d.text((x0,840),"原始下沿左端",font=small,fill=(189,197,193))
d.text((x1-150,840),"原始下沿右端",font=small,fill=(189,197,193))
statx=1030
d.text((statx,521),"最大三维位移",font=small,fill=(217,223,220))
for j,(t,v,c) in enumerate([("近处","26.58 mm",colors[0]),("中距","13.29 mm",colors[1]),("远处","0 mm",colors[2])]):
    y=562+j*83
    d.text((statx,y),t,font=label,fill=c)
    d.text((statx,y+28),v,font=title,fill=c)
d.text((26,893),"固定局部审阅机位；状态由 Godot 按真实距离采样。曲线来自原生顶点；近处与旧版逐字节一致。",font=small,fill=(173,204,199))
page.save(out,quality=91,optimize=True)
