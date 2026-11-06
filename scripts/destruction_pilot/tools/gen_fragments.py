#!/usr/bin/env python3
"""Voronoi 碎片生成器（v2 混凝土整墙用，可复用资产）。

思路：每面墙按门窗洞口拆成若干凸子矩形（zone），每个 zone 内独立撒种子
做 Voronoi（半平面裁剪 Sutherland-Hodgman，纯标准库实现）。zone 是凸的、
Voronoi 胞元是凸的，裁剪结果恒为凸多边形——Godot 侧可用
ConvexPolygonShape3D 做碰撞体。

种子密度：rejection sampling + 变间距。爆心预定位置附近间距小（碎得细）、
远处大。胞元向质心收缩 gap/2 留发丝缝，读作裂纹线。

支撑关系（几何邻接，非应力计算）：同墙内每个碎片的 supporters =
底边正下方相邻的碎片 id 列表，或 "ground"（底边贴地）。屋顶支撑者 =
正面/左侧墙的顶排碎片。全部写进 JSON，Godot 运行时直接读。

输出：data/house_fragments.json
坐标：墙本地 (u, v)，u 沿墙长、v 自地面向上，单位米。
"""
import json
import math
import random
import sys

WALL_H = 2.8
GAP = 0.0035         # 碎片间总缝宽（每片收缩一半）
MIN_AREA = 0.016     # 小于此面积的胞元判定生成失败、换种子重试

# ---------- 几何小工具 ----------

def clip_halfplane(poly, a, b):
    """保留 (x-a)·b <= 0 一侧（Sutherland-Hodgman 单边裁剪）。"""
    if not poly:
        return poly
    out = []
    n = len(poly)
    for i in range(n):
        p = poly[i]
        q = poly[(i + 1) % n]
        dp = (p[0] - a[0]) * b[0] + (p[1] - a[1]) * b[1]
        dq = (q[0] - a[0]) * b[0] + (q[1] - a[1]) * b[1]
        pin = dp <= 1e-12
        qin = dq <= 1e-12
        if pin:
            out.append(p)
        if pin != qin:
            t = dp / (dp - dq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out

def poly_area(poly):
    s = 0.0
    for i in range(len(poly)):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % len(poly)]
        s += x1 * y2 - x2 * y1
    return 0.5 * s

def poly_centroid(poly):
    a = poly_area(poly)
    cx = cy = 0.0
    for i in range(len(poly)):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % len(poly)]
        w = x1 * y2 - x2 * y1
        cx += (x1 + x2) * w
        cy += (y1 + y2) * w
    return (cx / (6 * a), cy / (6 * a))

def voronoi_cells(rect, seeds):
    """rect=(u0,v0,u1,v1) 内 seeds 的 Voronoi 胞元（裁剪到 rect）。"""
    u0, v0, u1, v1 = rect
    cells = []
    for i, s in enumerate(seeds):
        poly = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        for j, t in enumerate(seeds):
            if i == j:
                continue
            mid = ((s[0] + t[0]) / 2.0, (s[1] + t[1]) / 2.0)
            d = (t[0] - s[0], t[1] - s[1])
            poly = clip_halfplane(poly, mid, d)
            if not poly:
                break
        cells.append(poly)
    return cells

def sample_seeds(rect, spacing_fn, rng, max_tries=4000):
    """变间距 rejection sampling：spacing_fn(u,v) 给出该点最小种子间距。"""
    u0, v0, u1, v1 = rect
    seeds = []
    tries = 0
    target_area = (u1 - u0) * (v1 - v0)
    while tries < max_tries:
        tries += 1
        u = rng.uniform(u0 + 0.02, u1 - 0.02)
        v = rng.uniform(v0 + 0.02, v1 - 0.02)
        s = spacing_fn(u, v)
        ok = True
        for t in seeds:
            need = 0.5 * (s + spacing_fn(t[0], t[1]))
            if (u - t[0]) ** 2 + (v - t[1]) ** 2 < need * need * 0.81:
                ok = False
                break
        if ok:
            seeds.append((u, v))
            # 估算已填满则停：已接受数 * 单胞期望面积 > 区域面积
            if len(seeds) * 0.8 * s * s > target_area * 1.15 and tries > 60:
                # 仍允许继续少量补充，靠 max_tries 收尾即可
                pass
    return seeds

def spacing_with_hotspot(base, hot, hot_r, hot_s):
    def fn(u, v):
        d = math.hypot(u - hot[0], v - hot[1])
        if d >= hot_r:
            return base
        t = d / hot_r
        return hot_s + (base - hot_s) * t
    return fn

def const_spacing(s):
    return lambda u, v: s

def shrink(poly, centroid, gap):
    """向质心收缩：每条边大约内移 gap/2（按平均半径比例缩放）。"""
    rs = [math.hypot(p[0] - centroid[0], p[1] - centroid[1]) for p in poly]
    r_avg = sum(rs) / len(rs)
    if r_avg < 1e-6:
        return poly
    k = max(0.0, 1.0 - (gap / 2.0) / r_avg)
    return [(centroid[0] + (p[0] - centroid[0]) * k,
             centroid[1] + (p[1] - centroid[1]) * k) for p in poly]

# ---------- 墙体定义 ----------
# zone: (rect, spacing_fn, count_hint)
# front 本地 u∈[0,7]（x=-3.5..3.5），窗 u[0.9,2.3] v[0.9,2.0]，门 u[5.4,6.3] v[0,2.1]
BLAST1_UV = (1.6, 0.35)     # 第一爆：正面墙窗下基部
BLAST2_UV_LEFT = (1.9, 0.55)  # 第二爆在左墙本地（u 自前角起算，z≈0.6 处）

def build_zones():
    f_hot = spacing_with_hotspot(0.62, BLAST1_UV, 1.5, 0.33)
    return {
        "front": [
            ((0.0, 0.0, 0.9, WALL_H), const_spacing(0.66)),          # A 窗左墙垛
            ((0.9, 0.0, 2.3, 0.9), const_spacing(0.34)),              # B 窗下（爆心区）
            ((0.9, 2.0, 2.3, WALL_H), const_spacing(0.5)),            # C 窗上过梁
            ((2.3, 0.0, 5.4, WALL_H), f_hot),                         # D 中段
            ((5.4, 2.1, 6.3, WALL_H), const_spacing(0.45)),           # E 门上过梁
            ((6.3, 0.0, 7.0, WALL_H), const_spacing(0.66)),           # F 门右墙垛
        ],
        "left": [
            ((0.0, 0.0, 5.14, WALL_H),
             spacing_with_hotspot(0.8, BLAST2_UV_LEFT, 1.5, 0.44)),
        ],
        "right": [
            ((0.0, 0.0, 5.14, WALL_H), const_spacing(1.05)),
        ],
        "back": [
            ((0.0, 0.0, 7.0, WALL_H), const_spacing(1.15)),
        ],
    }

GLASS_RECT = (0.9, 0.9, 2.3, 2.0)   # front 窗洞，与 B/C 区衔接

WALL_DEFS = {
    # origin = (u=0,v=0) 的世界坐标；u_axis 单位向量；normal 朝外
    "front": {"origin": [-3.5, 0.0, 2.75], "u_axis": [1, 0, 0], "normal": [0, 0, 1]},
    "back":  {"origin": [3.5, 0.0, -2.75], "u_axis": [-1, 0, 0], "normal": [0, 0, -1]},
    "left":  {"origin": [-3.5, 0.0, 2.57], "u_axis": [0, 0, -1], "normal": [-1, 0, 0]},
    "right": {"origin": [3.5, 0.0, -2.57], "u_axis": [0, 0, 1], "normal": [1, 0, 0]},
}

def _pt_seg_dist(p, a, b):
    """点到线段距离，返回 (dist, 线段上最近点)。"""
    abx, aby = b[0] - a[0], b[1] - a[1]
    l2 = abx * abx + aby * aby
    if l2 < 1e-12:
        t = 0.0
    else:
        t = max(0.0, min(1.0, ((p[0] - a[0]) * abx + (p[1] - a[1]) * aby) / l2))
    q = (a[0] + abx * t, a[1] + aby * t)
    return math.hypot(p[0] - q[0], p[1] - q[1]), q

def _closest_between_polys(pa, pb):
    """两多边形边之间的最小距离，返回 (dist, pa 上的点, pb 上的点)。"""
    best = (1e9, None, None)
    for i in range(len(pa)):
        a1, a2 = pa[i], pa[(i + 1) % len(pa)]
        for j in range(len(pb)):
            b1, b2 = pb[j], pb[(j + 1) % len(pb)]
            for p, seg, flip in ((a1, (b1, b2), False), (a2, (b1, b2), False),
                                 (b1, (a1, a2), True), (b2, (a1, a2), True)):
                d, q = _pt_seg_dist(p, seg[0], seg[1])
                if d < best[0]:
                    best = (d, q, p) if flip else (d, p, q)
    return best

def compute_supporters(frags):
    """同墙（含玻璃）内按几何邻接算支撑者：g 是 f 的支撑者当且仅当
    两多边形近乎贴合（共享边、收缩后距离 <2cm）、接触点位于 f 的底部
    附近与 g 的顶部附近、且 g 的质心在 f 之下。原地写入 supporters。"""
    by_wall = {}
    for f in frags:
        by_wall.setdefault(f["wall"], []).append(f)
    for wall, group in by_wall.items():
        for f in group:
            if f["bottom"] <= 0.06:
                f["supporters"] = "ground"
                continue
            sup = []
            for g in group:
                if g is f:
                    continue
                if g["centroid"][1] >= f["centroid"][1] - 0.02:
                    continue
                d, pf, pg = _closest_between_polys(f["_poly_abs"], g["_poly_abs"])
                if d > 0.02:
                    continue
                # 接触点须在 f 的下半部、且不低于 g 质心太多（排除纯侧向邻居）
                if pf[1] > f["centroid"][1] + 0.05 or pg[1] < g["centroid"][1] - 0.15:
                    continue
                sup.append(g["id"])
            f["supporters"] = sup

def gen_wall(wall, zones, rng, frags, next_id):
    for rect, sfn in zones:
        seeds = sample_seeds(rect, sfn, rng)
        cells = voronoi_cells(rect, seeds)
        for poly in cells:
            if len(poly) < 3:
                continue
            a = poly_area(poly)
            if a < 0:
                poly = poly[::-1]
                a = -a
            if a < MIN_AREA:
                raise RuntimeError(f"tiny cell area={a:.4f} wall={wall}")
            c = poly_centroid(poly)
            sp = shrink(poly, c, GAP)
            frags.append({
                "id": next_id, "wall": wall, "glass": False,
                "centroid": [round(c[0], 4), round(c[1], 4)],
                "poly": [[round(p[0] - c[0], 4), round(p[1] - c[1], 4)] for p in sp],
                "_poly_abs": sp,
                "area": round(a, 4),
                "mass": round(a * 10.0 + 0.8, 2),
                "bottom": round(min(p[1] for p in sp), 4),
                "top": round(max(p[1] for p in sp), 4),
            })
            next_id += 1
    return next_id

def gen_glass(rng, frags, next_id):
    seeds = sample_seeds(GLASS_RECT, const_spacing(0.55), rng)
    cells = voronoi_cells(GLASS_RECT, seeds)
    for poly in cells:
        if len(poly) < 3:
            continue
        a = poly_area(poly)
        if a < 0:
            poly = poly[::-1]
            a = -a
        c = poly_centroid(poly)
        sp = shrink(poly, c, 0.004)
        frags.append({
            "id": next_id, "wall": "front", "glass": True,
            "centroid": [round(c[0], 4), round(c[1], 4)],
            "poly": [[round(p[0] - c[0], 4), round(p[1] - c[1], 4)] for p in sp],
            "_poly_abs": sp,
            "area": round(a, 4),
            "mass": round(a * 2.0 + 0.15, 2),
            "bottom": round(min(p[1] for p in sp), 4),
            "top": round(max(p[1] for p in sp), 4),
        })
        next_id += 1
    return next_id

def main():
    for attempt in range(20):
        rng = random.Random(20261105 + attempt)
        frags = []
        nid = 0
        try:
            zones = build_zones()
            for wall in ("front", "left", "right", "back"):
                nid = gen_wall(wall, zones[wall], rng, frags, nid)
            nid = gen_glass(rng, frags, nid)
        except RuntimeError as e:
            print(f"attempt {attempt}: {e}, retry")
            continue
        break
    else:
        print("FAILED: could not generate clean fragments")
        sys.exit(1)

    compute_supporters(frags)
    roof_sup = {"front": [], "left": []}
    for f in frags:
        if f["glass"]:
            continue
        if f["wall"] in roof_sup and f["top"] >= WALL_H - 0.1:
            roof_sup[f["wall"]].append(f["id"])
    counts = {}
    for f in frags:
        counts[f["wall"]] = counts.get(f["wall"], 0) + 1
        del f["_poly_abs"]
    # 玻璃明度单独标记，Godot 按 glass 字段选材质
    rng2 = random.Random(99)
    for f in frags:
        f["shade"] = round(rng2.uniform(0.97, 1.03), 3)
    out = {
        "wall_h": WALL_H,
        "thickness": 0.18,
        "glass_thickness": 0.03,
        "walls": WALL_DEFS,
        "fragments": frags,
        "roof_supporters": roof_sup,
    }
    path = "data/house_fragments.json"
    with open(path, "w") as fh:
        json.dump(out, fh)
    sup_none = [f["id"] for f in frags if f["supporters"] == []]
    print(f"attempt={attempt} fragments={len(frags)} counts={counts} "
          f"glass={sum(1 for f in frags if f['glass'])}")
    print(f"roof_supporters front={len(roof_sup['front'])} left={len(roof_sup['left'])}")
    print(f"supporters empty (not ground, none found) = {sup_none}")
    areas = [f["area"] for f in frags]
    print(f"cell area min={min(areas):.3f} max={max(areas):.3f} "
          f"sum={sum(areas):.2f} (wall net area ~= 59.3 + glass 1.54)")

if __name__ == "__main__":
    main()
