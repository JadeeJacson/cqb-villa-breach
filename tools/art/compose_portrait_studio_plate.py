"""Compose the same camera three times, with descriptive light/ambient swatches."""
import argparse
import json
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[2]
p=argparse.ArgumentParser(description=__doc__);p.add_argument('studio_json',type=Path);p.add_argument('photos',type=Path);p.add_argument('output',type=Path);a=p.parse_args()
modes=json.loads(a.studio_json.read_text())['modes']
plate=Image.new('RGB',(1472,555),(24,30,33));d=ImageDraw.Draw(plate)
main=(238,234,218);secondary=(177,195,195);gold=(222,184,125)
def txt(x,y,word,size=17,color=main,b=False):
    f=ImageFont.truetype(str(ROOT/'fonts'/('NotoSansSC-Bold.ttf' if b else 'NotoSansSC-Regular.ttf')),size)
    d.text((x,y),word,font=f,fill=color,anchor='lm')
txt(28,41,'换一盏光，看同一张脸',37,b=True);txt(480,47,'人物小像   /   摄影棚',21,gold)
txt(28,91,'近看面部按 F，切换灯光按 L。姿态与机位不变；下方色样是实际主光、补光、轮廓光的设定色。',20,secondary)
for i,(key,title,info) in enumerate([('original','01　原始柔光','原来的暖主光与冷色补光'),('window','02　北窗冷光','偏冷主光，抬起环境补光'),('side','03　暖侧光','暖光从侧面掠过鼻梁和面颊')]):
    x=28+i*478;pic=Image.open(a.photos/(key+'.jpg')).convert('RGB')
    plate.paste(pic.resize((459,258),Image.Resampling.LANCZOS),(x,130));txt(x,416,title,22,b=True);txt(x,450,info,16,secondary)
    for n,lamp in enumerate(modes[i]['lights']):
        col=tuple(round(255*c) for c in lamp['color'])
        d.rectangle((x+n*46,475,x+n*46+38,482),fill=col)
d.line((28,505,1443,505),fill=(72,86,87))
txt(28,530,'真实展厅人物、镜头、三盏原灯和背景；Blender Cycles CPU 对照，不是 Godot 实机截图。',16,secondary)
plate.save(a.output,quality=94,subsampling=0,optimize=True)
