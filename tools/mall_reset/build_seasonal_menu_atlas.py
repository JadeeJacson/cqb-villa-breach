"""Build the original four-season café cards using the game's bundled typefaces (Pillow)."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/environment/mall_reset/cafe/seasonal_menu_atlas.png"
W, H = 384, 512
CREAM, INK = "#F3ECDD", "#263C35"
MENU = [
    ("B1", "冬", "WINTER", "#334E72", "#C4D4DE", "黑糖焙茶", "ROASTED TEA", "24", "热可可", "DARK COCOA", "26"),
    ("1F", "春", "SPRING", "#496E56", "#C7D8AF", "茉莉拿铁", "JASMINE LATTE", "26", "青梅苏打", "PLUM SODA", "22"),
    ("2F", "夏", "SUMMER", "#B9573E", "#F1C47A", "柚子冷萃", "CITRUS BREW", "28", "桃子冰茶", "PEACH ICED TEA", "24"),
    ("3F", "秋", "AUTUMN", "#805037", "#D8B277", "桂花拿铁", "OSMANTHUS LATTE", "26", "栗子奶茶", "CHESTNUT MILK TEA", "25"),
]

def font(size, family):
    file = {"wide":"NotoSansSC-Regular.ttf","bold":"NotoSansSC-Bold.ttf","cond":"BarlowCondensed-SemiBold.ttf"}[family]
    return ImageFont.truetype(str(ROOT / "fonts" / file), size)

def make(i, item):
    floor, han, season, accent, pale, a, ae, ap, b, be, bp = item
    im = Image.new("RGB",(W,H),CREAM); draw=ImageDraw.Draw(im)
    def t(pos,text,size,face="wide",colour=INK,anchor="lt"):
        draw.text(pos,text,font=font(size,face),fill=colour,anchor=anchor)
    # The quiet top margin is genuinely hidden by the modeled metal clip.
    draw.line((23,37,W-23,37),fill=INK,width=2)
    t((24,51),"四 时 小 馆",29,"bold"); t((W-25,54),floor+"  /  04",23,"cond",accent,"rt")
    t((26,91),"FOUR SEASONS  /  COFFEE COUNTER",16,"cond")
    draw.rectangle((23,124,W-24,288),fill=accent)
    # Original flat-print seasonal motifs: concentric tea rings, sprouting leaves, citrus, falling leaf.
    if i == 0:
        for r in [48,38,28,18]:
            draw.ellipse((288-r,205-r*.64,288+r,205+r*.64),outline=pale,width=4)
        draw.arc((267,142,307,179),90,255,fill=pale,width=3)
    elif i == 1:
        draw.line((248,265,318,164),fill=pale,width=5)
        for x,y in [(271,230),(288,207),(301,189)]:
            draw.ellipse((x-23,y-23,x+1,y-1),fill=pale)
            draw.ellipse((x+3,y-1,x+28,y+16),fill=pale)
    elif i == 2:
        draw.ellipse((241,154,338,251),fill=pale)
        draw.ellipse((250,163,329,242),outline=accent,width=3)
        for x,y in [(252,202),(261,176),(289,163),(315,175),(328,202),(316,228),(290,241),(263,230)]:
            draw.line((290,202,x,y),fill=accent,width=3)
    else:
        draw.polygon([(251,246),(260,194),(284,164),(326,153),(316,197),(288,231)],fill=pale)
        draw.line((248,253,315,169),fill=accent,width=3)
        for x,y in [(267,227),(280,211),(294,195)]:draw.line((x,y,x+18,y-2),fill=accent,width=2)
    t((40,143),han,80,"bold",CREAM);t((42,242),season+"  BLEND",24,"cond",CREAM)
    t((24,307),"本 季 饮 品",17,"bold",accent);t((W-24,307),"SEASONAL MENU",16,"cond",accent,"rt")
    draw.line((24,335,W-24,335),fill=accent,width=2)
    for y,cn,en,price in [(351,a,ae,ap),(412,b,be,bp)]:
        t((25,y),cn,27,"bold");t((25,y+31),en,14,"cond");t((W-25,y+2),price,30,"cond",INK,"rt")
    draw.line((24,470,W-24,470),fill=INK,width=2)
    t((25,481),"每日现做",13,"wide"); t((W-25,482),"PRINT No. 0"+str(i+1),14,"cond",INK,"rt")
    return im

def main():
    out = Image.new("RGB",(W*2,H*2),CREAM)
    for i,item in enumerate(MENU):out.paste(make(i,item),((i%2)*W,(i//2)*H))
    OUT.parent.mkdir(parents=True,exist_ok=True); out.save(OUT,optimize=True)

if __name__ == "__main__": main()
