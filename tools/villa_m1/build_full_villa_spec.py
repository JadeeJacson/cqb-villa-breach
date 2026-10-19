#!/usr/bin/env python3
"""M1 full-villa structure spec generator (single source of truth).

Rooms + portals are authored here once; wall segments, door openings, door
hinges, floor/ceiling slabs, anchors and routes are DERIVED from them and
written to data/levels/villa_full_m1.json. The runtime builder
(scripts/world/villa_full_builder.gd) and the plan image
(tools/villa_m1/render_plan.py) both read only that JSON plus the already
published living/service/bedroom specs, so plan and runtime share one source.

Coordinates: metre, Y up, north = -Z. 1F = 0.0, 2F = 3.4.
Usage: python3 tools/villa_m1/build_full_villa_spec.py   (run from repo root)
"""
import hashlib, json, os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "data/levels/villa_full_m1.json")
BASES = {
    "living": "data/levels/villa_living_wing.json",
    "service_source": "data/levels/villa_service_wing.json",
    "service_runtime": "data/levels/villa_service_runtime.json",
    "bedroom": "data/levels/villa_rooms/batch1.json",
}
T = 0.22            # wall thickness
F1, F2 = 0.0, 3.4   # floor elevations
DOOR_W, DOOR_H = 1.4, 2.2
LEAF_W = DOOR_W - 0.04

def sha(path):
    with open(os.path.join(ROOT, path), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()

def r3(v):
    return [round(float(x), 4) for x in v]

# ---------------------------------------------------------------- rooms
ROOMS = [
    # id, floor, bounds [x0,x1,z0,z1], label, purpose
    ("west.hall", "1f", [-2.2, 0, -11, -3], "西翼走廊", "连接客厅、书房、储藏室与内院的一层西侧走廊"),
    ("west.study", "1f", [-8, -2.2, -11, -6], "书房", "西翼书房，带西院外门，CQB 侧翼突入点"),
    ("west.storage", "1f", [-8, 0, -14, -11], "储藏室", "北侧长条储藏间，带西院外门"),
    ("exterior.courtyard", "1f", [-8, -2.2, -6, -3], "内院廊下", "客厅北窗外的有顶廊下内院，与西院相通"),
    ("exterior.west", "1f", [-11, -8, -16, -3], "西院", "西侧院落，连接书房/储藏室外门与后院"),
    ("exterior.rear_west", "1f", [-8, 0, -16, -14], "后院西段", "储藏室北侧通道，与后院平台相连形成外环"),
    ("upper.west_hall", "2f", [-2.2, 0, -10.6, -2.8], "二层西走廊", "上层画廊西侧走廊，连接主卧、次卧与浴室"),
    ("upper.bedroom_b", "2f", [-8, -2.2, -6.8, -2.8], "次卧", "二层西侧次卧"),
    ("upper.bath", "2f", [-8, -2.2, -10.6, -6.8], "公共浴室", "二层西北浴室"),
    ("upper.master", "2f", [-8, 0, -2.8, 2.2], "主卧", "客厅上方主卧，任务关键房间"),
    ("upper.closet", "2f", [-8, -4, 2.2, 5], "主卧衣帽间", "主卧西南衣帽间"),
    ("upper.master_bath", "2f", [-4, 0, 2.2, 5], "主卧浴室", "主卧东南浴室"),
    ("upper.lounge", "2f", [0, 6, -2.8, 4], "二层起居室", "餐厅上方家庭起居室"),
    ("upper.terrace", "2f", [0, 6, 4, 8], "南露台", "画廊上方露天露台，矮墙围合"),
    ("upper.north_bedroom", "2f", [0, 6, -10.6, -5], "北卧室", "batch1 北卧室（PR #9 资产）正式接入公共别墅"),
]

# ---------------------------------------------------------------- portals
# (id, kind, from, to, wall axis, wall coord, centre along wall, floor y, width)
#  axis "z": wall at constant Z, opening runs along X.   axis "x": wall at constant X.
# Door leaves swing away from "from" (the test opens from the start point).
PORTALS = [
    ("m1.living_hall", "door", "west.hall", "villa.living", "z", -3, -1.1, F1, DOOR_W),
    ("m1.hall_courtyard", "door", "west.hall", "exterior.courtyard", "x", -2.2, -4.5, F1, DOOR_W),
    ("m1.hall_study", "door", "west.hall", "west.study", "x", -2.2, -8.5, F1, DOOR_W),
    ("m1.hall_storage", "door", "west.hall", "west.storage", "z", -11, -1.1, F1, DOOR_W),
    # Exterior doors swing INTO the building: a leaf opened into the 3 m west yard
    # stands across the yard path (QA run 2: courtyard_yard / yard_rear blocked).
    ("m1.study_yard", "door", "exterior.west", "west.study", "x", -8, -8.5, F1, DOOR_W),
    ("m1.storage_yard", "door", "exterior.west", "west.storage", "x", -8, -12.5, F1, DOOR_W),
    ("m1.courtyard_yard", "opening", "exterior.courtyard", "exterior.west", "x", -8, -4.5, F1, 2.6),
    ("m1.yard_rear_west", "opening", "exterior.west", "exterior.rear_west", "x", -8, -15, F1, 1.8),
    ("m1.rear_west_rear", "opening", "exterior.rear_west", "exterior.rear", "x", 0, -15, F1, 1.8),
    ("m1.gallery_hall", "opening", "villa.upper_gallery", "upper.west_hall", "x", 0, -3.9, F2, 1.6),
    ("m1.hall_bedroom_b", "door", "upper.west_hall", "upper.bedroom_b", "x", -2.2, -4.8, F2, DOOR_W),
    ("m1.hall_bath", "door", "upper.west_hall", "upper.bath", "x", -2.2, -8.7, F2, DOOR_W),
    ("m1.hall_master", "door", "upper.west_hall", "upper.master", "z", -2.8, -1.1, F2, DOOR_W),
    ("m1.master_closet", "door", "upper.master", "upper.closet", "z", 2.2, -5.9, F2, DOOR_W),
    ("m1.master_bath", "door", "upper.master", "upper.master_bath", "z", 2.2, -1.9, F2, DOOR_W),
    ("m1.gallery_lounge", "door", "villa.upper_gallery", "upper.lounge", "z", -2.8, 1.4, F2, DOOR_W),
    ("m1.lounge_terrace", "door", "upper.lounge", "upper.terrace", "z", 4, 3.0, F2, DOOR_W),
]
# Bedroom batch1 doorway is already cut in its imported shell (X 4.6..5.8, Z -5).
BEDROOM_PORTAL = {"id": "m1.gallery_north_bedroom", "kind": "door", "from": "villa.upper_gallery",
    "to": "upper.north_bedroom", "start": [5.2, F2, -4.2], "end": [5.2, F2, -5.8], "width": 1.2,
    "height": 2.2, "bidirectional": True}

# ---------------------------------------------------------------- walls
# (id, axis, coord, a, b, y0, y1, material)   openings are cut from PORTALS on the same line.
H1, H2 = (F1, 3.4), (F2, 6.66)
WALLS = [
    ("W1_LivingNorthEast", "z", -3, -2.2, 0, 0, 3.2, "VL_Plaster"),   # replaces LivingNorthB
    ("W1_HallWest", "x", -2.2, -11, -3, *H1, "VL_Plaster"),
    ("W1_CourtyardStudy", "z", -6, -8, -2.2, *H1, "VL_Plaster"),
    ("W1_StudyWest", "x", -8, -11, -6, *H1, "VL_Plaster"),
    ("W1_StorageSouth", "z", -11, -8, 0, *H1, "VL_Plaster"),
    ("W1_StorageWest", "x", -8, -14, -11, *H1, "VL_Plaster"),
    ("W1_StorageNorth", "z", -14, -8, 0, *H1, "VL_Plaster"),
    ("W2_GalleryWest", "x", 0, -5, -2.8, 3.4, 6.5, "VL_Plaster"),     # replaces UpperWest
    ("W2_UpperNorthEast", "z", -5, 6, 9, 3.4, 6.5, "VL_Plaster"),     # remainder of UpperNorth
    ("W2_HallWest", "x", -2.2, -10.6, -2.8, *H2, "VL_Plaster"),
    ("W2_North", "z", -10.6, -8, 0, 3.2, 6.66, "VL_Plaster"),
    ("W2_BedBath", "z", -6.8, -8, -2.2, *H2, "VL_Plaster"),
    ("W2_West", "x", -8, -10.6, 5, 3.2, 6.66, "VL_Plaster"),
    ("W2_MasterNorth", "z", -2.8, -8, 0, *H2, "VL_Plaster"),
    ("W2_LoungeNorth", "z", -2.8, 0, 6, 3.4, 6.5, "VL_Plaster"),        # replaces UpperGallerySouth
    ("W2_MasterSouth", "z", 2.2, -8, 0, *H2, "VL_Plaster"),
    ("W2_ClosetBath", "x", -4, 2.2, 5, *H2, "VL_Plaster"),
    ("W2_South", "z", 5, -8, 0, 3.2, 6.66, "VL_Plaster"),
    ("W2_LoungeWest", "x", 0, -2.8, 5, *H2, "VL_Plaster"),
    ("W2_LoungeSouth", "z", 4, 0, 6, *H2, "VL_Plaster"),
    ("P2_TerraceSouth", "z", 8, 0, 6.11, F2, F2 + 1.1, "VL_Stone"),
    ("P2_TerraceWest", "x", 0, 5, 8, F2, F2 + 1.1, "VL_Stone"),
    ("PX_WestFence", "x", -11, -16, -3, F1, 2.4, "VL_Stone"),
    ("PX_NorthFence", "z", -16, -11, 0, F1, 2.4, "VL_Stone"),
    ("PX_WestYardSouth", "z", -3, -11, -8, F1, 2.4, "VL_Stone"),
]

SLABS = []  # (id, kind, x0,x1, z0,z1, y0,y1, material, surf)
def slab(i, kind, b, y0, y1, mat, surf):
    SLABS.append((i, kind, b[0], b[1], b[2], b[3], y0, y1, mat, surf))
for rid, fl, b, *_ in ROOMS:
    if rid == "upper.north_bedroom":
        continue  # imported batch1 shell owns its own floor/ceiling
    tag = rid.replace(".", "_")
    outdoor = rid.startswith("exterior.") or rid == "upper.terrace"
    if fl == "1f":
        slab("Floor_" + tag, "floor", b, -0.24, 0.0, "VL_Stone" if outdoor else "VL_FloorOak", "stone" if outdoor else "wood")
        if not rid.startswith("exterior.") or rid == "exterior.courtyard":
            slab("Ceiling_" + tag, "ceiling", b, 3.2, 3.3, "VL_Plaster", "concrete")
    else:
        slab("Floor_" + tag, "floor", b, 3.3, 3.4, "VL_Stone" if outdoor else "VL_FloorOak", "stone" if outdoor else "wood")
        if not outdoor:
            slab("Ceiling_" + tag, "ceiling", b, 6.5, 6.66, "VL_Plaster", "concrete")
# 1F roofs where nothing is built above (storage + hall north strip).
slab("Roof_storage", "ceiling", [-8, 0, -14, -11], 3.3, 3.4, "VL_Stone", "concrete")
slab("Roof_hall_north", "ceiling", [-8, 0, -11, -10.6], 3.3, 3.4, "VL_Stone", "concrete")

def box(i, kind, x0, x1, y0, y1, z0, z1, mat, surf):
    return {"id": i, "kind": kind, "center": r3([(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2]),
            "size": r3([x1 - x0, y1 - y0, z1 - z0]), "material": mat, "surf": surf}

def portal_rows():
    rows, doors, cuts = [], [], {}
    for pid, kind, a, b, axis, c, m, y, w in PORTALS:
        ra = next(r for r in ROOMS if r[0] == a)[2] if a.split(".")[0] in ("west", "exterior", "upper") and any(r[0] == a for r in ROOMS) else None
        start, end = ([c, y, m], [c, y, m]) if axis == "x" else ([m, y, c], [m, y, c])
        k = 0 if axis == "x" else 2
        # which side is "from": decide by room centre
        sign = side_of(a, axis, c)
        start[k] = c + 0.7 * sign
        end[k] = c - 0.7 * sign
        rows.append({"id": pid, "kind": kind, "from": a, "to": b, "start": r3(start), "end": r3(end),
                     "width": w, "height": DOOR_H, "bidirectional": True})
        cuts.setdefault((axis, c, y), []).append((m - w / 2, m + w / 2, y + DOOR_H if kind == "door" else y + DOOR_H + 0.3, pid))
        if kind == "door":
            # The leaf sweeps into the "to" room. Hinge on the jamb nearest that
            # room's corner so the open leaf folds against the side wall instead
            # of standing as a blade in the approach path (QA: hall_storage).
            tb = ALL_ROOMS[b]
            lo, hi = (tb[0], tb[1]) if axis == "z" else (tb[2], tb[3])
            near_low = (m - w / 2) - lo <= hi - (m + w / 2)
            if axis == "z":
                hinge, yaw = ([m - w / 2 + 0.02, y, c], 0) if near_low else ([m + w / 2 - 0.02, y, c], 180)
            else:
                hinge, yaw = ([c, y, m - w / 2 + 0.02], -90) if near_low else ([c, y, m + w / 2 - 0.02], 90)
            doors.append({"portal": pid, "hinge": r3(hinge), "width": round(LEAF_W, 4), "yaw_degrees": yaw,
                          "open_sign": 1, "panel_gap": 0.018, "panel_height": 2.162})
    return rows, doors, cuts

ALL_ROOMS = {}
def load_base_rooms():
    liv = json.load(open(os.path.join(ROOT, BASES["living"])))
    svc = json.load(open(os.path.join(ROOT, BASES["service_runtime"])))
    for r in liv["rooms"] + svc["rooms"]:
        ALL_ROOMS[r["id"]] = r["bounds"]
    for rid, fl, b, *_ in ROOMS:
        ALL_ROOMS[rid] = b

def side_of(room, axis, c):
    b = ALL_ROOMS[room]
    centre = (b[0] + b[1]) / 2 if axis == "x" else (b[2] + b[3]) / 2
    return 1 if centre > c else -1

def wall_rows(cuts):
    rows = []
    for wid, axis, c, a, b, y0, y1, mat in WALLS:
        holes = sorted(h for (ax, cc, fy), hs in cuts.items() for h in hs
                       if ax == axis and abs(cc - c) < 1e-6 and y0 - 0.01 <= fy < y1 and a - 1e-6 <= h[0] and h[1] <= b + 1e-6)
        cur, n = a, 0
        def emit(p0, p1, q0, q1, suffix):
            if p1 - p0 < 1e-4 or q1 - q0 < 1e-4:
                return
            if axis == "z":
                rows.append(box(wid + suffix, "wall", p0, p1, q0, q1, c - T / 2, c + T / 2, mat, "concrete" if mat == "VL_Plaster" else "stone"))
            else:
                rows.append(box(wid + suffix, "wall", c - T / 2, c + T / 2, q0, q1, p0, p1, mat, "concrete" if mat == "VL_Plaster" else "stone"))
        for h0, h1, head, pid in holes:
            emit(cur, h0, y0, y1, "_%d" % n); n += 1
            emit(h0, h1, max(head, y0), y1, "_Head%d" % n) if head < y1 else None
            cur = h1
        emit(cur, b, y0, y1, "_%d" % n)
    return rows

ANCHORS = [
    # id, room, position, role, facing, purpose
    ("m1.west_hall", "west.hall", [-1.1, F1, -6.5], "patrol", [0, 0, -1], "西翼走廊中段巡逻点"),
    ("m1.study", "west.study", [-5.0, F1, -8.5], "observation", [1, 0, 0], "书房中心"),
    ("m1.storage", "west.storage", [-4.0, F1, -12.5], "observation", [1, 0, 0], "储藏室中心"),
    ("m1.courtyard", "exterior.courtyard", [-5.0, F1, -4.5], "cover", [1, 0, 0], "内院廊下掩体位"),
    ("m1.west_yard", "exterior.west", [-9.5, F1, -8.5], "entry", [1, 0, 0], "西院突入集结点"),
    ("m1.rear_west", "exterior.rear_west", [-4.0, F1, -15.0], "patrol", [1, 0, 0], "后院西段巡逻点"),
    ("m1.upper_hall", "upper.west_hall", [-1.1, F2, -6.5], "patrol", [0, 0, 1], "二层西走廊中段"),
    ("m1.bedroom_b", "upper.bedroom_b", [-5.0, F2, -4.8], "observation", [1, 0, 0], "次卧中心"),
    ("m1.bath", "upper.bath", [-5.0, F2, -8.7], "observation", [1, 0, 0], "浴室中心"),
    ("m1.master", "upper.master", [-4.0, F2, -0.3], "objective", [0, 0, 1], "主卧——任务目标房间"),
    ("m1.closet", "upper.closet", [-6.0, F2, 3.6], "hold", [0, 0, -1], "衣帽间守点"),
    ("m1.master_bath", "upper.master_bath", [-2.0, F2, 3.6], "hold", [0, 0, -1], "主卧浴室守点"),
    ("m1.lounge", "upper.lounge", [3.0, F2, 1.6], "observation", [0, 0, 1], "二层起居室中心"),
    ("m1.terrace", "upper.terrace", [3.0, F2, 6.2], "observation", [0, 0, -1], "露台观察点"),
    ("m1.north_bedroom", "upper.north_bedroom", [5.2, F2, -6.75], "observation", [0, 0, -1], "北卧室门内（batch1 inside 锚点）"),
    ("m1.north_bedroom_window", "upper.north_bedroom", [4.8, F2, -10.0], "objective", [0, 0, -1], "北卧室窗边（batch1 window 锚点）"),
]
ROUTES = [
    ("m1.route.living_hall", "probe.living_north", "m1.west_hall", "客厅北门进入西翼走廊"),
    ("m1.route.hall_study", "m1.west_hall", "m1.study", "走廊到书房"),
    ("m1.route.hall_courtyard", "m1.west_hall", "m1.courtyard", "走廊外门到内院"),
    ("m1.route.hall_storage", "m1.west_hall", "m1.storage", "走廊到储藏室"),
    ("m1.route.study_yard", "m1.study", "m1.west_yard", "书房外门到西院"),
    ("m1.route.storage_yard", "m1.storage", "m1.west_yard", "储藏室外门到西院"),
    ("m1.route.courtyard_yard", "m1.courtyard", "m1.west_yard", "内院到西院开放口"),
    ("m1.route.yard_rear", "m1.west_yard", "service.rear", "西院经后院西段到后门平台（外环）"),
    ("m1.route.gallery_hall", "probe.upper_gallery", "m1.upper_hall", "上层画廊到二层西走廊"),
    ("m1.route.hall_bedroom_b", "m1.upper_hall", "m1.bedroom_b", "二层走廊到次卧"),
    ("m1.route.hall_bath", "m1.upper_hall", "m1.bath", "二层走廊到浴室"),
    ("m1.route.hall_master", "m1.upper_hall", "m1.master", "二层走廊到主卧"),
    ("m1.route.master_closet", "m1.master", "m1.closet", "主卧到衣帽间"),
    ("m1.route.master_bath", "m1.master", "m1.master_bath", "主卧到主卧浴室"),
    ("m1.route.gallery_lounge", "probe.upper_gallery", "m1.lounge", "画廊到二层起居室"),
    ("m1.route.lounge_terrace", "m1.lounge", "m1.terrace", "起居室到露台"),
    ("m1.route.gallery_north_bedroom", "probe.upper_gallery", "m1.north_bedroom", "画廊经卧室门进入北卧室"),
    ("m1.route.north_bedroom_window", "m1.north_bedroom", "m1.north_bedroom_window", "北卧室门内到窗边"),
    ("m1.mission.front_to_master", "service.front", "m1.master", "任务主线：正门→玄关→画廊→楼梯→二层→主卧"),
    ("m1.mission.rear_to_north_bedroom", "service.rear", "m1.north_bedroom_window", "任务主线：后门→车库→厨房→餐厅→楼梯→北卧室"),
    ("m1.mission.west_to_terrace", "m1.west_yard", "m1.terrace", "侧翼：西院→书房→走廊→客厅→楼梯→起居室→露台"),
    ("m1.mission.side_to_bath", "service.side", "m1.bath", "侧门：侧院→服务走廊→厨房→餐厅→楼梯→二层西浴室"),
]
LIGHTS = []  # placeholder fill lights (no shadows) so new rooms are not pitch black; tuned in lighting pass
for rid, fl, b, *_ in ROOMS:
    if rid.startswith("exterior.") or rid in ("upper.terrace", "upper.north_bedroom"):
        continue
    y = (3.2 if fl == "1f" else 6.5) - 0.45
    LIGHTS.append({"id": "M1Fill_" + rid.replace(".", "_"), "position": r3([(b[0] + b[1]) / 2, y, (b[2] + b[3]) / 2]),
                   "color": [1.0, 0.86, 0.68], "energy": 0.9, "range": max(b[1] - b[0], b[3] - b[2]) * 0.75 + 1.0,
                   "shadow": False, "group": "practical"})

def main():
    load_base_rooms()
    portals, doors, cuts = portal_rows()
    portals.append(BEDROOM_PORTAL)
    walls = wall_rows(cuts)
    slabs = [box(i, k, x0, x1, y0, y1, z0, z1, m, s) for i, k, x0, x1, z0, z1, y0, y1, m, s in SLABS]
    spec = {
        "version": 1,
        "stage": "m1_full_structure",
        "status_note": "M1 完整结构：灰盒墙体/楼板/门洞 + 已发布客厅/服务/北卧室资产。灯光与细节在后续阶段替换。",
        "base_sha256": {k: sha(v) for k, v in BASES.items()},
        "remove_base_geometry": ["UpperNorth", "UpperWest", "UpperGallerySouth", "LivingNorthB", "UpperPlanter"],
        "move_base_instances": [{"id": "upper.plant", "position": [5.3, F2, 3.3], "yaw_degrees": 0,
                                  "collision": {"id": "M1_LoungePlanter", "center": [5.3, F2 + 0.3, 3.3], "size": [0.65, 0.6, 0.65], "surf": "wood"}}],
        "rooms": [{"id": i, "floor": f, "bounds": b, "label": l, "purpose": p} for i, f, b, l, p in ROOMS],
        "portals": portals,
        "doors": doors,
        "bedroom_door": {"portal": BEDROOM_PORTAL["id"], "hinge": [4.6, F2, -5.0], "width": 1.2, "yaw_degrees": 0,
                          "open_sign": 1, "panel_gap": 0.018, "panel_height": 2.162},
        "anchors": [{"id": i, "room": r, "position": r3(p), "role": ro, "facing": f, "purpose": pu} for i, r, p, ro, f, pu in ANCHORS],
        "routes": [{"id": i, "from": a, "to": b, "purpose": p} for i, a, b, p in ROUTES],
        "geometry": walls + slabs,
        "lighting": LIGHTS,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(spec, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("wrote", os.path.relpath(OUT, ROOT), "rooms", len(ROOMS) , "portals", len(portals), "doors", len(doors) + 1,
          "boxes", len(spec["geometry"]), "routes", len(ROUTES))

if __name__ == "__main__":
    main()
