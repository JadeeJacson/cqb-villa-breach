#!/usr/bin/env python3
"""Bot 学习 P1 · DefensePlan 生成器（离线工具，不被游戏运行时引用）。

吃一图的 heatmap_data.json（tools/telemetry/build_heatmap.py 产物）+ 种子，
产 defense_plan.json（格式定稿见同目录 DEFENSE_PLAN_FORMAT.md）。

站位池来源（二选一，产物里 stations_source 逐字标注口径）：
  --stations-json  关卡数据文件提取的作者站位
                   {"stations":[{"id": "...", "pos":[x,y,z]}], "source":"authored"}
  --jsonl <局文件...>  无作者站位时，从遥测里敌方 actor 的首个样本位置
                   跨局聚类反推（telemetry_derived）
巡逻路线（可选）：
  --patrols-json   {"patrols":[{"id":"a1","positions":[[x,y,z],...]}]}
                   无此输入或图无真实巡逻数据时 patrols 为空并写明 note。

决定性：不读时钟/随机源；同输入同种子产物逐字节一致。
  --verify-determinism  同输入生成两遍并比对字节，不一致 exit 1。

用法：
  python3 tools/telemetry/build_defense_plan.py heatmap_data.json \
      --stations-json stations.json --patrols-json patrols.json \
      --seed 20261 --out defense_plan.json [--verify-determinism]
"""
import argparse
import hashlib
import json
import math
import statistics
import sys
from pathlib import Path

# 楼层带与 build_heatmap.FLOOR_BANDS 同源（同目录工具，直接引用不另抄一份）。
sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_heatmap import FLOOR_BANDS  # noqa: E402

RULES = {
    "coverage_radius_m": 6.0,
    "flow_weight": 4.0,
    "gain_coef": 1.0,
    "clamp_lo": 0.5,
    "clamp_hi": 2.0,
    "floor_fraction": 3.0,      # 保底：倍率不低于 base / 3（见 FORMAT §2.1）
    "patrol_radius_m": 3.0,
    "patrol_cold_share": 0.15,
    "patrol_max_multiplier": 1.5,
    "throwable_share_threshold": 0.60,
    "throwable_station_radius_m": 10.0,
    "floor_isolation": True,    # v2：热力增益按层隔离（见 DEFENSE_PLAN_FORMAT §7）
}


def canonical_bytes(obj) -> bytes:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"),
                      ensure_ascii=False).encode("utf-8")


def int_digest(seed: int, payload: bytes) -> int:
    """S4 口径的整数散列：种子逐字节折入 sha256 流，全程整数运算。"""
    h = seed & 0xFFFFFFFFFFFFFFFF
    for b in hashlib.sha256(payload).digest():
        h = (h * 31 + b) & 0xFFFFFFFFFFFFFFFF
        h ^= (h >> 13)
        h = (h * 0x85EBCA6B) & 0xFFFFFFFFFFFFFFFF
    return h


def cell_heat(heatmap: dict, flow_weight: float) -> dict:
    """路线热度（FORMAT §2）：dwell + flow_weight × 流线出入计数，全 actor 口径。"""
    grid = heatmap.get("grid", {})
    heat = {}
    for k, v in grid.get("dwell", {}).items():
        x, z = (int(t) for t in k.split(","))
        heat[(x, z)] = heat.get((x, z), 0.0) + float(v)
    for row in grid.get("flow_top", []):
        for end in ("from", "to"):
            c = tuple(row[end])
            heat[c] = heat.get(c, 0.0) + flow_weight * float(row["count"])
    return heat


def floor_bands_of(heatmap: dict) -> list:
    """楼层带：优先 heatmap 自带的 floor_bands（生成时同源），缺了按 map_id 查表。"""
    raw = heatmap.get("floor_bands")
    if raw:
        return [(float(raw[k][0]), float(raw[k][1])) for k in sorted(raw, key=lambda s: int(s))]
    return list(FLOOR_BANDS.get(heatmap.get("map_id", ""), []))


def floor_of_bands(bands: list, y: float) -> int:
    for i, (lo, hi) in enumerate(bands):
        if lo <= y < hi:
            return i
    return -1


def cell_heat_by_floor(heatmap: dict, flow_weight: float) -> dict:
    """按层路线热度（v2）：{层序: {(x,z): heat}}，同层 dwell + 同层流线出入。
    heatmap 没有按层网格（v1 旧产物）时返回 {-2: XZ 全量热度} 作兼容回落，
    读法在 heat_for_floor 里收口，产物 audit 会注明回落。"""
    grid = heatmap.get("grid", {})
    by_floor_raw = grid.get("dwell_by_floor")
    if not by_floor_raw:
        return {-2: cell_heat(heatmap, flow_weight)}
    out = {}
    flow_raw = grid.get("flow_top_by_floor", {})
    for fl_key, dwell in by_floor_raw.items():
        heat = {}
        for k, v in dwell.items():
            x, z = (int(t) for t in k.split(","))
            heat[(x, z)] = heat.get((x, z), 0.0) + float(v)
        for row in flow_raw.get(fl_key, []):
            for end in ("from", "to"):
                c = tuple(row[end])
                heat[c] = heat.get(c, 0.0) + flow_weight * float(row["count"])
        out[int(fl_key)] = heat
    return out


def heat_for_floor(by_floor: dict, floor: int) -> dict:
    if floor in by_floor:
        return by_floor[floor]
    if -2 in by_floor:      # v1 heatmap 回落：全层共用 XZ 热度
        return by_floor[-2]
    return {}


def heat_near(heat: dict, pos, radius: float) -> float:
    total = 0.0
    px, pz = float(pos[0]), float(pos[2])
    for (cx, cz), v in heat.items():
        if math.hypot(cx + 0.5 - px, cz + 0.5 - pz) <= radius:
            total += v
    return total


def derive_stations(jsonl_paths) -> list:
    """敌方 actor 首样本位置跨局聚类（半径 1.5m，贪心，输入顺序决定性）。"""
    firsts = []
    for p in sorted(str(x) for x in jsonl_paths):
        seen = {}
        for line in Path(p).read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            row = json.loads(line)
            if row.get("type") == "sample" and row.get("role") == "enemy":
                if row["actor"] not in seen:
                    seen[row["actor"]] = row["pos"]
        firsts.extend(seen.values())
    firsts.sort(key=lambda v: (round(v[0], 2), round(v[2], 2), round(v[1], 2)))
    clusters = []
    for pos in firsts:
        hit = None
        for c in clusters:
            if math.dist(c["centroid"], pos) <= 1.5:
                hit = c
                break
        if hit is None:
            clusters.append({"centroid": list(pos), "n": 1, "ys": [float(pos[1])]})
        else:
            n = hit["n"]
            hit["centroid"] = [(hit["centroid"][i] * n + pos[i]) / (n + 1) for i in range(3)]
            hit["n"] = n + 1
            hit["ys"].append(float(pos[1]))
    clusters.sort(key=lambda c: (round(c["centroid"][0], 2), round(c["centroid"][2], 2)))
    # pos 仍取簇质心（与 v1 同口径，站位坐标不因楼层拆分而漂移）；
    # floor_y 单列 = 来源轨迹 Y 中位数，只用于定层（质心会被跨层噪声拉偏，
    # 中位数不会）。
    return [{"id": "derived.%d" % i, "pos": [round(v, 3) for v in c["centroid"]],
             "floor_y": round(statistics.median(c["ys"]), 3)}
            for i, c in enumerate(clusters)]


def generate(heatmap: dict, stations: list, stations_source: str,
             patrols: list, patrols_note: str, seed: int) -> dict:
    bands = floor_bands_of(heatmap)
    by_floor = cell_heat_by_floor(heatmap, RULES["flow_weight"])
    floor_fallback = -2 in by_floor
    heat = cell_heat(heatmap, RULES["flow_weight"])   # 仅投掷方向站位沿用 XZ 口径
    payload = canonical_bytes(heatmap)
    digest = int_digest(seed, payload)

    rows = []
    heats = []
    for s in stations:
        # 定层：作者锚点用真实 Y；遥测反推站位用来源轨迹 Y 中位数（floor_y）。
        fy = float(s.get("floor_y", s["pos"][1]))
        fl = floor_of_bands(bands, fy)
        h = heat_near(heat_for_floor(by_floor, fl), s["pos"],
                      RULES["coverage_radius_m"]) if fl >= 0 else 0.0
        heats.append(h)
        rows.append({"id": str(s["id"]), "pos": [round(float(v), 3) for v in s["pos"]],
                     "base": 1.0, "route_heat": round(h, 2),
                     "floor": fl, "floor_unknown": fl < 0})
    # 归一化也按层隔离：gain = 本层 route_heat / 本层最大 route_heat。
    max_heat_by_floor = {}
    for r, h in zip(rows, heats):
        if r["floor"] >= 0:
            max_heat_by_floor[r["floor"]] = max(max_heat_by_floor.get(r["floor"], 0.0), h)
    floor_min = 1.0 / RULES["floor_fraction"]
    floored = 0
    floor_unknown = 0
    for r, h in zip(rows, heats):
        if r["floor_unknown"]:
            # 定不了层：权重强制 1.0（不奖不罚），不许拿别层的热度冒充。
            floor_unknown += 1
            r["gain"] = 0.0
            r["multiplier"] = 1.0
            r["floored"] = False
            continue
        mh = max_heat_by_floor.get(r["floor"], 0.0)
        gain = (h / mh) if mh > 0 else 0.0
        mult = 1.0 + RULES["gain_coef"] * gain
        mult = min(RULES["clamp_hi"], max(RULES["clamp_lo"], mult))
        is_floored = False
        if mult < floor_min:
            mult = floor_min
            is_floored = True
            floored += 1
        r["gain"] = round(gain, 4)
        r["multiplier"] = round(mult, 4)
        r["floored"] = is_floored
    rows.sort(key=lambda r: r["id"])

    patrol_rows = []
    patrol_adjusted = 0
    if patrols:
        traffics = []
        for p in patrols:
            # 巡逻点热度同样按层隔离：每个点只吃自己那层的路线热度。
            t = sum(heat_near(heat_for_floor(by_floor, floor_of_bands(bands, float(pos[1]))),
                              pos, RULES["patrol_radius_m"]) for pos in p["positions"])
            traffics.append(t)
        total_t = sum(traffics)
        for p, t in zip(patrols, traffics):
            share = (t / total_t) if total_t > 0 else 0.0
            mult = 1.0
            if share < RULES["patrol_cold_share"]:
                mult = min(RULES["patrol_max_multiplier"],
                           1.0 + (RULES["patrol_cold_share"] - share)
                           / RULES["patrol_cold_share"] * 0.5)
                if mult > 1.0:
                    patrol_adjusted += 1
            patrol_rows.append({"id": str(p["id"]),
                                "points": [str(x) for x in p.get("point_ids", [])],
                                "traffic": round(t, 2), "share": round(share, 4),
                                "multiplier": round(mult, 4)})
        patrol_rows.sort(key=lambda r: r["id"])

    doors = heatmap.get("doors", {})
    by_cell = doors.get("by_cell", [])
    tweak = None
    if by_cell and by_cell[0]["share"] > RULES["throwable_share_threshold"]:
        cell = by_cell[0]["cell"]
        near_ids = [r["id"] for r in rows
                    if math.hypot(r["pos"][0] - (cell[0] + 0.5),
                                  r["pos"][2] - (cell[1] + 0.5))
                    <= RULES["throwable_station_radius_m"]]
        tweak = {"door_cell": cell, "share": by_cell[0]["share"],
                 "item": "flash", "delta": 1 if digest % 2 == 1 else -1,
                 "direction_station_ids": sorted(near_ids)}
        t_note = "triggered: top door cell share %.3f > %.2f" % (
            by_cell[0]["share"], RULES["throwable_share_threshold"])
    elif by_cell:
        t_note = "not triggered: top door cell share %.3f <= %.2f (total %d)" % (
            by_cell[0]["share"], RULES["throwable_share_threshold"], doors.get("total", 0))
    else:
        t_note = "not triggered: no door_breach data in heatmap"

    mults = [r["multiplier"] for r in rows]
    bins = {}
    for m in mults:
        b = min(5, int((m - RULES["clamp_lo"]) / 0.25))
        bins[b] = bins.get(b, 0) + 1
    entropy = 0.0
    if mults:
        for n in bins.values():
            p = n / len(mults)
            entropy -= p * math.log2(p)
    audit = {
        "station_count": len(rows),
        "max_multiplier": max(mults) if mults else 0.0,
        "min_multiplier": min(mults) if mults else 0.0,
        "floored_count": floored,
        "weight_entropy": round(entropy, 4),
        "bands": {
            "high": sum(1 for m in mults if m >= 1.5),
            "mid": sum(1 for m in mults if 1.0 <= m < 1.5),
            "low": sum(1 for m in mults if m < 1.0),
        },
        "patrol_adjusted": patrol_adjusted,
        "throwable_triggered": tweak is not None,
        "inputs_digest": hashlib.sha256(payload).hexdigest()[:16],
        "heatmap_version": heatmap.get("version", 0),
        "floor_unknown_count": floor_unknown,
        "floor_fallback_xz": floor_fallback,
    }

    return {
        "format": "cqb.defense_plan",
        "version": 2,
        "map_id": heatmap.get("map_id", ""),
        "generated_from": {
            "heatmap_format": heatmap.get("format", ""),
            "heatmap_version": heatmap.get("version", 0),
            "heatmap_floor_model": heatmap.get("floor_model", ""),
            "heatmap_rounds": heatmap.get("rounds", 0),
            "heatmap_event_counts": heatmap.get("event_counts", {}),
        },
        "seed": seed,
        "digest": digest,
        "rules": dict(RULES),
        "stations": rows,
        "stations_source": stations_source,
        "patrols": patrol_rows,
        "patrols_note": patrols_note,
        "throwable_tweak": tweak,
        "throwable_note": t_note,
        "audit": audit,
    }


def serialize(plan: dict) -> bytes:
    return (json.dumps(plan, sort_keys=True, indent=1, ensure_ascii=False) + "\n").encode("utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("heatmap", type=Path)
    ap.add_argument("--stations-json", type=Path)
    ap.add_argument("--jsonl", nargs="*", type=Path, default=[])
    ap.add_argument("--patrols-json", type=Path)
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--verify-determinism", action="store_true")
    args = ap.parse_args()

    heatmap = json.loads(args.heatmap.read_text(encoding="utf-8"))
    if args.stations_json:
        spec = json.loads(args.stations_json.read_text(encoding="utf-8"))
        stations = spec["stations"]
        stations_source = spec.get("source", "authored")
    elif args.jsonl:
        stations = derive_stations(args.jsonl)
        stations_source = "telemetry_derived"
    else:
        print("need --stations-json or --jsonl", file=sys.stderr)
        return 2

    patrols = []
    patrols_note = "no patrol data provided"
    if args.patrols_json:
        pspec = json.loads(args.patrols_json.read_text(encoding="utf-8"))
        patrols = pspec.get("patrols", [])
        patrols_note = pspec.get("note", "patrol routes from level spec")
    if not patrols and patrols_note == "no patrol data provided":
        patrols_note = "no authored patrol routes for this map (defenders are single-point hold); patrols left empty by design"

    plan = generate(heatmap, stations, stations_source, patrols, patrols_note, args.seed)
    blob = serialize(plan)
    if args.verify_determinism:
        again = serialize(generate(heatmap, stations, stations_source,
                                   patrols, patrols_note, args.seed))
        if again != blob:
            print("DETERMINISM FAIL: two runs differ", file=sys.stderr)
            return 1
        print("determinism: OK (byte-identical, %d bytes)" % len(blob))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_bytes(blob)
    print("wrote %s stations=%d patrols=%d throwable=%s" % (
        args.out, len(plan["stations"]), len(plan["patrols"]),
        plan["audit"]["throwable_triggered"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
