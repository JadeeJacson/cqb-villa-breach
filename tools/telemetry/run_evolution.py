#!/usr/bin/env python3
"""Bot 学习 P2 · 进化主循环（离线工具，不被游戏运行时引用）。

设计 6.2/6.3/6.4 的可执行落地，偏差全部在此与报告中明示：

- 基因组 = 件1 实测 mapped 的 19 参数 × 3 兵种 = 57 基因（9 个设计
  参数无对应机制、unmapped，不进基因组）。域以设计 6.2 为准，设计域
  不含现行值时以「初始 = 现值」优先扩域（vision_range/reaction/
  burst_gap/burst_len(marksman)，报告注明）；reaction_ms 域下限
  230ms 仍高于公平红线 aim_settle 150ms（该参数本身 unmapped）。
- 一个个体 = 三兵种参数组打包的完整守方档案，适应度按整队打。
- 单局得分逐字照 6.4 公式（守方视角）；个体适应度 = 当代 3 局中位数
  （6.3 防运气局口径）。攻守交换在本书架构下不可行（BotProfile 只
  参数化守方敌人，攻方恒为脚本玩家队），故只打守方局——见报告。
- 协议：精英保留 8（6.3 原文）、均匀交叉、高斯变异 σ = 域宽 5%
  （逐基因 30% 概率施加）、每 10 代注入 4 随机、每 5 代复古赛。
- 地图池：训练别墅/北仓 + 第三槽轮换（商场/教学楼/旅馆——商场属
  训练池、教学楼/旅馆属验证池轮换抽样，照 6.4 三分）；电视台（5）
  硬编码排除并在启动时自证（池里出现 5 直接退出）。
- 规模（实测驱动，见报告定标）：种群 12、每代 3 局/个体、计划 8 代，
  墙钟预算守卫（--budget-hours，默认 9）：超时不开启新一代。
  商场局单局帧上限 9000（150 模拟秒）：操作员跨层未通（P1 已知），
  250s 与 150s 的可处理数同为个位数，信号同源、墙钟省 40%；
  其余图 15000。首轮 gen0 跑 28 分钟仅完 2/36 局后按此定标重开
  （未消费任何适应度结果，公式与协议未动）。
  v2 定标（首轮重开后实测再收缩）：商场在 4 并行下单局 269–894s、
  6 局全 timeout 且操作员仅处理个位数敌人（近零信号），一代 36 局
  按当时速率需约 5 小时。故每代改 2 局（别墅+北仓，两张操作员能
  打完、守方有真实交火的图），商场退出训练轮换、只进验收赛（双方
  同条件）；教学楼/旅馆验证轮换一并取消（验证职能由复古赛与验收
  的留出图承担）。计划代数改 10 代、预算守卫由调用方给 5.5h。
  设计原案 48×12×40 在本沙箱单局 228–604s 的实测下需数百小时，
  不可达，按工单「宁小而跑完」缩减并如实记录。
- 断点续跑：state.json 落盘种群与历史，重跑同命令即续。

用法：
  python3 tools/telemetry/run_evolution.py --godot <Godot 4.7.2> \
      --work ~/workspace/bot_learning_design/evolution/run1 \
      [--pop 12] [--gens 8] [--parallel 4] [--budget-hours 9]
"""
import argparse
import json
import math
import random
import statistics
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from run_tournament import run_job  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
BASELINE_PATH = ROOT / "data/telemetry/bot_profiles/baseline_v0.json"
CLASSES = ("infantry", "rusher", "marksman")
HELD_OUT_MAP = 5  # 电视台：进化全程禁用

# 基因域（lo, hi, is_int）：设计 6.2，扩域处见文件头注
GENOME = {
    "vision_cone_cos": (0.5, 0.9, False),
    "vision_range_m": (10.0, 40.0, False),
    "hear_gain": (0.7, 1.5, False),
    "reaction_ms": (230.0, 1150.0, False),
    "peripheral_alert": (0.5, 1.5, False),
    "burst_len": (2, 6, True),
    "burst_gap_ms": (0.0, 600.0, False),
    "peek_time_s": (0.4, 1.6, False),
    "peek_cooldown_s": (0.5, 3.0, False),
    "cover_score_w_dist": (0.0, 2.0, False),
    "cover_score_w_height": (0.0, 2.0, False),
    "cover_score_w_angle": (0.0, 2.0, False),
    "advance_speed_pref": (0.7, 1.2, False),
    "retreat_hp_frac": (0.1, 0.5, False),
    "grenade_cooldown_s": (4.0, 20.0, False),
    "callout_radius_m": (6.0, 25.0, False),
    "morale_hit": (0.5, 1.5, False),
    "morale_recover_s": (3.0, 15.0, False),
    "surrender_threshold": (0.7, 1.3, False),
}
INT_FLOOR = {"marksman": {"burst_len": 1}}  # 射手单发是现行机制，域下限例外


def clamp_gene(cls, key, v):
    lo, hi, is_int = GENOME[key]
    lo = INT_FLOOR.get(cls, {}).get(key, lo)
    v = max(lo, min(hi, v))
    if is_int:
        v = int(round(v))
    return round(float(v), 4) if not is_int else v


def baseline_genes():
    prof = json.loads(BASELINE_PATH.read_text(encoding="utf-8"))
    genes = {}
    for cls in CLASSES:
        seg = prof["classes"][cls]
        genes[cls] = {k: seg[k] for k in GENOME}
    return genes, prof["classes"]["buddy"]


def mutate(rng, genes, sigma_frac=0.05, prob=0.3):
    out = {}
    for cls in CLASSES:
        seg = {}
        for k, (lo, hi, _i) in GENOME.items():
            v = genes[cls][k]
            if rng.random() < prob:
                v = v + rng.gauss(0.0, sigma_frac * (hi - lo))
            seg[k] = clamp_gene(cls, k, v)
        out[cls] = seg
    return out


def crossover(rng, a, b):
    out = {}
    for cls in CLASSES:
        out[cls] = {k: (a[cls][k] if rng.random() < 0.5 else b[cls][k]) for k in GENOME}
    return out


def random_genes(rng):
    out = {}
    for cls in CLASSES:
        seg = {}
        for k, (lo, hi, is_int) in GENOME.items():
            lo2 = INT_FLOOR.get(cls, {}).get(k, lo)
            v = rng.randint(int(lo2), int(hi)) if is_int else rng.uniform(lo2, hi)
            seg[k] = clamp_gene(cls, k, v)
        out[cls] = seg
    return out


def write_profile(profiles_dir: Path, ind_id: str, genes, buddy_seg, derived: str):
    prof = {"profile_id": ind_id, "derived_from": derived, "version": 1,
            "classes": {cls: dict(genes[cls]) for cls in CLASSES}}
    prof["classes"]["buddy"] = buddy_seg  # 搭档段逐字复制基线，攻方恒定
    profiles_dir.mkdir(parents=True, exist_ok=True)
    (profiles_dir / (ind_id + ".json")).write_text(
        json.dumps(prof, ensure_ascii=False, indent=1), encoding="utf-8")


def match_score(rec) -> float:
    """设计 6.4 单局得分（守方视角），逐项对应公式。"""
    if not rec.get("done"):
        return -500.0
    held = 1.0 if rec.get("winner") != "attack" else 0.0
    return (100.0 * held
            + 4.0 * rec.get("kills_by_defense", 0)
            - 3.0 * rec.get("kills_by_attack", 0)
            + 0.5 * (rec.get("dmg_by_defense", 0.0) / 10.0)
            - 0.3 * (rec.get("dmg_by_attack", 0.0) / 10.0)
            - 2.0 * rec.get("stuck_defense", 0)
            - 1.0 * rec.get("throws_ineffective_defense", 0)
            - 0.1 * rec.get("sim_seconds", 0.0) * 0.1
            - 10.0 * rec.get("ff_events_defense", 0))


def behavior_check(records):
    """当代最优的行为体检：带外只标记待审、不自动晋级（6.4）。"""
    ok = [r for r in records if r.get("done")]
    if not ok:
        return {"flags": ["no_completed_matches"], "review_required": True}
    engage = statistics.mean(r.get("engage_dist_defense_mean", 0.0) for r in ok)
    stuck = statistics.mean(r.get("stuck_defense", 0.0) for r in ok)
    throws = statistics.mean(r.get("throws_defense", 0.0) for r in ok)
    cover = statistics.mean(r.get("cover_occupancy_end", 0.0) for r in ok)
    flags = []
    if not (1.0 <= engage <= 22.0):
        flags.append("engage_dist_out_of_band:%.2f" % engage)
    if stuck > 35.0:
        flags.append("stuck_high:%.1f" % stuck)
    return {"engage_dist_mean": round(engage, 2), "stuck_per_match": round(stuck, 1),
            "throws_per_match": round(throws, 2), "cover_occupancy_end": round(cover, 3),
            "flags": flags, "review_required": bool(flags)}


def gen_match_plan(gen):
    # v2 定标（见文件头注）：每代 2 局 = 别墅 + 北仓。
    maps = [0, 1]
    assert HELD_OUT_MAP not in maps, "留出图电视台混入地图池"
    seeds = [880000 + gen * 1000 + s * 100 + 17 for s in range(2)]
    return maps, seeds, gen % 3


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--godot", required=True)
    ap.add_argument("--work", required=True, type=Path)
    ap.add_argument("--pop", type=int, default=12)
    ap.add_argument("--gens", type=int, default=8)
    ap.add_argument("--parallel", type=int, default=4)
    ap.add_argument("--budget-hours", type=float, default=9.0)
    ap.add_argument("--frames", type=int, default=15000)
    ap.add_argument("--timeout", type=int, default=1800)
    args = ap.parse_args()
    assert HELD_OUT_MAP == 5

    work = args.work
    work.mkdir(parents=True, exist_ok=True)
    profiles_dir = work / "profiles"
    tour_out = work / "tournament"
    state_path = work / "state.json"
    log_path = work / "evolution_log.jsonl"
    base_genes, buddy_seg = baseline_genes()
    rng = random.Random(20261106)

    if state_path.exists():
        state = json.loads(state_path.read_text(encoding="utf-8"))
        print("resume at gen", state["next_gen"], flush=True)
    else:
        pop = [{"id": "g0i0", "genes": base_genes, "origin": "baseline"}]
        for i in range(1, args.pop):
            pop.append({"id": "g0i%d" % i, "genes": mutate(rng, base_genes, 0.08, 0.7),
                        "origin": "baseline_mutant"})
        state = {"next_gen": 0, "population": pop, "history": [],
                 "ancestors": {}, "started_at": time.time(), "elapsed_before": 0.0}
    t_start = time.time() - float(state.get("elapsed_before", 0.0))

    def elapsed():
        return time.time() - t_start

    while state["next_gen"] < args.gens:
        gen = state["next_gen"]
        if gen > 0 and elapsed() > args.budget_hours * 3600:
            print("budget guard: stop before gen", gen, flush=True)
            break
        pop = state["population"]
        for ind in pop:
            write_profile(profiles_dir, ind["id"], ind["genes"], buddy_seg,
                          "evo_gen%d" % gen)
        maps, seeds, route = gen_match_plan(gen)
        jobs = [(ind, maps[s], seeds[s], route) for ind in pop for s in range(len(maps))]
        # 长局先发（商场 > 北仓 > 教学楼 > 旅馆 > 别墅的实测墙钟序），
        # 减少一代收尾被单个商场局拖住的尾延迟。
        cost = {3: 5, 1: 4, 4: 3, 2: 2, 0: 1}
        jobs.sort(key=lambda j: -cost[j[1]])
        print("gen %d: %d matches (maps %s route %d)" % (gen, len(jobs), maps, route), flush=True)
        results = {}
        with ThreadPoolExecutor(max_workers=args.parallel) as pool:
            futs = {pool.submit(run_job, Path(args.godot), ROOT, tour_out, m, sd, rt,
                                ind["id"], 9000 if m == 3 else args.frames,
                                args.timeout, str(profiles_dir)): ind["id"]
                    for (ind, m, sd, rt) in jobs}
            for fut in as_completed(futs):
                rec = fut.result()
                results.setdefault(futs[fut], []).append(rec)
        scored = []
        for ind in pop:
            recs = results.get(ind["id"], [])
            scores = [match_score(r) for r in recs]
            fit = statistics.median(scores) if scores else -500.0
            scored.append({"id": ind["id"], "fitness": fit, "scores": scores,
                           "matches": len(recs)})
        scored.sort(key=lambda x: -x["fitness"])
        best_id = scored[0]["id"]
        best_ind = next(i for i in pop if i["id"] == best_id)
        check = behavior_check(results.get(best_id, []))
        med = statistics.median(s["fitness"] for s in scored)
        entry = {"gen": gen, "best": scored[0], "median_fitness": med,
                 "ranking": scored, "behavior_check_best": check,
                 "elapsed_hours": round(elapsed() / 3600.0, 2)}
        # 复古赛：每 5 代与祖先（gen0 最优）打别墅+北仓配对局
        if gen > 0 and gen % 5 == 0 and state["ancestors"].get("gen0"):
            anc_id = state["ancestors"]["gen0"]
            retro = {}
            for pid in (best_id, anc_id):
                recs = []
                for mi, mp in enumerate((0, 1)):
                    recs.append(run_job(Path(args.godot), ROOT, tour_out, mp,
                                        885000 + gen * 10 + mi, 0, pid,
                                        args.frames, args.timeout, str(profiles_dir)))
                retro[pid] = [match_score(r) for r in recs]
            entry["retro_vs_gen0"] = retro
            print("gen %d retro: best %s vs gen0 %s" % (gen, retro[best_id], retro[anc_id]), flush=True)
        if gen == 0:
            state["ancestors"]["gen0"] = best_id
            # 祖先档案快照（后续代的个体文件会被同名覆盖风险不存在，id 唯一）
        state["history"].append(entry)
        with log_path.open("a", encoding="utf-8") as f:
            f.write(json.dumps(entry, ensure_ascii=False) + "\n")
        snap_dir = work / "snapshots"
        snap_dir.mkdir(exist_ok=True)
        (snap_dir / ("gen_%03d.json" % gen)).write_text(json.dumps(
            {"gen": gen, "population": pop, "ranking": scored},
            ensure_ascii=False, indent=1), encoding="utf-8")
        print("gen %d done: best=%s fit=%.1f median=%.1f flags=%s elapsed=%.2fh" % (
            gen, best_id, scored[0]["fitness"], med, check["flags"], elapsed() / 3600.0), flush=True)
        # 繁殖下一代
        elites = [next(i for i in pop if i["id"] == s["id"]) for s in scored[:8]]
        nxt = [{"id": "g%di%d" % (gen + 1, n), "genes": e["genes"],
                "origin": "elite_from_" + e["id"]}
               for n, e in enumerate(elites)]
        slot = len(nxt)
        inject = (gen + 1) % 10 == 0
        while slot < args.pop:
            if inject and slot >= args.pop - 4:
                nxt.append({"id": "g%di%d" % (gen + 1, slot), "genes": random_genes(rng),
                            "origin": "random_injection"})
            else:
                a, b = rng.sample(elites, 2)
                child = mutate(rng, crossover(rng, a["genes"], b["genes"]))
                nxt.append({"id": "g%di%d" % (gen + 1, slot), "genes": child,
                            "origin": "cross_%s_x_%s" % (a["id"], b["id"])})
            slot += 1
        state["population"] = nxt
        state["next_gen"] = gen + 1
        state["elapsed_before"] = elapsed()
        state_path.write_text(json.dumps(state, ensure_ascii=False, indent=1), encoding="utf-8")

    summary = {"gens_completed": state["next_gen"],
               "history": [{"gen": h["gen"], "best_id": h["best"]["id"],
                            "best_fitness": h["best"]["fitness"],
                            "median_fitness": h["median_fitness"],
                            "behavior_flags": h["behavior_check_best"]["flags"]}
                           for h in state["history"]],
               "ancestors": state["ancestors"],
               "total_elapsed_hours": round(elapsed() / 3600.0, 2)}
    (work / "evolution_summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=1), encoding="utf-8")
    print("evolution done:", json.dumps(summary["history"], ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
