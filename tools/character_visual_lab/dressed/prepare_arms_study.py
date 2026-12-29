"""Prepare local, independent open-handed clothing/skin art from pinned sources."""
import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blender", required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    args=parser.parse_args()
    root=Path(__file__).resolve().parent
    source=args.source.resolve()
    output=args.output_dir.resolve()
    output.mkdir(parents=True,exist_ok=True)
    if (output/"human-arms-motion.glb").exists():
        raise SystemExit("Output exists; choose another directory")
    with tempfile.TemporaryDirectory(prefix="ordinary-arm-art-") as directory:
        work=Path(directory)
        neutral=work/"human-arms-neutral.glb"
        baked=work/"baked.glb"
        profile=work/"blender-profile"
        profile.mkdir()
        env=dict(os.environ,BLENDER_USER_RESOURCES=str(profile))
        def run(*command):
            subprocess.run([str(item) for item in command],check=True,env=env)
        run(sys.executable,root/"extract_arms.py","--source",source,"--output",neutral)
        run(args.blender,"-b","-t","6","--python-exit-code","1","--python",root/"pose_arms.py","--","--asset",neutral,"--output",baked,"--preview",work/"preview")
        run(sys.executable,root/"transplant_arms.py","--source",neutral,"--baked",baked,"--output",output/"human-arms-motion.glb")
        run(args.blender,"-b","-t","6","--python-exit-code","1","--python",root/"render_arms.py","--","--asset",output/"human-arms-motion.glb","--preview",output/"arms-preview")
        (output/"human-arms-neutral.json").write_bytes(neutral.with_suffix(".json").read_bytes())
        print(hashlib.sha256((output/"human-arms-motion.glb").read_bytes()).hexdigest())
if __name__=="__main__":
    main()
