#!/usr/bin/env python3
"""Build an optional independent rigid oral geometry LOD for the conservative asset."""
from argparse import ArgumentParser
from pathlib import Path
import os,shutil,subprocess,tempfile,json
from transplant_oral import splice

ROOT=Path(__file__).resolve().parents[3]
ASSETS=ROOT/"artifacts/character_dressed_lab"
SOURCE=ASSETS/"human-motion-conservative.glb"
OUTPUT=ASSETS/"human-motion-conservative-low.glb"

def main():
    p=ArgumentParser(description=__doc__)
    p.add_argument("--blender",default="blender")
    p.add_argument("--source",type=Path,default=SOURCE)
    a=p.parse_args()
    if OUTPUT.exists():raise SystemExit("Output exists; not overwriting")
    if not a.source.is_file():raise SystemExit("Prepare D3a conservative asset first.")
    blender=shutil.which(a.blender) or str(Path(a.blender).resolve())
    with tempfile.TemporaryDirectory(dir=ASSETS,prefix=".oral-lod-") as folder:
        stage=Path(folder)
        env=os.environ.copy()
        for key,d in (("BLENDER_USER_CONFIG","config"),("BLENDER_USER_SCRIPTS","scripts"),("XDG_CACHE_HOME","cache"),("XDG_CONFIG_HOME","xdg-config"),("XDG_DATA_HOME","xdg-data")):
            dest=stage/d;dest.mkdir();env[key]=str(dest)
        baked=stage/"baked.glb"
        subprocess.run([blender,"-b","-t","4","--python-exit-code","1","--python",str(Path(__file__).with_name("decimate_oral.py")),"--","--source",str(a.source.resolve()),"--output",str(baked)],
                       env=env,check=True,timeout=600)
        result,report=splice(a.source.read_bytes(),baked.read_bytes())
        staged=stage/"candidate.glb";staged.write_bytes(result);staged.rename(OUTPUT)
        OUTPUT.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(f"Oral LOD candidate: {OUTPUT}")

if __name__=="__main__":
    main()
