#!/usr/bin/env python3
"""Build the independent ordinary-motion candidate from existing C1 and D2a assets."""
from argparse import ArgumentParser
from pathlib import Path
import os,shutil,subprocess,tempfile
from preserve_motion import preserve

ROOT=Path(__file__).resolve().parents[3]
ASSETS=ROOT/"artifacts/character_dressed_lab"
SOURCE=ROOT/"artifacts/character_visual_lab/mannequin.glb"
OUTPUT=ASSETS/"human-motion.glb"

def main():
    p=ArgumentParser(description=__doc__)
    p.add_argument("--blender",default="blender")
    p.add_argument("--source",type=Path,default=SOURCE)
    p.add_argument("--target",type=Path,default=ASSETS/"human-fitted.glb")
    args=p.parse_args()
    if OUTPUT.exists():raise SystemExit("Output exists; not overwriting")
    if not args.source.is_file() or not args.target.is_file():
        raise SystemExit("Prepare C1 neutral source and D1/D2a fitted person first.")
    blender=shutil.which(args.blender) or str(Path(args.blender).resolve())
    with tempfile.TemporaryDirectory(prefix=".motion-build-",dir=ASSETS) as folder:
        base=Path(folder)
        env=os.environ.copy()
        for key,d in (("BLENDER_USER_CONFIG","config"),("BLENDER_USER_SCRIPTS","scripts"),("XDG_CACHE_HOME","cache"),("XDG_CONFIG_HOME","xdg-config"),("XDG_DATA_HOME","xdg-data")):
            dest=base/d;dest.mkdir();env[key]=str(dest)
        baked=base/"baked.glb"
        args_run=[blender,"-b","-t","4","--python-exit-code","1","--python",str(Path(__file__).with_name("retarget_motion.py")),"--","--source",str(args.source.resolve()),"--target",str(args.target.resolve()),"--out",str(baked)]
        subprocess.run(args_run,env=env,check=True,timeout=600)
        result,report=preserve(args.target.read_bytes(),baked.read_bytes())
        staged=base/"human-motion.glb";staged.write_bytes(result)
        staged.rename(OUTPUT)
        import json
        OUTPUT.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(f"Independent motion asset: {OUTPUT}")

if __name__=="__main__":
    main()
