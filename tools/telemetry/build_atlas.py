#!/usr/bin/env python3
"""Bot 学习 P1 · 六图图册流水线（离线工具，不被游戏运行时引用）。

吃 run_batch.py 的输出目录，对每张图依次：
  1. build_heatmap.py 产 heatmap_data.json + 6 张 PNG
     （运行时 meta 没带房间表的图，用关卡数据文件 --rooms-json 补算，
      逐图在 ATLAS_SUMMARY 里注明来源；教学楼的房间表由 campus 数据
      按 position±shell/2 现场推导，推导规则写进产物旁的 rooms_derived.json）
  2. 提取站位池（作者站位优先；别墅/商场用遥测反推口径，逐图标注）
  3. build_defense_plan.py 产 defense_plan.json（带决定性自校验）
最后写 ATLAS_SUMMARY.md（逐图账 + DefensePlan 权重审查表）。

用法：
  python3 tools/telemetry/build_atlas.py --batch-dir <run_batch 输出> \
      --atlas-dir ~/workspace/bot_learning_design/samples/atlas
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOLS = Path(__file__).resolve().parent
MAPS = [
    (0, "villa", "夜袭别墅"),
    (1, "depot", "北仓重置"),
    (2, "motel", "双环旅馆"),
    (3, "mall", "商场重置"),
    (4, "classroom", "放学后教学楼"),
    (5, "tv_station", "深夜电视台"),
]
PLAN_SEED_BASE = 2026100


def load_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def meta_of(jsonl: Path):
    for line in jsonl.read_text(encoding="utf-8").splitlines():
        if line.strip():
            row = json.loads(line)
            if row.get("type") == "meta":
                return row
    return {}


def classroom_rooms() -> dict:
    """教学楼房间表：campus.json 的房间只有 position+shell_size，
    按 position ± shell/2 推 bounds（yaw 只有 0/180，轴向不变）；
    楼层高程取同层房间 position.y 的众数。推导口径，非原始数据。"""
    campus = load_json(ROOT / "data/levels/classroom/classroom.campus.json")
    floors = {}
    for r in campus["rooms"]:
        floors.setdefault(r["floor"], set()).add(r["position"][1])
    floor_rows = [{"id": str(f), "elevation": sorted(v)[0]} for f, v in sorted(floors.items())]
    rooms = []
    skipped = 0
    for r in campus["rooms"]:
        if r.get("yaw_deg", 0.0) not in (0.0, 180.0):
            skipped += 1
            continue
        x, _y, z = r["position"]
        w, _h, d = r["shell_size"]
        rooms.append({"id": r["id"], "floor": str(r["floor"]),
                      "bounds": [x - w / 2, x + w / 2, z - d / 2, z + d / 2]})
    return {"floors": floor_rows, "rooms": rooms, "derived_from": "classroom.campus.json",
            "derivation": "bounds = position ± shell_size/2 (yaw in {0,180}); floor elevation = campus position.y per floor",
            "skipped_non_axis_aligned": skipped}


def _anchor_pos(v):
    """spec.anchors 的值有两种形状：裸位置 [x,y,z] 或 {"position": [x,y,z]}。"""
    return v["position"] if isinstance(v, dict) else v


def stations_for(key: str, map_dir: Path, jsonl_files) -> dict | None:
    """返回 {path, source, count} 或 None（走生成器的 --jsonl 反推）。"""
    if key == "depot":
        d = load_json(ROOT / "data/levels/depot_reset.json")
        rows = [{"id": a["id"], "pos": a["position"]} for a in d["anchors"]
                if a.get("role") == "hold"]
        src = "authored"
    elif key in ("motel", "classroom", "tv_station"):
        spec_path = {"motel": "data/levels/motel_ring/motel.mission.json",
                     "classroom": "data/levels/classroom/classroom.mission.json",
                     "tv_station": "data/levels/tv_station/tv_station.mission.json"}[key]
        spec = load_json(ROOT / spec_path)
        anchors = spec.get("anchors", {})
        rows = []
        seen = set()
        for e in spec.get("enemies", []):
            aid = e["anchor"]
            if aid in seen or aid not in anchors:
                continue
            seen.add(aid)
            rows.append({"id": aid, "pos": _anchor_pos(anchors[aid])})
        src = "authored"
    else:
        return None     # villa / mall: 站位不在单一数据文件里，用遥测反推
    if not rows:
        return None
    p = map_dir / "stations.json"
    p.write_text(json.dumps({"stations": rows, "source": src}, ensure_ascii=False, indent=1),
                 encoding="utf-8")
    return {"path": p, "source": src, "count": len(rows)}


def patrols_for(key: str, map_dir: Path) -> Path | None:
    spec_path = {"classroom": "data/levels/classroom/classroom.mission.json",
                 "tv_station": "data/levels/tv_station/tv_station.mission.json"}.get(key)
    if not spec_path:
        return None
    spec = load_json(ROOT / spec_path)
    patrols = spec.get("patrols")
    if not patrols:
        return None
    anchors = spec.get("anchors", {})
    rows = []
    for rid, point_ids in patrols.items():
        positions = [_anchor_pos(anchors[pid]) for pid in point_ids if pid in anchors]
        if positions:
            rows.append({"id": rid, "point_ids": point_ids, "positions": positions})
    if not rows:
        return None
    p = map_dir / "patrols.json"
    p.write_text(json.dumps({"patrols": rows, "note": "patrol routes from level spec (spec.patrols)"},
                            ensure_ascii=False, indent=1), encoding="utf-8")
    return p


ROOMS_JSON = {
    "motel": "data/levels/motel_ring/motel.level.json",
    "tv_station": "data/levels/tv_station/tv_station.level.json",
    "mall": "data/levels/mall_reset/mall_reset.level.json",
}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--batch-dir", required=True, type=Path)
    ap.add_argument("--atlas-dir", required=True, type=Path)
    args = ap.parse_args()
    batch = args.batch_dir.resolve()
    atlas = args.atlas_dir.resolve()
    atlas.mkdir(parents=True, exist_ok=True)

    results = []
    if (batch / "batch_results.json").exists():
        results = load_json(batch / "batch_results.json")

    summary = ["# 六图遥测图册汇总（ATLAS_SUMMARY）", "",
               "驱动口径：tests/telemetry/batch_driver（正式入口 + 生产 Player/AI + 战斗清扫，",
               "不做物证/人质/撤离的完整任务结算；一局在敌人处理完/玩家阵亡/15000 帧上限先到时结束）。",
               "样本是脚本操作员的清扫轨迹，不是真人路线；流线/房间结论按此口径读。", ""]
    review_rows = []

    for mission, key, label in MAPS:
        map_dir = atlas / key
        map_dir.mkdir(parents=True, exist_ok=True)
        files = sorted((batch / "jsonl" / key).glob("*.jsonl"))
        rows = [r for r in results if r["mission"] == mission]
        produced = [r for r in rows if r.get("done") is not None and r["new_jsonl"]]
        failed = [r for r in rows if r not in produced]
        end_reasons = {"sweep_complete": 0, "operator_dead": 0, "frame_cap": 0, "gm_ended": 0}
        handled_sum = 0
        enemies_sum = 0
        for r in produced:
            d = r["done"]
            handled_sum += d.get("handled", 0)
            enemies_sum += d.get("enemies_total", 0)
            if d.get("resolved"):
                end_reasons["sweep_complete"] += 1
            elif d.get("player_dead"):
                end_reasons["operator_dead"] += 1
            elif d.get("frames", 0) >= 15000:
                end_reasons["frame_cap"] += 1
            else:
                end_reasons["gm_ended"] += 1
        entry = {"map": key, "label": label, "attempted": len(rows),
                 "produced": len(produced), "jsonl_files": len(files),
                 "end_reasons": end_reasons,
                 "handled_sum": handled_sum, "enemies_sum": enemies_sum}
        if not files:
            entry["error"] = "no jsonl produced"
            summary.append("## %s（%s）\n\n- ⚠️ 无遥测文件产出，见失败局日志。\n" % (key, label))
            review_rows.append(entry)
            continue

        meta = meta_of(files[0])
        # 房间表来源决策：meta 自带 → 不传；否则用关卡数据文件补算
        rooms_arg = None
        rooms_note = "meta"
        if not meta.get("rooms"):
            if key == "classroom":
                derived = classroom_rooms()
                rp = map_dir / "rooms_derived.json"
                rp.write_text(json.dumps(derived, ensure_ascii=False, indent=1), encoding="utf-8")
                rooms_arg = rp
                rooms_note = "campus 推导（position±shell/2）"
            elif key in ROOMS_JSON:
                rooms_arg = ROOT / ROOMS_JSON[key]
                rooms_note = ROOMS_JSON[key]
            else:
                rooms_note = "none"

        cmd = [sys.executable, str(TOOLS / "build_heatmap.py")]
        cmd += [str(f) for f in files]
        cmd += ["--out", str(map_dir)]
        if rooms_arg:
            cmd += ["--rooms-json", str(rooms_arg)]
        run = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8")
        if run.returncode != 0:
            entry["error"] = "heatmap failed: " + run.stderr.strip()[-300:]
            summary.append("## %s（%s）\n\n- ⚠️ heatmap 生成失败：%s\n" % (key, label, entry["error"]))
            review_rows.append(entry)
            continue
        hm = load_json(map_dir / "heatmap_data.json")
        entry.update({
            "rounds": hm["rounds"],
            "samples": sum(hm["samples_per_round"]),
            "events": hm["event_counts"],
            "rooms_source": hm["rooms_source"],
            "rooms_note": rooms_note,
            "rooms_count": len(hm["rooms"]),
            "cover_mode": hm["cover"]["mode"],
            "doors_total": hm["doors"]["total"],
            "doors_top_share": hm["doors"]["by_cell"][0]["share"] if hm["doors"]["by_cell"] else 0.0,
            "stuck_derived": len(hm["stuck_derived"]),
        })

        # DefensePlan
        st = stations_for(key, map_dir, files)
        plan_cmd = [sys.executable, str(TOOLS / "build_defense_plan.py"),
                    str(map_dir / "heatmap_data.json"),
                    "--seed", str(PLAN_SEED_BASE + mission),
                    "--out", str(map_dir / "defense_plan.json"),
                    "--verify-determinism"]
        if st:
            plan_cmd += ["--stations-json", str(st["path"])]
            entry["stations_source"] = st["source"]
            entry["stations_count"] = st["count"]
        else:
            plan_cmd += ["--jsonl"] + [str(f) for f in files]
            entry["stations_source"] = "telemetry_derived"
        patrol_path = patrols_for(key, map_dir)
        if patrol_path:
            plan_cmd += ["--patrols-json", str(patrol_path)]
        prun = subprocess.run(plan_cmd, capture_output=True, text=True, encoding="utf-8")
        if prun.returncode != 0:
            entry["plan_error"] = prun.stderr.strip()[-300:]
        else:
            plan = load_json(map_dir / "defense_plan.json")
            a = plan["audit"]
            entry["plan"] = {
                "stations": a["station_count"], "max_mult": a["max_multiplier"],
                "min_mult": a["min_multiplier"], "entropy": a["weight_entropy"],
                "bands": a["bands"], "floored": a["floored_count"],
                "patrol_adjusted": a["patrol_adjusted"],
                "throwable": a["throwable_triggered"],
                "digest": plan["digest"],
            }
            if "stations_count" not in entry:
                entry["stations_count"] = a["station_count"]
            entry["determinism"] = "OK" if "determinism: OK" in prun.stdout else "?"

        ev = entry["events"]
        summary.append("## %s（%s）" % (key, label))
        summary.append("")
        summary.append("- 跑测：尝试 %d 局，产出 %d 局（JSONL %d 份）%s" % (
            entry["attempted"], entry["produced"], entry["jsonl_files"],
            ("；失败/未产出局：" + ", ".join("r%02d(exit=%s%s)" % (
                r["round"], r["exit_code"], ",timeout" if r["timeout"] else "")
                for r in failed)) if failed else ""))
        er = entry["end_reasons"]
        summary.append("- 结束原因：清扫完成 %d / 操作员阵亡 %d / gm 提前结算 %d / 帧上限 %d；"
                       "敌人处理合计 %d/%d（gm 提前结算多为任务失败条件触发，如人质损失——"
                       "清扫驱动不做人质保护，此口径下属预期）" % (
                           er["sweep_complete"], er["operator_dead"], er["gm_ended"],
                           er["frame_cap"], entry["handled_sum"], entry["enemies_sum"]))
        summary.append("- 轨迹采样 %d；事件 shot %d / hit %d / kill %d / first_contact %d / door_breach %d / throwable %d" % (
            entry["samples"], ev.get("shot", 0), ev.get("hit", 0), ev.get("kill", 0),
            ev.get("first_contact", 0), ev.get("door_breach", 0), ev.get("throwable", 0)))
        summary.append("- 房间层：%d 间，来源 %s（%s）；掩体口径 %s；stuck 推导 %d 条" % (
            entry["rooms_count"], entry["rooms_source"], rooms_note,
            entry["cover_mode"], entry["stuck_derived"]))
        summary.append("- 门格：door_breach 共 %d，最大格占比 %.3f" % (
            entry["doors_total"], entry["doors_top_share"]))
        if ev.get("shot", 0) == 0 and ev.get("kill", 0) == 0:
            summary.append("- ⚠️ 异常：零交火图（shot=kill=0），先查驱动/记录再读其它指标。")
        if "plan" in entry:
            p = entry["plan"]
            summary.append("- DefensePlan：站位 %d（口径 %s），倍率 max %.2f / min %.2f，熵 %.3f，"
                           "高/中/低 %d/%d/%d，保底触发 %d，巡逻上调 %d，投掷微调 %s，决定性 %s" % (
                               p["stations"], entry["stations_source"], p["max_mult"], p["min_mult"],
                               p["entropy"], p["bands"]["high"], p["bands"]["mid"], p["bands"]["low"],
                               p["floored"], p["patrol_adjusted"],
                               "触发" if p["throwable"] else "未触发", entry.get("determinism", "?")))
        elif "plan_error" in entry:
            summary.append("- ⚠️ DefensePlan 生成失败：%s" % entry["plan_error"])
        summary.append("")
        review_rows.append(entry)

    summary.append("## DefensePlan 权重审查表")
    summary.append("")
    summary.append("| 图 | 站位口径 | 站位数 | max 倍率 | min 倍率 | 熵 | 高/中/低 | 保底 | 巡逻上调 | 投掷微调 |")
    summary.append("|---|---|---|---|---|---|---|---|---|---|")
    for e in review_rows:
        p = e.get("plan")
        if not p:
            summary.append("| %s | %s | – | – | – | – | – | – | – | – |" % (
                e["map"], e.get("stations_source", "?")))
            continue
        summary.append("| %s | %s | %d | %.2f | %.2f | %.3f | %d/%d/%d | %d | %d | %s |" % (
            e["map"], e.get("stations_source", "?"), p["stations"], p["max_mult"],
            p["min_mult"], p["entropy"], p["bands"]["high"], p["bands"]["mid"],
            p["bands"]["low"], p["floored"], p["patrol_adjusted"],
            "触发" if p["throwable"] else "—"))
    summary.append("")
    summary.append("审查读法：max 倍率贴 2.0 上限且高档站位扎堆 = 路线热度过度集中，"
                   "接线前要人工看该图热力图复核；min 倍率在本公式下限为 1.0（只有增益、无惩罚项），"
                   "保底规则是为将来惩罚项预留的硬约束，本批触发 0 属预期。")
    (atlas / "ATLAS_SUMMARY.md").write_text("\n".join(summary) + "\n", encoding="utf-8")
    (atlas / "atlas_review.json").write_text(
        json.dumps(review_rows, ensure_ascii=False, indent=1), encoding="utf-8")
    print("atlas written to", atlas)
    for e in review_rows:
        print(e["map"], "produced", e.get("produced"), "rounds", e.get("rounds"),
              "error" in e and e["error"] or "")
    return 0


if __name__ == "__main__":
    sys.exit(main())
