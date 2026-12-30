"""Compose two pairs of unretouched renders (identical camera by row)."""
from pathlib import Path
import sys
from PIL import Image, ImageDraw, ImageFont

before,after,out=map(Path,sys.argv[1:])
root=Path(__file__).resolve().parents[2]
font=root/"fonts/NotoSansSC-Regular.ttf"
title=ImageFont.truetype(str(font),34)
body=ImageFont.truetype(str(font),21)
face=ImageFont.truetype(str(root/"fonts/BarlowCondensed-SemiBold.ttf"),26)
page=Image.new("RGB",(1440,1064),(25,32,36))
pen=ImageDraw.Draw(page)
pen.text((28,16),"TIDE VESSEL  /  别墅画廊 · 潮碗",fill=(227,229,219),font=title)
for x,d,heading in [(28,before,"BEFORE   /   原素白盘口"),(732,after,"AFTER   /   青釉潮碗")]:
    pen.text((x,70),heading,font=body,fill=(176,204,204))
    for y,name,w in [(109,"console",680),(525,"detail",680)]:
        with Image.open(d/(name+".jpg")) as im:
            img=im.convert("RGB")
            img.thumbnail((w,490),Image.Resampling.LANCZOS)
            page.paste(img,(x,y))
pen.text((28,1021),"NATIVE GODOT GLB / CYCLES CPU / SAME CAMERA & LIGHTS",font=face,fill=(176,204,204))
page.save(out,quality=91,optimize=True)
