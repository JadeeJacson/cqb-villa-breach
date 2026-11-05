#!/usr/bin/env python3
"""v4 阶段六生成器：一栋「整体结构」的塔（data/tower_intact.json）。

与阶段二~五的塔（gen_tower.py 系）的根本区别在生成方式：

1. 外墙按**整面全高**生成：每面墙先由洞口（窗/门）把 (u,v) 平面
   切成互不重叠的凸矩形 zone——窗柱之间的墙垛是 v∈[0,24] 的整高
   zone，窗间带只存在于窗列宽度内；再在每个 zone 内做二维
   Voronoi。结果：碎片胞元自由跨越楼层线，整面墙上不存在任何
   一条在楼层高度贯穿对齐的水平缝；窗洞仍按层排布（建筑事实），
   但窗列两侧是整高墙垛，缝不对齐成带。
2. 柱是竖向连续构件：每条柱线由 4~5 段长件（每段约跨 2 层）
   组成，接头高度逐线错开（施工缝错茬），且接头避开楼层线
   ±0.35m。柱的**结构单元**仍逐层记账（求解器/监视器口径与
   阶段五一致），长件按其质心所在层归入该层单元——单元 AABB
   按层带几何给出（记账格），不由碎片反推，因此单元仍严格
   平铺、碎片几何与单元归属解耦。
3. 楼板仍逐层生成（水平构件的事实），属内部构件。
4. 第一层与全楼同法：首层墙垛/柱件与上面连续生成，碎片跨越
   1~2 层分界；爆破区（正面/左面首层角部）沿用热点加密。
5. 结构图 = 碎片为节点、几何相邻为键：同面 Voronoi 相邻
   （多边形距 <2cm）+ 跨构件 AABB 相邻（膨胀 3cm 相交）两类
   键，strength 为接触尺度代理量（见 bond_strength 注释）。
   截面（逐层切面）只作为 load_monitor 的记账概念存在于单元
   的 story 字段里，不对应任何刚体划分。

求解器输入与阶段五同构：columns 表逐字沿用 gen_tower 的校准，
单元字段（type/floor/story/line/pos/mass_kg/aabb/shard_ids）
齐备，frame_solver 与 collapse/structure_graph 可直接读。
碎片字段与 tower4_building.json 同构（rest_pos/aabb_rel 由本
脚本按 gen_tower2 的口径计算），另加 bonds 表。

运行：python3 tools/gen_tower_intact.py（在 destruction_spike 目录下）。

粒度参数（游戏化测试一·拆迁档）：生成规则不变，只用命令行
参数改胞元尺度——墙 spacing / 板 spacing / 柱长件步长 / 爆区
热点 spacing。**缺省自第十五轮起为标准版（粗粒度）配方**
（docs §6.8 定版注记；标准粒度塔 data/tower_intact.json 须以
显式参数生成：--wall-spacing 1.08 --slab-spacing 1.6
--col-step 4.6 5.9 --hotspot-spacing 0.5
--out data/tower_intact.json）。细粒度版（data/tower_fine.json）：
  python3 tools/gen_tower_intact.py --out data/tower_fine.json \
      --wall-spacing 0.66 --slab-spacing 0.92 --col-step 2.2 3.0 \
      --hotspot-spacing 0.42 --perf-src data/tower_intact.json
--perf-src：把指定建筑 JSON 的 collapse.perf 段（阶段七性能
系统参数）原样并入输出，保证细粒度塔与标准塔同调度口径。
"""
import json
import math
import random
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_fragments as gf

PITCH = 3.0
BAND = 2.78
SLAB_T = 0.22
WALL_T = 0.18
GLASS_T = 0.03
FLOORS = 8
TOTAL_H = FLOORS * PITCH
GAP_WALL = 0.0035
GAP_SLAB = 0.005
MIN_AREA = 0.004

HX, HZ = 3.0, 3.0
COL_X = [-2.7, 0.0, 2.7]
COL_Z = [-2.7, 0.0, 2.7]

WIN_FB = [1.8, 4.2]
WIN_SIDE = [3.0]
WIN_HALF = 0.75
SILL, WTOP = 0.85, 2.05
DOOR_U0, DOOR_U1 = 4.7, 5.6     # 仅底层正面，门高 = WTOP


def win_centers(length, front):
    """窗中心 u 坐标（按墙长生成；6m 墙与历史值逐值相同：
    正/背面 [1.8, 4.2]、侧面 [3.0]）。"""
    if front:
        out = []
        c = 1.8
        while c < length - 1.2:
            out.append(round(c, 3))
            c += 2.4
        return out
    if length < 7.5:
        return [round(length / 2.0, 3)]
    return [2.4, round(length - 2.4, 3)]


def build_geometry():
    """按当前 FLOORS/HX/HZ 重建 WALL_DEFS / COL_LINES（默认值
    与历史硬编码逐值相同）。capacity = round10(166×trib) 再乘
    高度系数 hf=clamp(F/8, 0.75, 1.6)（街区标定同 gen_district；
    默认 8F 时 hf=1 且 round10 给出 450/740/1210 原值）；截面
    按位置类 0.45/0.50/0.60 × sqrt(hf)（默认 hf=1 不变）。"""
    global WALL_DEFS, COL_LINES
    WALL_DEFS = {
        "front": {"origin": [-HX, 0.0, HZ], "u_axis": [1, 0, 0], "normal": [0, 0, 1], "len": 2 * HX},
        "back":  {"origin": [HX, 0.0, -HZ], "u_axis": [-1, 0, 0], "normal": [0, 0, -1], "len": 2 * HX},
        "left":  {"origin": [-HX, 0.0, HZ], "u_axis": [0, 0, -1], "normal": [-1, 0, 0], "len": 2 * HZ},
        "right": {"origin": [HX, 0.0, -HZ], "u_axis": [0, 0, 1], "normal": [1, 0, 0], "len": 2 * HZ},
    }
    hf = min(1.6, max(0.75, FLOORS / 8.0))
    lines = []
    for cx in COL_X:
        for cz in COL_Z:
            tw = (HX + 0.3) / 2 if cx != 0.0 else HX - 0.3
            td = (HZ + 0.3) / 2 if cz != 0.0 else HZ - 0.3
            trib = tw * td
            if cx == 0.0 and cz == 0.0:
                sec = 0.60
            elif cx == 0.0 or cz == 0.0:
                sec = 0.50
            else:
                sec = 0.45
            cap = math.floor(166.0 * trib / 10.0 + 0.5) * 10.0
            lines.append({"key": f"{cx:g},{cz:g}", "x": cx, "z": cz,
                          "tributary_m2": round(trib, 3),
                          "capacity_kN": float(round(cap * hf)),
                          "section_m": round(sec * math.sqrt(hf), 3)})
    COL_LINES = lines


WALL_DEFS = {}
COL_LINES = []
build_geometry()

# ---------- 粒度参数（默认值 = 阶段六标准粒度） ----------
WALL_SPACING = 1.08
SLAB_SPACING = 1.6
COL_STEP = (4.6, 5.9)
HOTSPOT_SPACING = 0.5
SEED = 20261112
OUT_PATH = "data/tower_intact.json"
PERF_SRC = ""


def openings_for(wall):
    """洞口矩形列表 [(u0, v0, u1, v1)]（绝对 v）。"""
    wd = WALL_DEFS[wall]
    wins = win_centers(wd["len"], wall in ("front", "back"))
    ops = []
    for f in range(FLOORS):
        for wc in wins:
            ops.append((wc - WIN_HALF, f * PITCH + SILL,
                        wc + WIN_HALF, f * PITCH + WTOP))
    if wall == "front":
        ops.append((wd["len"] - 1.3, 0.0, wd["len"] - 0.4, WTOP))
    return ops


def zones_for(wall):
    """由洞口 u 边切竖条，条内取洞口 v 区间的补集为 zone。
    返回 [(rect(u0,v0,u1,v1), kind)]，kind: pier（整高）/ strip。"""
    ops = openings_for(wall)
    edges = {0.0, WALL_DEFS[wall]["len"]}
    for o in ops:
        edges.add(o[0])
        edges.add(o[2])
    edges = sorted(edges)
    zones = []
    for i in range(len(edges) - 1):
        ua, ub = edges[i], edges[i + 1]
        if ub - ua < 0.05:
            continue
        mid = (ua + ub) / 2.0
        ivs = sorted((o[1], o[3]) for o in ops if o[0] < mid < o[2])
        merged = []
        for a, b in ivs:
            if merged and a <= merged[-1][1] + 1e-9:
                merged[-1] = (merged[-1][0], max(merged[-1][1], b))
            else:
                merged.append((a, b))
        cur = 0.0
        for a, b in merged:
            if a - cur > 0.2:
                zones.append(((ua, cur, ub, a),
                              "pier" if a - cur > TOTAL_H - 0.01 else "strip"))
            cur = max(cur, b)
        if TOTAL_H - cur > 0.2:
            zones.append(((ua, cur, ub, TOTAL_H),
                          "pier" if TOTAL_H - cur > TOTAL_H - 0.01 else "strip"))
    return zones


def gen_cells_best(rect, sfn, rng, tries=14):
    """多试几组种子，取最小胞元面积最大的一组（避免掉片/碎渣）。"""
    best = None
    best_min = -1.0
    for _ in range(tries):
        seeds = gf.sample_seeds(rect, sfn, rng)
        cells = gf.voronoi_cells(rect, seeds)
        out = []
        mn = 1e9
        ok = True
        for poly in cells:
            if len(poly) < 3:
                ok = False
                break
            a = gf.poly_area(poly)
            if a < 0:
                poly = poly[::-1]
                a = -a
            mn = min(mn, a)
            out.append((poly, a))
        if not ok or not out:
            continue
        if mn > best_min:
            best_min = mn
            best = out
        if mn >= MIN_AREA:
            break
    if best is None:
        raise RuntimeError(f"zone {rect} 生成失败")
    return best


def spacing_for(rect, wall):
    w = rect[2] - rect[0]
    base = WALL_SPACING
    if w < 0.85:
        # 窄条 zone：胞元不得宽于条身；标准粒度下与原式
        # max(0.5, w*1.15) 逐值等价（w<0.85 时 w*1.15<0.98<base）
        base = min(max(w * 1.15, min(0.5, base)), base)
    sfn = gf.const_spacing(base)
    if wall in ("front", "left") and rect[1] < 2.0 and rect[0] < 2.2:
        # 爆区（首层正面角，两面 u 小端 + 低 v）加密
        sfn = gf.spacing_with_hotspot(base, (0.9, 0.9), 2.4, HOTSPOT_SPACING)
    return sfn


def frag_corners_wall(f, walls, meta):
    wd = walls[f["wall"]]
    o = wd["origin"]
    ua = wd["u_axis"]
    n = wd["normal"]
    t = meta["glass_thickness"] if f["kind"] == "glass" else meta["wall_thickness"]
    cu, cv = f["centroid"]
    cs = []
    for pu, pv in f["poly"]:
        bx = o[0] + ua[0] * (cu + pu)
        by = cv + pv
        bz = o[2] + ua[2] * (cu + pu)
        cs.append((bx + n[0] * t / 2, by, bz + n[2] * t / 2))
        cs.append((bx - n[0] * t / 2, by, bz - n[2] * t / 2))
    return cs


def aabb_rel_of(corners, rest):
    lo = [min(c[i] for c in corners) for i in range(3)]
    hi = [max(c[i] for c in corners) for i in range(3)]
    rel = []
    for a in (lo[0], hi[0]):
        for b in (lo[1], hi[1]):
            for c in (lo[2], hi[2]):
                rel.append([round(a - rest[0], 4), round(b - rest[1], 4),
                            round(c - rest[2], 4)])
    return rel, lo, hi


def main():
    global TOTAL_H
    TOTAL_H = FLOORS * PITCH
    build_geometry()
    rng = random.Random(SEED)
    frags = []
    units = []
    nid = [0]

    def new_id():
        i = nid[0]
        nid[0] += 1
        return i

    unit_by_id = {}

    def add_unit(uid, typ, floor, material, pos, aabb_min, aabb_max, extra=None):
        u = {"unit_id": uid, "type": typ, "floor": floor,
             "material": material, "pos": [round(v, 3) for v in pos],
             "shard_ids": [], "mass_kg": 0.0,
             "aabb_min": [round(v, 4) for v in aabb_min],
             "aabb_max": [round(v, 4) for v in aabb_max],
             "story": floor if typ != "slab" else floor - 1}
        if extra:
            u.update(extra)
        units.append(u)
        unit_by_id[uid] = u
        return u

    # ---------- 单元先建（记账格） ----------
    for wall, wd in WALL_DEFS.items():
        o, ua = wd["origin"], wd["u_axis"]
        wlen = wd["len"]
        for f in range(FLOORS):
            cx = o[0] + ua[0] * wlen / 2
            cz = o[2] + ua[2] * wlen / 2
            n = wd["normal"]
            amin = [min(o[0], o[0] + ua[0] * wlen) - abs(n[0]) * WALL_T / 2,
                    f * PITCH,
                    min(o[2], o[2] + ua[2] * wlen) - abs(n[2]) * WALL_T / 2]
            amax = [max(o[0], o[0] + ua[0] * wlen) + abs(n[0]) * WALL_T / 2,
                    f * PITCH + PITCH,
                    max(o[2], o[2] + ua[2] * wlen) + abs(n[2]) * WALL_T / 2]
            add_unit(f"wall_{wall}_{f}", "wall", f, "infill_masonry",
                     [cx, f * PITCH + BAND / 2, cz], amin, amax)
    for level in range(1, FLOORS + 1):
        for side, (x0, x1) in (("left", (-HX, 0.0)), ("right", (0.0, HX))):
            sup = [l["key"] for l in COL_LINES
                   if (l["x"] <= 0.0 if side == "left" else l["x"] >= 0.0)]
            fe = [l["key"] for l in COL_LINES
                  if l["z"] == COL_Z[-1] and
                  (l["x"] <= 0.0 if side == "left" else l["x"] >= 0.0)]
            add_unit(f"slab_{level}_{side}", "slab", level, "frame_concrete",
                     [(x0 + x1) / 2, level * PITCH - SLAB_T / 2, 0.0],
                     [x0, level * PITCH - SLAB_T, -HZ], [x1, level * PITCH, HZ],
                     {"support_lines": sup, "front_edge_lines": fe})
    for line in COL_LINES:
        sec = line["section_m"]
        for f in range(FLOORS):
            add_unit(f"col_{line['key']}_{f}", "column", f, "frame_concrete",
                     [line["x"], f * PITCH + BAND / 2, line["z"]],
                     [line["x"] - sec / 2, f * PITCH, line["z"] - sec / 2],
                     [line["x"] + sec / 2, f * PITCH + BAND, line["z"] + sec / 2],
                     {"line": line["key"], "capacity_kN": line["capacity_kN"],
                      "section_m": sec})

    def assign(frag, uid):
        u = unit_by_id[uid]
        frag["unit_id"] = uid
        frag["story"] = u["story"]
        u["shard_ids"].append(frag["id"])
        u["mass_kg"] += frag["mass"]
        frags.append(frag)

    # ---------- 墙体碎片（整面全高 Voronoi）+ 玻璃 ----------
    wall_polys_abs = {}   # fid -> 收缩后绝对 (u,v) 多边形（建键用）
    for wall in ("front", "back", "left", "right"):
        for rect, _kind in zones_for(wall):
            sfn = spacing_for(rect, wall)
            for poly, a in gen_cells_best(rect, sfn, rng):
                c = gf.poly_centroid(poly)
                sp = gf.shrink(poly, c, GAP_WALL)
                fid = new_id()
                fl = min(FLOORS - 1, max(0, int(c[1] // PITCH)))
                frag = {"id": fid, "kind": "wall", "wall": wall, "floor": fl,
                        "centroid": [round(c[0], 4), round(c[1], 4)],
                        "poly": [[round(p[0] - c[0], 4), round(p[1] - c[1], 4)]
                                 for p in sp],
                        "area": round(a, 4),
                        "mass": round(a * WALL_T * 1800.0, 2)}
                wall_polys_abs[fid] = sp
                assign(frag, f"wall_{wall}_{fl}")
        wins = win_centers(WALL_DEFS[wall]["len"],
                           wall in ("front", "back"))
        for f in range(FLOORS):
            for wc in wins:
                rect = [(wc - WIN_HALF, SILL), (wc + WIN_HALF, SILL),
                        (wc + WIN_HALF, WTOP), (wc - WIN_HALF, WTOP)]
                rect = [(p[0], p[1] + f * PITCH) for p in rect]
                a = abs(gf.poly_area(rect))
                c = gf.poly_centroid(rect)
                sp = gf.shrink(rect, c, 0.004)
                fid = new_id()
                frag = {"id": fid, "kind": "glass", "wall": wall, "floor": f,
                        "centroid": [round(c[0], 4), round(c[1], 4)],
                        "poly": [[round(p[0] - c[0], 4), round(p[1] - c[1], 4)]
                                 for p in sp],
                        "area": round(a, 4),
                        "mass": round(a * GLASS_T * 2500.0, 2)}
                wall_polys_abs[fid] = sp
                assign(frag, f"wall_{wall}_{f}")

    # ---------- 楼板碎片（逐层，内部构件，生成法同 gen_tower） ----------
    for level in range(1, FLOORS + 1):
        for side, (x0, x1) in (("left", (-HX, 0.0)), ("right", (0.0, HX))):
            uid = f"slab_{level}_{side}"
            rect = (x0, -HZ, x1, HZ)
            sfn = gf.const_spacing(SLAB_SPACING)
            for poly, a in gen_cells_best(rect, sfn, rng, tries=10):
                c = gf.poly_centroid(poly)
                sp = gf.shrink(poly, c, GAP_SLAB)
                fid = new_id()
                frag = {"id": fid, "kind": "slab", "wall": "", "floor": level,
                        "centroid": [round(c[0], 4), round(c[1], 4)],
                        "poly": [[round(p[0] - c[0], 4), round(p[1] - c[1], 4)]
                                 for p in sp],
                        "area": round(a, 4),
                        "mass": round(a * SLAB_T * 2400.0, 2)}
                assign(frag, uid)

    # ---------- 柱长件（错茬接头） ----------
    joints_report = {}
    for li, line in enumerate(COL_LINES):
        jrng = random.Random(7700 + li * 131 + (SEED - 20261112))
        joints = []
        y = 0.0
        while True:
            step = jrng.uniform(COL_STEP[0], COL_STEP[1])
            y += step
            if y >= TOTAL_H - 2.2:
                break
            # 接头避开楼层线 ±0.35
            frac = y % PITCH
            if frac < 0.35:
                y += 0.45
            elif frac > PITCH - 0.35:
                y -= 0.45
            joints.append(round(y, 3))
        bounds = [0.0] + joints + [TOTAL_H]
        joints_report[line["key"]] = joints
        sec = line["section_m"]
        for i in range(len(bounds) - 1):
            y0, y1 = bounds[i], bounds[i + 1]
            fid = new_id()
            cy = (y0 + y1) / 2.0
            fl = min(FLOORS - 1, max(0, int(cy // PITCH)))
            frag = {"id": fid, "kind": "column", "wall": "", "floor": fl,
                    "centroid": [line["x"], line["z"]],
                    "pos": [line["x"], round(cy, 3), line["z"]],
                    "size": [sec, round(y1 - y0, 3), sec],
                    "poly": [], "area": round(sec * sec, 4),
                    "mass": round(sec * sec * (y1 - y0) * 2400.0, 2),
                    "span": [y0, y1]}
            assign(frag, f"col_{line['key']}_{fl}")

    # ---------- rest_pos / aabb_rel / AABB（口径同 gen_tower2） ----------
    meta = {"floors": FLOORS, "pitch": PITCH, "band": BAND,
            "wall_thickness": WALL_T, "glass_thickness": GLASS_T,
            "slab_thickness": SLAB_T}
    frag_aabb = {}
    for f in frags:
        if f["kind"] in ("wall", "glass"):
            wd = WALL_DEFS[f["wall"]]
            rest = [wd["origin"][0] + wd["u_axis"][0] * f["centroid"][0],
                    f["centroid"][1],
                    wd["origin"][2] + wd["u_axis"][2] * f["centroid"][0]]
            corners = frag_corners_wall(f, WALL_DEFS, meta)
        elif f["kind"] == "slab":
            rest = [f["centroid"][0], f["floor"] * PITCH - SLAB_T / 2,
                    f["centroid"][1]]
            cx, cz = f["centroid"]
            yc = f["floor"] * PITCH - SLAB_T / 2
            corners = [(cx + px, yc + s * SLAB_T / 2, cz + pz)
                       for px, pz in f["poly"] for s in (1, -1)]
        else:
            rest = list(f["pos"])
            p, s = f["pos"], [v / 2 for v in f["size"]]
            corners = [(p[0] + a * s[0], p[1] + b * s[1], p[2] + c * s[2])
                       for a in (1, -1) for b in (1, -1) for c in (1, -1)]
        rel, lo, hi = aabb_rel_of(corners, rest)
        f["rest_pos"] = [round(v, 4) for v in rest]
        f["aabb_rel"] = rel
        frag_aabb[f["id"]] = (lo, hi)

    rng2 = random.Random(4243)
    for f in frags:
        f["shade"] = round(rng2.uniform(0.97, 1.03), 3)
    for u in units:
        u["mass_kg"] = round(u["mass_kg"], 1)
    # 柱单元 pos 取其长件的质量重心（阶段五口径下 pos 即碎片中心；
    # 长件跨层时用实际重心，求解器质心/摆和才不失真）。空单元
    # 质量为 0、pos 不参与任何加权，保持带中心不动。
    frag_by_id = {f["id"]: f for f in frags}
    for u in units:
        if u["type"] != "column" or not u["shard_ids"]:
            continue
        acc = [0.0, 0.0, 0.0]
        for fid in u["shard_ids"]:
            f = frag_by_id[fid]
            for i in range(3):
                acc[i] += f["rest_pos"][i] * f["mass"]
        m = u["mass_kg"]
        u["pos"] = [round(acc[i] / m, 3) for i in range(3)]

    # ---------- 键（几何邻接） ----------
    bonds = {}

    def add_bond(a, b, strength):
        if a == b or strength <= 0:
            return
        k = (a, b) if a < b else (b, a)
        if k not in bonds or strength > bonds[k]:
            bonds[k] = round(strength, 3)

    # 同面墙/玻璃：多边形最近距 < 2cm（gen_fragments 口径）
    by_wall = {}
    for f in frags:
        if f["kind"] in ("wall", "glass"):
            by_wall.setdefault(f["wall"], []).append(f)
    for wall, group in by_wall.items():
        for i, f in enumerate(group):
            for g in group[i + 1:]:
                if abs(f["centroid"][0] - g["centroid"][0]) > 2.6 or \
                        abs(f["centroid"][1] - g["centroid"][1]) > 2.6:
                    continue
                d, _pf, _pg = gf._closest_between_polys(
                    wall_polys_abs[f["id"]], wall_polys_abs[g["id"]])
                if d < 0.02:
                    s = math.sqrt(min(f["area"], g["area"])) * (1.0 - d / 0.02)
                    add_bond(f["id"], g["id"], s)
    # 跨构件：rest AABB 膨胀 3cm 相交
    grid = {}
    for f in frags:
        lo, hi = frag_aabb[f["id"]]
        c = tuple(int(math.floor((lo[i] + hi[i]) / 2 / 3.0)) for i in range(3))
        grid.setdefault(c, []).append(f["id"])
    fa = {f["id"]: f for f in frags}
    for f in frags:
        lo, hi = frag_aabb[f["id"]]
        c = tuple(int(math.floor((lo[i] + hi[i]) / 2 / 3.0)) for i in range(3))
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    for gid in grid.get((c[0] + dx, c[1] + dy, c[2] + dz), []):
                        if gid <= f["id"]:
                            continue
                        glo, ghi = frag_aabb[gid]
                        ov = [min(hi[i], ghi[i]) - max(lo[i], glo[i]) + 0.03
                              for i in range(3)]
                        if all(v > 0 for v in ov):
                            vol = ov[0] * ov[1] * ov[2]
                            add_bond(f["id"], gid, vol ** (2.0 / 3.0))
    bond_list = [[a, b, s] for (a, b), s in sorted(bonds.items())]

    # ---------- 统计与自检 ----------
    counts = {}
    for f in frags:
        counts[f["kind"]] = counts.get(f["kind"], 0) + 1
    ucounts = {}
    for u in units:
        ucounts[u["type"]] = ucounts.get(u["type"], 0) + 1
    cross = 0
    wall_n = 0
    for f in frags:
        if f["kind"] != "wall":
            continue
        wall_n += 1
        vs = [p[1] + f["centroid"][1] for p in f["poly"]]
        if any(min(vs) < k * PITCH < max(vs) for k in range(1, FLOORS)):
            cross += 1
    tot_mass = sum(u["mass_kg"] for u in units)

    out = {
        "meta": {
            "floors": FLOORS, "pitch": PITCH, "band": BAND,
            "wall_thickness": WALL_T, "glass_thickness": GLASS_T,
            "slab_thickness": SLAB_T,
            "footprint": [HX * 2, HZ * 2],
            "footprint_area_m2": round(HX * 2 * HZ * 2, 2),
            "live_load_kN_m2": 3.0, "roof_live_kN_m2": 1.0,
            "crush_depth_m": 0.85,
            "stage6_note": "intact generation: full-height wall voronoi, "
                           "staggered column pieces, fragment bond graph; "
                           "stories are accounting only",
        },
        "walls": WALL_DEFS,
        "columns": COL_LINES,
        "units": units,
        "fragments": frags,
        "bonds": bond_list,
        "collapse": {
            "_doc": "本楼 collapse 覆盖段（合并顺序：全局 < 本段 < profile）。"
                    "section_capacity_factor 沿用阶段五基线口径；crush/* 为"
                    "阶段六碎片级渐进压碎的新参数（阶段五代码不读这些键，"
                    "互不影响）。阈值标定依据见 report_v4_stage6.md。",
            "section_capacity_factor": 1.0,
            "crush": {
                "impact_base_mps": {"wall": 7.0, "glass": 3.0,
                                    "slab": 8.0, "column": 13.0},
                "strength_jitter": 0.3,
                "cluster_ratio": 0.72,
                "cluster_max": 5,
                "overburden_k": 2.5,
                "overburden_bond": {"wall": 1.0, "glass": 0.3,
                                    "slab": 1.6, "column": 3.2},
                "tear_ratio_lo": 0.15,
                "tear_ratio_hi": 0.55,
                "contact_h_m": 0.35,
                "pen_tol_m": 0.05,
                "watch_lead_rad": 0.10,
                "delta_cap_m": 0.35,
        "tear_zone_h_m": 3.2,
                "tear_zone_s_min": -0.3,
            },
            "grounding": {"band_only_split": True},
        },
        "stats": {"frag_counts": counts, "frag_total": len(frags),
                  "unit_counts": ucounts, "unit_total": len(units),
                  "bond_total": len(bond_list)},
    }
    if PERF_SRC:
        with open(PERF_SRC) as fh:
            out["collapse"]["perf"] = json.load(fh)["collapse"]["perf"]
    # 胞元尺度统计（粒度验收口径：墙/玻璃/板取 sqrt(面积)，
    # 柱取截面边长——即碎片的特征边长）
    sizes = []
    for f in frags:
        if f["kind"] == "column":
            sizes.append(min(f["size"][0], f["size"][2]))
        else:
            sizes.append(math.sqrt(max(f["area"], 1e-6)))
    sizes.sort()

    def _pct(p):
        return sizes[min(len(sizes) - 1, int(p * len(sizes)))]

    cell_stats = {"p10": round(_pct(0.10), 3), "p50": round(_pct(0.50), 3),
                  "p90": round(_pct(0.90), 3),
                  "in_0.4_0.9_frac": round(
                      sum(1 for s in sizes if 0.4 <= s <= 0.9)
                      / max(len(sizes), 1), 3)}
    out["stats"]["gen_params"] = {
        "wall_spacing": WALL_SPACING, "slab_spacing": SLAB_SPACING,
        "col_step": list(COL_STEP), "hotspot_spacing": HOTSPOT_SPACING,
        "seed": SEED}
    out["stats"]["cell_size_m"] = cell_stats
    with open(OUT_PATH, "w") as fh:
        json.dump(out, fh)
    print(f"units total={len(units)} {ucounts}")
    print(f"fragments total={len(frags)} {counts}")
    print(f"bonds total={len(bond_list)}")
    print(f"cell size m: {cell_stats}")
    print(f"total structural mass = {tot_mass/1000.0:.1f} t")
    print(f"wall frags crossing >=1 floor line: {cross}/{wall_n} "
          f"= {cross/max(wall_n,1)*100:.0f}%")
    for k, js in joints_report.items():
        print(f"col {k}: joints at {js}")
    empty_units = [u["unit_id"] for u in units if not u["shard_ids"]]
    print("units with no frags (accounting only):", empty_units)


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser()
    # 缺省 = 标准版粒度（粗粒度大块碎片，2026-11-05 定版，见
    # docs §6.8）：wall/slab 4.2、柱步 5.5–7.5、热点 4.2（不加密），
    # 裸跑复现 data/tower_coarse.json。其余档位须显式传参：
    # 标准粒度（data/tower_intact.json）= wall 1.08 / slab 1.6 /
    # col-step 4.6 5.9 / hotspot 0.5；细粒度见文件头注释。
    ap.add_argument("--out", default="data/tower_coarse.json")
    ap.add_argument("--wall-spacing", type=float, default=4.2)
    ap.add_argument("--slab-spacing", type=float, default=4.2)
    ap.add_argument("--col-step", type=float, nargs=2, default=[5.5, 7.5])
    ap.add_argument("--hotspot-spacing", type=float, default=4.2)
    ap.add_argument("--seed", type=int, default=20261112)
    # perf 段缺省从标准粒度塔并入（同族建筑同调度口径；第十一轮
    # 粗塔即以 --perf-src data/tower_intact.json 生成，设为缺省后
    # 裸跑与已提交 data/tower_coarse.json 逐值一致）
    ap.add_argument("--perf-src", default="data/tower_intact.json")
    ap.add_argument("--floors", type=int, default=8)
    ap.add_argument("--hx", type=float, default=3.0)
    ap.add_argument("--hz", type=float, default=3.0)
    _a = ap.parse_args()
    OUT_PATH = _a.out
    WALL_SPACING = _a.wall_spacing
    SLAB_SPACING = _a.slab_spacing
    COL_STEP = tuple(_a.col_step)
    HOTSPOT_SPACING = _a.hotspot_spacing
    SEED = _a.seed
    PERF_SRC = _a.perf_src
    FLOORS = _a.floors
    HX = _a.hx
    HZ = _a.hz
    COL_X = [-(HX - 0.3), 0.0, HX - 0.3]
    COL_Z = [-(HZ - 0.3), 0.0, HZ - 0.3]
    main()
