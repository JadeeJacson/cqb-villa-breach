from pathlib import Path
import argparse
from PIL import Image,ImageDraw,ImageFont
import numpy as np
from native_material_glb import MaterialGLB
P=Path(__file__).resolve().parents[2]
parser=argparse.ArgumentParser(description="Lay out the fixed-camera comparison and project its measured tip markers.")
parser.add_argument("poses",type=Path);parser.add_argument("renders",type=Path);parser.add_argument("output",type=Path)
args=parser.parse_args();F=args.renders
plate=Image.new('RGB',(1472,650),(24,35,32));d=ImageDraw.Draw(plate)
ivory=(242,241,222);green=(181,204,185);gold=(249,198,105);gray=(141,151,141)
def f(n,b=False):return ImageFont.truetype(str(P/'fonts'/('NotoSansSC-Bold.ttf' if b else 'NotoSansSC-Regular.ttf')),n)
def txt(x,y,s,n,c=ivory,b=False):d.text((x,y),s,font=f(n,b),fill=c,anchor='lm')
txt(28,43,'庭园里的风',38,b=True);txt(286,48,'别墅庭园   /   枝叶研究',21,gold)
txt(28,97,'树枝不摇，叶片沿自己的叶柄弯曲。三个时刻用同一机位；灰线是静止参考，金色短线指向同一片叶尖。',21,green)
im=Image.open(F/'tree.jpg').convert('RGB').resize((280,347),Image.Resampling.LANCZOS);plate.paste(im,(28,137))
txt(28,515,'庭园树 A',23,b=True);txt(28,550,'196 片，树干与花盆固定',16,green)
eye=np.array([-.95,-2.5,3.54]);target=np.array([-.397,-.678,1.815]);fw=(target-eye)/np.linalg.norm(target-eye);right=np.cross(fw,[0,0,1]);right/=np.linalg.norm(right);up=np.cross(right,fw)
for i,(key,title,time) in enumerate([('rest','静止','00  /  原姿态'),('gust-a','顺风','01  /  8.1 秒'),('gust-b','回摆','02  /  11.0 秒')]):
    x=329+i*374;y=137
    # Crop all three source photographs identically around the measured leaf.
    native=Image.open(F/(key+'.jpg')).convert('RGB')
    photo=native.crop((84,4,485,364)).resize((360,323),Image.Resampling.LANCZOS)
    plate.paste(photo,(x,y))
    tree=MaterialGLB(args.poses/(key+'.glb'));p=tree.attr('VL_VeinedLeafLight','POSITION')[143]*1.55
    p=p[[0,2,1]]*np.array([1,-1,1]);px=np.array([310,210])+np.array([np.dot(p-target,right),-np.dot(p-target,up)])*620/.54
    cx=round(x+(px[0]-84)*360/401);cy=round(y+(px[1]-4)*323/360)
    base_x=round(x+(297.1496879-84)*360/401)
    # No painted body/leaf: the two marks stay on the background below its actual tip.
    for seg in range(cy+23,cy+62,7):d.line((base_x,seg,base_x,seg+3),fill=gray,width=2)
    d.line((cx,cy+4,cx,cy+18),fill=gold,width=3)
    d.line((x,470,x+359,470),fill=(70,89,77),width=1)
    txt(x,513,title,22,b=True);txt(x,550,time,16,gold)
d.line((28,581,1444,581),fill=(75,92,82))
txt(28,616,'两棵真实庭园树 · 引擎导出姿态 · 固定 Blender CPU 摄影棚，不是实机截图。',18,green)
plate.save(args.output,quality=94,subsampling=0,optimize=True)
