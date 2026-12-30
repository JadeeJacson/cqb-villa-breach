#!/usr/bin/env python3
"""Encode exact rendered frames with labels only; no interpolated frames or soundtrack."""
import argparse
import json
from pathlib import Path
import subprocess
import hashlib

parser=argparse.ArgumentParser()
parser.add_argument("--frames",type=Path,required=True)
parser.add_argument("--kind",choices=("body","arms"),required=True)
parser.add_argument("--out",type=Path,required=True)
args=parser.parse_args()
fps=18
count=108 if args.kind=="body" else 72
expected=[args.frames/f"frame-{frame:04d}.png" for frame in range(count)]
if any(not path.is_file() or path.stat().st_size==0 for path in expected):
    raise SystemExit("Missing actual render frames")
if set(args.frames.glob("frame-*.png"))!=set(expected):
    raise SystemExit("Unexpected extra frames")
if args.out.exists():raise SystemExit("Refuse existing output")
font="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
def label(text,x,y,size=16,extra=""):
    return f"drawtext=fontfile={font}:text='{text}':fontcolor=white:fontsize={size}:x={x}:y={y}{extra}"
if args.kind=="body":
    filters=[
        "pad=640:540:0:30:color=0x202b35",
        label("DIRECT CUT","(320-tw)/2",7),
        label("0.35 s BLEND","320+(320-tw)/2",7),
        label("Idle - Walk - Idle | In-place art, CPU render","(w-tw)/2",518,14),
    ]
else:
    filters=[
        "pad=640:420:0:30:color=0x202b35",
        label("ORDINARY EMPTY-HAND ART","(w-tw)/2",7),
        label("Idle | Lift  -  actual source clips, CPU render","(w-tw)/2",398,14),
    ]
command=["ffmpeg","-hide_banner","-loglevel","error","-framerate",str(fps),"-i",str(args.frames/"frame-%04d.png"),"-frames:v",str(count),"-vf",",".join(filters),"-c:v","libx264","-pix_fmt","yuv420p","-crf","19","-preset","fast","-an","-movflags","+faststart",str(args.out)]
subprocess.run(command,check=True)
info=json.loads(subprocess.check_output(["ffprobe","-v","error","-count_frames","-show_streams","-show_format","-of","json",str(args.out)],text=True))
streams=[s for s in info["streams"] if s["codec_type"]=="video"]
if len(streams)!=1 or int(streams[0]["nb_read_frames"])!=count or len(info["streams"])!=1:
    raise ValueError("Encoded video mismatch")
manifest={"kind":args.kind,"fps":fps,"frames":count,"duration_seconds":float(info["format"]["duration"]),"width":streams[0]["width"],"height":streams[0]["height"],"sha256":hashlib.sha256(args.out.read_bytes()).hexdigest(),"encoded_bytes":args.out.stat().st_size,"no_audio":True,"interpolated_frames":False,"frame_sha256":[hashlib.sha256(p.read_bytes()).hexdigest() for p in expected]}
args.out.with_suffix(".json").write_text(json.dumps(manifest,indent=2)+"\n")
print(json.dumps({key:value for key,value in manifest.items() if key!="frame_sha256"},indent=2))
