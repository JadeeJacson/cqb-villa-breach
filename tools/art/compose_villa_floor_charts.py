"""Place four pairs of identical-camera actual slab renders, no texture edits."""
from pathlib import Path
import sys
from PIL import Image,ImageDraw,ImageFont
before,after,out=map(Path,sys.argv[1:])
root=Path(__file__).resolve().parents[2];font=root/"fonts/NotoSansSC-Regular.ttf"
title=ImageFont.truetype(str(font),31);caption=ImageFont.truetype(str(font),21)
tag=ImageFont.truetype(str(root/"fonts/BarlowCondensed-SemiBold.ttf"),25)
w,h=620,425
canvas=Image.new("RGB",(1300,2060),(24,30,33));draw=ImageDraw.Draw(canvas)
draw.text((26,12),"别墅地面 · 四处同材质拼接边界",font=title,fill=(238,240,236))
rows=[("oak","客厅 / 餐厅 · 橡木"),("entry","玄关 / 下层画廊 · 石砖"),("gallery","下层画廊 / 相邻空间 · 石砖"),("upper","楼上画廊 / 相邻空间 · 石砖")]
for x,folder,heading in [(26,before,"BEFORE / 修复前"),(654,after,"AFTER / 修复后")]:
    draw.text((x,59),heading,font=caption,fill=(170,215,204))
    for i,(name,label) in enumerate(rows):
        y=121+i*480
        draw.text((x,y-35),label,font=caption,fill=(224,226,220))
        im=Image.open(folder/(name+".jpg")).convert("RGB").resize((w,h),Image.Resampling.LANCZOS)
        canvas.paste(im,(x,y))
        # Mark the geometric joint only in the margin, never retouch images.
        mid=x+w//2;gold=(235,194,106)
        draw.polygon(((mid-8,y-10),(mid+8,y-10),(mid,y-1)),fill=gold)
        draw.polygon(((mid-8,y+h+10),(mid+8,y+h+10),(mid,y+h+1)),fill=gold)
draw.text((26,2026),"NATIVE GODOT GLB / CYCLES CPU / IDENTICAL CAMERA AND LIGHTS / MARKERS INDICATE THE REAL MESH JOINT",font=tag,fill=(167,203,194))
canvas.save(out,quality=91,optimize=True)
