#!/usr/bin/env python3
"""Bot 学习 P2 · 验收赛（离线工具）：elite vs rookie 配对守方赛。

口径（与报告一致）：BotProfile 只参数化守方，故「攻守交换」实现为
两档分别守同一组配对种子/路线，交换比 = elite 平均单局得分 /
rookie 平均单局得分（6.4 公式单局分，run_evolution.match_score）。
rookie 均分 <= 0 时比值无定义，改报差值并标注。种子组与进化种子
完全不重叠（本工具种子段 990xxx）。

规模偏差：设计为每图攻守各 50 局；实测单局墙钟 228–604s 下
50×2×4 图 = 400 局不可达，本工具默认每图每档 10 局（5 种子 ×
路线 0/1），偏差与实际值在报告中如实记录。

用法：
  python3 tools/telemetry/run_acceptance.py --godot <Godot 4.7.2> \
      --out ~/workspace/bot_learning_design/evolution/acceptance \
      [--per-map 10] [--parallel 4]
"""
import argparse
import json
import statistics
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from run_tournament import run_job  # noqa: E402
from run_evolution import match_score  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TRAIN_MAPS = [0, 1, 3]     # 别墅/北仓/商场
HELD_OUT_MAP = 5           # 电视台（留出验收）


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--godot", required=True)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--per-map", type=int, default=6)
    ap.add_argument("--parallel", type=int, default=4)
    ap.add_argument("--frames", type=int, default=15000)
    ap.add_argument("--timeout", type=int, default=1800)
    args = ap.parse_args()

    seeds = [990100 + i * 7 for i in range(args.per_map // 2)]
    routes = [0, 1]
    jobs = []
    for mp in TRAIN_MAPS + [HELD_OUT_MAP]:
        for pid in ("elite", "rookie"):
            # rookie 即 baseline_v0（6.5：gen0 基线本身）；守方档案 id
            # 用仓内文件名：rookie 档文件由难度映射引用，验收直接用
            # baseline_v0 打 rookie 侧（同物，报告注明）。
            prof = "baseline_v0" if pid == "rookie" else "elite"
            for sd in seeds:
                for rt in routes[: max(1, args.per_map // len(seeds))]:
                    jobs.append((mp, sd, rt, prof, pid))
    print("acceptance: %d matches" % len(jobs), flush=True)
    results = {}
    with ThreadPoolExecutor(max_workers=args.parallel) as pool:
        futs = {pool.submit(run_job, Path(args.godot), ROOT, args.out, m, sd, rt,
                            prof, 9000 if m in (3, 5) else args.frames,
                            args.timeout, ""): (m, pid)
                for (m, sd, rt, prof, pid) in jobs}
        for fut in as_completed(futs):
            rec = fut.result()
            results.setdefault(futs[fut], []).append(rec)
    report = {}
    for mp in TRAIN_MAPS + [HELD_OUT_MAP]:
        row = {}
        for pid in ("elite", "rookie"):
            recs = results.get((mp, pid), [])
            scores = [match_score(r) for r in recs]
            row[pid] = {"matches": len(recs),
                        "mean_score": round(statistics.mean(scores), 2) if scores else None,
                        "scores": [round(s, 1) for s in scores],
                        "mean_dmg_defense": round(statistics.mean(
                            [r.get("dmg_by_defense", 0.0) for r in recs]), 1) if recs else None,
                        "mean_stuck": round(statistics.mean(
                            [r.get("stuck_defense", 0.0) for r in recs]), 1) if recs else None,
                        "mean_engage_dist": round(statistics.mean(
                            [r.get("engage_dist_defense_mean", 0.0) for r in recs]), 2) if recs else None,
                        "mean_throws": round(statistics.mean(
                            [r.get("throws_defense", 0.0) for r in recs]), 2) if recs else None,
                        "mean_cover_occ": round(statistics.mean(
                            [r.get("cover_occupancy_end", 0.0) for r in recs]), 3) if recs else None}
        e, r = row["elite"]["mean_score"], row["rookie"]["mean_score"]
        row["exchange_ratio"] = (round(e / r, 3) if (e is not None and r is not None and r > 0)
                                 else None)
        row["score_diff"] = (round(e - r, 2) if (e is not None and r is not None) else None)
        row["threshold"] = 1.3 if mp == HELD_OUT_MAP else 1.5
        report["map_%d" % mp] = row
        print("map", mp, json.dumps(row, ensure_ascii=False), flush=True)
    (args.out / "acceptance_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
    print("acceptance done ->", args.out / "acceptance_report.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
