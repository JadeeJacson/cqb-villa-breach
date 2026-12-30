#!/usr/bin/env python3
"""Bot 学习 P2 · 锦标赛编排器（离线工具，不被游戏运行时引用）。

一局一进程跑 tests/telemetry/tournament_driver.tscn：攻方 = 通用操作员
+ 生产 Buddy AI（固定口径），守方 = --def-profile 指定的 BotProfile。
固定种子组、断点续跑（results/<match_id>.json 已存在即跳过），结果
JSON 合并驱动账目与遥测聚合（round_stats）。

用法：
  python3 tools/telemetry/run_tournament.py --godot <Godot 4.7.2> --out <工作目录> \
      --def-profile elite --maps 0,1,3 --seeds 101,102,103 --routes 0,1,2 \
      [--parallel 4] [--frames 15000] [--timeout 900] [--profile-dir <候选档案目录>]

产物（--out 下）：
  results/<match_id>.json   逐局合并结果
  jsonl/<match_id>/*.jsonl  逐局遥测
  logs/<match_id>.log       逐局引擎日志
  tournament_summary.json   全部局汇总（含未跑完的失败记录）
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from round_stats import aggregate_round  # noqa: E402

MAP_KEYS = {0: "villa", 1: "depot", 2: "motel", 3: "mall", 4: "classroom", 5: "tv_station"}
DONE_RE = re.compile(r"\[TOUR-ROUND-DONE\] (\{.*\})")


def match_id(mission: int, seed: int, route: int, def_profile: str) -> str:
    safe = re.sub(r"[^A-Za-z0-9_.-]", "_", def_profile)
    return "%s_s%d_r%d_%s" % (MAP_KEYS[mission], seed, route, safe)


def run_job(godot: Path, root: Path, out: Path, mission: int, seed: int,
            route: int, def_profile: str, frames: int, timeout: int,
            profile_dir: str) -> dict:
    mid = match_id(mission, seed, route, def_profile)
    result_path = out / "results" / (mid + ".json")
    if result_path.exists():
        try:
            prev = json.loads(result_path.read_text(encoding="utf-8"))
            if prev.get("done"):
                prev["skipped"] = True
                return prev
        except json.JSONDecodeError:
            pass
    profile = out / "profiles" / mid
    profile.mkdir(parents=True, exist_ok=True)
    tele_dir = out / "jsonl" / mid
    tele_dir.mkdir(parents=True, exist_ok=True)
    before = {p.name for p in tele_dir.glob("*.jsonl")}
    env = os.environ.copy()
    env["XDG_DATA_HOME"] = str(profile)
    env["APPDATA"] = str(profile)
    env["CQB_TOUR_MISSION"] = str(mission)
    env["CQB_TOUR_SEED"] = str(seed)
    env["CQB_TOUR_ROUTE"] = str(route)
    env["CQB_TOUR_FRAMES"] = str(frames)
    env["CQB_TOUR_DEF_PROFILE"] = def_profile
    env["CQB_TELEMETRY_DIR"] = str(tele_dir)
    if profile_dir:
        env["CQB_BOT_PROFILE_DIR"] = profile_dir
    cmd = [str(godot), "--headless", "--fixed-fps", "60", "--path", str(root),
           "res://tests/telemetry/tournament_driver.tscn"]
    if mission == 1:
        cmd += ["--", "--depot-seed=%d" % seed]
    log_path = out / "logs" / (mid + ".log")
    log_path.parent.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    timed_out = False
    try:
        with log_path.open("w", encoding="utf-8") as stream:
            proc = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT,
                                  env=env, timeout=timeout)
        code = proc.returncode
    except subprocess.TimeoutExpired:
        code = 124
        timed_out = True
    wall = round(time.time() - t0, 1)
    text = log_path.read_text(encoding="utf-8", errors="replace").replace("\r\n", "\n")
    done = None
    m = DONE_RE.findall(text)
    if m:
        try:
            done = json.loads(m[-1])
        except json.JSONDecodeError:
            done = None
    after = sorted(tele_dir.glob("*.jsonl"))
    new_files = [p for p in after if p.name not in before] or after[-1:]
    stats = aggregate_round(new_files[-1]) if new_files else {"jsonl_missing": True}
    errors = len(re.findall(r"(?m)^(?:SCRIPT ERROR:|ERROR:)", text))
    rec = {"match_id": mid, "mission": mission, "map": MAP_KEYS[mission],
           "seed": seed, "route": route, "defender_profile": def_profile,
           "attacker_profile": "operator+buddy_baseline_v0",
           "exit_code": code, "timeout": timed_out, "wall_seconds_total": wall,
           "engine_errors": errors, "done": done is not None, "log": str(log_path)}
    if done:
        rec.update(done)
    rec.update(stats)
    result_path.parent.mkdir(parents=True, exist_ok=True)
    result_path.write_text(json.dumps(rec, ensure_ascii=False, indent=1), encoding="utf-8")
    return rec


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--godot", required=True)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--def-profile", required=True)
    ap.add_argument("--maps", default="0")
    ap.add_argument("--seeds", required=True, help="逗号分隔的种子列表")
    ap.add_argument("--routes", default="0,1,2")
    ap.add_argument("--frames", type=int, default=15000)
    ap.add_argument("--timeout", type=int, default=900)
    ap.add_argument("--parallel", type=int, default=4)
    ap.add_argument("--profile-dir", default="")
    args = ap.parse_args()

    root = Path(__file__).resolve().parents[2]
    out = args.out
    out.mkdir(parents=True, exist_ok=True)
    maps = [int(x) for x in args.maps.split(",") if x != ""]
    seeds = [int(x) for x in args.seeds.split(",") if x != ""]
    routes = [int(x) for x in args.routes.split(",") if x != ""]
    jobs = [(m, s, r) for m in maps for s in seeds for r in routes]
    print("tournament: %d matches, parallel=%d" % (len(jobs), args.parallel), flush=True)
    results = []
    with ThreadPoolExecutor(max_workers=args.parallel) as pool:
        futs = {pool.submit(run_job, Path(args.godot), root, out, m, s, r,
                            args.def_profile, args.frames, args.timeout,
                            args.profile_dir): (m, s, r) for (m, s, r) in jobs}
        for fut in as_completed(futs):
            rec = fut.result()
            results.append(rec)
            print("  %s done=%s winner=%s wall=%ss%s" % (
                rec["match_id"], rec["done"], rec.get("winner"),
                rec["wall_seconds_total"], " (skipped)" if rec.get("skipped") else ""),
                flush=True)
    summary_path = out / "tournament_summary.json"
    summary_path.write_text(json.dumps(results, ensure_ascii=False, indent=1), encoding="utf-8")
    ok = sum(1 for r in results if r["done"])
    print("tournament complete: %d/%d done -> %s" % (ok, len(results), summary_path))
    return 0 if ok == len(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
