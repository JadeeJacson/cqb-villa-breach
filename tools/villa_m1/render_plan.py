#!/usr/bin/env python3
"""Render the M1 villa plan (1F / 2F) from the SAME JSON files the runtime reads.
Output: docs/qa/villa-m1/plan.png.  Usage: python3 tools/villa_m1/render_plan.py"""
import json, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle
plt.rcParams["font.family"] = ["Noto Sans SC", "Noto Serif CJK SC", "DejaVu Sans"]
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
J = lambda p: json.load(open(os.path.join(ROOT, p), encoding="utf-8"))
liv, ssrc, srun = J("data/levels/villa_living_wing.json"), J("data/levels/villa_service_wing.json"), J("data/levels/villa_service_runtime.json")
bed, m1 = J("data/levels/villa_rooms/batch1.json"), J("data/levels/villa_full_m1.json")
rooms = liv["rooms"] + srun["rooms"] + m1["rooms"]
portals = liv["portals"] + srun["portals"] + m1["portals"]
anchors = liv["anchors"] + srun["anchors"] + m1["anchors"]
removed = set(m1["remove_base_geometry"])
walls = []  # (x0,x1,z0,z1,y0,y1,colour)
def add(rows, colour, kinds=None):
    for g in rows:
        if "size" not in g or g.get("id") in removed:
            continue
        c, s = g["center"], g["size"]
        if kinds and g.get("kind", g.get("group")) not in kinds:
            continue
        if s[1] < 0.5 and g.get("kind") not in ("wall",):
            continue
        walls.append((c[0]-s[0]/2, c[0]+s[0]/2, c[2]-s[2]/2, c[2]+s[2]/2, c[1]-s[1]/2, c[1]+s[1]/2, colour))
add([g for g in liv["geometry"] if g.get("group") in ("shell", "joinery")], "#333333")
add([g for g in liv["geometry"] if g.get("group") == "physics_only"], "#b08a5a")
add(ssrc["geometry"], "#1f4e79", ["wall"])
add(ssrc["fixtures"], "#b08a5a")
add([g for g in bed["collisions"] if g["id"].startswith("Room") and not g["id"].startswith(("RoomFloor", "RoomCeiling"))], "#7a2e8a")
add([g for g in bed["collisions"] if not g["id"].startswith("Room")], "#b08a5a")
add([g for g in m1["geometry"] if g["kind"] == "wall"], "#c0392b")
fig, axes = plt.subplots(1, 2, figsize=(20, 13))
for ax, (fid, elev, title) in zip(axes, [("1f", 0.0, "1F  (Y=0)"), ("2f", 3.4, "2F  (Y=3.4)")]):
    for r in rooms:
        if r["floor"] != fid:
            continue
        b = r["bounds"]
        new = r["id"].startswith(("west.", "upper.")) or r["id"] in ("exterior.courtyard", "exterior.west", "exterior.rear_west")
        out = r["id"].startswith("exterior.") or r["id"] == "upper.terrace"
        ax.add_patch(Rectangle((b[0], b[2]), b[1]-b[0], b[3]-b[2], fc="#e8f4e8" if out else ("#fff4d6" if new else "#eef2f8"), ec="#999", lw=.6))
        ax.text((b[0]+b[1])/2, (b[2]+b[3])/2, r.get("label", r["id"]) + "\n" + r["id"], ha="center", va="center", fontsize=7)
    for x0, x1, z0, z1, y0, y1, col in walls:
        if y1 > elev + 0.3 and y0 < elev + 1.5:
            ax.add_patch(Rectangle((x0, z0), x1-x0, z1-z0, fc=col, ec=col, lw=.3))
    for p in portals:
        s, e = p["start"], p["end"]
        if abs(s[1]-elev) > .2 and abs(e[1]-elev) > .2:
            continue
        col = {"door": "#e67e22", "opening": "#27ae60", "stairs": "#8e44ad"}[p["kind"]]
        ax.annotate("", xy=(e[0], e[2]), xytext=(s[0], s[2]), arrowprops=dict(arrowstyle="<->", color=col, lw=1.6))
    for a in anchors:
        if abs(a["position"][1]-elev) < .2:
            ax.plot(a["position"][0], a["position"][2], "o", ms=4, color="#2c3e50")
    ax.set_xlim(-12, 12); ax.set_ylim(11, -17); ax.set_aspect("equal"); ax.grid(alpha=.25)
    ax.set_title(title + "   north = -Z (up)"); ax.set_xlabel("X (m)"); ax.set_ylabel("Z (m)")
fig.suptitle("Villa M1 full structure — generated from data/levels/*.json (same files as runtime)\n"
             "red=M1 grey-box walls  black=living shell  blue=service shell  purple=north bedroom  brown=furniture colliders  "
             "orange=door  green=opening  violet=stairs", fontsize=11)
os.makedirs(os.path.join(ROOT, "docs/qa/villa-m1"), exist_ok=True)
fig.tight_layout()
fig.savefig(os.path.join(ROOT, "docs/qa/villa-m1/plan.png"), dpi=90)
print("wrote docs/qa/villa-m1/plan.png")
