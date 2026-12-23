"""Native camera photographs and schematic from actual Godot control rectangles."""
from pathlib import Path
import sys,json
from PIL import Image,ImageDraw,ImageFont
before,after,out=map(Path,sys.argv[1:])
root=Path(__file__).resolve().parents[2];font=root/"fonts/NotoSansSC-Regular.ttf"
def face(n):return ImageFont.truetype(str(font),n)
page=Image.new("RGB",(1380,1040),(23,30,34));d=ImageDraw.Draw(page)
d.text((24,14),"人物小像 · 不用鼠标也能观察不同高度",font=face(31),fill=(233,239,234))
for x,folder,label in [(24,before,"修复前 · 按 W 仍停在 14°"),(700,after,"修复后 · 四次 W 抬高到 34°")]:
    d.text((x,63),label,font=face(21),fill=(167,207,198))
    im=Image.open(folder/"rear.jpg").convert("RGB");im.thumbnail((650,374),Image.Resampling.LANCZOS)
    page.paste(im,(x,100))
d.text((24,484),"同一人物与灯光的原生镜头渲染 · 控制面板下图按实际控件坐标复绘，非游戏截图",font=face(18),fill=(188,204,200))
status=json.loads((after/"orbit.json").read_text());px,py,pw,ph=status["panel"]
origin=(35,564);S=1.9
def rect(r):
    x,y,w,h=r
    return (origin[0]+S*(x-px),origin[1]+S*(y-py),origin[0]+S*(x+w-px),origin[1]+S*(y+h-py))
d.rounded_rectangle(rect(status["panel"]),radius=8,fill=(13,18,20),outline=(105,117,114),width=4)
d.text((origin[0]+23,origin[1]+19),"观察机位",font=face(32),fill=(226,231,228))
xs,ys,_,_=rect(status["status_rect"])
d.text((xs,ys+5),status["status"],font=face(26),fill=(226,193,117))
for key,item in status["buttons"].items():
    r=rect(item["rect"])
    d.rounded_rectangle(r,radius=5,fill=(29,40,47),outline=(235,192,95) if key=="OrbitUp" else (98,111,114),width=4 if key=="OrbitUp" else 2)
    d.text(((r[0]+r[2])/2,(r[1]+r[3])/2),item["text"],font=face(round(item["font"]*S)),anchor="mm",fill=(237,238,229))
x=550
d.text((x,567),"六个真正可聚焦的相机按钮",font=face(30),fill=(233,239,233))
for i,(k,desc) in enumerate([("A / D","转动方位"),("W / S","调整俯仰高度"),("±","靠近、远离"),("Tab / Enter","焦点与执行按钮"),("R","当前机位复位")]):
    y=627+i*66
    d.text((x,y),k,font=face(24),fill=(233,195,111))
    d.text((x+220,y),desc,font=face(23),fill=(220,226,221))
d.text((24,1000),"原生 GLB + Cycles CPU (统一 +1.5 EV 审阅曝光) · 角色姿态与三灯相同 · 不进入玩法",font=face(18),fill=(166,205,194))
page.save(out,quality=92,optimize=True)
