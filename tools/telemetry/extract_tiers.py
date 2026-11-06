#!/usr/bin/env python3
"""Bot 学习 P2 · 四档产物提取（离线工具）。

照设计 6.5 从进化快照提取难度四档：
  rookie  = gen0 基线 = baseline_v0 本身（已在仓，不重复写）
  veteran = 中段代（末代//2）最优个体
  elite   = 末代最优个体
  ace     = elite + 协同组参数取末代前 8 精英的中位值
协同组（本书定义，报告注明）：callout_radius_m / morale_hit /
morale_recover_s（三兵种）——喊话协同与士气互相支撑类参数。
buddy 段四档一律逐字复制 baseline（搭档不参与难度分化）。

用法：
  python3 tools/telemetry/extract_tiers.py --run ~/workspace/bot_learning_design/evolution/run1 \
      [--out-dir data/telemetry/bot_profiles]
"""
import argparse
import json
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CLASSES = ("infantry", "rusher", "marksman")
COORD_GENES = ("callout_radius_m", "morale_hit", "morale_recover_s")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--run", required=True, type=Path)
    ap.add_argument("--out-dir", type=Path, default=ROOT / "data/telemetry/bot_profiles")
    args = ap.parse_args()

    snaps = sorted((args.run / "snapshots").glob("gen_*.json"))
    assert snaps, "no snapshots"
    parsed = [json.loads(p.read_text(encoding="utf-8")) for p in snaps]
    last = parsed[-1]
    mid = parsed[(len(parsed) - 1) // 2]  # 中段代（2 代时即 gen0 代最优）
    base = json.loads((ROOT / "data/telemetry/bot_profiles/baseline_v0.json").read_text(encoding="utf-8"))
    buddy = base["classes"]["buddy"]

    def best_of(snap):
        best_id = snap["ranking"][0]["id"]
        return next(i for i in snap["population"] if i["id"] == best_id)

    def write(pid, genes, derived):
        prof = {"profile_id": pid, "derived_from": derived, "version": 1,
                "classes": {cls: dict(genes[cls]) for cls in CLASSES}}
        prof["classes"]["buddy"] = buddy
        (args.out_dir / (pid + ".json")).write_text(
            json.dumps(prof, ensure_ascii=False, indent=1), encoding="utf-8")
        print("wrote", pid, "<-", derived)

    # rookie = gen0 基线本身：写真实文件（内容与 baseline_v0 逐值同，
    # profile_id 改 rookie，难度映射按此 id 引用）
    rookie = {"profile_id": "rookie", "derived_from": "gen0_baseline(=baseline_v0)",
              "version": 1, "classes": base["classes"]}
    (args.out_dir / "rookie.json").write_text(
        json.dumps(rookie, ensure_ascii=False, indent=1), encoding="utf-8")
    print("wrote rookie <- baseline_v0 copy")
    vet = best_of(mid)
    eli = best_of(last)
    write("veteran", vet["genes"], "evo_gen%d_best(%s)" % (mid["gen"], vet["id"]))
    write("elite", eli["genes"], "evo_gen%d_best(%s)" % (last["gen"], eli["id"]))

    top8 = last["ranking"][:8]
    by_id = {i["id"]: i for i in last["population"]}
    ace_genes = {cls: dict(eli["genes"][cls]) for cls in CLASSES}
    for cls in CLASSES:
        for g in COORD_GENES:
            vals = [by_id[s["id"]]["genes"][cls][g] for s in top8]
            ace_genes[cls][g] = round(statistics.median(vals), 4)
    write("ace", ace_genes, "evo_gen%d_best+coord_median_top8(%s)" % (last["gen"], eli["id"]))
    print("tiers extracted from gens 0..%d (mid=%d)" % (last["gen"], mid["gen"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
