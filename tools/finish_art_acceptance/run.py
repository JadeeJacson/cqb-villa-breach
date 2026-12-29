"""One isolated Godot art acceptance run. Python stdlib only; no formal game scene."""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import os
import platform
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ASSET = Path("artifacts/finish_collection")
EVIDENCE = Path("docs/qa/character-visual-plan/e9-evidence.json")
SOURCES = (Path("scripts/lab/finish_collection/gallery.gd"), Path("tools/finish_art_acceptance/probe.gd"))
HASH = "ed1daf0bf001b61586d9930840f2f1394092c079"
TRIANGLES = {"high": 19152, "low": 4296}
COLUMNS = ["wall_ms", "viewport_gpu_ms", "viewport_render_cpu_ms", "visible_draw_calls", "visible_primitives"]
ERROR = re.compile(r"(?m)^\s*(?:SCRIPT ERROR:|ERROR:|WARNING:|FINISH_ART_ACCEPTANCE_FAILED:)")
PROJECT = """config_version=5
[application]
config/name="CQB independent finish acceptance"
[rendering]
renderer/rendering_method="forward_plus"
[display]
window/size/viewport_width=1280
window/size/viewport_height=720
"""

def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)

def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()

def asset_manifest(root: Path) -> dict[str, dict]:
    evidence_path = root / EVIDENCE
    require(digest(evidence_path) == "795905077f139ff324dd0a8056bbcb43481f3b8b6c4a2f48cab8b07a9a76c5cb", "E9 evidence hash changed")
    evidence = json.loads(evidence_path.read_text(encoding="utf-8"))
    result = {}
    def add(name, sha, size):
        record = {"sha256": sha, "bytes": size}
        require(name not in result or result[name] == record, f"conflicting manifest: {name}")
        result[name] = record
    for asset in evidence["assets"]:
        add(asset["asset"] + ".gltf", asset["gltf_sha256"], asset["gltf_bytes"])
        sha = asset["geometry_buffer_sha256"]
        add(f"buffers/{sha}.bin", sha, asset["geometry_buffer_bytes"])
        for image in asset["embedded_images"]:
            sha = image["sha256"]
            add(f"images/{sha}.webp", sha, image["bytes"])
    require(len(result) == 33, "expected 33 immutable shared files")
    for name, record in result.items():
        path = root / ASSET / name
        require(path.is_file() and path.stat().st_size == record["bytes"] and digest(path) == record["sha256"],
                f"missing or changed shared asset: {name}")
    return result

def png_size(path: Path) -> tuple[int,int]:
    data = path.read_bytes()
    require(data[:8] == b"\x89PNG\r\n\x1a\n" and data[12:16] == b"IHDR" and
            data[-12:] == b"\x00\x00\x00\x00IEND\xaeB\x60\x82", "invalid PNG")
    return struct.unpack(">II", data[16:24])

def number(value) -> bool:
    return type(value) in (int,float) and math.isfinite(value)

def percentile(values: list[float], fraction: float) -> float:
    ordered = sorted(values)
    require(bool(ordered), "empty sample")
    index = (len(ordered) - 1) * fraction
    a, b = math.floor(index), math.ceil(index)
    return ordered[a] + (ordered[b] - ordered[a]) * (index - a)

def validate(report: dict, mode: str, quality: str, width: int, height: int,
             warmup: float, duration: float, folder: Path) -> None:
    require(report["schema"] == "finish-art-acceptance-v1" and report["mode"] == mode and report["quality"] == quality, "wrong report identity")
    require(report["version_hash"] == HASH and report["renderer"] == "forward_plus", "wrong engine or renderer")
    require(report["texture_reuse"] is False and report["palette"] == "sage", "wrong profile")
    require(report["triangles"] == TRIANGLES[quality] and report["mesh_groups"] == 19, "incorrect art content")
    require(report["resolution"] == [width,height] and report["requested_warmup_s"] == warmup and report["requested_sample_s"] == duration, "wrong configuration")
    if mode == "smoke":
        require(report["status"] == "load_only_no_native_metrics" and report["display"] == "headless" and
                report["hardware_candidate"] is False and report["rows"] == [] and report["screenshot"] is None
                and report["gpu_viewport_ms"] is None and report["wall_frame_ms"] is None, "headless results must be unmeasured")
        return
    adapter = report["adapter"].lower()
    require(report["hardware_candidate"] is True and report["display"] != "headless" and report["adapter_type"] in (1,2)
            and bool(adapter) and not any(x in adapter for x in ("llvmpipe","lavapipe","swiftshader","basic render","software","virtual")),
            "no verified hardware adapter")
    require(report["viewport_scale"] == 1 and report["vsync"] == 0 and report["max_fps"] == 0, "wrong viewport settings")
    if mode == "capture":
        require(report["status"] == "native_capture" and report["rows"] == [], "capture must not include timing")
        require(report["screenshot"] == "result.png" and png_size(folder / "result.png") == (width,height), "invalid capture")
        return
    require(report["status"] == "native_timing" and report["screenshot"] is None and report["columns"] == COLUMNS, "timing must not include capture")
    rows = report["rows"]
    require(len(rows) >= 20, "fewer than 20 frame samples")
    for row in rows:
        require(len(row) == len(COLUMNS) and number(row[0]) and row[0] > 0, "invalid frame sample")
        require(all(v is None or (number(v) and v > 0) for v in row[1:3]), "invalid optional viewport timing")
        require(all(type(v) in (int,float) and v >= 0 and float(v).is_integer() for v in row[3:]), "invalid visible counters")
    elapsed = report["elapsed_s"]
    require(number(elapsed) and elapsed >= duration and abs(sum(r[0] for r in rows)/1000 - elapsed) < .02, "inconsistent duration")
    require(any(row[3] > 0 and row[4] > 0 for row in rows), "empty render counters")

def summarize(report: dict, label: str) -> dict:
    rows = report["rows"]
    result = {"run":label,"quality":report["quality"],"frames":len(rows),"duration_s":report["elapsed_s"]}
    for i,col in enumerate(COLUMNS):
        samples = [r[i] for r in rows if r[i] is not None]
        result[col+"_valid_samples"] = len(samples)
        # Missing timestamps are not silently removed to make a speed claim.
        for q,name in ((.5,"p50"),(.95,"p95"),(.99,"p99")):
            result[col+"_"+name] = percentile(samples,q) if len(samples)==len(rows) else None
    result["mean_fps"] = len(rows)/report["elapsed_s"]
    return result

def compare_context(first: dict, next_report: dict) -> None:
    fields = ("version_hash","renderer","adapter","vendor","adapter_type","api","display","resolution","viewport_scale","vsync","max_fps","camera_transform","camera_size","palette","texture_reuse")
    for key in fields: require(first.get(key) == next_report.get(key), f"non-comparable run: {key}")

def launch(godot: Path, project: Path, folder: Path, mode: str, quality: str,
           width: int, height: int, warmup: float, duration: float) -> dict:
    folder.mkdir()
    output = folder / "result.json"
    command = [str(godot),"--path",str(project),"--rendering-method","forward_plus",
               "--resolution",f"{width}x{height}","--disable-vsync"]
    if mode == "smoke": command.append("--headless")
    command += ["--script","tools/finish_art_acceptance/probe.gd","--",mode,quality,str(output),str(width),str(height),str(warmup),str(duration)]
    env = os.environ.copy()
    # Godot user data for this fixed minimal project stays separate.
    # Windows uses APPDATA; Unix uses XDG directories. Do not change global settings.
    isolated = folder / "profile"
    for key, suffix in (("APPDATA","appdata"),("LOCALAPPDATA","localappdata"),("XDG_DATA_HOME","data"),("XDG_CONFIG_HOME","config"),("XDG_CACHE_HOME","cache")):
        path = isolated / suffix
        path.mkdir(parents=True,exist_ok=True)
        env[key] = str(path)
    with (folder/"engine.log").open("w",encoding="utf-8") as log:
        process = subprocess.run(command,stdout=log,stderr=subprocess.STDOUT,env=env,timeout=max(90,warmup+duration+60))
    log = (folder/"engine.log").read_text(encoding="utf-8",errors="replace")
    require(process.returncode == 0 and not ERROR.search(log), f"{folder.name} failed: inspect engine.log; no native pass")
    expected = "FINISH_ART_ACCEPTANCE_SMOKE" if mode=="smoke" else "FINISH_ART_ACCEPTANCE_NATIVE"
    require(expected in log and output.is_file(), f"missing completion marker in {folder.name}")
    report=json.loads(output.read_text(encoding="utf-8"))
    validate(report,mode,quality,width,height,warmup,duration,folder)
    return report

def run(args) -> None:
    root = args.root.resolve()
    target = args.out.resolve()
    require(args.width >= 320 and args.height >= 240 and args.warmup >= 1 and args.seconds >= 1, "invalid configuration")
    godot = Path(shutil.which(args.godot) or args.godot).resolve()
    require(godot.is_file(), "Godot executable not found")
    manifest = asset_manifest(root)
    target.mkdir(parents=True,exist_ok=False)
    source_hashes = {str(p):digest(root/p) for p in SOURCES}
    source_hashes[str(EVIDENCE)]=digest(root/EVIDENCE)
    revision = None
    try:
        revision = subprocess.check_output(["git","-C",str(root),"rev-parse","HEAD"],stderr=subprocess.DEVNULL,text=True,timeout=5).strip()
    except (OSError,subprocess.SubprocessError):
        pass
    (target/"inputs.json").write_text(json.dumps({"git_revision":revision,"sources":source_hashes,"assets":manifest,"platform":platform.system(),"power_note":args.power_note},indent=2)+"\n",encoding="utf-8")
    summary=[]
    reports=[]
    with tempfile.TemporaryDirectory(prefix="finish-art-acceptance-") as temp:
        project=Path(temp)
        (project/"project.godot").write_text(PROJECT,encoding="utf-8")
        for name in manifest:
            dest=project/ASSET/name
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(root/ASSET/name,dest)
            require(digest(dest)==manifest[name]["sha256"],"copy integrity")
        (project/ASSET/".gdignore").touch()
        for item in SOURCES:
            dest=project/item
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(root/item,dest)
            require(digest(dest)==source_hashes[str(item)],"source copy integrity")
        actions=[("smoke","high"),("smoke","low")] if args.smoke else [
            ("capture","high"),("capture","low"),
            ("timing","high"),("timing","low"),("timing","low"),("timing","high")]
        for count,(mode,quality) in enumerate(actions,1):
            label=f"{count:02d}-{mode}-{quality}"
            report=launch(godot,project,target/label,mode,quality,args.width,args.height,args.warmup,args.seconds)
            if reports: compare_context(reports[0],report)
            reports.append(report)
            if mode=="timing": summary.append(summarize(report,label))
    if summary:
        with (target/"timing-summary.csv").open("w",newline="",encoding="utf-8") as stream:
            writer=csv.DictWriter(stream,fieldnames=list(summary[0]))
            writer.writeheader();writer.writerows(summary)
    final={"status":"load_only_no_native_metrics" if args.smoke else "native_data_collected_visual_review_pending",
           "runs":len(reports),"source_files":source_hashes,"native_gpu_frame_time_measured":bool(summary) and all(row["viewport_gpu_ms_p95"] is not None for row in summary),
           "notes":"Isolated art only. Godot memory monitor estimates are not driver VRAM; no production FPS or visual pass claimed.","timing":summary}
    (target/"summary.json").write_text(json.dumps(final,indent=2)+"\n",encoding="utf-8")
    print(final["status"],target)

def main() -> None:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root",type=Path,default=ROOT)
    parser.add_argument("--godot",required=True)
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--width",type=int,default=1280)
    parser.add_argument("--height",type=int,default=720)
    parser.add_argument("--warmup",type=float,default=5)
    parser.add_argument("--seconds",type=float,default=12)
    parser.add_argument("--power-note",default="not recorded",help="Optional actual power profile/driver settings note")
    parser.add_argument("--smoke",action="store_true",help="Headless load check only; no native metrics")
    args=parser.parse_args()
    try:run(args)
    except (ValueError,OSError,KeyError,subprocess.SubprocessError) as exc: parser.exit(2,f"Acceptance incomplete: {exc}\n")

if __name__=="__main__":main()
