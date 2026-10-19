#!/usr/bin/env python3
"""Encode the actual stage-3 render frames (30 fps PNG) without painting or interpolation.
MP4: every frame, 30 fps, H.264. GIF: 960x540, 15 fps (every second actual frame; frames are
dropped, never synthesised). Usage: make_reload_media.py FRAMES_DIR OUT_STEM"""
import sys,subprocess,pathlib,json,hashlib
f=pathlib.Path(sys.argv[1]);stem=pathlib.Path(sys.argv[2]);stem.parent.mkdir(parents=True,exist_ok=True)
mp4=stem.with_suffix('.mp4');gif=stem.with_suffix('.gif');pal=stem.with_name(stem.name+'-palette.png')
q=['ffmpeg','-hide_banner','-loglevel','error','-y','-framerate','30','-i',str(f/'frame-%04d.png')]
subprocess.run(q+['-c:v','libx264','-pix_fmt','yuv420p','-crf','20','-preset','slow',str(mp4)],check=True)
subprocess.run(q+['-vf','select=not(mod(n\\,2)),setpts=N/15/TB,scale=960:-1:flags=lanczos,palettegen=max_colors=256:stats_mode=full','-frames:v','1',str(pal)],check=True)
subprocess.run(q+['-i',str(pal),'-filter_complex','[0:v]select=not(mod(n\\,2)),setpts=N/15/TB,scale=960:-1:flags=lanczos[v];[v][1:v]paletteuse=dither=sierra2_4a','-r','15','-loop','0',str(gif)],check=True)
probe=lambda p:json.loads(subprocess.check_output(['ffprobe','-v','error','-count_frames','-show_entries','stream=nb_read_frames,width,height,r_frame_rate','-of','json',str(p)]))['streams'][0]
r={'scope':'actual Godot frames only; MP4 all frames, GIF every 2nd frame; no painting/interpolation','mp4':{**probe(mp4),'bytes':mp4.stat().st_size,'sha256':hashlib.sha256(mp4.read_bytes()).hexdigest()},'gif':{**probe(gif),'bytes':gif.stat().st_size,'sha256':hashlib.sha256(gif.read_bytes()).hexdigest()},'source_frames':len(list(f.glob('frame-*.png')))}
stem.with_suffix('.media.json').write_text(json.dumps(r,indent=1));print(json.dumps(r))
