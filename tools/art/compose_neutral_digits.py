"""Lay out matched real resting-hand photographs and unchanged open gesture."""
from pathlib import Path
import sys
from PIL import Image,ImageDraw,ImageFont
before,after,out=map(Path,sys.argv[1:])
root=Path(__file__).resolve().parents[2];font=root/"fonts/NotoSansSC-Regular.ttf"
title=ImageFont.truetype(str(font),31);caption=ImageFont.truetype(str(font),21)
note=ImageFont.truetype(str(root/"fonts/BarlowCondensed-SemiBold.ttf"),25)
page=Image.new("RGB",(1328,1655),(23,30,34));p=ImageDraw.Draw(page)
p.text((24,14),"人物自然站姿 · 放松手指",font=title,fill=(238,239,235))
for x,d,tag in [(24,before,"BEFORE / 原有站姿"),(675,after,"AFTER / 自然垂手")]:
    p.text((x,59),tag,font=caption,fill=(165,211,202))
    for i,(stem,label) in enumerate([("outer","静止 · 外侧"),("side","静止 · 侧面"),("hello","问候 · 摊开手掌保持原动作")]):
        y=112+502*i
        p.text((x,y-29),label,font=caption,fill=(220,224,221))
        with Image.open(d/(stem+".jpg")) as im:
            im=im.convert("RGB");im.thumbnail((628,455),Image.Resampling.LANCZOS)
            page.paste(im,(x+(628-im.width)//2,y))
p.text((24,1617),"NATIVE SKINNED GODOT GLB / CYCLES CPU / SAME CAMERA & LIGHTS / UNARMED ART STUDY",font=note,fill=(166,204,195))
page.save(out,quality=92,optimize=True)
