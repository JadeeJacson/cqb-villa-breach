#!/usr/bin/env python3
"""平面图渲染器：把 probe_floorplan.gd 导出的 JSON 画成分层俯视图。

用法：
  python draw_floorplan.py [--in DIR] [--out DIR] [--maps 0,1,2,3]

数据来自 tests/probe_floorplan.tscn（Godot headless 导出），口径与 probe_map_audit 一致。
输出每张图每个楼层带一张 PNG：map{id}_f{k}.png。
"""
import argparse
import json
import os
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.patches as mpatches
from matplotlib import font_manager
from matplotlib.path import Path
import matplotlib.pyplot as plt

MAP_NAMES = {0: "夜袭别墅", 1: "北仓", 2: "商场", 3: "夜栖旅舍"}

# 颜色（浅色主题）
C_WALL = "#3d4657"
C_THIN = "#8d5b9e"
C_FLOOR = "#e8eaf0"
C_FURN = "#b9c4d4"
C_PROP = "#d8c9a3"
C_DOOR = "#e08a2e"
C_HOLD = "#2f6fb2"
C_PATROL = "#3d9a50"
C_RUSH = "#c0392b"
C_HOSTAGE = "#0e9aa7"
C_EVID = "#d4a017"
C_COVER = "#7d5ba6"
C_BUDDY = "#2471a3"
C_ENTRY = "#111111"

BEHAVIOR_COLOR = {"hold": C_HOLD, "patrol": C_PATROL, "rush": C_RUSH}


def register_cjk_font() -> bool:
    for path in ("C:/Windows/Fonts/NotoSansSC-VF.ttf",
                 "C:/Windows/Fonts/msyh.ttc",
                 "C:/Windows/Fonts/simhei.ttf"):
        if os.path.exists(path):
            try:
                font_manager.fontManager.addfont(path)
                name = font_manager.FontProperties(fname=path).get_name()
                plt.rcParams["font.family"] = [name]
                plt.rcParams["axes.unicode_minus"] = False
                return True
            except Exception:
                continue
    return False


def kind_style(kind: str):
    if kind.startswith("墙体"):
        return C_WALL, 1.0, 0.95
    if kind == "薄墙":
        return C_THIN, 0.85, 0.9
    if kind == "门板":
        return C_DOOR, 1.0, 0.9
    if kind.startswith("地面"):
        return C_FLOOR, 0.55, 0.5
    if kind.startswith("家具"):
        return C_FURN, 0.85, 0.9
    if kind.startswith("道具"):
        return C_PROP, 0.85, 0.9
    return "#9aa4b2", 0.8, 0.85


def floor_bands(data: dict):
    """按可行走层锚点（门/敌人/人质/掩体点/物证/出生点的 y）聚类出楼层，
    层与层之间取中点切开。几何体的 y 是连续的（通高墙、夹层），不能按 gap 聚类；
    锚点才站在真正的可行走面上。返回 [(lo, hi, label)]，首层向下无穷、末层向上无穷。
    """
    ys = []
    for n in data["doors"]:
        ys.append(n["c"][1])
    for key in ("enemies", "hostages", "evidence", "cover"):
        for n in data[key]:
            ys.append(n["p"][1])
    ys.append(data["entry"][1])
    ys.sort()
    clusters = []
    for y in ys:
        if clusters and y - clusters[-1][-1] <= 1.0:
            clusters[-1].append(y)
        else:
            clusters.append([y])
    if not clusters:
        return [(-1e9, 1e9, "?")]
    bounds = []
    for a, b in zip(clusters, clusters[1:]):
        ca = (a[0] + a[-1]) * 0.5
        cb = (b[0] + b[-1]) * 0.5
        bounds.append((ca + cb) * 0.5)
    out = []
    lo = -1e9
    for i, c in enumerate(clusters):
        hi = bounds[i] if i < len(bounds) else 1e9
        out.append((lo, hi, "可行走面 y %.1f~%.1f m" % (c[0], c[-1])))
        lo = hi
    return out


def in_band(aabb, lo, hi) -> bool:
    _, y, _, _, sy, _ = aabb
    return y < hi and y + sy > lo


def draw_door(ax, d):
    c = d["c"]
    yaw = d["yaw"]
    w = d.get("w", 0.9)
    color = C_RUSH if d.get("locked") else C_DOOR
    # 洞口：沿门平面的一条线（法线 = yaw 方向）
    import math
    nx, nz = math.cos(yaw), math.sin(yaw)
    tx, tz = -nz, nx
    ax.plot([c[0] - tx * w * 0.5, c[0] + tx * w * 0.5],
            [c[2] - tz * w * 0.5, c[2] + tz * w * 0.5],
            color=color, lw=2.4, solid_capstyle="butt", zorder=6)
    # 摆动弧（示意开门方向）
    arc = mpatches.Arc((c[0], c[2]), w * 2, w * 2, angle=math.degrees(yaw),
                       theta1=0, theta2=90, color=color, lw=0.9, alpha=0.7, zorder=6)
    ax.add_patch(arc)


def render(data: dict, out_path: str, title: str):
    bands = floor_bands(data)
    n = len(bands)
    fig, axes = plt.subplots(1, n, figsize=(7.2 * n, 7.2), squeeze=False)
    fig.suptitle(title, fontsize=15, fontweight="bold")

    for idx, (lo, hi, label) in enumerate(bands):
        ax = axes[0][idx]
        ax.set_title("楼层 %d（%s）" % (idx + 1, label), fontsize=11)
        ax.set_aspect("equal")
        ax.grid(True, ls=":", lw=0.4, alpha=0.5)
        ax.set_xlabel("X (m)")
        ax.set_ylabel("Z (m)")

        # 1) 碰撞盒
        for b in data["bodies"]:
            aabb = b["aabb"]
            if not in_band(aabb, lo, hi):
                continue
            x, y, z, sx, sy, sz = aabb
            color, lw, alpha = kind_style(b["kind"])
            ax.add_patch(mpatches.Rectangle((x, z), sx, sz,
                                            facecolor=color, edgecolor="#2228",
                                            lw=lw * 0.5, alpha=alpha, zorder=2))
        # 2) 门
        for d in data["doors"]:
            if lo <= d["c"][1] <= hi:
                draw_door(ax, d)
        # 3) 掩体点
        for c in data["cover"]:
            if lo <= c["p"][1] <= hi:
                ax.plot(c["p"][0], c["p"][2], marker="o", ms=2.6, color=C_COVER, zorder=5)
        # 4) 敌人
        for e in data["enemies"]:
            if lo <= e["p"][1] <= hi:
                col = BEHAVIOR_COLOR.get(str(e.get("behavior", "")), "#777")
                ax.plot(e["p"][0], e["p"][2], marker="^", ms=7, color=col,
                        mec="#0008", zorder=7)
        # 5) 队友
        for b in data.get("buddies", []):
            if lo <= b["p"][1] <= hi:
                ax.plot(b["p"][0], b["p"][2], marker="s", ms=6, color=C_BUDDY, zorder=7)
        # 6) 人质
        for h in data["hostages"]:
            if lo <= h["p"][1] <= hi:
                ax.plot(h["p"][0], h["p"][2], marker="o", ms=8, mfc="none",
                        mec=C_HOSTAGE, mew=2, zorder=7)
        # 7) 物证
        for ev in data["evidence"]:
            if lo <= ev["p"][1] <= hi:
                ax.plot(ev["p"][0], ev["p"][2], marker="*", ms=11, color=C_EVID,
                        mec="#0008", zorder=7)
        # 8) 出生点
        if lo <= data["entry"][1] <= hi:
            ax.plot(data["entry"][0], data["entry"][2], marker="x", ms=11,
                    mew=2.6, color=C_ENTRY, zorder=8)
            ax.annotate("出生点", (data["entry"][0], data["entry"][2]),
                        textcoords="offset points", xytext=(6, 6), fontsize=8)

        ax.autoscale_view()
        ax.margins(0.06)

    handles = [
        mpatches.Patch(color=C_WALL, label="墙体"),
        mpatches.Patch(color=C_THIN, label="薄墙"),
        mpatches.Patch(color=C_FLOOR, label="地面"),
        mpatches.Patch(color=C_FURN, label="家具"),
        mpatches.Patch(color=C_PROP, label="道具"),
        mpatches.Patch(color=C_DOOR, label="门（橙=可开）"),
        mpatches.Patch(color=C_RUSH, label="上锁的门 / rush 反应组"),
        mpatches.Patch(color=C_HOLD, label="hold 据守"),
        mpatches.Patch(color=C_PATROL, label="patrol 巡逻"),
        mpatches.Patch(color=C_HOSTAGE, label="人质"),
        mpatches.Patch(color=C_EVID, label="物证"),
        mpatches.Patch(color=C_COVER, label="掩体点"),
        mpatches.Patch(color=C_BUDDY, label="队友"),
        mpatches.Patch(color=C_ENTRY, label="出生点"),
    ]
    fig.legend(handles=handles, loc="lower center", ncol=7, fontsize=8,
               frameon=False, bbox_to_anchor=(0.5, 0.005))
    fig.tight_layout(rect=(0, 0.05, 1, 0.96))
    fig.savefig(out_path, dpi=130)
    plt.close(fig)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="indir",
                    default="F:/Dev/Projects/game-lab/_scratch/floorplan")
    ap.add_argument("--out", dest="outdir",
                    default="F:/Dev/Projects/game-lab/_scratch/floorplan")
    ap.add_argument("--maps", default="0,1,2,3")
    args = ap.parse_args()
    register_cjk_font()

    for mid in [int(x) for x in args.maps.split(",")]:
        src = os.path.join(args.indir, "map%d.json" % mid)
        if not os.path.exists(src):
            print("missing", src, file=sys.stderr)
            continue
        with open(src, encoding="utf-8") as f:
            data = json.load(f)
        out = os.path.join(args.outdir, "map%d_plan.png" % mid)
        render(data, out, "图 %d「%s」平面图（种子 %d）" % (mid, MAP_NAMES.get(mid, "?"), data["seed"]))
        print("rendered", out)


if __name__ == "__main__":
    main()
