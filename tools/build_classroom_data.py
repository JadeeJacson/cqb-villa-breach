#!/usr/bin/env python3
"""classroom 地图数据管线：教室工程(Blender Z-up) -> cqb(Godot Y-up)。

源：F:/Dev/Projects/game-lab/ClassroomAfterClass_Godot47/assets/models/ 下的
  campus_placement.json / campus_colliders.json / classroom_colliders.json
产出（本工程 data/levels/classroom/）：
  classroom.campus.json        房间布点 + spawn + anchors（Godot 坐标）
  classroom.colliders.json     楼体静态盒（世界坐标，Godot）
  classroom.room-colliders.json 三套家具变体静态盒（房间局部坐标，Godot）

轴映射（与教室工程 scripts/input_setup.gd 的 to_godot 完全一致）：
  Blender (x, y, z) -> Godot (x, z, -y)
  尺寸   (sx,sy,sz) -> (sx, sz, sy)
  yaw（绕 Blender +Z 的度数）-> 绕 Godot +Y 同号
"""
from __future__ import annotations

import json
import math
import re
import struct
import sys
from pathlib import Path

SRC = Path(r"F:/Dev/Projects/game-lab/ClassroomAfterClass_Godot47/assets/models")
DST = Path(__file__).resolve().parent.parent / "data" / "levels" / "classroom"


def pos(p: list) -> list:
    """Blender 位置 -> Godot 位置。"""
    return [round(float(p[0]), 4), round(float(p[2]), 4), round(-float(p[1]), 4)]


def size(s: list) -> list:
    """Blender 尺寸 -> Godot 尺寸（轴随位置映射重排）。"""
    return [round(float(s[0]), 4), round(float(s[2]), 4), round(float(s[1]), 4)]


def conv_static(item: dict) -> dict:
    out = {"name": item["name"], "kind": "static",
           "center": pos(item["center"]), "size": size(item["size"])}
    return out


def glb_node_aabbs(path: Path, pattern: str) -> list:
    """从 GLB 提取匹配节点的世界 AABB（glTF 节点已 Y-up，坐标可直接当 Godot 用）。

    返回 [{"name","center","size"}]（Godot 米制）。只处理无旋转节点；
    台阶/平台在源模型里均为平移件。
    """
    data = path.read_bytes()
    off = 12
    clen, _ = struct.unpack_from("<I4s", data, off)
    js = json.loads(data[off + 8:off + 8 + clen])
    nodes = js["nodes"]
    meshes = js["meshes"]
    accs = js["accessors"]
    rx = re.compile(pattern)
    out = []
    for n in nodes:
        name = n.get("name", "")
        if not rx.match(name):
            continue
        if n.get("rotation") or n.get("matrix") or "mesh" not in n:
            continue  # 带旋转/矩阵的件不合入（当前源没有）
        t = n.get("translation", [0.0, 0.0, 0.0])
        acc = accs[meshes[n["mesh"]]["primitives"][0]["attributes"]["POSITION"]]
        mn, mx = acc.get("min"), acc.get("max")
        if mn is None or mx is None:
            continue
        center = [round(t[i] + (mn[i] + mx[i]) / 2.0, 4) for i in range(3)]
        size3 = [round(mx[i] - mn[i], 4) for i in range(3)]
        out.append({"name": name + "_SH", "kind": "static",
                    "center": center, "size": size3})
    return out


OVERLAP = 0.18  # 余盒向洞内搭接量：平接的两块独立盒 recast 会分岛，搭接成一体


def cut_hole(box: dict, hole: tuple) -> list:
    """AABB 减法（搭接版）：从 box 挖掉 hole，余盒向洞内多伸 OVERLAP，
    保证余盒之间互相搭接——recast 对"共边平接"的两块独立盒不连，
    必须靠重叠把楼面缝成连续 span。"""
    bx0 = box["center"][0] - box["size"][0] / 2
    bx1 = box["center"][0] + box["size"][0] / 2
    bz0 = box["center"][2] - box["size"][2] / 2
    bz1 = box["center"][2] + box["size"][2] / 2
    hx0, hx1, hz0, hz1 = hole
    out = []

    def slab(x0, x1, z0, z1, tag):
        if x1 - x0 < 0.01 or z1 - z0 < 0.01:
            return
        out.append({"name": box["name"] + tag, "kind": "static",
                    "center": [round((x0 + x1) / 2, 4), box["center"][1],
                               round((z0 + z1) / 2, 4)],
                    "size": [round(x1 - x0, 4), box["size"][1],
                             round(z1 - z0, 4)]})

    slab(bx0, min(bx1, hx0) + OVERLAP, bz0, bz1, "_L")   # 洞西侧全深条（搭入洞内）
    slab(max(bx0, hx1) - OVERLAP, bx1, bz0, bz1, "_R")   # 洞东侧全深条
    mx0, mx1 = max(bx0, hx0), min(bx1, hx1)
    slab(mx0, mx1, bz0, min(bz1, hz0) + OVERLAP, "_N")   # 洞内北侧条
    slab(mx0, mx1, max(bz0, hz1) - OVERLAP, bz1, "_S")   # 洞内南侧条
    return out


def cut_stairwell_openings(statics: list) -> list:
    """给塔楼板切楼梯井开洞。

    源楼板 AABB（TowFloor_*）是整片无洞盒，把每层"上半跑"楼梯（St*_b）
    上方的净空压到 1.875m 以下，recast 直接丢弃 b 跑的 nav 面——层间就此断开。
    这里按 b 跑的 xz 包络（b 跑 AABB 含从低端到高端的完整包络）+ 0.15m 余量，
    在与其顶面相接的楼板上开洞。开洞区 2F 楼面出现真实"楼梯井"：nav 自然断开，
    人掉下去落在楼梯上（与实体建筑行为一致）。
    """
    # 收集 b 跑（上半跑）坡面：名字 St{tower}{level}_b_slope_SH（rebuild 产物）。
    flights: dict = {}
    for s in statics:
        m = re.match(r"^(St[AB]\d+_b)_slope_SH$", s["name"])
        if not m or "slope_top" not in s:
            continue
        key = m.group(1)
        c, sz = s["center"], s["size"]
        flights[key] = {
            "x0": c[0] - sz[0] / 2, "x1": c[0] + sz[0] / 2,
            "lo_z": s["lo_z"], "hi_z": s["hi_z"],
            "top": s["slope_top"],
        }

    out = []
    M = 0.15
    for s in statics:
        if not re.match(r"^TowFloor_[AB]\d", s["name"]):
            out.append(s)
            continue
        fy1 = s["center"][1] + s["size"][1] / 2
        fy0 = s["center"][1] - s["size"][1] / 2
        # 找坡面高端顶面落在这块楼板 y 带上的 b 跑（坡通向这层楼面）。
        # 洞从坡面高端边缘起挖到低端 + 余量：高端端头的楼板保留，与坡面顶面
        # 平接（nav 连续）；高端以外的楼板盖住坡道上空（净空不足），必须挖。
        holes = []
        for key, e in flights.items():
            if abs(e["top"] - fy1) < 0.12 or (fy0 - 0.1) <= e["top"] <= fy1:
                x_h0, x_h1 = e["x0"] - M, e["x1"] + M
                z_lo = min(e["lo_z"], e["hi_z"])
                z_hi = max(e["lo_z"], e["hi_z"])
                # 高端让 0.05（楼板与坡面顶平接），低端方向外扩 M。
                holes.append((x_h0, x_h1, z_lo + 0.05, z_hi + M))
        if not holes:
            out.append(s)
            continue
        pieces = [s]
        for h in holes:
            nxt = []
            for p in pieces:
                nxt.extend(cut_hole(p, h))
            pieces = nxt
        out.extend(pieces)

    # ---- 起步口 Sill 开洞：塔端窗台板（TowOut_Sill_*，y 从 -0.4 到 0.55 的
    # 实心台）横在 A 塔楼梯起步口（z 11.82~12.04 ⊃ 坡面低端），坡面前 0.3m
    # 被整个埋进台里，nav 从塔地面跨不过 0.55 高差——A 塔入口被物理封死。
    # 在每个 a 跑坡面起步口把 Sill 挖穿（x 取坡宽 ± 余量，z 跨起步口）。
    flights_a = {}
    for s in statics:
        m = re.match(r"^(St[AB]\d+_a)_slope_SH$", s["name"])
        if not m or "slope_base" not in s:
            continue
        c, sz = s["center"], s["size"]
        flights_a[m.group(1)] = {
            "x0": c[0] - sz[0] / 2, "x1": c[0] + sz[0] / 2,
            "lo_z": s["lo_z"], "base": s["slope_base"],
        }
    out2 = []
    for s in out:
        if re.match(r"^TowOut_Sill_[AB]\d", s["name"]) and flights_a:
            c, sz = s["center"], s["size"]
            bx0, bx1 = c[0] - sz[0] / 2, c[0] + sz[0] / 2
            bz0, bz1 = c[2] - sz[2] / 2, c[2] + sz[2] / 2
            hit = None
            for key, e in flights_a.items():
                if bx1 > e["x0"] - M and bx0 < e["x1"] + M:
                    hit = e
                    break
            if hit is not None:
                z_lo = min(hit["lo_z"], hit["lo_z"])  # 起步口中心 = lo_z
                hole = (hit["x0"] - M, hit["x1"] + M,
                        z_lo - 0.55, z_lo + 0.25)
                pieces = [s]
                nxt = []
                for p in pieces:
                    nxt.extend(cut_hole(p, hole))
                out2.extend(nxt)
                continue
        out2.append(s)
    out = out2

    # ---- 门洞缝板：塔楼板（TowFloor_*）与走廊楼板（Slab_*）是两块独立盒，
    # 平接处 recast 分岛不连（1F 靠连续大地板无事，2F 起每层门洞都断）。
    # 在每层门洞下放一块跨缝薄板把两侧面缝成一体。
    # 门洞位置（源数据实测）：A 翼 VestEnd 沿 Z 墙 z=2.32、门洞中线 x=10.12；
    # B 翼南北镜像，VestEnd 沿 X 墙 y=43.44（Godot z=-43.44）、门洞中线 x=36.96。
    stitches = []
    seen_stitches = set()
    for s in list(out):
        base = s["name"]
        for tag in ("_L_L", "_N_L", "_S_L", "_R_L", "_L", "_N", "_S", "_R"):
            base = base.replace(tag, "")
        m = re.match(r"^TowFloor_([AB])(\d)$", base)
        if not m or int(m.group(2)) < 1:
            continue
        wing, level = m.group(1), m.group(2)
        fy1 = s["center"][1] + s["size"][1] / 2
        stamp = (wing, level, round(fy1, 3))
        if stamp in seen_stitches:
            continue
        seen_stitches.add(stamp)
        if wing == "A":
            cx, cz = 10.12, 2.32
        else:
            cx, cz = 36.96, -43.44
        stitches.append({
            "name": "DoorwayStitch_%s%s_SH" % (wing, level), "kind": "static",
            "center": [round(cx, 4), round(fy1 - 0.075, 4), round(cz, 4)],
            "size": [1.9, 0.15, 0.9],
        })
    out.extend(stitches)
    return out


def rebuild_flights(statics: list) -> list:
    """把源 JSON 的台阶包络件重建为**连续坡面碰撞盒**（motel 同款做法）。

    源件是「从跑段低端到本级的全长包络柱」，互相叠压：recast 在踏面上
    判不出 agent 净空，楼梯 nav 断成碎片；台阶盒逐级重建又会在起步/
    收尾与地面/平台的平接处留缝。坡面盒（俯仰 atan(0.15/0.26)≈30°，
    < max_slope 40°）是一整张连续面，两端各搭接 0.25m 压在相邻地面/
    平台上，物理与 nav 都不用跨缝。可见台阶网格不动，只是碰撞换坡面。
    """
    RISER, TREAD = 0.15, 0.26
    import math
    theta = math.degrees(math.atan2(RISER, TREAD))
    groups: dict = {}
    keep = []
    for s in statics:
        m = re.match(r"^(St[AB]\d+_[ab])_", s["name"])
        if not m or "_soffit" in s["name"]:
            keep.append(s)
            continue
        g = groups.setdefault(m.group(1), [])
        c, sz = s["center"], s["size"]
        g.append({
            "x0": c[0] - sz[0] / 2, "x1": c[0] + sz[0] / 2,
            "z0": c[2] - sz[2] / 2, "z1": c[2] + sz[2] / 2,
            "y0": c[1] - sz[1] / 2, "y1": c[1] + sz[1] / 2,
        })
    for key, items in groups.items():
        items.sort(key=lambda e: e["y1"])
        base_y = min(e["y0"] for e in items)
        x0 = min(e["x0"] for e in items)
        x1 = max(e["x1"] for e in items)
        zlo = min(e["z0"] for e in items)
        zhi = max(e["z1"] for e in items)
        n = len(items)
        run = TREAD * n
        rise = RISER * n
        # 前进方向：最高一级包络贴哪端，哪端是高端。
        top = items[-1]
        toward_min = abs(top["z0"] - zlo) < abs(top["z1"] - zhi)
        lo_z = zhi if toward_min else zlo          # 低端（起步）z
        hi_z = zlo if toward_min else zhi          # 高端（到位）z
        # 坡面盒：低端与塔地面同高共点（Sill 起步口已挖穿，LIFT 必须为 0——
        # 任何抬升都会让低段悬空失 nav）；高端搭接 OVER 压进平台，顶面棱
        # ~0.09m（< max_climb 0.25，nav 连续、物理可跨）。
        # 轴心 = 上表面中点下移半厚（0.15·cosθ）。
        LIFT, OVER = 0.10, 0.15
        L = (run + OVER) / math.cos(math.radians(theta))
        mid_z = lo_z + ((run + OVER) / 2.0 if not toward_min
                        else -(run + OVER) / 2.0)
        mid_y = (base_y + LIFT + rise / 2.0
                 - 0.15 * math.cos(math.radians(theta)))
        keep.append({
            "name": "%s_slope_SH" % key, "kind": "static",
            "center": [round((x0 + x1) / 2, 4), round(mid_y, 4),
                       round(mid_z, 4)],
            "size": [round(x1 - x0, 4), 0.3, round(L, 4)],
            # Godot 绕 +X 正旋转使 -Z 端上翘：高端贴 zlo（-Z 方向）时用 +θ。
            "pitch_deg": round(theta if toward_min else -theta, 2),
            # 语义字段（builder 忽略；cut_stairwell_openings 用）：
            "slope_top": round(base_y + LIFT + rise, 4),
            "slope_base": round(base_y + LIFT, 4),
            "lo_z": round(lo_z, 4), "hi_z": round(hi_z, 4),
        })
        # 低端垫脚板：桥"坡面低端 ↔ 地面/平台顶"的平接缝（recast 对共点
        # 不连）。y 位置分两种，避开关卡内净空（agent_height 1.875）：
        #   a 跑（低端贴层地面）：pad 贴地 y∈[base-0.02, base+0.07]；
        #   b 跑（低端贴平台盒下沿 base，平台顶 = base+0.18）：
        #       pad 嵌入平台顶 y∈[base+0.13, base+0.22]——若用 base-0.055
        #       会悬在层内 1.70m 处，把下方楼板的 L 条 nav 拦腰切断
        #       （塔南段每层孤岛的元凶）。
        pad_lo_z = lo_z + (0.25 if toward_min else -0.25)
        keep.append({
            "name": "%s_pad_SH" % key, "kind": "static",
            "center": [round((x0 + x1) / 2, 4),
                       round(base_y + LIFT - 0.055, 4), round(pad_lo_z, 4)],
            "size": [round(x1 - x0, 4), 0.09, 0.5],
        })
    return keep


def main() -> int:
    DST.mkdir(parents=True, exist_ok=True)

    place = json.loads((SRC / "campus_placement.json").read_text("utf-8"))
    shell_col = json.loads((SRC / "campus_colliders.json").read_text("utf-8"))
    room_col = json.loads((SRC / "classroom_colliders.json").read_text("utf-8"))

    # ---- 0. 楼梯碰撞：源碰撞清单**自带**台阶级包络件（裸名 StA0_a_0 等，
    #      全长包络柱）与楼梯平台（LandA*），但包络柱互相叠压出假净空，
    #      recast 烤不出可站面——rebuild_flights 把它们重建为互不重叠的真台阶。
    #      （GLB 里同名节点与源件一致，无需再从 GLB 提取。）

    # ---- 1. placement 转换 ----
    campus = {
        "version": 1,
        "source": "ClassroomAfterClass_Godot47 campus_placement.json",
        "coordinate_system": {"unit": "metre", "up": "Y", "north": "-Z"},
        "modules": dict(place["modules"]),  # GLB 文件名原样
        "tier_policy": {"A": {"rigid_bodies": False},
                        "B": {"rigid_bodies": False}},  # cqb 接入一律静态
        "rooms": [
            {"id": r["id"], "wing": r["wing"], "floor": r["floor"],
             "index": r["index"], "variant": r["variant"], "tier": r["tier"],
             "yaw_deg": float(r["yaw_deg"]),
             "position": pos(r["position"]),
             "shell_size": size(r["shell_size"])}
            for r in place["rooms"]
        ],
        "spawn": {"position": pos(place["spawn"]["position"]),
                  "yaw_deg": float(place["spawn"]["yaw_deg"])},
        "anchors": [
            {"id": a["id"], "kind": a["kind"], "floor": a["floor"],
             "wing": a.get("wing", ""), "position": pos(a["position"])}
            for a in place.get("anchors", [])
        ],
        "bounds": place.get("bounds", {}),
    }
    (DST / "classroom.campus.json").write_text(
        json.dumps(campus, ensure_ascii=False, indent=1), "utf-8")

    # ---- 2. 楼体静态盒（世界坐标）+ 楼梯碰撞（程序化真台阶）+ 楼梯井开洞 ----
    colliders = {
        "version": 1,
        "coordinate_system": {"unit": "metre", "up": "Y", "north": "-Z"},
        "statics": cut_stairwell_openings(rebuild_flights(
            [conv_static(s) for s in shell_col["statics"]])),
    }
    (DST / "classroom.colliders.json").write_text(
        json.dumps(colliders, ensure_ascii=False, indent=1), "utf-8")

    # ---- 3. 房间局部盒（V1/V2/V3）+ 教室前门洞（WallR 开洞）----
    # 源壳体教室与走廊之间是整面无洞实心墙（WallR x7.80~7.92 全高全深），
    # 唯一出入口是后门。按制作人要求前后各一门：在 WallR 上开走廊侧门洞
    # （壳内 z -2.10~-1.20、洞宽 0.90、洞高 2.10，避开荣誉带/公告栏/空调
    # 挂件区 z -2.45~-6.72），配套 Wain_R/Skirt_R/Trim_R（踢脚/墙裙/压条）
    # 同步开洞。视觉网格墙仍在洞区（GLB 不可重导出），关门时由门扇遮蔽、
    # 开门后的洞内"网格墙"为已知视觉穿帮，待 Blender 侧重导出修复。
    FRONT_DOOR = {"z0": -2.10, "z1": -1.20, "h": 2.10, "wx0": 7.80, "wx1": 7.92}

    def split_wall_z(name: str, item: dict, gap: tuple) -> list:
        """沿 z 把墙盒挖掉 gap=(gz0,gz1)（y 全高），返回 1~2 个余盒。"""
        c, sz = item["center"], item["size"]
        z0, z1 = c[2] - sz[2] / 2, c[2] + sz[2] / 2
        gz0, gz1 = gap
        out = []
        if z1 - z0 < 0.01:
            return [item]
        if z0 < gz0 - 0.005:
            out.append({"name": name + "_a", "kind": "static",
                        "center": [c[0], c[1], round((z0 + min(z1, gz0)) / 2, 4)],
                        "size": [sz[0], sz[1], round(min(z1, gz0) - z0, 4)]})
        if z1 > gz1 + 0.005:
            out.append({"name": name + "_b", "kind": "static",
                        "center": [c[0], c[1], round((max(z0, gz1) + z1) / 2, 4)],
                        "size": [sz[0], sz[1], round(z1 - max(z0, gz1), 4)]})
        return out or [item]

    room_out = {"version": 1,
                "coordinate_system": {"unit": "metre", "up": "Y",
                                      "frame": "room-local"}}
    for variant, data in room_col.items():
        if not isinstance(data, dict):
            continue
        statics = [conv_static(s) for s in data.get("statics", [])]
        statics += [{"name": d["name"] + "_frozen", "kind": "static",
                     "center": pos(d["center"]), "size": size(d["size"])}
                    for d in data.get("dynamic", [])]
        patched = []
        for s in statics:
            nm = s["name"]
            c, sz = s["center"], s["size"]
            if nm.startswith("WallR"):
                # 全高墙 → 左条 + 右条 + 楣（洞区留空 = 前门洞）
                z0, z1 = c[2] - sz[2] / 2, c[2] + sz[2] / 2
                y0, y1 = c[1] - sz[1] / 2, c[1] + sz[1] / 2
                g0, g1 = FRONT_DOOR["z0"], FRONT_DOOR["z1"]
                patched.append({"name": "WallR_a", "kind": "static",
                    "center": [c[0], c[1], round((z0 + g0) / 2, 4)],
                    "size": [sz[0], sz[1], round(g0 - z0, 4)]})
                patched.append({"name": "WallR_b", "kind": "static",
                    "center": [c[0], c[1], round((g1 + z1) / 2, 4)],
                    "size": [sz[0], sz[1], round(z1 - g1, 4)]})
                patched.append({"name": "WallR_head", "kind": "static",
                    "center": [c[0], round((FRONT_DOOR["h"] + y1) / 2, 4),
                               round((g0 + g1) / 2, 4)],
                    "size": [sz[0], round(y1 - FRONT_DOOR["h"], 4),
                             round(g1 - g0, 4)]})
            elif nm.startswith(("Wain_R", "Skirt_R", "Trim_R")):
                patched.extend(split_wall_z(nm, s,
                    (FRONT_DOOR["z0"], FRONT_DOOR["z1"])))
            else:
                patched.append(s)
        room_out[variant] = {"statics": patched}
    (DST / "classroom.room-colliders.json").write_text(
        json.dumps(room_out, ensure_ascii=False, indent=1), "utf-8")

    # ---- 4. 门与教室内部锚点 ----
    # 教室后门：壳体（classroom_shell.glb）每间 1 樘，壳内局部参数实测自
    # DoorFrame_L/R/T 节点：洞沿墙 x 1.28~2.22（宽 0.94）、墙线 z=0.05、
    # 洞高 2.10、门扇外开（normal 指向壳外 -z）。世界位置 = 房间 holder
    # 变换（position + yaw）× 壳内局部。外开 normal 壳内 (0,0,-1)。
    # 楼梯塔-走廊门洞 8 处（VestEnd 墙、洞宽 1.4）：A 塔墙 z=2.26 洞 x
    # 9.42~10.82；B 塔墙 z=-43.44 洞 x 36.26~37.66。源模型无门扇，补 cqb 门。
    doors = []
    anchors_extra = {}

    def yaw_rot(x: float, z: float, yaw_deg: float) -> tuple:
        r = math.radians(yaw_deg)
        c, s = math.cos(r), math.sin(r)
        return (x * c + z * s, -x * s + z * c)

    for r in campus["rooms"]:
        px, py, pz = r["position"]
        yaw = r["yaw_deg"]
        rid = r["id"]
        # 壳内坐标系：教室体在 z 负方向（室内出生点 z=-0.90 面朝黑板），
        # 后门洞沿墙 x 1.30~2.20、墙线 z=0.05，门扇外开（过厅侧，z 正向）。
        # 铰链取洞 x 小端 + 外开侧偏 0.15（z 正）。
        hx_l, hz_l = yaw_rot(1.30, 0.05 - 0.15, yaw)
        hinge = [round(px + hx_l, 4), round(py + 0.0, 4),
                 round(pz + hz_l, 4)]
        along = yaw_rot(1.0, 0.0, yaw)
        rot_y = round(math.degrees(math.atan2(-along[1], along[0])), 2)
        # AI 开门参考点：inner=教室内（壳内 z 0.05-0.75，教室前部无课桌）、
        # outer=过厅/外廊侧（壳内 z 0.05+0.75）。
        ix, iz = yaw_rot(1.75, -0.75, yaw)
        ox, oz = yaw_rot(1.75, 0.75, yaw)
        inner = [round(px + ix, 4), round(py + 0.05, 4), round(pz + iz, 4)]
        outer = [round(px + ox, 4), round(py + 0.05, 4), round(pz + oz, 4)]
        doors.append({"id": "door.room.%s" % rid, "kind": "room_back",
                      "room": rid, "floor": r["floor"], "wing": r["wing"],
                      "hinge": hinge, "width": 0.90, "rot_y": rot_y,
                      "open_sign": 1.0, "locked": False,
                      "height": 2.07, "ai_inner": inner, "ai_outer": outer})
        anchors_extra["room.door.%s" % rid] = inner
        # 前门（走廊侧，WallR 开洞 z -2.10~-1.20）：向走廊外开（normal 壳内
        # +x），铰链在洞 z 大端（-1.20 侧）。inner=教室内（x 7.05）、
        # outer=走廊（x 8.61）。
        fx_l, fz_l = yaw_rot(FRONT_DOOR["wx1"] + 0.15, FRONT_DOOR["z1"] - 0.02,
                             yaw)
        along_f = yaw_rot(0.0, -1.0, yaw)  # 沿墙（洞 z 大端→小端）
        rot_y_f = round(math.degrees(math.atan2(-along_f[1], along_f[0])), 2)
        fh = [round(px + fx_l, 4), round(py + 0.0, 4), round(pz + fz_l, 4)]
        aix, aiz = yaw_rot(6.9, -1.4, yaw)
        fix, fiz = yaw_rot(3.5, -1.5, yaw)
        fox, foz = yaw_rot(8.61, -1.65, yaw)
        doors.append({"id": "door.front.%s" % rid, "kind": "room_front",
                      "room": rid, "floor": r["floor"], "wing": r["wing"],
                      "hinge": fh, "width": 0.86, "rot_y": rot_y_f,
                      "open_sign": -1.0, "locked": False,
                      "height": 2.07,
                      "ai_inner": [round(px + aix, 4), round(py + 0.05, 4),
                                   round(pz + aiz, 4)],
                      "ai_outer": [round(px + fox, 4), round(py + 0.05, 4),
                                   round(pz + foz, 4)]})
        anchors_extra["room.front.%s" % rid] = [round(px + fix, 4), round(py + 0.05, 4), round(pz + fiz, 4)]
        # 讲台区锚点（教室前部中偏黑板侧，课桌阵列之外）
        stx, stz = yaw_rot(5.9, -1.5, yaw)
        anchors_extra["room.stage.%s" % rid] = [round(px + stx, 4),
                                                round(py + 0.05, 4),
                                                round(pz + stz, 4)]
        # 2F 起教室地板（房间局部盒，顶 py+0.10）与走廊楼板 Slab（顶 = 层
        # 站面）平接分岛——在每间 2F+ 教室后门放跨缝薄板把两面缝成一体
        # （1F 有连续大地板无需处理）。
        if r["floor"] >= 2:
            sx, sz2 = yaw_rot(1.75, 0.05, yaw)
            colliders["statics"].append({
                "name": "RoomStitch_%s_SH" % rid, "kind": "static",
                "center": [round(px + sx, 4), round(py + 0.025, 4),
                           round(pz + sz2, 4)],
                "size": [1.3, 0.15, 1.1],
            })

    # 塔门：墙沿 x，洞 1.4 宽，双塔四层。inner=塔内：A 塔在门 z 正侧（nz=+1）、
    # B 塔镜像在负侧（nz=-1）；outer=走廊侧。
    for wing, floors in (("A", (1, 2, 3, 4)), ("B", (1, 2, 3, 4))):
        for fl in floors:
            fy = {1: 0.0, 2: 4.80, 3: 8.40, 4: 12.00}[fl]
            if wing == "A":
                cx, cz, nz = 10.12, 2.26, 1.0
            else:
                cx, cz, nz = 36.96, -43.44, -1.0
            hx = cx - 0.70 + 0.02
            hinge = [round(hx + 0.0, 4), round(fy, 4),
                     round(cz + nz * 0.15, 4)]
            ix, iz = (cx, cz + nz * 0.75)
            ox, oz = (cx, cz - nz * 0.75)
            doors.append({
                "id": "door.tower.%s%d" % (wing, fl), "kind": "tower",
                "room": "tower_%s" % wing, "floor": fl, "wing": wing,
                "hinge": hinge, "width": 1.36, "rot_y": 0.0,
                "open_sign": 1.0, "locked": fl == 1,
                "height": 2.10,
                "ai_inner": [round(ix, 4), round(fy + 0.05, 4),
                             round(iz, 4)],
                "ai_outer": [round(ox, 4), round(fy + 0.05, 4),
                             round(oz, 4)],
            })

    (DST / "classroom.doors.json").write_text(
        json.dumps({"version": 1, "doors": doors}, ensure_ascii=False,
                   indent=1), "utf-8")

    # 教室门口内侧锚点并入 campus.json（供敌人布点/fit 校验）
    campus["anchors"].extend(
        {"id": k, "kind": "room_door", "floor": 0, "wing": "", "position": v}
        for k, v in sorted(anchors_extra.items()))
    (DST / "classroom.campus.json").write_text(
        json.dumps(campus, ensure_ascii=False, indent=1), "utf-8")

    n_static = len(colliders["statics"])
    per_v = {v: len(room_out[v]["statics"]) for v in ("V1", "V2", "V3")
             if v in room_out}
    print(f"OK rooms={len(campus['rooms'])} spawn={campus['spawn']['position']}"
          f" anchors={len(campus['anchors'])} doors={len(doors)}"
          f" shell_statics={n_static} room_statics={per_v}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
