"""Encode recorded mannequin skin replay frames with measured floor-contact annotation."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

from PIL import Image, ImageDraw, ImageFont


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--frames",type=Path,required=True)
    parser.add_argument("--report",type=Path,required=True)
    parser.add_argument("--out",type=Path,required=True)
    args=parser.parse_args()
    if args.out.exists():raise SystemExit("Refuse existing output")
    report=json.loads(args.report.read_text())
    count,fps=report["baked_frames"],report["fps"]
    expected=[args.frames/f"frame-{index:04d}.png" for index in range(count)]
    if set(args.frames.glob("frame-*.png"))!=set(expected):
        raise ValueError("Missing or extra source frames")
    if count!=81 or fps!=20 or len(report["frames"])!=81:
        raise ValueError("Unexpected captured source timeline")
    font=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",15)
    with tempfile.TemporaryDirectory(prefix="neutral-replay-encode-") as temporary:
        staged=Path(temporary)
        for index,path in enumerate(expected):
            with Image.open(path) as source:
                if source.size!=(640,480):
                    raise ValueError("Unexpected source frame size")
                overlay=Image.new("RGB",(640,540),(32,43,53))
                overlay.paste(source.convert("RGB"),(0,30))
                draw=ImageDraw.Draw(overlay)
                title="ACTUAL GODOT POSE CAPTURE | BLENDER CPU REPLAY"
                draw.text((320,15),title,font=font,fill="white",anchor="mm")
                frame=report["frames"][index]
                if frame["tick"]!=index*3:raise ValueError("Timestamp mismatch")
                penetration=max(0,-float(frame["min_y_m"])*100)
                footer=f"{frame['tick']/60:4.2f} s | mesh below floor: {penetration:5.1f} cm | original pose"
                draw.text((320,525),footer,font=font,fill="#ffd5a8" if penetration>1 else "white",anchor="mm")
                overlay.save(staged/f"frame-{index:04d}.png")
        subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-framerate",str(fps),"-i",str(staged/"frame-%04d.png"),"-frames:v",str(count),"-c:v","libx264","-pix_fmt","yuv420p","-crf","18","-preset","fast","-an","-movflags","+faststart",str(args.out)],check=True)
    info=json.loads(subprocess.check_output(["ffprobe","-v","error","-count_frames","-show_streams","-show_format","-of","json",str(args.out)],text=True))
    stream=info["streams"][0]
    if len(info["streams"])!=1 or int(stream["nb_read_frames"])!=count:
        raise ValueError("Incorrect video timeline")
    manifest={"frames":count,"fps":fps,"duration_seconds":float(info["format"]["duration"]),"width":stream["width"],"height":stream["height"],
        "source_capture_sha256":report["source_capture_sha256"],"replay_sha256":report["replay_sha256"],
        "sha256":hashlib.sha256(args.out.read_bytes()).hexdigest(),"encoded_bytes":args.out.stat().st_size,
        "no_audio":True,"interpolated_frames":False,"frame_sha256":[hashlib.sha256(p.read_bytes()).hexdigest() for p in expected]}
    args.out.with_suffix(".json").write_text(json.dumps(manifest,indent=2)+"\n")
    print(json.dumps({k:v for k,v in manifest.items() if k!="frame_sha256"},indent=2))

if __name__=="__main__":
    main()
