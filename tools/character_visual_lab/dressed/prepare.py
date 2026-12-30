#!/usr/bin/env python3
"""Reproducible, isolated MPFB ordinary clothed character creation."""
from argparse import ArgumentParser
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import urllib.request
import zipfile

ROOT=Path(__file__).resolve().parents[3]
OUTPUT=ROOT/"artifacts"/"character_dressed_lab"
MPFB_URL="https://codeload.github.com/makehumancommunity/mpfb2/zip/refs/tags/v2.0.18"
MPFB_COMMIT="d0a32e57a7f915cb2f2b95410e2117648c7bbb7e"
MPFB_SHA="ada7c4ff11e79cf6ed9b441bccabc52c9359f2848b988f66e89c14c30b21fed7"
ASSETS_URL="https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip"
ASSETS_SHA="b542127a8e25547c7c29c19f2d1d2adb9a664c80396ecd694095dbc8028a0107"
SELECTED={"young_asian_male","low-poly","brown","eyebrow004","eyelashes01","short01","male_casualsuit01","shoes02","teeth_base","tongue01"}
EXPLICIT_FILES={"eyes/materials/brown.mhmat","eyes/materials/brown_eye.png","packs/makehuman_system_assets.json"}

def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()

def acquire(path,url,expected,local=None):
    if local:
        path=local.resolve()
    else:
        with urllib.request.urlopen(url,timeout=180) as response, path.open("wb") as dest:
            shutil.copyfileobj(response,dest)
    if digest(path)!=expected:
        raise ValueError(f"Source archive hash mismatch: {path.name}")
    return path

def extract_assets(archive,target):
    with zipfile.ZipFile(archive) as z:
        manifest=json.loads(z.read("packs/makehuman_system_assets.json"))
        for name in SELECTED:
            if manifest[name]["license"]!="CC0":
                raise ValueError(f"Asset not CC0: {name}")
        files={}
        for member in z.infolist():
            path=Path(member.filename)
            fields=member.filename.split("/")
            keep=member.filename in EXPLICIT_FILES or (len(fields)>2 and fields[1] in SELECTED)
            if keep and not member.is_dir():
                if path.is_absolute() or ".." in path.parts:
                    raise ValueError("Unexpected archive path")
                data=z.read(member)
                out=target/path
                out.parent.mkdir(parents=True,exist_ok=True)
                out.write_bytes(data)
                files[member.filename]=hashlib.sha256(data).hexdigest()
    return {"assets":{name:manifest[name] for name in sorted(SELECTED)},"file_sha256":files}

def main():
    parser=ArgumentParser(description=__doc__)
    parser.add_argument("--blender",default="blender")
    parser.add_argument("--mpfb-archive",type=Path)
    parser.add_argument("--asset-archive",type=Path)
    args=parser.parse_args()
    blender=shutil.which(args.blender) or str(Path(args.blender).resolve())
    if OUTPUT.exists():
        raise SystemExit("Output already exists; move it aside before regenerating.")
    OUTPUT.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".dressed-build-",dir=OUTPUT.parent) as temp:
        base=Path(temp)
        mpfb=acquire(base/"mpfb.zip",MPFB_URL,MPFB_SHA,args.mpfb_archive)
        asset_archive=acquire(base/"assets.zip",ASSETS_URL,ASSETS_SHA,args.asset_archive)
        with zipfile.ZipFile(mpfb) as z:
            # pinned archive known and checked before extraction
            z.extractall(base/"upstream")
        src=base/"upstream/mpfb2-2.0.18"
        chosen=base/"selected-assets"
        provenance=extract_assets(asset_archive,chosen)
        env=os.environ.copy()
        for key,folder in (("BLENDER_USER_CONFIG","config"),("BLENDER_USER_SCRIPTS","scripts"),("XDG_CACHE_HOME","cache"),("XDG_CONFIG_HOME","xdg-config"),("XDG_DATA_HOME","xdg-data")):
            env[key]=str(base/folder)
            (base/folder).mkdir()
        out=base/"candidate";out.mkdir()
        log=out/"build.log"
        def run(arguments):
            with log.open("a",encoding="utf-8") as handle:
                subprocess.run([blender,*arguments],env=env,stdout=handle,stderr=subprocess.STDOUT,check=True,timeout=600)
        run(["--command","extension","build","--source-dir",str(src/"src/mpfb"),"--output-dir",str(base)])
        run(["--command","extension","install-file","-r","user_default","-e",str(base/"mpfb-2.0.18.zip")])
        run(["-b","--python-exit-code","1","-t","4","--python",str(Path(__file__).with_name("build.py")),"--","--assets",str(chosen),"--out",str(out)])
        if not all((out/name).is_file() for name in ("human-neutral.glb","human-editable.blend","human-opaque.glb")):
            raise RuntimeError("Character output incomplete")
        provenance.update(mpfb_commit=MPFB_COMMIT,mpfb_archive_sha256=MPFB_SHA,asset_archive_sha256=ASSETS_SHA,
                          output_sha256={name:digest(out/name) for name in ("human-neutral.glb","human-editable.blend","human-opaque.glb")})
        (out/"provenance.json").write_text(json.dumps(provenance,indent=2)+"\n",encoding="utf-8")
        (out/"LICENSE-MPFB-assets.md").write_bytes((src/"LICENSE.ASSETS.md").read_bytes())
        (out/".gdignore").touch()
        out.rename(OUTPUT)
    print(f"Independent character asset: {OUTPUT}")

if __name__=="__main__":
    main()
