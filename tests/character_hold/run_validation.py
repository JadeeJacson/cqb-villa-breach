#!/usr/bin/env python3
"""Rebuild and validate this isolated study without changing production project.godot."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
ERROR = re.compile(r"SCRIPT ERROR|Parse Error|Compile Error|(?:^|\n)ERROR:", re.M)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--render", action="store_true")
    parser.add_argument("--renderer", choices=["gl_compatibility", "forward_plus"], default="forward_plus")
    args = parser.parse_args()
    output = Path(args.output).resolve()
    if output == ROOT or ROOT in output.parents:
        parser.error("--output must be outside the source project")
    if output.exists():
        parser.error("--output must be a new directory; previous failures are preserved")
    output.mkdir(parents=True)
    godot = str(Path(args.godot).resolve())
    version = subprocess.check_output([godot, "--version"], text=True, encoding="utf-8").strip()
    if not version.startswith("4.7.2.stable"):
        parser.error("Godot 4.7.2 stable is required")
    study = output / "study-project"
    study.mkdir()
    paths = ["assets/characters", "scripts/characters", "art_sources/characters/hold",
             "art_sources/characters/wardrobe", "tests/character_hold", "tests/character_wardrobe"]
    for path in paths:
        shutil.copytree(ROOT / path, study / path,
                        ignore=shutil.ignore_patterns("*.import", "__pycache__", "*.pyc"))
    (study / "tests/character_v2_probe.gd").write_bytes((ROOT / "tests/character_v2_probe.gd").read_bytes())
    (study / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="Isolated M3 Hold Validation"\n'
        '[display]\nwindow/size/viewport_width=1280\nwindow/size/viewport_height=720\n'
        '[rendering]\nrenderer/rendering_method="' + args.renderer + '"\n'
    )
    report = {"engine": version, "scope": "isolated character study, not production AI integration",
              "renderer": args.renderer, "runs": [], "passed": False}
    env = dict(os.environ, LP_NUM_THREADS="2")
    env["XDG_DATA_HOME"] = str(output / "profile")
    env["XDG_CONFIG_HOME"] = str(output / "config")
    env["XDG_RUNTIME_DIR"] = str(output / "runtime")
    Path(env["XDG_RUNTIME_DIR"]).mkdir(mode=0o700)
    def run(label, command, marker=None, extra=None, timeout=180):
        current = env.copy()
        current.update(extra or {})
        log = output / (label + ".log")
        with log.open("w") as stream:
            try:
                code = subprocess.run(command, cwd=study, env=current, stdout=stream,
                                      stderr=subprocess.STDOUT, timeout=timeout).returncode
            except subprocess.TimeoutExpired:
                code = 124
        text = log.read_text(encoding="utf-8")
        ok = code == 0 and not ERROR.search(text)
        if marker:
            matches = re.findall(marker, text)
            ok = ok and len(matches) == 1
        report["runs"].append({"label": label, "exit_code": code, "passed": bool(ok),
                              "sha256": hashlib.sha256(log.read_bytes()).hexdigest()})
        (output / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
        print(label, "PASS" if ok else "FAIL", flush=True)
        if not ok:
            raise RuntimeError(label + " failed; see preserved log")
    g = [godot, "--headless", "--path", str(study)]
    try:
        run("prop-build", [sys.executable, "art_sources/characters/hold/build_prop.py"], r"HOLD_PROP_BUILD_DONE")
        run("skin-refine", [sys.executable, "art_sources/characters/hold/refine_axilla.py"], r"HOLD_SKIN_REFINE_DONE")
        run("import", g + ["--editor", "--import", "--quit"])
        run("bake", g + ["--script", "res://art_sources/characters/hold/bake_holds.gd"],
            r"HOLD_BAKE_DONE clips=10 failures=0")
        for name, count in [("pose_probe", 59), ("deform_probe", 107), ("transition_probe", 104)]:
            prefix = {"pose_probe": "POSE", "deform_probe": "DEFORM", "transition_probe": "TRANSITION"}[name]
            run(name, g + ["res://tests/character_hold/" + name + ".tscn"],
                rf"HOLD_{prefix}_DONE checks={count} failures=0")
        geometry = output / "contact-geometry.json"
        run("contact-export", g + ["res://tests/character_hold/export_contact.tscn"],
            r"HOLD_CONTACT_EXPORT_DONE frames=24",
            {"M3_HOLD_CONTACT_EXPORT": str(geometry)})
        run("contact-check", [sys.executable, "tests/character_hold/check_contact.py",
                              str(geometry), str(output / "contact-report.json")],
            r"HOLD_CONTACT_CHECK_DONE frames=24 failures=0")
        if args.render:
            if not env.get("DISPLAY"):
                raise RuntimeError("--render requires a working DISPLAY")
            graphics = [godot, "--path", str(study), "--audio-driver", "Dummy",
                        "--fixed-fps", "60", "--resolution", "1280x720",
                        "res://tests/character_hold/capture.tscn"]
            specs = [("baseline","aim_idle","right","1","0"), ("aim-right","aim_idle","right","0","0"),
                     ("aim-front","aim_idle","front","0","0"), ("aim-back","aim_idle","back","0","0"),
                     ("crouch-aim","crouch_aim","crouch","0","0"),
                     ("crouch-ready","crouch_ready","crouch","0","0"),
                     ("transition","aim_idle","full","0","1")]
            for name, clip, view, baseline, bridge in specs:
                run(name, graphics, r"HOLD_CAPTURE_DONE baseline=(?:true|false) result=0",
                    {"M3_HOLD_CLIP":clip, "M3_HOLD_VIEW":view, "M3_HOLD_BASELINE":baseline,
                     "M3_HOLD_TRANSITION":bridge, "M3_HOLD_CAPTURE":str(output/(name+".png"))})
            run("interactive", graphics, r"HOLD_INTERACTIVE_DONE actions=12 failures=0",
                {"M3_HOLD_SMOKE":"1", "M3_HOLD_UI_CAPTURE":str(output/"interactive.png")})
        report["passed"] = True
    except Exception as exc:
        report["error"] = str(exc)
    (output / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
    print("HOLD_VALIDATION_DONE passed=" + str(report["passed"]).lower())
    return 0 if report["passed"] else 1

if __name__ == "__main__":
    sys.exit(main())