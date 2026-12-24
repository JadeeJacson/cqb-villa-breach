"""Combine matched native furniture photographs with captions, no pixel retouch."""
from pathlib import Path
import sys
from PIL import Image,ImageDraw,ImageFont
before,after,out=map(Path,sys.argv[1:])
out.mkdir(parents=True,exist_ok=True)
root=Path(__file__).resolve().parents[2]
font=root/"fonts/NotoSansSC-Regular.ttf"
title=ImageFont.truetype(str(font),33);caption=ImageFont.truetype(str(font),21);small=ImageFont.truetype(str(font),18)
w,h=640,524
rows=[("armchair","扶手椅 · 木腿、扶手支柱"),("dining_chair","餐椅 · 木腿、靠背支撑")]
for kind,head,filename,footer in [
    ("walnut","别墅家具 · 正式胡桃木纹理","villa-wood-rods-preview.jpg","原生 Godot GLB / Blender Cycles CPU / 相同机位与照明；原纹理、形状和材质不变。"),
    ("grid","别墅家具 · 真实比例 UV 格纹诊断","villa-wood-rods-grid.jpg","原生 Godot GLB / Blender Cycles CPU / 离线诊断格纹，非游戏材质。"),
]:
    canvas=Image.new("RGB",(1340,1275),(26,32,35));draw=ImageDraw.Draw(canvas)
    draw.text((22,12),head,font=title,fill=(237,239,233))
    for x,folder,label in [(22,before,"修复前  /  BEFORE"),(678,after,"修复后  /  AFTER")]:
        draw.text((x,59),label,font=caption,fill=(178,220,204))
        for i,(name,subtitle) in enumerate(rows):
            y=122+i*554
            draw.text((x,y-31),subtitle,font=caption,fill=(224,226,220))
            im=Image.open(folder/(name+"-"+kind+".jpg")).convert("RGB").resize((w,h),Image.Resampling.LANCZOS)
            canvas.paste(im,(x,y))
    draw.text((22,1215),footer,font=small,fill=(174,210,198))
    draw.text((22,1237),"2 个家具原型、12 个圆杆、688 面；所有原木杆 UV 尺度恢复，无新增顶点、网格及贴图。",font=small,fill=(174,210,198))
    canvas.save(out/filename,quality=88,optimize=True)
