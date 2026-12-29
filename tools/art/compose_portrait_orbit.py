"""Place the two native camera render pairs in one clearly labeled comparison."""
from pathlib import Path
import sys
from PIL import Image,ImageDraw,ImageFont
before,after,out=map(Path,sys.argv[1:])
root=Path(__file__).resolve().parents[2]
font=root/"fonts/NotoSansSC-Regular.ttf"
title=ImageFont.truetype(str(font),31)
caption=ImageFont.truetype(str(font),21)
note=ImageFont.truetype(str(root/"fonts/BarlowCondensed-SemiBold.ttf"),25)
canvas=Image.new("RGB",(1460,1020),(23,30,34))
draw=ImageDraw.Draw(canvas)
draw.text((28,14),"360° 人物小像 · 背景不再挡住角色",font=title,fill=(238,240,236))
for x,folder,head in [(28,before,"BEFORE   /   修复前"),(744,after,"AFTER   /   修复后")]:
    draw.text((x,63),head,font=caption,fill=(164,210,198))
    for y,name,cap in [(102,"rear","背面 · 7 m · 实际查看器上限"),(548,"front","默认全身机位 · 原生相机不变")]:
        with Image.open(folder/(name+".jpg")) as im:
            im=im.convert("RGB")
            im.thumbnail((688,387),Image.Resampling.LANCZOS)
            canvas.paste(im,(x,y))
        draw.text((x,y+395),cap,font=caption,fill=(222,225,224))
draw.text((28,990),"NATIVE GLB / CYCLES CPU / MATCHED CAMERAS, LIGHTS AND REVIEW EXPOSURE (+1.5 EV)",font=note,fill=(167,204,195))
canvas.save(out,quality=93,optimize=True)
