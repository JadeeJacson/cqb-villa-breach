#!/usr/bin/env python3
"""Integration gate; logs/saves outside checkout, no retries hiding failures."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
ENGINE_ERROR = re.compile(r"SCRIPT ERROR|Parse Error|Compile Error|(?:^|\n)ERROR:")

def assess(text, code, marker, minimum):
    matches = re.findall(r"\[" + re.escape(marker) + r"\] checks=(\d+) failed=(\d+)", text)
    issues = []
    if code: issues.append(f"exit={code}")
    if ENGINE_ERROR.search(text): issues.append("engine_error")
    if "Production ragdoll setup rejected:" in text or "Production ragdoll presentation rejected:" in text:
        issues.append("production_fallback")
    if len(matches) != 1:
        issues.append(f"completion_markers={len(matches)}")
    elif int(matches[0][0]) < minimum or int(matches[0][1]) != 0:
        issues.append(f"checks/failed={matches[0]}")
    return {"passed": not issues, "issues": issues, "exit_code": code}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    out = args.out.resolve()
    if out.is_relative_to(ROOT): parser.error("--out must be outside the checkout")
    out.mkdir(parents=True, exist_ok=True)
    version = subprocess.check_output([args.godot, "--version"], text=True, encoding="utf-8").strip()
    if not version.startswith("4.7.2.stable"): parser.error("Expected official Godot 4.7.2 stable: " + version)
    report = {"engine": version, "checks": []}
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1", XDG_DATA_HOME=str(out / "user"))
    def record(name, result):
        report["checks"].append({"name": name, **result})
        (out / "summary.json").write_text(json.dumps(report, ensure_ascii=False, indent=2))
        print(name, json.dumps(result), flush=True)
    # Existing runner enforces full compile coverage, not exit code alone.
    compile_cmd = [sys.executable, str(ROOT / "tests/run_regression.py"), "--godot", args.godot,
                   "--suites", "compile", "--output", str(out / "compile")]
    try:
        code = subprocess.run(compile_cmd, cwd=ROOT, env=env, timeout=400).returncode
    except subprocess.TimeoutExpired:
        code = 124
    record("import_compile", {"passed": code == 0, "exit_code": code})
    if code: return 1
    specs = [
        ("scale", ["--script", "res://tests/ragdoll/verify_production_scale.gd"], 60, "PRODUCTION-SCALE", 10),
        ("production", ["res://tests/character_gameplay/production_death_presenter.tscn"], 180, "PRODUCTION-DEATH-PRESENTER", 29),
    ]
    for name, switches, timeout, marker, minimum in specs:
        log = out / (name + ".log")
        with log.open("wb") as stream:
            try:
                code = subprocess.run([args.godot, "--headless", "--fixed-fps", "60", "--path", str(ROOT), *switches],
                    cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT, timeout=timeout).returncode
            except subprocess.TimeoutExpired:
                code = 124
        text = re.sub(r"\x1b\[[0-9;]*m", "", log.read_text(errors="replace"))
        record(name, assess(text, code, marker, minimum))
    return int(any(not row["passed"] for row in report["checks"]))

if __name__ == "__main__":
    sys.exit(main())
