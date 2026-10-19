#!/usr/bin/env python3
"""Axonometric structure preview (no GPU needed) from the same JSON the runtime
builds: walls/floors of living + service + north bedroom + M1 grey-box.
Ceilings/roofs are omitted so rooms are visible. Output docs/qa/villa-m1/axonometric.png"""
import json, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from mpl_toolkits.mplot3d.art3d import Poly3DCollection
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
J = lambda p: json.load(open(os.path.join(ROOT, p), encoding="utf-8"))
liv, ssrc = J("data/levels/villa_living_wing.json"), J("data/levels/villa_service_wing.json")
bed, m1 = J("data/levels/villa_rooms/batch1.json"), J("data/levels/villa_full_m1.json")
removed = set(m1["remove_base_geometry"])
boxes = []
def add(rows, col, skip=lambda g: False):
    for g in rows:
        if "size" in g and g["id"] not in removed and not skip(g):
            boxes.append((g["center"], g["size"], col))
ceil = lambda g: g["id"].startswith(("Ceiling", "Roof", "RoomCeiling")) or g.get("kind") == "ceiling"
add([g for g in liv["geometry"] if g["group"] in ("shell", "surfaces", "physics_only")], "#9aa3ad", ceil)
add(ssrc["geometry"] + ssrc["fixtures"], "#6f8fb0", ceil)
add(bed["collisions"], "#a07ab0", ceil)
add(m1["geometry"], "#d9a066", ceil)
fig = plt.figure(figsize=(16, 12))
ax = fig.add_subplot(111, projection="3d")
for (c, s, col) in boxes:
    x0, x1 = c[0]-s[0]/2, c[0]+s[0]/2; y0, y1 = c[1]-s[1]/2, c[1]+s[1]/2; z0, z1 = c[2]-s[2]/2, c[2]+s[2]/2
    # matplotlib axes: X=x, Y=-z (north up), Z=y
    P = lambda x, y, z: (x, -z, y)
    faces = [[P(x0,y1,z0),P(x1,y1,z0),P(x1,y1,z1),P(x0,y1,z1)],
             [P(x0,y0,z0),P(x1,y0,z0),P(x1,y1,z0),P(x0,y1,z0)], [P(x0,y0,z1),P(x1,y0,z1),P(x1,y1,z1),P(x0,y1,z1)],
             [P(x0,y0,z0),P(x0,y0,z1),P(x0,y1,z1),P(x0,y1,z0)], [P(x1,y0,z0),P(x1,y0,z1),P(x1,y1,z1),P(x1,y1,z0)]]
    ax.add_collection3d(Poly3DCollection(faces, facecolor=col, edgecolor="#444", linewidths=.15, alpha=.92))
for row in liv["geometry"]:
    if row.get("type") == "stairs":
        s, e, w = row["start"], row["end"], row["width"]
        ax.add_collection3d(Poly3DCollection([[(s[0]-w/2,-s[2],s[1]),(s[0]+w/2,-s[2],s[1]),(e[0]+w/2,-e[2],e[1]),(e[0]-w/2,-e[2],e[1])]], facecolor="#8e44ad", alpha=.8))
ax.set_xlim(-12, 12); ax.set_ylim(-11, 17); ax.set_zlim(0, 12)
ax.set_box_aspect((24, 28, 9)); ax.view_init(elev=38, azim=-58)
ax.set_xlabel("X"); ax.set_ylabel("north (-Z)"); ax.set_zlabel("Y")
ax.set_title("Villa M1 structure (ceilings hidden) — grey=living  blue=service  purple=north bedroom  orange=M1 grey-box")
fig.tight_layout(); fig.savefig(os.path.join(ROOT, "docs/qa/villa-m1/axonometric.png"), dpi=80)
print("wrote docs/qa/villa-m1/axonometric.png", len(boxes), "boxes")
