#!/usr/bin/env python3
"""Local non-commercial GDQuest arms art study, neutral Idle and Walk only."""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile
import urllib.request
from prepare import ROOT, neutral_glb

SOURCE="https://raw.githubusercontent.com/gdquest-demos/godot-4-FPS-arms/c76bc362b488e71c375837226eebdb15f5e4e5b2/assets/fps_arms.glb"
LICENSE="https://github.com/gdquest-demos/godot-4-FPS-arms/blob/c76bc362b488e71c375837226eebdb15f5e4e5b2/LICENSE"
EXPECTED="07cd2d7315a758d00f679c027c9e9aaa63183165"
CLIPS={"Idle","Walk"}
CACHED=ROOT/"tools/open_effects_lab/runtime/arms/assets/fps_arms.glb"
OUTPUT=ROOT/"artifacts/character_arms_visual_lab"

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",type=Path)
    args=parser.parse_args()
    if OUTPUT.exists():
        raise SystemExit("Output already exists; move it aside before regenerating.")
    if args.source or CACHED.is_file():
        raw=(args.source or CACHED).read_bytes()
    else:
        with urllib.request.urlopen(SOURCE,timeout=90) as response:
            raw=response.read(16*1024*1024+1)
        if len(raw)>16*1024*1024:
            raise ValueError("Unexpected source size")
    asset=neutral_glb(raw,EXPECTED,CLIPS)
    OUTPUT.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT.parent,prefix=".arms-stage-") as folder:
        stage=Path(folder)/"gallery"
        stage.mkdir()
        (stage/".gdignore").touch()
        (stage/"arms.glb").write_bytes(asset)
        (stage/"ATTRIBUTION.txt").write_text(
            "GDQuest Godot 4 FPS Arms art, CC BY-NC-SA 4.0. Local personal/non-commercial study only.\n"
            "Modified: retained only Idle and Walk animations and compacted GLB buffers.\n"
            f"Source: {SOURCE}\nOriginal license: {LICENSE}\n"
            "https://creativecommons.org/licenses/by-nc-sa/4.0/\n",encoding="utf-8")
        (stage/"manifest.json").write_text(json.dumps({
            "source_git_blob":EXPECTED,"asset_sha256":hashlib.sha256(asset).hexdigest(),"clips":sorted(CLIPS),
            "source_bytes":len(raw),"asset_bytes":len(asset),"license":"CC BY-NC-SA 4.0"},indent=2)+"\n",encoding="utf-8")
        stage.rename(OUTPUT)
    print(f"Prepared {len(asset):,} bytes at {OUTPUT}")

if __name__=="__main__":
    main()
