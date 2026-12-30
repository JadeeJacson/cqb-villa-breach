#!/usr/bin/env python3
"""Actor fabric gates; optional captures are structural output, not visual acceptance."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
SPECS = [
    ("materials", "character_materials/probe.tscn", "CHARACTER_MATERIALS_DONE", 108),
    ("skeleton", "character_v2_probe.tscn", "CHARACTER_V2_PROBE_DONE", 59),
]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--wardrobe", action="store_true", help="Also validate the isolated garment geometry pose/deformation contracts")
    parser.add_argument("--captures", action="store_true", help="Needs a display; offline fixed-step, NOT a realtime benchmark")
    args = parser.parse_args()
    godot = shutil.which(args.godot)
    if not godot:
        parser.error("Godot executable not found")
    version = subprocess.check_output([godot, "--version"], text=True, encoding="utf-8").strip()
    if not version.startswith("4.7.2.stable"):
        parser.error("Requires official Godot 4.7.2 stable")
    out = args.output.resolve()
    if out.is_relative_to(ROOT):
        parser.error("Output must be outside the project")
    out.mkdir(parents=True, exist_ok=True)
    report = {"engine": version, "suites": [], "captures": [], "visual_acceptance": "not_assessed_by_runner"}
    def run(name, arguments, timeout, extra=None):
        env = os.environ.copy()
        env["XDG_DATA_HOME"] = str(out / "profiles" / name)
        env.update(extra or {})
        began = time.monotonic()
        log = out / (name + ".log")
        with log.open("w") as stream:
            try:
                code = subprocess.run([godot, "--path", str(ROOT), *arguments], stdout=stream,
                                      stderr=subprocess.STDOUT, env=env, timeout=timeout).returncode
            except subprocess.TimeoutExpired:
                code = 124
        text = log.read_text(encoding="utf-8")
        row = {"name": name, "exit_code": code, "seconds": round(time.monotonic()-began, 2),
               "engine_errors": len(re.findall(r"(?m)^(?:SCRIPT ERROR:|ERROR:)", text)),
               "warnings": len(re.findall(r"(?m)^WARNING:", text)), "log": log.name,
               "sha256": hashlib.sha256(log.read_bytes()).hexdigest()}
        return row, text
    specs = SPECS + ([
        ("wardrobe_pose", "character_wardrobe/pose_probe.tscn", "CHARACTER_WARDROBE_POSE_DONE", 59),
        ("wardrobe_deform", "character_wardrobe/deform_probe.tscn", "GARMENT_DEFORM_DONE", 107),
    ] if args.wardrobe else [])
    for name, scene, marker, minimum in specs:
        row, text = run(name, ["--headless", "res://tests/" + scene], 90)
        matches = re.findall(r"(?m)^" + marker + r" checks=(\d+) failures=(\d+)$", text)
        row["checks"], row["failures"] = map(int, matches[0]) if len(matches) == 1 else (0, -1)
        row["passed"] = row["exit_code"] == 0 and row["checks"] >= minimum and row["failures"] == 0 and row["engine_errors"] == 0 and row["warnings"] == 0
        report["suites"].append(row)
        print("PASS" if row["passed"] else "FAIL", name, row["checks"], row["failures"], flush=True)
    if args.captures:
        for name in ["full", "close", "night"]:
            image = out / (name + ".png")
            image.unlink(missing_ok=True)
            row, text = run(name, ["--audio-driver", "Dummy", "--fixed-fps", "60", "--resolution", "1280x720", "res://tests/character_materials/capture.tscn"], 240,
                            {"M3_CAPTURE": str(image), "M3_CLOSEUP": "0" if name == "full" else "1", "M3_NIGHT": "1" if name == "night" else "0"})
            png = image.read_bytes() if image.exists() else b""
            row["image_sha256"] = hashlib.sha256(png).hexdigest()
            row["output_written"] = row["exit_code"] == 0 and row["engine_errors"] == 0 and row["warnings"] == 0 and png[:8] == b"\x89PNG\r\n\x1a\n" and "M3_CAPTURE_DONE" in text
            report["captures"].append(row)
    (out / "summary.json").write_text(json.dumps(report, indent=2))
    return int(not all(row["passed"] for row in report["suites"]) or any(not row["output_written"] for row in report["captures"]))

if __name__ == "__main__":
    raise SystemExit(main())
