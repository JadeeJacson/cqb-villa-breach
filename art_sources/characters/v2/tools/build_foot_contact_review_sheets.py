"""Chronological cropped review sheets from actual60Hz Godot master PNGs.
Every frame gets a SHA256 index; sheet samples15Hz and is not a video replacement.
"""
from PIL import Image,ImageDraw,ImageFont
import pathlib,json,hashlib,argparse
parser=argparse.ArgumentParser();parser.add_argument('--evidence',type=pathlib.Path,required=True);args=parser.parse_args()
root=args.evidence; font=ImageFont.load_default(size=14)
for view in ['body','feet']:
 frames=sorted((root/('motion-'+view)).glob('*.png'))
 assert len(frames)==481
 records=[]
 for f in frames:records.append({'frame':int(f.stem),'time_s':int(f.stem)/60,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()})
 (root/('motion-'+view+'-frames.json')).write_text(json.dumps({'fps':60,'cycles':2,'frames':records},indent=2)+'\n')
 for segment in range(4):
  sheet=Image.new('RGB',(1920,1072),(25,30,32));draw=ImageDraw.Draw(sheet)
  for j,frame in enumerate(range(segment*120,segment*120+121,4)):
   im=Image.open(frames[frame]);im=im.crop((490,160,800,755) if view=='body' else (410,330,940,735));im.thumbnail((238,238));x=(j%8)*240+(240-im.width)//2;y=(j//8)*268+24
   sheet.paste(im,(x,y));draw.text(((j%8)*240+5,(j//8)*268+3),f'{view} t={frame/60:.3f}s frame={frame}',font=font,fill='white')
  sheet.save(root/'views'/f'motion-{view}-{segment}.png')
print('MOTION_SHEETS_DONE 8 sheets;15Hz chronological inspection from uninterrupted60Hz recording')
