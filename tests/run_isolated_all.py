#!/usr/bin/env python3
"""聚合 isolated 门禁（P4-4 F3）：回放核心 / live 控制 / live 视觉 / 训练战术
四套最深的隔离测试此前不在任何聚合门禁里——各自单独跑、改坏了默认无信号。
本脚本只做编排：依次以独立输出目录运行四个 runner，汇总退出码并逐套打印
一行 JSON，任一失败整体非零退出。它不替代 run_regression.py 的日常五件套，
定位是「动回放或训练地基时必跑」的专项门禁（见 AGENTS.md）。

用法：python3 tests/run_isolated_all.py --godot <godot 路径> --output <目录>
"""
import argparse
import json
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

SUITES = [
    ("replay_core", "tests/replay/run_isolated.py"),
    ("replay_live_controls", "tests/replay_live/run_controls_isolated.py"),
    ("replay_live_visual", "tests/replay_live/run_visual_isolated.py"),
    ("training_tactics", "tests/training/run_tactics_isolated.py"),
]


def main() -> int:
    ap = argparse.ArgumentParser(description="Run all isolated contract runners (replay core/live, training tactics).")
    ap.add_argument("--godot", required=True)
    ap.add_argument("--output", required=True)
    args = ap.parse_args()
    out = Path(args.output)
    out.mkdir(parents=True, exist_ok=True)
    all_pass = True
    for name, rel in SUITES:
        suite_out = out / name
        start = time.time()
        proc = subprocess.run(
            [sys.executable, str(ROOT / rel), "--godot", args.godot, "--output", str(suite_out)],
            capture_output=True, text=True, encoding="utf-8", errors="replace",
        )
        (out / f"{name}.log").write_text(proc.stdout + proc.stderr, encoding="utf-8")
        ok = proc.returncode == 0
        all_pass = all_pass and ok
        print(json.dumps({"suite": name, "passed": ok, "exit_code": proc.returncode,
                          "seconds": round(time.time() - start, 2), "log": f"{name}.log"}), flush=True)
    print(("PASS " if all_pass else "FAIL ") + str(out))
    return 0 if all_pass else 1


if __name__ == "__main__":
    sys.exit(main())
