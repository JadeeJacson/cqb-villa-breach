#!/usr/bin/env python3
"""Real Godot stair-arm closeups. Optional explicitly-labelled x-ray diagnostics."""
from pathlib import Path
import argparse,os,subprocess
p=argparse.ArgumentParser();p.add_argument('--godot',default=os.environ.get('GODOT','godot'));p.add_argument('--project',type=Path,default=Path(__file__).resolve().parents[2]);p.add_argument('--out',type=Path,required=True);p.add_argument('--diagnostic',action='store_true');p.add_argument('--baseline',action='store_true');a=p.parse_args();a.out.mkdir(parents=True,exist_ok=True);frames=a.out/'frames'
if frames.exists() and any(frames.iterdir()):raise SystemExit('Use a fresh capture directory.')
env=os.environ|{'RAGDOLL_CAPTURE_DIR':str(frames.resolve()),'RAGDOLL_ARM_DIAGNOSTIC':str(int(a.diagnostic)),'RAGDOLL_GEAR_BASELINE':str(int(a.baseline)),'GODOT_SILENCE_ROOT_WARNING':'1'}
with (a.out/'render.log').open('w') as f:subprocess.run([a.godot,'--path',str(a.project.resolve()),'--resolution','960x640','--fixed-fps','60','--disable-render-loop','--audio-driver','Dummy','res://scenes/labs/character_death_stair_arm_showcase.tscn'],env=env,stdout=f,stderr=subprocess.STDOUT,timeout=420,check=True)
text=(a.out/'render.log').read_text(encoding="utf-8")
if 'SCRIPT ERROR:' in text or '\nERROR:' in text:raise SystemExit('Runtime error; inspect render.log.')
for name,size,colors in [('comparison','768:512',96),('archive','608:404',28)]:
 graph=f'[0:v]scale={size}:flags=lanczos,split[a][b];[a]palettegen=max_colors={colors}:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=3'
 subprocess.run(['ffmpeg','-v','error','-y','-framerate','10','-pattern_type','glob','-i',str(frames/'frame-*.png'),'-filter_complex',graph,'-loop','0',str(a.out/(name+'.gif'))],check=True)
print('Encoded complete stair arms: '+('X-RAY diagnostic' if a.diagnostic else 'normal render'))
