"""Run a pinned, visual-only Godot 4.7.2 arm-art acceptance in a disposable project."""
import argparse, hashlib, json, os, re, shutil, subprocess, tempfile
from pathlib import Path

FILES = {
    "assets/fps/ar/arm_materials/material_tiles.json": "a89e4d468f41d9dc309deaa5bb9f496b1d55ffca",
    "assets/fps/ak/hands_v4/arms_ads.gltf": "9f6d6c76e3a29397f1134128d4ef2e9a20bf680c",
    "scripts/fps/arms/fps_arm_tile_cache.gd": "cb09726959922d59b22f0865badd1d499aba8dd0",
    "scripts/fps/arms/fps_arm_materials.gd": "1c9223c8351f8d11a6cab2a8e4c080f06d2dcf98",
    "scripts/fps/arms/fps_arm_surface.gdshader": "deac2a0d1069e7af342485fc3bf6a01f132795bc",
    "scripts/fps/ar/fps_ar_materials.gd": "041ee0c60f05cd80f6a1de54bf56e0614db7cdfd",
    "scripts/fps/ar/fps_ar_surface.gdshader": "74cc1814ad993b1fa002ff98ee754010a5a9a7e2",
    "tests/g4_arm_art_cache_contract.gd": "551ea4670f0b1c2f05db4f86f91d7e19fc0d1182",
    "tests/g5_actual_arm_art_contract.gd": "e7733a99323275a1e106cc0fe812e2fa97235460",
}
def blob(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest()

def run(command,env,log,timeout):
    proc=subprocess.run([str(x) for x in command],env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout)
    txt=proc.stdout.decode("utf-8",errors="replace")
    log.write_text(txt,encoding="utf-8")
    if proc.returncode or re.search(r"(?m)^\s*(ERROR|SCRIPT ERROR|WARNING):",txt):
        raise RuntimeError(f"Command failed: {log.name}, exit {proc.returncode}")
    return txt

def verify(godot,source,output):
    source=source.resolve();output=output.resolve()
    if output.exists():raise FileExistsError(output)
    pinned={}
    for path,expected in FILES.items():
        data=(source/path).read_bytes();actual=blob(data)
        if actual!=expected:raise RuntimeError(f"Frozen source changed: {path} ({actual})")
        pinned[path]=actual
    output.mkdir(parents=True)
    results=[]
    with tempfile.TemporaryDirectory(prefix="cqb-g6-arm-") as folder:
        root=Path(folder);project=root/"project";project.mkdir()
        for path in FILES:
            dest=project/path;dest.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source/path,dest)
            if blob(dest.read_bytes())!=pinned[path]:raise RuntimeError(f"Copy changed: {path}")
        (project/"project.godot").write_text('config_version=5\n[application]\nconfig/name="CQB G6 Isolated Arm Art"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n',encoding="utf-8")
        env=os.environ.copy()
        for name in ("XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME","APPDATA","LOCALAPPDATA"):
            d=root/name;d.mkdir();env[name]=str(d)
        version=run([godot,"--version"],env,output/"version.log",30).strip()
        if "4.7.2.stable.official.ed1daf0bf" not in version:
            raise RuntimeError("Expected pinned Godot 4.7.2 official ed1daf0bf")
        run([godot,"--headless","--path",project,"--editor","--import","--quit"],env,output/"import.log",180)
        for stage,path in [("G4","tests/g4_arm_art_cache_contract.gd"),("G5","tests/g5_actual_arm_art_contract.gd")]:
            for mode in (0,1):
                e=env|{"EXPECT_SHARED":str(mode),"CQB_FPS_ARM_SHARED_TEXTURES":str(mode)}
                txt=run([godot,"--headless","--path",project,"--script",path],e,output/f"{stage.lower()}-{mode}.log",90)
                marker=stage+"_PASS "
                lines=[line for line in txt.splitlines() if line.startswith(marker)]
                if len(lines)!=1:raise RuntimeError("Missing or duplicated successful test marker")
                row=json.loads(lines[0][len(marker):])
                if row["texture_identities"]!=(4 if mode else 8) or row["shared"]!=bool(mode):
                    raise RuntimeError("Unexpected visual texture identities")
                if stage=="G4" and (row["independent_materials"]!=8 or row["image_assertions"]!=96):
                    raise RuntimeError("Unexpected G4 contracts")
                if stage=="G5" and (row["actual_arm_groups"]!=2 or row["actual_meshes"]!=4 or row["joint_count"]!=164 or not row["mesh_and_animation_resource_metadata_unchanged"]):
                    raise RuntimeError("Unexpected actual arm source metadata")
                results.append({"stage":stage,"mode":mode,**row})
    summary={"version":version,"source_blobs":pinned,"runs":results,"passed":len(results)==4,"scope":"isolated headless visual-only actual asset/resource tests; no native shader render/gameplay/GPU/FPS"}
    (output/"summary.json").write_text(json.dumps(summary,indent=2),encoding="utf-8")
    return summary
if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--godot",required=True)
    parser.add_argument("--source",type=Path,default=Path("."))
    parser.add_argument("--out",type=Path,required=True)
    a=parser.parse_args()
    engine=Path(a.godot)
    godot=str(engine.resolve()) if engine.is_file() else a.godot
    print(json.dumps(verify(godot,a.source,a.out),indent=2))
