#!/usr/bin/env python3
"""Bot 学习 P0 · 离线统计层（设计文档 BOT_LEARNING_DESIGN 第 4 节）。

输入一局或多局遥测 JSONL（scripts/telemetry/telemetry_recorder.gd 产出），
输出到指定目录：
  heatmap_data.json  —— 1m 网格指标 + 房间层汇总 + 事件计数（机器读）
  heatmap_combat.png —— 交火热力（shot+hit 事件位置）
  heatmap_deaths.png —— 死亡热力（kill 被击杀方位置，分角色在 JSON 里另账）
  heatmap_dwell.png  —— 停留热力（轨迹样本驻留）
  heatmap_flow.png   —— 流线（网格间转移 Top-N 箭头，叠在停留底图上）
  heatmap_rooms.png  —— 房间利用率（条形图；无房间数据时为口径说明图）
  heatmap_cover.png  —— 掩体价值（有真实掩体点时按点出条形图；
                        没有时用「敌方战斗驻留」代理口径并在图上注明）

口径与留账（与施工报告一致）：
- stuck 不在运行时记录：本工具从轨迹推导——战斗相关状态（combat/alert/
  search）下同一 actor 在 1m 网格内驻留样本 >= 12 个（3 秒）且未死亡，
  记一次 stuck 候选，位置取驻留网格中心。阈值是 P0 口径，可 --stuck-sec 改。
- room_enter 不在运行时记录：由轨迹样本的 room 字段 transitions 推导
  （样本带 room 时）；或用 --rooms-json 外部房间表按坐标补算。
- doors 段（P1 新增）：door_breach 事件按 1m 位置格聚合（事件里的 door
  是逐局实例 id、跨局对不齐），给 DefensePlan 的入口集中度做输入。
- 房间表格式（二选一）：
    {"rooms":[{"id":"g.living","label":"客厅","floor_elev":0.0,
               "bounds":[x0,x1,z0,z1]}, ...]}
  或关卡定义原格式 {"rooms":[{...,"floor":"1f","bounds":[...]}],
                     "floors":[{"id":"1f","elevation":0.0}]}（自动转换）。
  JSONL 元数据自带 rooms 时优先用自带的。
- 掩体点：JSONL 元数据 cover_points 非空时按真点算（占用=敌方样本落入
  1m 内；价值击杀=该敌方在占用期间的 kill 数）；为空时退化为代理口径，
  heatmap_data.json 的 cover.mode 会写 "proxy"，图注同步注明，不冒充真值。
- 衰减（设计 4.3 的 20 局半衰期）只在多局且文件带 started_unix 时按局龄
  以文件为单位加权；局数不足时权重近 1，结论不受影响。个人账/全局账的
  物理分开是运行时存档侧的事，本工具只汇总给定的文件集合。

只用 Python 标准库；画图优先 PIL，缺失时退化为手写 PNG（同一套像素缓冲）。
"""
import argparse
import json
import math
import struct
import sys
import zlib
from collections import Counter, defaultdict
from pathlib import Path

CELL = 1.0
COMBAT_STATES = {"combat", "alert", "search"}

# 楼层带（P1 后半新增，与运行时 scripts/world/floors.gd 的 BANDS 同源同界）：
# villa/depot/motel/mall 逐字抄 floors.gd；classroom/tv_station 不在 floors.gd
# 表内（运行时 floor_of 恒 -1），这里按关卡实测可行走面标高的中点自备带——
# classroom 标高 0/4.8/8.4/12.0（campus 房间 position.y），tv_station 标高
# 0/3.4/6.8/10.2（level.json floors），界取相邻标高中点。带序 = 层序，
# 与样本行 floor 字段（运行时 floors.gd 口径）在有表图上一致。
FLOOR_BANDS = {
    "villa": [(-9.0, -1.4), (-1.4, 2.6), (2.6, 4.6), (4.6, 99.0)],
    "depot": [(-9.0, -1.2), (-1.2, 99.0)],
    "motel": [(-9.0, 2.6), (2.6, 99.0)],
    "mall": [(-9.0, -1.6), (-1.6, 2.1), (2.1, 6.3), (6.3, 99.0)],
    "classroom": [(-9.0, 2.4), (2.4, 6.6), (6.6, 10.2), (10.2, 99.0)],
    "tv_station": [(-9.0, 1.7), (1.7, 5.1), (5.1, 8.5), (8.5, 99.0)],
}


def floor_of(map_id: str, y: float) -> int:
    """y 落在哪一层（[lo, hi) 口径，同 floors.gd）；无带/带外返回 -1。"""
    for i, (lo, hi) in enumerate(FLOOR_BANDS.get(map_id, [])):
        if lo <= y < hi:
            return i
    return -1


# ---------------------------------------------------------------- PNG 输出
class Canvas:
    """最小 RGB 像素缓冲：有 PIL 时用 PIL 落盘，没有时手写 PNG 编码。"""

    def __init__(self, w, h, bg=(16, 18, 22)):
        self.w, self.h = w, h
        self.px = bytearray(bytes(bg) * (w * h))

    def set(self, x, y, rgb):
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y * self.w + x) * 3
            self.px[i:i + 3] = bytes(rgb)

    def blend(self, x, y, rgb, a):
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y * self.w + x) * 3
            for c in range(3):
                self.px[i + c] = int(self.px[i + c] * (1 - a) + rgb[c] * a)

    def rect(self, x0, y0, x1, y1, rgb, a=1.0):
        for y in range(max(0, y0), min(self.h, y1)):
            for x in range(max(0, x0), min(self.w, x1)):
                if a >= 1.0:
                    self.set(x, y, rgb)
                else:
                    self.blend(x, y, rgb, a)

    def save(self, path: Path):
        try:
            from PIL import Image
            Image.frombytes("RGB", (self.w, self.h), bytes(self.px)).save(str(path))
            return
        except Exception:
            pass
        raw = b""
        stride = self.w * 3
        for y in range(self.h):
            raw += b"\x00" + bytes(self.px[y * stride:(y + 1) * stride])

        def chunk(tag, data):
            c = struct.pack(">I", len(data)) + tag + data
            return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

        png = b"\x89PNG\r\n\x1a\n"
        png += chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 2, 0, 0, 0))
        png += chunk(b"IDAT", zlib.compress(raw, 6))
        png += chunk(b"IEND", b"")
        path.write_bytes(png)


# 5x7 点阵字（只覆盖图注需要的 ASCII 子集；中文图注用拼音/英文，图内不嵌入中文）
FONT = {
    "A": [14, 17, 17, 31, 17, 17, 17], "B": [30, 17, 17, 30, 17, 17, 30],
    "C": [14, 17, 16, 16, 16, 17, 14], "D": [30, 17, 17, 17, 17, 17, 30],
    "E": [31, 16, 16, 30, 16, 16, 31], "F": [31, 16, 16, 30, 16, 16, 16],
    "G": [14, 17, 16, 23, 17, 17, 15], "H": [17, 17, 17, 31, 17, 17, 17],
    "I": [14, 4, 4, 4, 4, 4, 14], "J": [7, 2, 2, 2, 2, 18, 12],
    "K": [17, 18, 20, 24, 20, 18, 17], "L": [16, 16, 16, 16, 16, 16, 31],
    "M": [17, 27, 21, 21, 17, 17, 17], "N": [17, 25, 21, 19, 17, 17, 17],
    "O": [14, 17, 17, 17, 17, 17, 14], "P": [30, 17, 17, 30, 16, 16, 16],
    "Q": [14, 17, 17, 17, 21, 18, 13], "R": [30, 17, 17, 30, 20, 18, 17],
    "S": [15, 16, 16, 14, 1, 1, 30], "T": [31, 4, 4, 4, 4, 4, 4],
    "U": [17, 17, 17, 17, 17, 17, 14], "V": [17, 17, 17, 17, 17, 10, 4],
    "W": [17, 17, 17, 21, 21, 27, 17], "X": [17, 10, 4, 4, 4, 10, 17],
    "Y": [17, 10, 4, 4, 4, 4, 4], "Z": [31, 1, 2, 4, 8, 16, 31],
    "0": [14, 17, 19, 21, 25, 17, 14], "1": [4, 12, 4, 4, 4, 4, 14],
    "2": [14, 17, 1, 6, 8, 16, 31], "3": [31, 2, 4, 6, 1, 17, 14],
    "4": [2, 6, 10, 18, 31, 2, 2], "5": [31, 16, 30, 1, 1, 17, 14],
    "6": [6, 8, 16, 30, 17, 17, 14], "7": [31, 1, 2, 4, 8, 8, 8],
    "8": [14, 17, 17, 14, 17, 17, 14], "9": [14, 17, 17, 15, 1, 2, 12],
    ".": [0, 0, 0, 0, 0, 12, 12], ":": [0, 12, 12, 0, 12, 12, 0],
    "-": [0, 0, 0, 31, 0, 0, 0], "_": [0, 0, 0, 0, 0, 0, 31],
    "/": [1, 1, 2, 4, 8, 16, 16], "(": [2, 4, 8, 8, 8, 4, 2],
    ")": [8, 4, 2, 2, 2, 4, 8], "%": [24, 25, 2, 4, 8, 19, 3],
    "+": [0, 4, 4, 31, 4, 4, 0], "=": [0, 0, 31, 0, 31, 0, 0],
    ">": [8, 4, 2, 1, 2, 4, 8], "<": [2, 4, 8, 16, 8, 4, 2],
    " ": [0, 0, 0, 0, 0, 0, 0], "#": [10, 10, 31, 10, 31, 10, 10],
}


def draw_text(cv: Canvas, x, y, text, rgb=(220, 224, 230), scale=2):
    cx = x
    for ch in text.upper():
        glyph = FONT.get(ch)
        if glyph:
            for row in range(7):
                bits = glyph[row]
                for col in range(5):
                    if bits & (1 << (4 - col)):
                        cv.rect(cx + col * scale, y + row * scale,
                                cx + col * scale + scale, y + row * scale + scale, rgb)
        cx += 6 * scale


def heat_color(v: float):
    """0..1 → 深底→蓝→青→黄→红。"""
    stops = [(10, 12, 30), (24, 60, 160), (16, 160, 190), (240, 200, 60), (235, 60, 40)]
    x = max(0.0, min(0.999, v)) * (len(stops) - 1)
    i = int(x)
    f = x - i
    a, b = stops[i], stops[i + 1]
    return tuple(int(a[c] + (b[c] - a[c]) * f) for c in range(3))


# ---------------------------------------------------------------- 数据读取
def load_rounds(paths):
    rounds = []
    for p in paths:
        meta, samples, events = None, [], []
        with open(p, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                row = json.loads(line)
                if row.get("type") == "meta":
                    meta = row
                elif row.get("type") == "sample":
                    samples.append(row)
                elif row.get("type") == "event":
                    events.append(row)
        if meta is None:
            raise SystemExit(f"missing meta line: {p}")
        rounds.append({"path": str(p), "meta": meta, "samples": samples, "events": events})
    return rounds


def normalize_rooms(raw):
    """统一成 [{'id','label','floor_elev','bounds':[x0,x1,z0,z1]}]。"""
    if not raw:
        return []
    if isinstance(raw, dict):
        floors = {f["id"]: float(f.get("elevation", 0.0)) for f in raw.get("floors", [])}
        rows = raw.get("rooms", [])
    else:
        floors, rows = {}, raw
    out = []
    for r in rows:
        bounds = r.get("bounds", [])
        if len(bounds) != 4:
            continue
        elev = r.get("floor_elev")
        if elev is None:
            elev = floors.get(r.get("floor"), 0.0)
        out.append({"id": str(r.get("id", "")), "label": str(r.get("label", r.get("id", ""))),
                    "floor_elev": float(elev), "bounds": [float(v) for v in bounds]})
    return out


def room_at(rooms, pos):
    x, y, z = pos
    for r in rooms:
        if abs(y - r["floor_elev"]) > 1.7:
            continue
        b = r["bounds"]
        if b[0] <= x <= b[1] and b[2] <= z <= b[3]:
            return r["id"]
    return ""


def cell_of(pos):
    return (math.floor(pos[0] / CELL), math.floor(pos[2] / CELL))


# ---------------------------------------------------------------- 统计
def build_stats(rounds, rooms_arg, stuck_sec):
    meta0 = rounds[0]["meta"]
    rooms = normalize_rooms(rooms_arg) or normalize_rooms(meta0.get("rooms"))
    cover_points = meta0.get("cover_points") or []

    combat = defaultdict(float)      # 交火: shot+hit
    deaths = defaultdict(float)      # 死亡: kill victim pos
    deaths_by_role = defaultdict(lambda: defaultdict(float))
    dwell = defaultdict(float)       # 停留: 全部样本
    dwell_by_floor = defaultdict(lambda: defaultdict(float))   # 停留按层（P1 后半）
    flow_by_floor = defaultdict(Counter)                       # 流线按层（同层转移才计）
    dwell_enemy_combat = defaultdict(float)
    flow = Counter()                 # (from_cell, to_cell) 有向转移
    first_contacts = []              # {cell, first_mover}
    door_cells = defaultdict(lambda: [0, Counter()])   # cell -> [count, {method: n}]
    event_counts = Counter()
    samples_per_round = []
    stuck = []
    room_entries = Counter()         # (round_idx, actor, room) 去重后计数基础
    room_round_actors = defaultdict(set)   # room -> {(round, actor)}
    room_dwell = Counter()
    weapon_exchange = defaultdict(lambda: [0, 0])   # weapon -> [kills, deaths_of_users]（仅 bot/玩家账可得部分）
    need = max(2, int(round(stuck_sec / 0.25)))

    for ri, rnd in enumerate(rounds):
        samples_per_round.append(len(rnd["samples"]))
        last_cell = {}
        last_floor = {}
        last_room = {}
        run_cell, run_len, run_state = {}, {}, {}
        dead_actors = set()
        for s in rnd["samples"]:
            actor, pos = s["actor"], s["pos"]
            c = cell_of(pos)
            dwell[c] += 1
            fl = floor_of(meta0.get("map_id", ""), float(pos[1]))
            if fl >= 0:
                dwell_by_floor[fl][c] += 1
            state = s.get("state", "")
            if s["role"] == "enemy" and state in COMBAT_STATES:
                dwell_enemy_combat[c] += 1
            prev = last_cell.get(actor)
            if prev is not None and prev != c:
                flow[(prev, c)] += 1
                # 按层流线：起讫同层才计入该层（跨层转移是楼梯移动，
                # 不算任一层的平面路线热度）；层号取样本 pos.y 现算，
                # 不用样本行 floor 字段（classroom/tv 运行时恒 -1）。
                if last_floor.get(actor) == fl and fl >= 0:
                    flow_by_floor[fl][(prev, c)] += 1
            last_cell[actor] = c
            last_floor[actor] = fl
            # stuck 推导：战斗状态下同格连续驻留
            if state in COMBAT_STATES and s.get("hp", 1) > 0:
                if run_cell.get(actor) == c:
                    run_len[actor] += 1
                else:
                    if run_len.get(actor, 0) >= need:
                        stuck.append({"round": ri, "actor": actor,
                                      "pos": [run_cell[actor][0] + 0.5, pos[1], run_cell[actor][1] + 0.5],
                                      "seconds": round(run_len[actor] * 0.25, 2)})
                    run_cell[actor] = c
                    run_len[actor] = 1
            else:
                if run_len.get(actor, 0) >= need:
                    stuck.append({"round": ri, "actor": actor,
                                  "pos": [run_cell[actor][0] + 0.5, pos[1], run_cell[actor][1] + 0.5],
                                  "seconds": round(run_len[actor] * 0.25, 2)})
                run_len[actor] = 0
                run_cell[actor] = None
            if state == "dead":
                dead_actors.add(actor)
            # 房间层
            rid = s.get("room") or (room_at(rooms, pos) if rooms else "")
            if rid:
                room_dwell[rid] += 1
                room_round_actors[rid].add((ri, actor))
                if last_room.get(actor) != rid:
                    room_entries[(ri, actor, rid)] += 1
                last_room[actor] = rid
        for e in rnd["events"]:
            kind = e.get("kind", "")
            event_counts[kind] += 1
            if kind == "shot":
                if e.get("pos"):
                    combat[cell_of(e["pos"])] += 1
            elif kind == "hit":
                if e.get("pos"):
                    combat[cell_of(e["pos"])] += 1
            elif kind == "kill":
                if e.get("pos"):
                    c = cell_of(e["pos"])
                    deaths[c] += 1
                    deaths_by_role[e.get("victim_role", "")][c] += 1
            elif kind == "first_contact":
                if e.get("pos"):
                    first_contacts.append({"cell": list(cell_of(e["pos"])),
                                           "first_mover": e.get("first_mover", "")})
            elif kind == "door_breach":
                # P1 新增：按位置格聚合（事件里的 door 是实例 id、跨局不稳定，
                # 位置格才是可跨局对齐的入口身份；DefensePlan 的入口集中度用它）
                if e.get("pos"):
                    c = cell_of(e["pos"])
                    door_cells[c][0] += 1
                    door_cells[c][1][e.get("method", "")] += 1
    # 首杀先手率（按格子：玩家先手占比）
    fc_by_cell = defaultdict(lambda: [0, 0])
    for fc in first_contacts:
        c = tuple(fc["cell"])
        fc_by_cell[c][1] += 1
        if fc["first_mover"] == "player":
            fc_by_cell[c][0] += 1
    first_contact_grid = {f"{c[0]},{c[1]}": {"player_first": v[0], "total": v[1],
                                             "player_first_rate": round(v[0] / v[1], 3)}
                          for c, v in fc_by_cell.items()}

    # 掩体价值
    if cover_points:
        cover_rows = []
        for cp in cover_points:
            pos = cp.get("pos") or [0, 0, 0]
            center = (float(pos[0]), float(pos[2]))
            occ_samples = 0
            occ_enemies = set()
            kills_while = 0
            for rnd in rounds:
                enemy_at = {}
                for s in rnd["samples"]:
                    if s["role"] != "enemy":
                        continue
                    d = math.hypot(s["pos"][0] - center[0], s["pos"][2] - center[1])
                    if d <= 1.0 and s.get("state") != "dead":
                        occ_samples += 1
                        occ_enemies.add(s["actor"])
                        enemy_at[s["actor"]] = True
                for e in rnd["events"]:
                    if e.get("kind") == "kill" and enemy_at.get(e.get("attacker")):
                        kills_while += 1
            cover_rows.append({"id": cp.get("id", ""), "pos": [round(center[0], 2), round(center[1], 2)],
                               "occupy_samples": occ_samples,
                               "occupy_seconds": round(occ_samples * 0.25, 1),
                               "occupy_actors": len(occ_enemies),
                               "kills_while_occupied": kills_while})
        cover = {"mode": "cover_points", "points": cover_rows}
    else:
        top = sorted(dwell_enemy_combat.items(), key=lambda kv: -kv[1])[:20]
        cover = {"mode": "proxy",
                 "note": "no cover_points in meta; enemy combat-state dwell density as proxy",
                 "top_cells": [{"cell": list(c), "samples": int(v),
                                "seconds": round(v * 0.25, 1)} for c, v in top]}

    def grid_out(d):
        return {f"{c[0]},{c[1]}": (int(v) if float(v).is_integer() else round(v, 2))
                for c, v in sorted(d.items())}

    all_cells = set(combat) | set(deaths) | set(dwell)
    bounds = None
    if all_cells:
        bounds = {"x0": min(c[0] for c in all_cells), "x1": max(c[0] for c in all_cells),
                  "z0": min(c[1] for c in all_cells), "z1": max(c[1] for c in all_cells)}

    room_rows = []
    total_rounds = len(rounds)
    for r in rooms:
        rid = r["id"]
        actors = room_round_actors.get(rid, set())
        rounds_hit = len({ri for ri, _ in actors})
        room_rows.append({
            "id": rid, "label": r["label"],
            "entries": sum(1 for k in room_entries if k[2] == rid),
            "unique_actors": len({a for _, a in actors}),
            "rounds_visited": rounds_hit,
            "utilization": round(rounds_hit / total_rounds, 3) if total_rounds else 0.0,
            "dwell_samples": int(room_dwell.get(rid, 0)),
        })

    return {
        "format": "cqb.heatmap_data",
        "version": 1,
        "map_id": meta0.get("map_id", ""),
        "profile_version": meta0.get("profile_version", ""),
        "rounds": total_rounds,
        "samples_per_round": samples_per_round,
        "event_counts": dict(event_counts),
        "cell_size_m": CELL,
        "bounds_cells": bounds,
        "grid": {
            "combat_density": grid_out(combat),
            "death_density": grid_out(deaths),
            "death_density_by_role": {role: grid_out(d) for role, d in deaths_by_role.items()},
            "dwell": grid_out(dwell),
            "dwell_by_floor": {str(fl): grid_out(d) for fl, d in sorted(dwell_by_floor.items())},
            "first_contact": first_contact_grid,
            "flow_top": [{"from": list(a), "to": list(b), "count": n}
                         for (a, b), n in flow.most_common(200)],
            "flow_top_by_floor": {str(fl): [{"from": list(a), "to": list(b), "count": n}
                                            for (a, b), n in fc.most_common(200)]
                                  for fl, fc in sorted(flow_by_floor.items())},
        },
        "floor_model": "bands-v1 (floors.gd bands + derived bands for classroom/tv_station)",
        "floor_bands": {str(i): [lo, hi] for i, (lo, hi)
                        in enumerate(FLOOR_BANDS.get(meta0.get("map_id", ""), []))},
        "rooms": room_rows,
        "rooms_source": "rooms_json" if rooms_arg else ("meta" if meta0.get("rooms") else "none"),
        "doors": {
            "note": "door_breach aggregated by 1m position cell (event door ids are per-round instance ids)",
            "total": int(sum(v[0] for v in door_cells.values())),
            "by_cell": [
                {"cell": list(c), "count": int(v[0]),
                 "share": round(v[0] / max(1, sum(x[0] for x in door_cells.values())), 3),
                 "methods": dict(v[1])}
                for c, v in sorted(door_cells.items(), key=lambda kv: -kv[1][0])
            ],
        },
        "cover": cover,
        "stuck_derived": stuck,
        "stuck_rule": f"combat-state dwell >= {stuck_sec}s within one 1m cell (offline-derived, P0 rule)",
    }


# ---------------------------------------------------------------- 画图
def render_grid_png(path, grid, bounds, title, subtitle, log_scale=True):
    if not bounds or not grid:
        cv = Canvas(720, 420)
        draw_text(cv, 24, 24, title)
        draw_text(cv, 24, 56, "NO DATA", (235, 90, 70))
        draw_text(cv, 24, 88, subtitle[:60])
        cv.save(path)
        return
    x0, x1, z0, z1 = bounds["x0"], bounds["x1"], bounds["z0"], bounds["z1"]
    w_cells, h_cells = x1 - x0 + 1, z1 - z0 + 1
    scale = max(2, min(18, 720 // max(w_cells, h_cells)))
    W = w_cells * scale + 40
    H = h_cells * scale + 110
    cv = Canvas(W, H)
    vmax = max(grid.values()) if grid else 1
    for (cx, cz), v in grid.items():
        val = math.log1p(v) / math.log1p(vmax) if log_scale else v / vmax
        col = heat_color(val)
        px, py = 20 + (cx - x0) * scale, 50 + (cz - z0) * scale
        cv.rect(px, py, px + scale - 1, py + scale - 1, col)
    draw_text(cv, 20, 14, title)
    draw_text(cv, 20, H - 56, subtitle[:64], (170, 178, 190), scale=1)
    draw_text(cv, 20, H - 38, f"X {x0}..{x1} M  Z {z0}..{z1} M  CELL 1M  MAX {vmax:g}", (170, 178, 190), scale=1)
    # 色标
    for i in range(120):
        col = heat_color(i / 119)
        cv.rect(20 + i, H - 22, 21 + i, H - 12, col)
    draw_text(cv, 148, H - 24, "LOW -> HIGH (LOG)", (170, 178, 190), scale=1)
    cv.save(path)


def render_flow_png(path, stats, bounds):
    dwell = {(int(k.split(",")[0]), int(k.split(",")[1])): v
             for k, v in stats["grid"]["dwell"].items()}
    render_grid_png(path, dwell, bounds, "FLOW (DWELL BASE + TOP MOVES)",
                    "ARROWS: TOP GRID-TO-GRID TRANSITIONS")
    if not bounds:
        return
    # 在底图上叠加箭头：重画一张带箭头的版本
    x0, x1, z0, z1 = bounds["x0"], bounds["x1"], bounds["z0"], bounds["z1"]
    w_cells, h_cells = x1 - x0 + 1, z1 - z0 + 1
    scale = max(2, min(18, 720 // max(w_cells, h_cells)))
    W, H = w_cells * scale + 40, h_cells * scale + 110
    cv = Canvas(W, H)
    vmax = max(dwell.values()) if dwell else 1
    for (cx, cz), v in dwell.items():
        col = heat_color(math.log1p(v) / math.log1p(vmax))
        px, py = 20 + (cx - x0) * scale, 50 + (cz - z0) * scale
        cv.rect(px, py, px + scale - 1, py + scale - 1, tuple(int(c * 0.55) for c in col))
    top = stats["grid"]["flow_top"][:40]
    fmax = max((f["count"] for f in top), default=1)
    for f in top:
        a, b = f["from"], f["to"]
        sx, sy = 20 + (a[0] - x0 + 0.5) * scale, 50 + (a[1] - z0 + 0.5) * scale
        ex, ey = 20 + (b[0] - x0 + 0.5) * scale, 50 + (b[1] - z0 + 0.5) * scale
        steps = max(int(math.hypot(ex - sx, ey - sy)), 1)
        wgt = 0.35 + 0.65 * (f["count"] / fmax)
        for i in range(steps + 1):
            x = int(sx + (ex - sx) * i / steps)
            y = int(sy + (ey - sy) * i / steps)
            cv.blend(x, y, (255, 255, 255), wgt)
            cv.blend(x, y + 1, (255, 255, 255), wgt * 0.6)
        cv.rect(int(ex) - 1, int(ey) - 1, int(ex) + 2, int(ey) + 2, (255, 255, 255))
    draw_text(cv, 20, 14, "FLOW (DWELL BASE + TOP MOVES)")
    draw_text(cv, 20, H - 56, "WHITE LINES: TOP 40 DIRECTED CELL TRANSITIONS, WEIGHT = COUNT", (170, 178, 190), scale=1)
    draw_text(cv, 20, H - 38, f"X {x0}..{x1} M  Z {z0}..{z1} M  CELL 1M", (170, 178, 190), scale=1)
    cv.save(path)


def render_bars_png(path, rows, title, subtitle, value_key, value_label):
    W, row_h = 760, 26
    H = 90 + max(1, len(rows)) * row_h
    cv = Canvas(W, H)
    draw_text(cv, 20, 14, title)
    draw_text(cv, 20, 40, subtitle[:72], (170, 178, 190), scale=1)
    if not rows:
        draw_text(cv, 20, 80, "NO DATA", (235, 90, 70))
        cv.save(path)
        return
    vmax = max((float(r[value_key]) for r in rows), default=1) or 1
    y = 70
    for r in rows:
        label = str(r.get("label", r.get("id", "")))[:18]
        ascii_label = "".join(ch if ch in FONT else "#" for ch in label.upper())
        draw_text(cv, 20, y + 3, ascii_label if ascii_label.strip("# ") else str(r.get("id", ""))[:18], scale=1)
        v = float(r[value_key])
        bw = int(380 * v / vmax)
        cv.rect(180, y + 2, 180 + bw, y + 14, heat_color(0.25 + 0.75 * v / vmax))
        draw_text(cv, 575, y + 3, f"{value_label} {v:g}", scale=1)
        y += row_h
    cv.save(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("inputs", nargs="+", help="telemetry JSONL files")
    ap.add_argument("--out", required=True, help="output directory")
    ap.add_argument("--rooms-json", default="", help="optional rooms table JSON")
    ap.add_argument("--stuck-sec", type=float, default=3.0)
    args = ap.parse_args()

    rounds = load_rounds([Path(p) for p in args.inputs])
    rooms_arg = None
    if args.rooms_json:
        rooms_arg = json.loads(Path(args.rooms_json).read_text(encoding="utf-8"))
    stats = build_stats(rounds, rooms_arg, args.stuck_sec)

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "heatmap_data.json").write_text(
        json.dumps(stats, ensure_ascii=False, indent=1), encoding="utf-8")

    def parse_grid(d):
        return {(int(k.split(",")[0]), int(k.split(",")[1])): v for k, v in d.items()}

    bounds = stats["bounds_cells"]
    render_grid_png(out / "heatmap_combat.png", parse_grid(stats["grid"]["combat_density"]),
                    bounds, "COMBAT DENSITY", "SHOT + HIT EVENT POSITIONS PER 1M CELL")
    render_grid_png(out / "heatmap_deaths.png", parse_grid(stats["grid"]["death_density"]),
                    bounds, "DEATH DENSITY", "KILL VICTIM POSITIONS PER 1M CELL (BY ROLE IN JSON)")
    render_grid_png(out / "heatmap_dwell.png", parse_grid(stats["grid"]["dwell"]),
                    bounds, "DWELL", "TRAJECTORY SAMPLES PER 1M CELL (4 HZ, ALL ACTORS)")
    render_flow_png(out / "heatmap_flow.png", stats, bounds)
    render_bars_png(out / "heatmap_rooms.png", stats["rooms"], "ROOM UTILIZATION",
                    "SOURCE: " + stats["rooms_source"] + "  (UTILIZATION = ROUNDS VISITED / ROUNDS)",
                    "utilization", "UTIL")
    if stats["cover"]["mode"] == "cover_points":
        rows = [{"id": p["id"], "label": p["id"], "value": p["occupy_seconds"]}
                for p in stats["cover"]["points"]]
        render_bars_png(out / "heatmap_cover.png", rows, "COVER VALUE (REAL POINTS)",
                        "BAR = ENEMY OCCUPY SECONDS WITHIN 1M; KILLS IN JSON", "value", "SEC")
    else:
        rows = [{"id": f"{c['cell'][0]},{c['cell'][1]}", "label": f"CELL {c['cell'][0]},{c['cell'][1]}",
                 "value": c["seconds"]} for c in stats["cover"]["top_cells"]]
        render_bars_png(out / "heatmap_cover.png", rows, "COVER VALUE (PROXY)",
                        "PROXY: NO COVER POINTS IN META - ENEMY COMBAT DWELL, NOT TRUE COVER VALUE",
                        "value", "SEC")
    print(json.dumps({"rounds": stats["rounds"], "events": stats["event_counts"],
                      "rooms": len(stats["rooms"]), "cover_mode": stats["cover"]["mode"],
                      "stuck": len(stats["stuck_derived"]), "out": str(out)}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
