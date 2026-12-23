"""Build a labelled review plate, NOT a screenshot, from the native layout and CPU figure."""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

def main():
    p = argparse.ArgumentParser()
    p.add_argument("proof", type=Path)
    p.add_argument("output", type=Path)
    a = p.parse_args()
    controls = json.loads((a.proof / "ui.json").read_bytes())["greeting"]["controls"]
    photo = Image.open(a.proof / "figure.jpg").convert("RGB")
    if photo.size != (1280, 720):
        raise ValueError("use the native 1280 × 720 review camera")
    fonts = Path(__file__).resolve().parents[2] / "fonts"
    def font(size, bold=False):
        return ImageFont.truetype(str(fonts / ("NotoSansSC-Bold.ttf" if bold else "NotoSansSC-Regular.ttf")), size)
    graphic = Image.new("RGBA", photo.size)
    d = ImageDraw.Draw(graphic)
    for panel in ("Guide", "Navigation"):
        x,y,w,h = controls[panel]["rect"]
        d.rounded_rectangle((x,y,x+w,y+h), radius=2, fill=(15,18,20,240), outline=(96,105,102,255))
    for name, node in controls.items():
        if "text" not in node:
            continue
        x,y,w,h = node["rect"]
        is_button = node["type"] == "Button"
        if is_button:
            d.rounded_rectangle((x,y,x+w,y+h), radius=2, fill=(32,38,45,250), outline=(78,83,86))
        color = (235,230,221)
        if name in ("Intro","CameraGuide"): color = (169,180,188)
        if name in ("Edition","GalleryStatus"): color = (218,194,139)
        d.text((x+(12 if is_button else 0),y+h/2),node["text"],anchor="lm",
               font=font(node["font_px"], name=="ExhibitTitle"),fill=color)
    figure = Image.alpha_composite(photo.convert("RGBA"),graphic).convert("RGB")
    plate = Image.new("RGB",(1328,890),(16,21,25))
    d = ImageDraw.Draw(plate)
    d.text((24,34),"人物小像",font=font(30,True),anchor="lm",fill=(238,234,224))
    d.text((171,37),"肖像展厅导览   /   FIGURE STUDIES  01",font=font(17),anchor="lm",fill=(211,188,136))
    d.text((1304,37),"原生机位与控件布局 · CPU 复刻，非游戏截图",font=font(17),anchor="rm",fill=(182,192,193))
    plate.paste(figure,(24,70))
    d.line((24,791,1304,791),fill=(108,100,76))
    d.text((24,830),"主菜单  →  内容与实验室  →  人物  →  人物小像",font=font(22,True),anchor="lm",fill=(233,230,220))
    d.text((24,863),"H 挥手问好    /    F 拉近镜头    /    V 眨眼    /    M 微笑",font=font(16),anchor="lm",fill=(178,190,195))
    d.text((1304,848),"模型、动作、相机位置取自 Godot；灯光与界面为导览复刻。",font=font(15),anchor="rm",fill=(156,169,174))
    a.output.parent.mkdir(parents=True,exist_ok=True)
    plate.save(a.output,quality=92,optimize=True,subsampling=0)

if __name__ == "__main__":
    main()
