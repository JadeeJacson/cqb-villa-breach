#!/usr/bin/env python3
"""Bot 学习 P1 · 六图批量跑测编排器（离线工具，不被游戏运行时引用）。

对每张正位图并行启动 tests/telemetry/batch_driver.tscn 跑 N 局战斗清扫
遥测样本，每局一个进程、一个隔离档案目录，遥测 JSONL 按图分目录落盘。

用法：
  python3 tools/telemetry/run_batch.py --godot <Godot 4.7.2> --out <工作目录> \
      [--maps 0,1,2,3,4,5] [--rounds 30] [--parallel 3] [--frames 15000] \
      [--seed-base 20261200] [--timeout 600] [--only 0:0,3:1]

产物（--out 下）：
  jsonl/<map_key>/*.jsonl   遥测原始局数据
  logs/<map_key>_r<n>.log   每局引擎日志
  batch_results.json        逐局结果（BATCH-ROUND-DONE 解析 + 退出码 + 落盘文件）
"""
import argparse
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

MAP_KEYS = {0: "villa", 1: "depot", 2: "motel", 3: "mall", 4: "classroom", 5: "tv_station"}
DONE_RE = re.compile(r"\[BATCH-ROUND-DONE\] (\{.*\})")


def run_job(godot: Path, root: Path, out: Path, mission: int, rnd: int,
            seed: int, frames: int, timeout: int) -> dict:
    key = MAP_KEYS[mission]
    profile = out / "profiles" / ("%s_r%02d" % (key, rnd))
    profile.mkdir(parents=True, exist_ok=True)
    tele_dir = out / "jsonl" / key
    tele_dir.mkdir(parents=True, exist_ok=True)
    before = {p.name for p in tele_dir.glob("*.jsonl")}
    env = os.environ.copy()
    env["XDG_DATA_HOME"] = str(profile)
    env["APPDATA"] = str(profile)
    env["CQB_BATCH_MISSION"] = str(mission)
    env["CQB_BATCH_SEED"] = str(seed)
    env["CQB_BATCH_FRAMES"] = str(frames)
    env["CQB_TELEMETRY_DIR"] = str(tele_dir)
    cmd = [str(godot), "--headless", "--fixed-fps", "60", "--path", str(root),
           "res://tests/telemetry/batch_driver.tscn"]
    if mission == 1:
        cmd += ["--", "--depot-seed=%d" % seed]
    log_path = out / "logs" / ("%s_r%02d.log" % (key, rnd))
    log_path.parent.mkdir(parents=True, exist_ok=True)
    timed_out = False
    try:
        with log_path.open("w", encoding="utf-8") as stream:
            proc = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT,
                                  env=env, timeout=timeout)
        code = proc.returncode
    except subprocess.TimeoutExpired:
        code = 124
        timed_out = True
    text = log_path.read_text(encoding="utf-8", errors="replace").replace("\r\n", "\n")
    done = None
    m = DONE_RE.findall(text)
    if m:
        try:
            done = json.loads(m[-1])
        except json.JSONDecodeError:
            done = None
    after = {p.name for p in tele_dir.glob("*.jsonl")}
    new_files = sorted(after - before)
    errors = len(re.findall(r"(?m)^(?:SCRIPT ERROR:|ERROR:)", text))
    return {"map": key, "mission": mission, "round": rnd, "seed": seed,
            "exit_code": code, "timeout": timed_out, "done": done,
            "new_jsonl": new_files, "engine_errors": errors,
            "log": str(log_path)}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--godot", required=True)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--maps", default="0,1,2,3,4,5")
    ap.add_argument("--rounds", type=int, default=30)
    ap.add_argument("--parallel", type=int, default=3)
    ap.add_argument("--frames", type=int, default=15000)
    ap.add_argument("--seed-base", type=int, default=20261200)
    ap.add_argument("--timeout", type=int, default=600)
    ap.add_argument("--only", default="", help="只跑指定局，如 0:0,3:1（map:round）")
    args = ap.parse_args()

    root = Path(__file__).resolve().parents[2]
    godot = Path(args.godot)
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)

    jobs = []
    if args.only:
        for pair in args.only.split(","):
            mid, rnd = pair.split(":")
            jobs.append((int(mid), int(rnd)))
    else:
        for mid in [int(x) for x in args.maps.split(",")]:
            for rnd in range(args.rounds):
                jobs.append((mid, rnd))

    results = []
    results_path = out / "batch_results.json"
    if results_path.exists():
        results = json.loads(results_path.read_text(encoding="utf-8"))
    done_keys = {(r["mission"], r["round"]) for r in results
                 if r.get("done") is not None}
    todo = [(m, r) for (m, r) in jobs if (m, r) not in done_keys]
    print("jobs=%d todo=%d (skip done=%d)" % (len(jobs), len(todo), len(jobs) - len(todo)),
          flush=True)

    def work(job):
        mid, rnd = job
        seed = args.seed_base + mid * 1000 + rnd
        return run_job(godot, root, out, mid, rnd, seed, args.frames, args.timeout)

    with ThreadPoolExecutor(max_workers=args.parallel) as ex:
        futs = {ex.submit(work, j): j for j in todo}
        for fut in as_completed(futs):
            row = fut.result()
            results.append(row)
            results_path.write_text(json.dumps(results, indent=1), encoding="utf-8")
            d = row["done"] or {}
            print("done %s r%02d exit=%s kills=%s handled=%s frames=%s jsonl=%d err=%d"
                  % (row["map"], row["round"], row["exit_code"], d.get("kills"),
                     d.get("handled"), d.get("frames"), len(row["new_jsonl"]),
                     row["engine_errors"]), flush=True)

    ok = sum(1 for r in results if r.get("done") is not None and r["new_jsonl"])
    print("BATCH SUMMARY: %d/%d rounds produced telemetry" % (ok, len(jobs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
