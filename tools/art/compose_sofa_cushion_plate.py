"""Make the sofa proof page from actual fixed photographs and measured center sections."""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from native_material_glb import MaterialGLB
ROOT=Path(__file__).resolve().parents[2]
a=argparse.ArgumentParser(description=__doc__)
for arg in ['old_photos','new_photos','old_glb','new_glb','output']:a.add_argument(arg,type=Path)
args=a.parse_args();W,H=1440,780
paper=(246,241,227);ink=(39,48,41);dim=(81,97,84);accent=(130,78,48)
im=Image.new('RGB',(W,H),paper);draw=ImageDraw.Draw(im)
def label(x,y,t,s=18,col=ink,bold=False):
    font=ImageFont.truetype(str(ROOT/'fonts'/('NotoSansSC-Bold.ttf' if bold else 'NotoSansSC-Regular.ttf')),s)
    draw.text((x,y),t,font=font,fill=col,anchor='lm')
label(28,40,'两只亚麻抱枕',38,bold=True);label(330,45,'别墅客厅  /  软装研究',20,accent)
label(28,88,'同一张沙发、同一机位。原先的圆角厚板，换成有腹部、细边与独立织纹的软垫。',21,dim)
for i,(folder,glb,m,title,sub) in enumerate([(args.old_photos,args.old_glb,'VL_FabricOlive','之前','同一张平面跨过整个枕面'),(args.new_photos,args.new_glb,'VL_FernLinen','之后','叶纹与菱纹，包边之间鼓起')]):
    x=28+700*i
    wide=Image.open(folder/'sofa.jpg').convert('RGB').resize((681,340),Image.Resampling.LANCZOS);im.paste(wide,(x,116))
    detail=Image.open(folder/'cushion.jpg').convert('RGB').resize((278,229),Image.Resampling.LANCZOS);im.paste(detail,(x,474))
    label(x+299,492,title,22,bold=True);label(x+299,528,sub,17,dim)
    label(x+299,564,'实测：沿枕心剖面',15,accent)
    # Compute an actual x=0 slice of the engine-exported local surface.
    # Local Y runs horizontally and Z vertically; same physical scale in both charts.
    model=MaterialGLB(glb);p=model.attr(m,'POSITION');ix=model.arr(model.parts[m]['indices']).reshape(-1,3);origin=(x+485,637);scale=720
    def xy(q):return (round(origin[0]+scale*q[1]),round(origin[1]-scale*q[2]))
    draw.line((x+305,origin[1],x+660,origin[1]),fill=(199,195,179),width=1)
    for tri in p[ix]:
        pts=[]
        for aa,bb in zip(tri,np.roll(tri,-1,axis=0)):
            if abs(aa[0])<1e-8:pts.append(aa)
            if aa[0]*bb[0]<0:pts.append(aa-aa[0]*(bb-aa)/(bb[0]-aa[0]))
        if len(pts)>=2:
            far=max(((np.linalg.norm(v-w),v,w) for ii,v in enumerate(pts) for w in pts[ii+1:]),key=lambda k:k[0])
            if far[0]>1e-8:draw.line((xy(far[1]),xy(far[2])),fill=accent if i else dim,width=3)
draw.line((28,720,1412,720),fill=(180,181,161))
label(28,752,'实际 Godot 导出 / 固定 Blender Cycles CPU 摄影棚；不是游戏截图。剖面来自同一导出网格，不是手绘示意。',17,dim)
im.save(args.output,quality=94,subsampling=0,optimize=True)
