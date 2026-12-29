"""Compose matched native photographs; captions only, no rendering retouch."""
from pathlib import Path
import sys
from PIL import Image,ImageDraw,ImageFont
before,after,out=map(Path,sys.argv[1:])
root=Path(__file__).resolve().parents[2]
font=root/"fonts/NotoSansSC-Regular.ttf"
title=ImageFont.truetype(str(font),33);caption=ImageFont.truetype(str(font),22)
small=ImageFont.truetype(str(font),18)
w,h=660,530
canvas=Image.new("RGB",(1380,1845),(26,32,35));draw=ImageDraw.Draw(canvas)
draw.text((24,13),"别墅餐椅 · 弯木靠背的真实纹理坐标",font=title,fill=(237,239,233))
for x,folder,heading in [(24,before,"修复前  /  BEFORE"),(696,after,"修复后  /  AFTER")]:
    draw.text((x,60),heading,font=caption,fill=(177,219,203))
    for i,(name,label) in enumerate([
        ("walnut","正式胡桃木纹理 · 近景"),
        ("rim","格纹诊断 · 弧面完整采样"),
        ("edge","格纹诊断 · 窄边和倒角"),
    ]):
        y=125+i*560
        draw.text((x,y-31),label,font=caption,fill=(224,226,220))
        im=Image.open(folder/(name+".jpg")).convert("RGB").resize((w,h),Image.Resampling.LANCZOS)
        canvas.paste(im,(x,y))
draw.text((24,1794),"原生 Godot GLB / Blender Cycles CPU / 相同机位与照明；格纹仅供离线诊断，非游戏材质。",font=small,fill=(174,210,198))
draw.text((24,1818),"每把椅背：116 个退化 UV 面 → 0；336 个低密度面 → 0。原有形状、胡桃木纹理与摆放不变。",font=small,fill=(174,210,198))
canvas.save(out,quality=89,optimize=True)
