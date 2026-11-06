#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""开洞原型 v3：单面墙生成器（tower 同源、零收缩）。

被否决的 v2（gen_breach_wall.py）把 debris 口径的 1.2 cm 收缩缝
带到了近景墙上，站立时满墙发丝缝、像马赛克拼板。本生成器改
从 tower 碎体系的源头取数：

- 碎法与 gen_pilot_tower.py 同源：整面墙在 (u,v) 平面做二维
  Voronoi（gen_fragments.voronoi_cells / sample_seeds，墙间距
  1.08 m = gen_pilot_tower 的标准粒度 WALL_SPACING），碎片 =
  凸多边形沿法向挤出棱柱；字段格式与 tower 建筑 JSON 的
  fragments 同构（centroid / poly(相对) / rest_pos / aabb_rel）。
- **零收缩**：不调用 gen_fragments.shrink，poly 就是 Voronoi
  胞元原多边形，相邻片共边贴合、整墙面积守恒（自检 Σarea=18）。
  站立外观靠运行时单一静态表示 + 整墙合并网格保证（见
  breach_blast_wall.gd），数据层先做到无缝。
- 材料同表：密度/色基读 ../data/materials.json 的
  infill_masonry（墙）与 frame_concrete（柱），不另立数值。
- 柱不是另设的锁定件：墙两端各一根 tower 角柱同款长件
  （截面 0.45 m、整高 3 m 一件、frame_concrete、capacity 450 kN
  ——gen_pilot_tower 角线口径 round10(166×trib)，trib=1.65²）。
  柱作为 fragments 中的 column 件与墙片同账，键按 tower 的
  跨构件口径（AABB 膨胀 3 cm 交叠体积的 2/3 次幂）生成。
- 键：同面相邻按 tower 口径（多边形最近距 <2 cm，strength =
  sqrt(min(area))×(1-d/0.02)）；零收缩下 d=0、strength =
  sqrt(min(area))。锚：底边贴地碎片带 ground 锚（边长），
  左右贴柱碎片与柱片直接成键、柱自身接地。

确定性：种子自 SEED_BASE 起逐个试，取首个满足「最小胞元面积
≥0.5 m² 且片数 16..20」的种子（生成质量门，不是效果标定）。
"""
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_fragments as gf

WALL_W = 6.0
WALL_H = 3.0
THICK = 0.20            # 本墙厚（任务口径 ~0.2 m；tower 墙厚 0.18）
WALL_SPACING = 1.08     # gen_pilot_tower 标准粒度 WALL_SPACING
SEED_BASE = 20261121
MIN_AREA = 0.5
COL_SECTION = 0.45      # tower 角柱截面
COL_CAPACITY_KN = 450.0  # gen_pilot_tower 角线 capacity
COL_CENTERS_X = (-3.225, 3.225)  # 内侧面恰与墙端 x=±3.0 相接

HERE = os.path.dirname(os.path.abspath(__file__))
MATERIALS = os.path.join(HERE, "..", "data", "materials.json")
OUT = os.path.join(HERE, "..", "breach", "blast_wall_data.json")


def aabb_rel_wall(poly_rel, thick):
    xs = [p[0] for p in poly_rel]
    ys = [p[1] for p in poly_rel]
    lo = (min(xs), min(ys), -thick / 2.0)
    hi = (max(xs), max(ys), thick / 2.0)
    return [[round(a, 4), round(b, 4), round(c, 4)]
            for a in (lo[0], hi[0]) for b in (lo[1], hi[1])
            for c in (lo[2], hi[2])]


def boundary_len(poly, side):
    tot = 0.0
    for i in range(len(poly)):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % len(poly)]
        on = False
        if side == "ground":
            on = abs(y1) < 1e-9 and abs(y2) < 1e-9
        elif side == "left":
            on = abs(x1) < 1e-9 and abs(x2) < 1e-9
        elif side == "right":
            on = abs(x1 - WALL_W) < 1e-9 and abs(x2 - WALL_W) < 1e-9
        if on:
            tot += math.hypot(x2 - x1, y2 - y1)
    return tot


def main():
    with open(MATERIALS, encoding="utf-8") as f:
        mats = json.load(f)["materials"]
    wall_mat = mats["infill_masonry"]
    col_mat = mats["frame_concrete"]
    wall_density = float(wall_mat["density"])
    col_density = float(col_mat["density"])

    rect = (0.0, 0.0, WALL_W, WALL_H)
    chosen = None
    for attempt in range(40):
        seed = SEED_BASE + attempt
        rng = random.Random(seed)
        seeds = gf.sample_seeds(rect, gf.const_spacing(WALL_SPACING), rng)
        cells = gf.voronoi_cells(rect, seeds)
        fixed = []
        ok = True
        for poly in cells:
            if len(poly) < 3:
                ok = False
                break
            a = gf.poly_area(poly)
            if a < 0:
                poly = poly[::-1]
                a = -a
            fixed.append((poly, a))
        if not ok or not fixed:
            continue
        mn = min(a for _p, a in fixed)
        if mn >= MIN_AREA and 16 <= len(fixed) <= 20:
            chosen = (seed, fixed)
            break
    if chosen is None:
        raise RuntimeError("没有种子满足生成质量门")
    seed, cells = chosen

    frags = []
    abs_polys = {}
    wall_ids = []
    for idx, (poly, area) in enumerate(cells):
        c = gf.poly_centroid(poly)
        rel = [[round(p[0] - c[0], 4), round(p[1] - c[1], 4)] for p in poly]
        anchors = {}
        gl = boundary_len(poly, "ground")
        if gl > 0.02:
            anchors["ground"] = round(gl, 4)
        frag = {
            "id": idx, "kind": "wall", "wall": "front", "floor": 0,
            "centroid": [round(c[0], 4), round(c[1], 4)],
            "poly": rel,
            "area": round(area, 4),
            "mass": round(area * THICK * wall_density, 2),
            "unit_id": "wall_front_0", "story": 0,
            "rest_pos": [round(c[0] - WALL_W / 2.0, 4), round(c[1], 4), 0.0],
            "aabb_rel": aabb_rel_wall(rel, THICK),
            "shade": 1.0,
            "anchors": anchors,
        }
        frags.append(frag)
        abs_polys[idx] = poly
        wall_ids.append(idx)

    # 柱长件（tower 同款字段格式：centroid=[line_x, line_z]、
    # pos=[x, cy, z]、size、span）
    col_ids = []
    nid = len(frags)
    for cx in COL_CENTERS_X:
        size = [COL_SECTION, WALL_H, COL_SECTION]
        mass = COL_SECTION * COL_SECTION * WALL_H * col_density
        corners = [[round(a, 4), round(b, 4), round(c, 4)]
                   for a in (-COL_SECTION / 2, COL_SECTION / 2)
                   for b in (-WALL_H / 2, WALL_H / 2)
                   for c in (-COL_SECTION / 2, COL_SECTION / 2)]
        frags.append({
            "id": nid, "kind": "column", "wall": "", "floor": 0,
            "centroid": [cx, 0.0],
            "pos": [cx, WALL_H / 2.0, 0.0],
            "size": size, "poly": [], "area": round(COL_SECTION ** 2, 4),
            "mass": round(mass, 2), "span": [0.0, WALL_H],
            "unit_id": f"col_{cx:g},0_0", "story": 0,
            "rest_pos": [cx, WALL_H / 2.0, 0.0],
            "aabb_rel": corners,
            "shade": 1.0,
        })
        col_ids.append(nid)
        nid += 1

    # ---------- 键（tower 口径） ----------
    bonds = {}

    def add_bond(a, b, s):
        if a == b or s <= 0:
            return
        k = (a, b) if a < b else (b, a)
        if k not in bonds or s > bonds[k]:
            bonds[k] = round(s, 4)

    for i, fi in enumerate(wall_ids):
        for fj in wall_ids[i + 1:]:
            ca = frags[fi]["centroid"]
            cb = frags[fj]["centroid"]
            if abs(ca[0] - cb[0]) > 2.6 or abs(ca[1] - cb[1]) > 2.6:
                continue
            d, _p, _q = gf._closest_between_polys(abs_polys[fi], abs_polys[fj])
            if d < 0.02:
                s = math.sqrt(min(frags[fi]["area"], frags[fj]["area"])) \
                    * (1.0 - d / 0.02)
                add_bond(fi, fj, s)
    # 跨构件（墙片↔柱）：rest AABB 膨胀 3 cm 相交，体积 2/3 次幂
    def world_aabb(f):
        rp = f["rest_pos"]
        xs = [c[0] for c in f["aabb_rel"]]
        ys = [c[1] for c in f["aabb_rel"]]
        zs = [c[2] for c in f["aabb_rel"]]
        return ((rp[0] + min(xs), rp[1] + min(ys), rp[2] + min(zs)),
                (rp[0] + max(xs), rp[1] + max(ys), rp[2] + max(zs)))

    for fi in wall_ids:
        lo, hi = world_aabb(frags[fi])
        for ci in col_ids:
            clo, chi = world_aabb(frags[ci])
            ov = [min(hi[i], chi[i]) - max(lo[i], clo[i]) + 0.03
                  for i in range(3)]
            if all(v > 0 for v in ov):
                add_bond(fi, ci, (ov[0] * ov[1] * ov[2]) ** (2.0 / 3.0))
    bond_list = [[a, b, s] for (a, b), s in sorted(bonds.items())]

    units = [{
        "unit_id": "wall_front_0", "type": "wall", "floor": 0,
        "material": "infill_masonry", "pos": [0.0, WALL_H / 2.0, 0.0],
        "shard_ids": wall_ids,
        "mass_kg": round(sum(frags[i]["mass"] for i in wall_ids), 1),
        "aabb_min": [-WALL_W / 2.0, 0.0, -THICK / 2.0],
        "aabb_max": [WALL_W / 2.0, WALL_H, THICK / 2.0], "story": 0,
    }]
    for ci, cx in zip(col_ids, COL_CENTERS_X):
        units.append({
            "unit_id": f"col_{cx:g},0_0", "type": "column", "floor": 0,
            "material": "frame_concrete", "pos": [cx, WALL_H / 2.0, 0.0],
            "shard_ids": [ci], "mass_kg": frags[ci]["mass"],
            "aabb_min": [cx - COL_SECTION / 2, 0.0, -COL_SECTION / 2],
            "aabb_max": [cx + COL_SECTION / 2, WALL_H, COL_SECTION / 2],
            "story": 0, "line": f"{cx:g},0",
            "capacity_kN": COL_CAPACITY_KN, "section_m": COL_SECTION,
        })

    total_area = sum(frags[i]["area"] for i in wall_ids)
    assert abs(total_area - WALL_W * WALL_H) < 0.01, total_area
    out = {
        "meta": {
            "wall_w": WALL_W, "wall_h": WALL_H,
            "wall_thickness": THICK,
            "wall_spacing": WALL_SPACING,
            "seed": seed, "zero_shrink_m": 0.0,
            "wall_material": "infill_masonry",
            "column_material": "frame_concrete",
            "note": "tower 同源单面墙：整面 Voronoi、零收缩、柱同账；"
                    "站立表示与爆破结算见 breach_blast_wall.gd",
        },
        "units": units,
        "fragments": frags,
        "bonds": bond_list,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    areas = sorted(frags[i]["area"] for i in wall_ids)
    print(f"seed={seed} wall_shards={len(wall_ids)} columns={len(col_ids)} "
          f"bonds={len(bond_list)} area min/med/max="
          f"{areas[0]:.3f}/{areas[len(areas)//2]:.3f}/{areas[-1]:.3f} "
          f"sum={total_area:.3f} wall_mass="
          f"{sum(frags[i]['mass'] for i in wall_ids):.1f}kg -> {OUT}")


if __name__ == "__main__":
    main()
