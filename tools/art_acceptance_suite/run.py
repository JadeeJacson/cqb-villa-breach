"""One-command independent art acceptance: finish, body, hands and collectible.
Standard library only. Native metrics never inferred from headless or CPU renders.
"""
from __future__ import annotations
import argparse,csv,hashlib,importlib.util,json,math,os
from pathlib import Path
import shutil,subprocess,sys,tempfile,zipfile

ROOT=Path(__file__).resolve().parents[2]
DRESSED=Path("artifacts/character_dressed_lab")
ASSETS={
    DRESSED/"human-opaque.glb":"f50dfbb10ba24cd7141943c3e71f3b1a7c58cd184a42c8c22b2271054abf3972",
    DRESSED/"human-fitted.glb":"add076e560d40b86ddbdc979b0aafc6477a1c4f9bca7c14f4edfbc53216da474",
    DRESSED/"human-motion.glb":"abd528bdbe74357f00de2a2628295065a9855bcc5525aa31fa4530be6b484174",
    DRESSED/"human-motion-near-art.glb":"22148468204ba1d4af04adffb33be41f21bb7dc40ce9c89109d406589937f06c",
    DRESSED/"human-motion-conservative-far.glb":"944b2ca642ba539b6df5af76550e3728c1fb1e46c178694e079695577bd9c8d5",
    DRESSED/"human-arms-motion.glb":"307c7c4a00bf1f1efa1693e15d2ad5ee6fd0c678691459cf4a10be248bc4646e",
    DRESSED/"human-arms-skin-fine.glb":"f581f5591438be53bdc3be4babbf9ab28b8bd2e6be0a49423f855d6c39fbc544",
    Path("artifacts/cloth_hand_lab/hands-cloth-selected.glb"):"c92454c53086a6c95a6e9968a0f78303c5ae17451ca09e976d31779aa7729868",
    Path("artifacts/enamel_collectible_lab/enamel-seagull-high.glb"):"a3efcb24eba7287d4218fb8c4e8bf85977b58e3a2081894deeb91cf3384cf842",
    Path("artifacts/enamel_collectible_lab/enamel-seagull-low.glb"):"6014897cadd2f8105df8bb46f96744c917a2978a679561db854406b6cfe32e5b",
}
SOURCES=[Path(p) for p in (
    "scripts/lab/dressed_character/gallery.gd","scripts/lab/dressed_arms_visual/gallery.gd",
    "scripts/lab/cloth_hand/gallery.gd","scripts/lab/enamel_collectible/gallery.gd",
    "tools/art_acceptance_suite/probe.gd",
)]
GROUPS={
    "body":{"near":(47214,9),"far":(38315,9)},
    "hands":{"fine":(10620,2),"cloth":(10620,2)},
    "collectible":{"high":(7520,6),"low":(1160,6)},
}
# Reuse F1's independent schema helpers; F1's narrow launcher remains intact.
F1_PATH=Path(__file__).resolve().parents[1]/"finish_art_acceptance"/"run.py"
spec=importlib.util.spec_from_file_location("finish_acceptance",F1_PATH)
if spec is None or spec.loader is None:raise ImportError("F1 finish acceptance runner missing")
sys.dont_write_bytecode=True
f1=importlib.util.module_from_spec(spec);spec.loader.exec_module(f1)
require=f1.require
digest=f1.digest
number=f1.number

PACK_FILES={
    "CQB-D-stage-verified-art-assets.zip":[p for p in ASSETS if p.name in ("human-opaque.glb","human-fitted.glb","human-motion.glb","human-motion-conservative-far.glb","human-arms-motion.glb")],
    "CQB-E5-unified-near-art-add-on.zip":[p for p in ASSETS if p.name in ("human-motion-near-art.glb","human-arms-skin-fine.glb")],
    "CQB-F3-cloth-hand-art.zip":[Path("artifacts/cloth_hand_lab/hands-cloth-selected.glb")],
    "CQB-F4-enamel-collectible-art.zip":[Path("artifacts/enamel_collectible_lab/enamel-seagull-high.glb"),Path("artifacts/enamel_collectible_lab/enamel-seagull-low.glb")],
}
def e9_members(root):
    source=root/f1.EVIDENCE
    require(digest(source)=="795905077f139ff324dd0a8056bbcb43481f3b8b6c4a2f48cab8b07a9a76c5cb","E9 evidence hash changed")
    expected={}
    for asset in json.loads(source.read_text(encoding="utf-8"))["assets"]:
        expected[f1.ASSET/(asset["asset"]+".gltf")]=asset["gltf_sha256"]
        sha=asset["geometry_buffer_sha256"];expected[f1.ASSET/f"buffers/{sha}.bin"]=sha
        for img in asset["embedded_images"]:
            sha=img["sha256"];expected[f1.ASSET/f"images/{sha}.webp"]=sha
    require(len(expected)==33,"wrong finish member set")
    return expected

def materialize_pack_inputs(root,packs,stage):
    """Read only exact verified member paths; no extractall or repo write."""
    e9=e9_members(root)
    groups={name:{p:ASSETS[p] for p in paths} for name,paths in PACK_FILES.items()}
    groups["CQB-E9-complete-finish-collection.zip"]=e9
    records={}
    for name,members in groups.items():
        file=packs/name
        require(file.is_file(),f"missing downloaded package: {name}")
        records[name]={"sha256":digest(file),"bytes":file.stat().st_size,"required_members":len(members)}
        with zipfile.ZipFile(file) as archive:
            for relative,expected in members.items():
                name_in_zip=relative.as_posix()
                require(archive.namelist().count(name_in_zip)==1,f"missing or duplicate member: {name_in_zip}")
                info=archive.getinfo(name_in_zip)
                require(0<info.file_size<=40*1024*1024 and not info.is_dir(),f"unexpected art member size: {name_in_zip}")
                dest=stage/relative;dest.parent.mkdir(parents=True,exist_ok=True)
                require(not dest.exists(),f"duplicate staged output: {name_in_zip}")
                # The destination is formed only from our fixed allowlist.
                with archive.open(info) as source,dest.open("xb") as target:
                    checksum=hashlib.sha256();count=0
                    while chunk:=source.read(1024*1024):
                        count+=len(chunk)
                        require(count<=info.file_size,"archive member length exceeded")
                        checksum.update(chunk);target.write(chunk)
                require(count==info.file_size and checksum.hexdigest()==expected,f"changed package member: {name_in_zip}")
    for relative in SOURCES+[f1.EVIDENCE,Path("tools/finish_art_acceptance/run.py"),Path("tools/finish_art_acceptance/probe.gd"),Path("scripts/lab/finish_collection/gallery.gd")]:
        dest=stage/relative;dest.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(root/relative,dest)
        require(digest(dest)==digest(root/relative),"source copy integrity")
    (stage/"artifacts"/".gdignore").touch()
    return records

def validate(report,mode,group,quality,width,height,warmup,seconds,folder):
    require(report["schema"]=="character-art-acceptance-v1" and report["mode"]==mode and report["group"]==group and report["quality"]==quality,"wrong report identity")
    require(report["version_hash"]==f1.HASH and report["renderer"]=="forward_plus","wrong engine or renderer")
    require((report["triangles"],report["mesh_groups"])==GROUPS[group][quality],"incorrect subject geometry")
    require(report["resolution"]==[width,height] and report["requested_warmup_s"]==warmup and report["requested_sample_s"]==seconds,"wrong configuration")
    pose=report["pose"]
    if group=="body":
        require(pose["clip"]=="Idle" and abs(pose["phase_s"]-.8)<.001 and pose["view"]=="full" and pose["budget"]==("near_art" if quality=="near" else "conservative_far"),"body pose mismatch")
    elif group=="hands":
        require(pose["clip"]=="OpenHandsLift" and abs(pose["phase_s"]-.8)<.001 and pose["profile"]==quality and pose["graphite"] is True,"hand pose mismatch")
    else:
        require(pose["clip"]=="OpenHandsLift" and abs(pose["phase_s"]-1)<.001 and pose["view"]=="hands" and pose["art_time_s"]==3 and abs(pose["art_rotation_degrees"]-22)<.001,"collectible art pose mismatch")
    if mode=="smoke":
        require(report["status"]=="load_only_no_native_metrics" and report["display"]=="headless" and report["hardware_candidate"] is False and report["rows"]==[] and report["screenshot"] is None and report["gpu_viewport_ms"] is None and report["wall_frame_ms"] is None,"headless must remain unmeasured")
        return
    adapter=report["adapter"].lower()
    require(report["hardware_candidate"] is True and report["display"]!="headless" and report["adapter_type"] in (1,2) and bool(adapter) and not any(x in adapter for x in ("llvmpipe","lavapipe","swiftshader","basic render","software","virtual")),"no verified hardware")
    require(report["viewport_scale"]==1 and report["vsync"]==0 and report["max_fps"]==0,"wrong viewport")
    if mode=="capture":
        require(report["status"]=="native_capture" and report["rows"]==[] and report["screenshot"]=="result.png" and f1.png_size(folder/"result.png")== (width,height),"invalid capture")
        return
    require(report["status"]=="native_timing" and report["screenshot"] is None and report["columns"]==f1.COLUMNS,"timing must not include capture")
    rows=report["rows"]
    require(len(rows)>=20,"too few frames")
    for row in rows:
        require(len(row)==len(f1.COLUMNS) and number(row[0]) and row[0]>0,"invalid wall sample")
        require(all(v is None or (number(v) and v>0) for v in row[1:3]),"invalid optional GPU/CPU timing")
        require(all(type(v) in (int,float) and v>=0 and float(v).is_integer() for v in row[3:]),"invalid render counters")
    require(number(report["elapsed_s"]) and report["elapsed_s"]>=seconds and abs(sum(r[0] for r in rows)/1000-report["elapsed_s"])<.02,"inconsistent duration")
    require(any(r[3]>0 and r[4]>0 for r in rows),"empty visible counters")

def same_context(first,next_report):
    keys=("group","version_hash","renderer","display","adapter_type","adapter","vendor","api","resolution","viewport_scale","vsync","max_fps","camera_transform","camera_size","camera_fov","camera_projection")
    for key in keys:require(first.get(key)==next_report.get(key),f"non-comparable art group: {key}")
    def comparison_pose(report):
        return {k:v for k,v in report["pose"].items() if k not in ("budget","profile")}
    require(comparison_pose(first)==comparison_pose(next_report),"art pose changed")

def launch(godot,project,folder,mode,group,quality,args):
    folder.mkdir()
    command=[str(godot),"--path",str(project),"--rendering-method","forward_plus","--resolution",f"{args.width}x{args.height}","--disable-vsync"]
    if mode=="smoke":command.append("--headless")
    command += ["--script","tools/art_acceptance_suite/probe.gd","--",mode,group,quality,str(folder/"result.json"),str(args.width),str(args.height),str(args.warmup),str(args.seconds)]
    env=os.environ.copy()
    for key,suffix in (("APPDATA","appdata"),("LOCALAPPDATA","localappdata"),("XDG_DATA_HOME","data"),("XDG_CONFIG_HOME","config"),("XDG_CACHE_HOME","cache")):
        path=folder/"profile"/suffix;path.mkdir(parents=True,exist_ok=True);env[key]=str(path)
    with (folder/"engine.log").open("w",encoding="utf-8") as log:
        process=subprocess.run(command,stdout=log,stderr=subprocess.STDOUT,env=env,timeout=max(90,args.warmup+args.seconds+60))
    log=(folder/"engine.log").read_text(encoding="utf-8",errors="replace")
    require(process.returncode==0 and not f1.ERROR.search(log) and "CHARACTER_ART_ACCEPTANCE_FAILED:" not in log,f"{folder.name} failed; inspect engine.log; native pass not established")
    require(("CHARACTER_ART_ACCEPTANCE_SMOKE" if mode=="smoke" else "CHARACTER_ART_ACCEPTANCE_NATIVE") in log and (folder/"result.json").is_file(),"no completion marker")
    report=json.loads((folder/"result.json").read_text(encoding="utf-8"))
    validate(report,mode,group,quality,args.width,args.height,args.warmup,args.seconds,folder)
    return report

def run(args):
    root=args.root.resolve();output=args.out.resolve()
    if args.packs_dir is not None:
        with tempfile.TemporaryDirectory(prefix="verified-art-package-source-") as shared:
            staged=Path(shared)
            args.pack_records=materialize_pack_inputs(root,args.packs_dir.resolve(),staged)
            args.root=staged
            args.packs_dir=None
            return run(args)
    require(args.width>=320 and args.height>=240 and args.warmup>=1 and args.seconds>=1,"invalid configuration")
    godot=Path(shutil.which(args.godot) or args.godot).resolve()
    require(godot.is_file(),"Godot executable missing")
    # Validate all art inputs before doing a partial run or starting an engine.
    for relative,expected in ASSETS.items():
        p=root/relative
        require(p.is_file() and digest(p)==expected,f"missing or changed pinned art file: {relative}")
    finish=f1.asset_manifest(root)
    source_hash={str(p):digest(root/p) for p in SOURCES}
    source_hash["tools/art_acceptance_suite/run.py"]=digest(Path(__file__).resolve())
    source_hash["scripts/lab/finish_collection/gallery.gd"]=digest(root/"scripts/lab/finish_collection/gallery.gd")
    source_hash[str(Path("tools/finish_art_acceptance/run.py"))]=digest(root/"tools/finish_art_acceptance/run.py")
    source_hash[str(Path("tools/finish_art_acceptance/probe.gd"))]=digest(root/"tools/finish_art_acceptance/probe.gd")
    output.mkdir(parents=True,exist_ok=False)
    inputs={"asset_sha256":{str(p):sha for p,sha in ASSETS.items()},"finish_assets":finish,"sources":source_hash,"power_note":args.power_note,
            "scope":"isolated fixed-camera art galleries only; no production scenes","pack_records":getattr(args,"pack_records",None)}
    (output/"inputs.json").write_text(json.dumps(inputs,indent=2)+"\n")
    # Prior F1 runner has exact E9 verification, independent screenshots and ABBA.
    cmd=[sys.executable,str(root/"tools/finish_art_acceptance/run.py"),"--root",str(root),"--godot",str(godot),"--out",str(output/"finish"),"--width",str(args.width),"--height",str(args.height),"--warmup",str(args.warmup),"--seconds",str(args.seconds),"--power-note",args.power_note]
    if args.smoke:cmd.append("--smoke")
    subprocess.run(cmd,check=True)
    finish_result=json.loads((output/"finish"/"summary.json").read_text())
    finish_context=None
    if not args.smoke:
        finish_context=json.loads((output/"finish"/"01-capture-high"/"result.json").read_text())
    result_dir=output/"character-art";result_dir.mkdir()
    summaries=[];reports=[]
    with tempfile.TemporaryDirectory(prefix="character-art-acceptance-") as temp:
        project=Path(temp);(project/"project.godot").write_text(f1.PROJECT,encoding="utf-8")
        for rel in list(ASSETS)+SOURCES:
            src=root/rel;dst=project/rel
            dst.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(src,dst)
            require(digest(dst)==(ASSETS[rel] if rel in ASSETS else source_hash[str(rel)]),"copy integrity")
        (project/"artifacts"/".gdignore").touch()
        for group,profiles in GROUPS.items():
            first=None
            keys=list(profiles)
            actions=[("smoke",x) for x in keys] if args.smoke else [("capture",x) for x in keys]+[("timing",x) for x in (keys+keys[::-1] if args.repeat else keys)]
            # Default one AB pair per group; --repeat adds the balanced BA pair. No capture shares a timing process.
            for i,(mode,quality) in enumerate(actions,1):
                label=f"{group}-{i:02d}-{mode}-{quality}"
                print(label,flush=True)
                r=launch(godot,project,result_dir/label,mode,group,quality,args)
                if finish_context is not None:
                    for key in ("version_hash","renderer","display","adapter_type","adapter","vendor","api","resolution","viewport_scale","vsync","max_fps"):
                        require(finish_context.get(key)==r.get(key),f"hardware/context differs from finish: {key}")
                if first is not None:same_context(first,r)
                else:first=r
                reports.append(r)
                if mode=="timing":summaries.append({"group":group,**f1.summarize(r,label)})
    if summaries:
        with (output/"character-timing-summary.csv").open("w",newline="",encoding="utf-8") as f:
            writer=csv.DictWriter(f,fieldnames=list(summaries[0]));writer.writeheader();writer.writerows(summaries)
    result={"status":"load_only_no_native_metrics" if args.smoke else "native_data_collected_visual_review_pending","finish_runs":finish_result["runs"],"character_prop_runs":len(reports),"native_gpu_frame_time_measured":bool(summaries) and bool(finish_result["native_gpu_frame_time_measured"]) and all(r["viewport_gpu_ms_p95"] is not None for r in summaries),"character_timing_order":"ABBA" if args.repeat else "AB","character_timing":summaries,"notes":"Only fixed independent galleries. No visual/native pass until actual visual review; no formal game scenes, player control or GPU VRAM claim."}
    (output/"summary.json").write_text(json.dumps(result,indent=2)+"\n")
    print(result["status"],output)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path,default=ROOT);p.add_argument("--godot",required=True)
    p.add_argument("--out",type=Path,required=True)
    p.add_argument("--width",type=int,default=1280);p.add_argument("--height",type=int,default=720)
    p.add_argument("--warmup",type=float,default=5);p.add_argument("--seconds",type=float,default=12)
    p.add_argument("--power-note",default="not recorded")
    p.add_argument("--packs-dir",type=Path,help="Folder containing the five original downloaded art ZIPs; read only verified members and stage temporary inputs")
    p.add_argument("--repeat",action="store_true",help="Add a BA timing pair per character/prop group (F1 always ABBA)")
    p.add_argument("--smoke",action="store_true")
    args=p.parse_args()
    try:run(args)
    except (ValueError,OSError,KeyError,subprocess.SubprocessError,zipfile.BadZipFile) as exc:p.exit(2,f"Acceptance incomplete: {exc}\n")
if __name__=="__main__":main()
