#!/usr/bin/env python3
"""Round2 full-villa gates. Offline fixed step, NOT a realtime benchmark."""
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
# Only the outer offline watchdog is extended for all three cycles; original
# per-path deadlines, 27 assertions and exactly three won cycles remain intact.
SPECS = [
    # 直跑实测约 115s（隔离冷缓存 + 建图 + 全路线）；原 100s 预算在冷缓存下必超时。
    # 180s 给首跑导入缓存冷启动留余量，不改变任何断言与固定步进。
    ("verify_full_mission", "FULL-MISSION-FINAL", 89, 180),
    ("verify_full_routes", "FULL-ROUTES-DONE", 462, 150),
    ("verify_dynamic_doors", "FULL-ROUTES-DONE", 6, 80),
    ("verify_interaction_occlusion", "INTERACT-DONE", 7, 40),
    ("verify_door_side_lock", "SIDE-DONE", 6, 40),
    ("verify_door_sweep", "SWEEP-DONE", 4, 40),
    ("verify_initial_flash", "FLASH-DONE", 4, 40),
    ("verify_viewmodel_stall", "VM-DONE", 4, 40),
    ("verify_autonomous_ai", "AUTO-DONE", 13, 150),
    ("verify_formal_flow", "FORMAL-FLOW-DONE", 12, 100),
    ("play_full_mission", "PLAY-FULL-DONE", 27, 480),
    ("verify_tactical_replay", "TACTICAL-REPLAY-DONE", 90, 180),
    ("verify_live_replay", "LIVE-REPLAY-DONE", 320, 240),
    ("verify_replay_session", "REPLAY-SESSION-DONE", 2036, 110),
    ("verify_training_buddy_cuff_live", "TRAINING-BUDDY-CUFF-LIVE-DONE", 44, 110),
    ("verify_training_flow", "TRAINING-FLOW-DONE", 27, 150),
    ("verify_training_tactics_live", "TRAINING-TACTICS-LIVE-DONE", 33, 90),
    ("verify_training_buddy_door_live", "TRAINING-BUDDY-DOOR-LIVE-DONE", 72, 110),
    ("verify_training_buddy_live", "TRAINING-BUDDY-LIVE-DONE", 61, 110),
    ("verify_training_layout", "TRAINING-LAYOUT-DONE", 144, 90),
    ("verify_training_throwing_live", "TRAINING-THROWING-LIVE-DONE", 31, 90),
    ("verify_training_briefing", "TRAINING-BRIEFING-DONE", 291, 90),
]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--suites", nargs="+", choices=[s[0] for s in SPECS], help="Explicit subset; default is all gates")
    args = parser.parse_args()
    godot = shutil.which(args.godot)
    if not godot:
        parser.error("Godot executable not found")
    version = subprocess.check_output([godot, "--version"], text=True, encoding="utf-8").strip()
    if not version.startswith("4.7.2.stable"):
        parser.error("Requires official Godot 4.7.2 stable")
    out = args.output.resolve()
    if out.is_relative_to(ROOT):
        parser.error("--output must be outside project")
    out.mkdir(parents=True, exist_ok=True)
    specs = [s for s in SPECS if args.suites is None or s[0] in args.suites]
    report = {"engine": version, "timing": "offline fixed-fps60; not realtime", "requested": [s[0] for s in specs], "suites": []}
    for name, marker, minimum, budget in specs:
        env = os.environ.copy()
        env["XDG_DATA_HOME"] = str(out / "profiles" / name)
        # Windows 上 Godot 的 user:// 走 %APPDATA%\Godot\app_userdata\，XDG 不起作用
        # （AGENTS.md 明文的两条本机坑之一）：不隔离就会读写制作人真实存档。
        env["APPDATA"] = str(out / "profiles" / name)
        began = time.monotonic()
        log = out / (name + ".log")
        with log.open("w") as stream:
            try:
                result = subprocess.run([godot, "--headless", "--fixed-fps", "60", "--path", str(ROOT),
                                         "res://tests/villa_round2/" + name + ".tscn"],
                                        stdout=stream, stderr=subprocess.STDOUT, env=env, timeout=budget)
                code = result.returncode
            except subprocess.TimeoutExpired:
                code = 124
        text = log.read_text(encoding="utf-8")
        matches = re.findall(r"\[" + re.escape(marker) + r"\] checks=(\d+) failures=(\d+)", text)
        checks, failed = map(int, matches[-1]) if matches else (0, -1)
        errors = len(re.findall(r"(?m)^(?:SCRIPT ERROR:|ERROR:)", text))
        warnings = len(re.findall(r"(?m)^WARNING:", text))
        cycles = re.findall(r"(?m)^\[PLAY-CYCLE\] (.+)$", text)
        cycle_ok = name != "play_full_mission" or (len(cycles) == 3 and all(json.loads(c)["won"] for c in cycles))
        failure_lines = len(re.findall(r"(?m)^\[(?:FULL|PLAY)-FAIL\]", text))
        passed = code == 0 and len(matches) == 1 and checks >= minimum and failed == 0 and errors == 0 and warnings == 0 and failure_lines == 0 and cycle_ok
        row = dict(suite=name, passed=passed, checks=checks, failures=failed, exit_code=code,
                   engine_errors=errors, warnings=warnings, completion_markers=len(matches), failure_lines=failure_lines, seconds=round(time.monotonic()-began, 2),
                   log=log.name, sha256=hashlib.sha256(log.read_bytes()).hexdigest())
        report["suites"].append(row)
        (out / "summary.json").write_text(json.dumps(report, indent=2))
        print(("PASS" if passed else "FAIL"), name, checks, failed, flush=True)
        if errors:
            break
    complete = len(report["suites"]) == len(specs) and all(s["passed"] for s in report["suites"])
    print("PASS" if complete else "FAIL", out)
    return 0 if complete else 1

if __name__ == "__main__":
    raise SystemExit(main())
