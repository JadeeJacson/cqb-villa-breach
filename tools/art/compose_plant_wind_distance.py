"""Native broadleaf review crops plus honest isolated callback measurements."""
from pathlib import Path
import sys,re
from PIL import Image,ImageDraw,ImageFont
folder,bench,out=map(Path,sys.argv[1:])
root=Path(__file__).resolve().parents[2];font=root/"fonts/NotoSansSC-Regular.ttf"
def f(n):return ImageFont.truetype(str(font),n)
log=bench.read_text()
near=int(re.search(r"near_median=(\d+)",log).group(1))/1000
far=int(re.search(r"far_median=(\d+)",log).group(1))/1000
page=Image.new("RGB",(1240,810),(23,30,34));d=ImageDraw.Draw(page)
d.text((25,13),"五种装饰盆栽 · 远处停止逐叶更新",font=f(31),fill=(237,241,236))
for i,(key,label,sub) in enumerate([("near","3 m · 原近处效果","最大叶片位移 5.37mm"),("half","11 m · 摆幅一半","最大叶片位移 2.69mm"),("far","14 m+ · 原始叶姿","最大叶片位移 0mm")]):
    x=25+i*402;d.text((x,64),label,font=f(20),fill=(166,205,197))
    im=Image.open(folder/(key+".jpg")).convert("RGB");im.thumbnail((374,405),Image.Resampling.LANCZOS);page.paste(im,(x+(374-im.width)//2,100))
    d.text((x+5,515),sub,font=f(18),fill=(221,227,220))
d.text((25,569),"实际 CPU 回调 · 每组 2,500 次 / 5 株 / 56 片叶",font=f(23),fill=(232,235,228))
for i,(label,v,col) in enumerate([("近处有效风摆",near,(223,188,103)),("远处回到原姿态",far,(112,190,185))]):
    y=621+i*57;d.text((25,y),label,font=f(20),fill=(224,228,221))
    d.rectangle((227,y+3,227+v/near*760,y+28),fill=col)
    d.text((237+v/near*760,y),f"{v:.3f} ms",font=f(20),fill=col)
d.text((25,770),"同一固定审阅机位的真实 GLB · Linux headless 七次中位数 · 非 GPU/FPS 或整关耗时",font=f(17),fill=(170,201,195))
page.save(out,quality=91,optimize=True)
