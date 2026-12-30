"""Capture actual Godot views and uninterrupted two-cycle fixed-step playback.
Run in an existing graphics display (Linux Xvfb supported); software-rendered
recording is not real-time FPS, Windows/hardware or audio acceptance.
"""
import pathlib,subprocess,os,json,hashlib,argparse
parser=argparse.ArgumentParser();parser.add_argument('--godot',required=True);parser.add_argument('--project',type=pathlib.Path,required=True);parser.add_argument('--evidence',type=pathlib.Path,required=True);args=parser.parse_args()
out=args.evidence.resolve();(out/'views').mkdir(parents=True,exist_ok=True);views=[('front-standing',0,''),('front-mid',1,''),('front-crouch',2,''),('side-crouch',2,'side'),('back-crouch',2,'back'),('knees-crouch',2,'knees'),('feet-standing',0,'feet'),('feet-crouch',2,'feet'),('feet-side-crouch',2,'feet_side'),('feet-back-crouch',2,'feet_back'),('hands-crouch',2,'hands')]
engine=args.godot
for name,time,view in views:
 env={**os.environ,'LIBGL_ALWAYS_SOFTWARE':'1','CQB_CAPTURE_PATH':str(out/'views'/f'{name}.png'),'CQB_CAPTURE_TIME':str(time),'CQB_CAPTURE_VIEW':view,'CQB_CAPTURE_CLIP':'stand_to_crouch'}
 p=subprocess.run([engine,'--path',str(args.project.resolve()),'--rendering-method','gl_compatibility','--audio-driver','Dummy','res://scenes/labs/character_v2_stand_crouch_lab.tscn'],env=env,capture_output=True,text=True, encoding="utf-8",timeout=90)
 text=p.stdout+'\n'+p.stderr;(out/(name+'-graphic.log')).write_text(text)
 if p.returncode or 'CHARACTER_V2_CAPTURE_DONE error=0' not in text or 'ERROR:' in text:raise RuntimeError(name+' failed')
print('CONTACT_STATIC_CAPTURE_DONE views='+str(len(views)))
for view in ['body','feet']:
 dest=out/('motion-'+view);dest.mkdir(exist_ok=True)
 env={**os.environ,'LIBGL_ALWAYS_SOFTWARE':'1','CQB_CROUCH_MOTION_DIR':str(dest),'CQB_CROUCH_MOTION_VIEW':view}
 p=subprocess.run([engine,'--path',str(args.project.resolve()),'--rendering-method','gl_compatibility','--audio-driver','Dummy','res://scenes/labs/character_v2_stand_crouch_lab.tscn'],env=env,capture_output=True,text=True, encoding="utf-8",timeout=600)
 text=p.stdout+'\n'+p.stderr;(out/('motion-'+view+'-graphic.log')).write_text(text)
 if p.returncode or 'STAND_CROUCH_MOTION_CAPTURE_DONE frames=481' not in text or 'ERROR:' in text:raise RuntimeError('motion '+view+' failed')
 subprocess.run(['ffmpeg','-y','-framerate','60','-i',str(dest/'%04d.png'),'-c:v','libx264','-pix_fmt','yuv420p','-crf','22',str(out/('motion-'+view+'.mp4'))],stdout=subprocess.DEVNULL,stderr=open(out/('motion-'+view+'-encode.log'),'w'),check=True)
 print('CONTACT_MOTION_DONE',view,len(list(dest.glob('*.png'))))
