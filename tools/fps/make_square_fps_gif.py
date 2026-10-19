#!/usr/bin/env python3
"""Encode actual render frames; reserve sampled reticle colours in GIF palette.
No frame painting/interpolation. A generic palette can erase a 2-pixel red reticle.
Requires ffmpeg, Pillow, numpy. Input: 360 actual PNGs at30fps. Output:12s/20fps GIF.
"""
import argparse,pathlib,subprocess,json,hashlib
from PIL import Image
import numpy as np
p=argparse.ArgumentParser(description=__doc__);p.add_argument('frames',type=pathlib.Path);p.add_argument('output',type=pathlib.Path);a=p.parse_args();a.output.parent.mkdir(parents=True,exist_ok=True);palette=a.output.with_suffix('.palette.png')
subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-framerate','30','-i',str(a.frames/'frame-%04d.png'),'-vf','fps=20,palettegen=max_colors=256:stats_mode=full','-frames:v','1',str(palette)],check=True)
pal=Image.open(palette).convert('RGBA');source=Image.open(a.frames/'frame-0050.png').convert('RGB');sampled=[]
for i,xy in enumerate([(639,359),(638,359),(640,358)]):
 rgb=source.getpixel(xy);sampled.append(rgb);pal.putpixel(((250+i)%16,(250+i)//16),rgb+(255,))
pal.save(palette)
subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-framerate','30','-i',str(a.frames/'frame-%04d.png'),'-i',str(palette),'-filter_complex','[0:v]fps=20[v];[v][1:v]paletteuse=dither=sierra2_4a:diff_mode=rectangle','-loop','0',str(a.output)],check=True)
im=Image.open(a.output);duration=0;records=[]
for i in range(im.n_frames):
 im.seek(i);duration+=im.info.get('duration',0)
 if i in [30,40,90,150,160,210]:
  q=np.asarray(im.convert('RGB'),dtype=float)[345:375,625:655];m=(q[:,:,0]>170)&(q[:,:,0]>q[:,:,1]*1.6)&(q[:,:,0]>q[:,:,2]*1.6);records.append({'gif_frame':i,'red_pixels':int(m.sum())});assert m.any(),'GIF lost reticle colour'
assert duration==12000 and im.size==(1280,720)
report={'scope':'palette-only colour preservation sampled from actual reticle pixels; no source frame modification','size':im.size,'frames':im.n_frames,'duration_ms':duration,'sampled_colours':sampled,'spot_checks':records,'gif_sha256':hashlib.sha256(a.output.read_bytes()).hexdigest(),'bytes':a.output.stat().st_size};a.output.with_suffix('.json').write_text(json.dumps(report,indent=2));print(json.dumps(report))
