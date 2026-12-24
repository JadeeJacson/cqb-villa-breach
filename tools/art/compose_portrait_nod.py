"""Lay out two unretouched fixed-camera renders of the actual native poses."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
folder, out = map(Path, sys.argv[1:])
font = Path(__file__).resolve().parents[2] / "fonts/NotoSansSC-Regular.ttf"
face = lambda n: ImageFont.truetype(str(font), n)
plate = Image.new("RGB", (972, 628), "#182225")
d = ImageDraw.Draw(plate)
d.text((20, 10), "人物小像　／　轻轻点头", font=face(30), fill="#e9ece6")
d.text((22, 58), "01    自然站姿", font=face(19), fill="#a7cec6")
d.text((493, 58), "02    低头示意 · 13°", font=face(19), fill="#a7cec6")
for x, name in [(20,"neutral"), (492,"low")]:
    with Image.open(folder/(name+".jpg")) as image:
        if image.size != (460,460):
            raise ValueError("expected the 460px fixed-camera render")
        plate.paste(image,(x,99))
d.text((20, 576), "实际展厅蒙皮 · 固定机位与灯光 · Blender Cycles CPU 审阅渲染，非游戏截图", font=face(17), fill="#bfcbc8")
plate.save(out, quality=92, optimize=True)
