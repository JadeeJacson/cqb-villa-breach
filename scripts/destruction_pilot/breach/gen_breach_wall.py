#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R19 返工：不规则破洞墙生成器（与 tower 墙体同构）。

做法与 gen_pilot_tower.py 的墙面一致：
- 整面墙在 (u,v) 平面做二维 Voronoi（多试取最小胞元面积最大的一组），
  碎片 = 凸多边形沿法向挤出 wall_thickness 的棱柱；
- 键 = 同面相邻的共享边，strength = 共享边长（bond_graph 口径：
  接触尺度代理量）；键 hp 与共享边长成比例（见 BOND_HP_PER_M）；
- 贴墙界的碎片带锚键：底边 -> ground、左右/顶边 -> frame（锁定框架）。

与 tower 的差异只有两点（均为场景定义、不是规则差异）：
- 本墙是独立一面墙（6.0 x 3.0 m），无窗洞 zone 切割——整面连续 Voronoi；
- 胞元目标 0.35~0.7 m（比 tower 标准粒度细，为让洞口边缘参差）。

材料口径与 data/materials.json 的 infill_masonry 同表：
density 1800 kg/m^3、色基 [0.78, 0.76, 0.72]、厚 0.18 m（tower WALL_T）。
确定性：种子固定，同命令同输出。
"""
import json
import math
import os
import random
import sys

WALL_W = 6.0            # u in [-3, 3]
WALL_H = 3.0            # v in [0, 3]
THICK = 0.18            # tower WALL_T
DENSITY = 1800.0        # infill_masonry
COLOR_BASE = [0.78, 0.76, 0.72]
SEED = 20261120
BASE_SPACING = 0.52     # 胞元目标尺度（抖动后实际约 0.39~0.68 m）
MIN_AREA = 0.055        # 最小胞元面积下限（避免碎渣）
SHRINK = 0.012          # 向质心收缩量（m，沿顶点-质心向量的等效发丝缝）
BOND_HP_PER_M = 110.0   # 键 hp = 共享边长(m) * 此值；0.5m 边 ~= 55
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                   "breach_wall_data.json")


def clip_half(poly, mx, my, nx, ny):
    """保留 (p - m) . n <= 0 一侧（Sutherland-Hodgman）。"""
    if not poly:
        return poly
    out = []
    n = len(poly)
    for i in range(n):
        cx, cy = poly[i]
        px, py = poly[i - 1]
        dc = (cx - mx) * nx + (cy - my) * ny
        dp = (px - mx) * nx + (py - my) * ny
        cin, pin = dc <= 1e-9, dp <= 1e-9
        if cin != pin:
            t = dp / (dp - dc)
            out.append((px + (cx - px) * t, py + (cy - py) * t))
        if cin:
            out.append((cx, cy))
    return out


def voronoi_cells(rect, seeds):
    x0, y0, x1, y1 = rect
    cells = []
    for i, (sx, sy) in enumerate(seeds):
        poly = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
        for j, (tx, ty) in enumerate(seeds):
            if i == j:
                continue
            mx, my = (sx + tx) / 2.0, (sy + ty) / 2.0
            poly = clip_half(poly, mx, my, tx - sx, ty - sy)
            if not poly:
                break
        cells.append(poly)
    return cells


def poly_area(poly):
    a = 0.0
    for i in range(len(poly)):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % len(poly)]
        a += x1 * y2 - x2 * y1
    return a / 2.0


def poly_perimeter(poly):
    p = 0.0
    for i in range(len(poly)):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % len(poly)]
        p += math.hypot(x2 - x1, y2 - y1)
    return p


def sample_seeds(rng):
    """抖动栅格撒种：每格边长在 0.75~1.3 倍 BASE_SPACING 间逐格取，
    格心再抖 +/-0.16 m —— 胞元尺寸/形状因此参差（生成事实，非洞形预设）。"""
    seeds = []
    v = 0.0
    while v < WALL_H:
        row_h = BASE_SPACING * rng.uniform(0.78, 1.25)
        u = -WALL_W / 2.0
        while u < WALL_W / 2.0:
            w = BASE_SPACING * rng.uniform(0.78, 1.25)
            cx = min(max(u + w / 2.0 + rng.uniform(-0.16, 0.16),
                         -WALL_W / 2.0 + 0.05), WALL_W / 2.0 - 0.05)
            cy = min(max(v + row_h / 2.0 + rng.uniform(-0.16, 0.16),
                         0.05), WALL_H - 0.05)
            seeds.append((cx, cy))
            u += w
        v += row_h
    return seeds


def shared_edge(pa, pb):
    """两凸多边形的公共边长：收集彼此落在对方边上的顶点段近似——
    用边段重叠法：对 a 的每条边，取其与 b 的所有边段的共线重叠长度。"""
    def edges(p):
        return [(p[i], p[(i + 1) % len(p)]) for i in range(len(p))]
    total = 0.0
    for a1, a2 in edges(pa):
        ax, ay = a2[0] - a1[0], a2[1] - a1[1]
        la = math.hypot(ax, ay)
        if la < 1e-9:
            continue
        ux, uy = ax / la, ay / la
        for b1, b2 in edges(pb):
            # 共线判据：b 两端到 a 所在直线距离都近 0
            d1 = abs((b1[0] - a1[0]) * uy - (b1[1] - a1[1]) * ux)
            d2 = abs((b2[0] - a1[0]) * uy - (b2[1] - a1[1]) * ux)
            if d1 > 1e-6 or d2 > 1e-6:
                continue
            t1 = (b1[0] - a1[0]) * ux + (b1[1] - a1[1]) * uy
            t2 = (b2[0] - a1[0]) * ux + (b2[1] - a1[1]) * uy
            lo = max(0.0, min(t1, t2))
            hi = min(la, max(t1, t2))
            if hi > lo:
                total += hi - lo
    return total


def boundary_len(poly, side):
    """多边形落在墙界某边上的长度（锚键尺度）。"""
    tot = 0.0
    for i in range(len(poly)):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % len(poly)]
        on = False
        if side == "ground":
            on = abs(y1) < 1e-6 and abs(y2) < 1e-6
        elif side == "top":
            on = abs(y1 - WALL_H) < 1e-6 and abs(y2 - WALL_H) < 1e-6
        elif side == "left":
            on = abs(x1 + WALL_W / 2.0) < 1e-6 and abs(x2 + WALL_W / 2.0) < 1e-6
        elif side == "right":
            on = abs(x1 - WALL_W / 2.0) < 1e-6 and abs(x2 - WALL_W / 2.0) < 1e-6
        if on:
            tot += math.hypot(x2 - x1, y2 - y1)
    return tot


def main():
    rect = (-WALL_W / 2.0, 0.0, WALL_W / 2.0, WALL_H)
    rng = random.Random(SEED)
    best, best_min = None, -1.0
    for _try in range(14):
        seeds = sample_seeds(rng)
        cells = voronoi_cells(rect, seeds)
        ok, mn = True, 1e9
        fixed = []
        for poly in cells:
            if len(poly) < 3:
                ok = False
                break
            a = poly_area(poly)
            if a < 0:
                poly = poly[::-1]
                a = -a
            mn = min(mn, a)
            fixed.append((poly, a))
        if not ok or not fixed:
            continue
        if mn > best_min:
            best_min, best = mn, fixed
        if mn >= MIN_AREA:
            break
    if best is None or best_min < 0.03:
        raise RuntimeError(f"Voronoi 生成失败：min area {best_min}")

    shards = []
    raw_polys = []
    for idx, (poly, area) in enumerate(best):
        cx = sum(p[0] for p in poly) / len(poly)
        cy = sum(p[1] for p in poly) / len(poly)
        # 向质心收缩出一条发丝缝（tower 同口径）
        shrunk = []
        for px, py in poly:
            dx, dy = px - cx, py - cy
            d = math.hypot(dx, dy)
            s = max(0.0, d - SHRINK) / d if d > 1e-9 else 0.0
            shrunk.append((cx + dx * s, cy + dy * s))
        raw_polys.append(poly)
        anchors = {}
        for side, name in (("ground", "ground"), ("top", "frame"),
                           ("left", "frame"), ("right", "frame")):
            ln = boundary_len(poly, side)
            if ln > 0.02:
                anchors[name] = anchors.get(name, 0.0) + ln
        shards.append({
            "id": idx,
            "poly": [[round(x, 4), round(y, 4)] for x, y in shrunk],
            "tile_poly": [[round(x, 4), round(y, 4)] for x, y in poly],
            "centroid": [round(cx, 4), round(cy, 4)],
            "area": round(area, 4),
            "mass": round(area * THICK * DENSITY, 2),
            "perimeter": round(poly_perimeter(poly), 4),
            "shade": round(rng.uniform(0.0, 1.0), 3),
            "anchors": {k: round(v, 4) for k, v in anchors.items()},
        })

    bonds = []
    for i in range(len(raw_polys)):
        for j in range(i + 1, len(raw_polys)):
            ln = shared_edge(raw_polys[i], raw_polys[j])
            if ln > 0.02:
                bonds.append([i, j, round(ln, 4)])

    data = {
        "meta": {
            "wall_w": WALL_W, "wall_h": WALL_H, "thickness": THICK,
            "material": "infill_masonry", "density": DENSITY,
            "color_base": COLOR_BASE, "seed": SEED,
            "bond_hp_per_m": BOND_HP_PER_M,
            "note": "整面 Voronoi 碎片墙（tower 同构）；键强=共享边长",
        },
        "shards": shards,
        "bonds": bonds,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    areas = sorted(s["area"] for s in shards)
    print(f"shards={len(shards)} bonds={len(bonds)} "
          f"area min/med/max={areas[0]:.3f}/{areas[len(areas)//2]:.3f}/"
          f"{areas[-1]:.3f} total_mass="
          f"{sum(s['mass'] for s in shards):.1f}kg -> {OUT}")


if __name__ == "__main__":
    main()
