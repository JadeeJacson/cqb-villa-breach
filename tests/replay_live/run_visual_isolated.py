#!/usr/bin/env python3
"""Real Godot production visual serializer in isolation; NOT mission/game acceptance.
Synthetic native nodes/skeletons. Exact v1 byte compatibility, rejection atomicity,
rebuild/topology counterexamples, and paired full baseline/current capture timings.
Optional --lifecycle covers invalidated native playback layouts.
Logs, cache and user data stay outside source. No performance pass threshold.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EXPECTED_CHECKS = 4350
ERROR = re.compile(r"SCRIPT ERROR|Parse Error|Compile Error|(?m:^ERROR:)")
MARKER = re.compile(r"(?m)^VISUAL-TRACK checks=(\d+) failed=(\d+)$")
PATHS = ["scripts/replay/live_visual_track.gd", "tests/replay_live/verify_visual_track.gd",
         "tests/replay_live/fixtures/live_visual_track_b573cf5.gd", "tests/replay_live/verify_visual_lifecycle.gd"]


def assess(code, text, expected_checks=EXPECTED_CHECKS):
    markers = MARKER.findall(text)
    checks, failed = map(int, markers[-1]) if markers else (0, 0)
    errors = len(ERROR.findall(text))
    return dict(exit_code=code, checks=checks, failed=failed, engine_errors=errors,
                warnings=len(re.findall(r"(?m)^WARNING:", text)),
                passed=code == 0 and len(markers) == 1 and checks == expected_checks
                and failed == 0 and errors == 0 and "[VISUAL-FAIL]" not in text)


def run(command, env, log, timeout):
    try:
        result = subprocess.run(command, env=env, text=True, encoding="utf-8", capture_output=True, timeout=timeout)
        code, text = result.returncode, result.stdout + result.stderr
    except subprocess.TimeoutExpired as error:
        def decode(value):
            return value.decode(errors="replace") if isinstance(value, bytes) else (value or "")
        code, text = 124, decode(error.stdout) + decode(error.stderr) + "\nTIMEOUT\n"
    log.write_text(text)
    return code, text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--lifecycle", action="store_true", help="Run native playback invalidation counterexamples (23 checks)")
    args = parser.parse_args()
    out = args.output.resolve()
    if out.is_relative_to(ROOT):
        parser.error("Output must be outside source")
    if out.exists() and any(out.iterdir()):
        parser.error("Use a fresh output directory")
    version = subprocess.check_output([args.godot, "--version"], text=True, encoding="utf-8", timeout=15).strip()
    if not version.startswith("4.7.2.stable.official."):
        parser.error("Official Godot 4.7.2 required")
    out.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1", XDG_DATA_HOME=str(out / "user"))
    report = dict(mode="lifecycle" if args.lifecycle else "compatibility", scope="isolated_production_visual_serializer_synthetic_native_skeletons_not_mission_render_or_hardware",
                  engine=version, source_sha256={}, suites=[], passed=False)
    with tempfile.TemporaryDirectory(prefix="cqb-visual-") as tmp:
        root = Path(tmp)
        (root / "project.godot").write_text('config_version=5\n[application]\nconfig/name="CQB Visual Serializer Isolation"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        for rel in PATHS:
            source = ROOT / rel
            target = root / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
            uid = source.with_suffix(source.suffix + ".uid")
            if uid.is_file():
                shutil.copyfile(uid, target.with_suffix(target.suffix + ".uid"))
            report["source_sha256"][rel] = hashlib.sha256(source.read_bytes()).hexdigest()
        report["source_sha256"][str(Path(__file__).resolve().relative_to(ROOT))] = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
        base = [args.godot, "--headless", "--path", str(root)]
        code, text = run(base + ["--editor", "--import", "--quit"], env, out / "import.log", 90)
        imported = dict(suite="import", exit_code=code, engine_errors=len(ERROR.findall(text)),
                        passed=code == 0 and not ERROR.search(text))
        report["suites"].append(imported)
        if imported["passed"]:
            for uid in root.rglob("*.gd.uid"):
                target = out / "uids" / uid.relative_to(root)
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(uid, target)
            code, text = run(base + ["--script", "res://tests/replay_live/verify_visual_lifecycle.gd" if args.lifecycle else "res://tests/replay_live/verify_visual_track.gd"],
                             env, out / "visual.log", 120)
            report["suites"].append(dict(suite="lifecycle" if args.lifecycle else "visual", **assess(code, text, 23 if args.lifecycle else EXPECTED_CHECKS)))
            metrics = re.findall(r"(?m)^VISUAL-METRICS (.+)$", text)
            if len(metrics) == 1:
                report["paired_capture_metrics"] = json.loads(metrics[0])
    report["passed"] = len(report["suites"]) == 2 and all(s["passed"] for s in report["suites"])
    (out / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({k:v for k,v in report.items() if k != "paired_capture_metrics"}))
    return int(not report["passed"])


if __name__ == "__main__":
    raise SystemExit(main())