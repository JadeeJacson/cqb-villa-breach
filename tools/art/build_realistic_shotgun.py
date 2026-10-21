#!/usr/bin/env python3
"""Build the original, reference-directed pump shotgun runtime glTF modules.

The reference images are used only for broad silhouette/material direction.  This
generator does not reproduce trademarks, engravings, internal mechanisms, or
manufacturing dimensions.  Runtime coordinates are Godot-native metres:
+X right, +Y up, -Z muzzle.
"""

from __future__ import annotations

import base64
import io
import json
import math
import random
import struct
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterable

from PIL import Image


MATERIALS = [
    ("Receiver blued steel", [0.055, 0.065, 0.075, 1], 0.78, 0.30),
    ("Barrel parkerized steel", [0.035, 0.042, 0.048, 1], 0.82, 0.37),
    ("Dark walnut", [0.22, 0.075, 0.025, 1], 0.05, 0.34),
    ("Walnut highlight", [0.38, 0.14, 0.045, 1], 0.03, 0.30),
    ("Rubber", [0.018, 0.020, 0.022, 1], 0.0, 0.82),
    ("Sight black", [0.012, 0.014, 0.016, 1], 0.60, 0.52),
    ("Brass", [0.42, 0.23, 0.055, 1], 0.72, 0.25),
    ("Shell red", [0.36, 0.018, 0.012, 1], 0.0, 0.42),
    ("Port dark", [0.006, 0.008, 0.010, 1], 0.18, 0.72),
]
TEXTURE_KINDS = [
    "steel_blued", "steel_park", "walnut_dark", "walnut_light",
    "rubber", "sight_black", "brass", "shell_red", "port_dark",
]


def texture_png(kind: str, size: int = 128) -> bytes:
    rng = random.Random("cqb-shotgun-" + kind)
    image = Image.new("RGB", (size, size))
    pixels = image.load()
    palettes = {
        "steel_blued": (24, 30, 35),
        "steel_park": (18, 22, 25),
        "walnut_dark": (79, 29, 10),
        "walnut_light": (126, 54, 18),
        "rubber": (15, 16, 17),
        "sight_black": (9, 11, 12),
        "brass": (151, 91, 20),
        "shell_red": (132, 12, 9),
        "port_dark": (4, 6, 7),
    }
    base = palettes[kind]
    phase = rng.random() * math.tau
    for y in range(size):
        drift = 7.0 * math.sin(y * 0.024 + phase) + 2.2 * math.sin(y * 0.071 + phase * 0.4)
        for x in range(size):
            noise = rng.uniform(-2.2, 2.2)
            if kind.startswith("walnut"):
                grain = 15.0 * math.sin(x * 0.105 + drift) + 5.0 * math.sin(x * 0.31 + y * 0.018)
                pore = -13.0 if rng.random() < 0.004 else 0.0
                delta = grain + noise + pore
            elif kind.startswith("steel"):
                brush = 3.0 * math.sin(x * 0.55) + (9.0 if rng.random() < 0.0015 else 0.0)
                delta = brush + noise
            elif kind == "brass":
                delta = 6.0 * math.sin(y * 0.18) + noise
            else:
                delta = noise
            pixels[x, y] = tuple(max(0, min(255, int(channel + delta))) for channel in base)
    stream = io.BytesIO()
    image.save(stream, format="PNG", optimize=True)
    return stream.getvalue()


@dataclass
class MeshData:
    name: str
    material: int
    positions: list[tuple[float, float, float]] = field(default_factory=list)
    normals: list[tuple[float, float, float]] = field(default_factory=list)
    uvs: list[tuple[float, float]] = field(default_factory=list)
    indices: list[int] = field(default_factory=list)


def box(name: str, size: tuple[float, float, float], center: tuple[float, float, float], material: int) -> MeshData:
    sx, sy, sz = (v * 0.5 for v in size)
    cx, cy, cz = center
    faces = [
        ((1, 0, 0), [(sx, -sy, -sz), (sx, sy, -sz), (sx, sy, sz), (sx, -sy, sz)]),
        ((-1, 0, 0), [(-sx, -sy, sz), (-sx, sy, sz), (-sx, sy, -sz), (-sx, -sy, -sz)]),
        ((0, 1, 0), [(-sx, sy, -sz), (-sx, sy, sz), (sx, sy, sz), (sx, sy, -sz)]),
        ((0, -1, 0), [(-sx, -sy, sz), (-sx, -sy, -sz), (sx, -sy, -sz), (sx, -sy, sz)]),
        ((0, 0, 1), [(sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz), (-sx, -sy, sz)]),
        ((0, 0, -1), [(-sx, -sy, -sz), (-sx, sy, -sz), (sx, sy, -sz), (sx, -sy, -sz)]),
    ]
    out = MeshData(name, material)
    for normal, verts in faces:
        start = len(out.positions)
        out.positions.extend((x + cx, y + cy, z + cz) for x, y, z in verts)
        out.normals.extend([normal] * 4)
        out.uvs.extend([(0, 0), (0, 1), (1, 1), (1, 0)])
        out.indices.extend([start, start + 1, start + 2, start, start + 2, start + 3])
    return out


def cylinder(
    name: str,
    radius: float,
    length: float,
    center: tuple[float, float, float],
    material: int,
    segments: int = 20,
    axis: str = "z",
) -> MeshData:
    out = MeshData(name, material)
    cx, cy, cz = center

    def point(rad: float, axial: float, a: float) -> tuple[float, float, float]:
        u, v = math.cos(a) * rad, math.sin(a) * rad
        if axis == "z":
            return cx + u, cy + v, cz + axial
        if axis == "x":
            return cx + axial, cy + u, cz + v
        return cx + u, cy + axial, cz + v

    def normal(a: float) -> tuple[float, float, float]:
        u, v = math.cos(a), math.sin(a)
        if axis == "z":
            return u, v, 0
        if axis == "x":
            return 0, u, v
        return u, 0, v

    half = length * 0.5
    for i in range(segments + 1):
        a = math.tau * i / segments
        n = normal(a)
        out.positions.extend([point(radius, -half, a), point(radius, half, a)])
        out.normals.extend([n, n])
        out.uvs.extend([(i / segments, 0), (i / segments, 1)])
    for i in range(segments):
        p = i * 2
        out.indices.extend([p, p + 1, p + 3, p, p + 3, p + 2])
    for sign, z, nz in [(-1, -half, -1), (1, half, 1)]:
        center_idx = len(out.positions)
        out.positions.append(point(0, z, 0))
        if axis == "z":
            cap_n = (0, 0, nz)
        elif axis == "x":
            cap_n = (nz, 0, 0)
        else:
            cap_n = (0, nz, 0)
        out.normals.append(cap_n)
        out.uvs.append((0.5, 0.5))
        ring = len(out.positions)
        for i in range(segments):
            a = math.tau * i / segments
            out.positions.append(point(radius, z, a))
            out.normals.append(cap_n)
            out.uvs.append((0.5 + math.cos(a) * 0.5, 0.5 + math.sin(a) * 0.5))
        for i in range(segments):
            a, b = ring + i, ring + (i + 1) % segments
            out.indices.extend([center_idx, b, a] if sign < 0 else [center_idx, a, b])
    return out


def prism_yz(
    name: str,
    x_width: float,
    yz: list[tuple[float, float]],
    material: int,
) -> MeshData:
    """Convex prism whose outline is (y,z), triangulated as a fan."""
    out = MeshData(name, material)
    half = x_width * 0.5
    count = len(yz)
    for side, x, nx in [(0, -half, -1), (1, half, 1)]:
        start = len(out.positions)
        for y, z in yz:
            out.positions.append((x, y, z))
            out.normals.append((nx, 0, 0))
            out.uvs.append((z, y))
        for i in range(1, count - 1):
            if side == 0:
                out.indices.extend([start, start + i + 1, start + i])
            else:
                out.indices.extend([start, start + i, start + i + 1])
    for i in range(count):
        j = (i + 1) % count
        y0, z0 = yz[i]
        y1, z1 = yz[j]
        dy, dz = y1 - y0, z1 - z0
        inv = 1.0 / max(math.hypot(dy, dz), 1e-9)
        n = (0, dz * inv, -dy * inv)
        start = len(out.positions)
        out.positions.extend([(-half, y0, z0), (half, y0, z0), (half, y1, z1), (-half, y1, z1)])
        out.normals.extend([n] * 4)
        out.uvs.extend([(0, 0), (1, 0), (1, 1), (0, 1)])
        out.indices.extend([start, start + 1, start + 2, start, start + 2, start + 3])
    return out


def add_rail(meshes: list[MeshData], prefix: str, y: float, z0: float, teeth: int, material: int) -> None:
    meshes.append(box(prefix + "Base", (0.034, 0.006, teeth * 0.012 + 0.012), (0, y, z0), material))
    for i in range(teeth):
        meshes.append(box(f"{prefix}Tooth{i:02d}", (0.040, 0.008, 0.006), (0, y + 0.007, z0 - teeth * 0.006 + i * 0.012), material))


def core_module() -> tuple[list[MeshData], list[dict]]:
    m: list[MeshData] = [
        box("ReceiverMain", (0.072, 0.100, 0.225), (0, 0.030, -0.035), 0),
        box("ReceiverTop", (0.065, 0.026, 0.205), (0, 0.091, -0.042), 0),
        box("ReceiverRearSlope", (0.066, 0.080, 0.055), (0, 0.018, 0.100), 0),
        cylinder("Barrel", 0.0125, 0.590, (0, 0.091, -0.440), 1, 24),
        cylinder("BarrelCollar", 0.017, 0.038, (0, 0.091, -0.157), 1, 24),
        cylinder("MagazineTube", 0.015, 0.505, (0, 0.043, -0.387), 1, 24),
        cylinder("TubeCap", 0.019, 0.025, (0, 0.043, -0.644), 1, 24),
        box("EjectionPortInset", (0.0025, 0.038, 0.088), (0.0373, 0.058, -0.055), 8),
        box("EjectionPortBoltFace", (0.003, 0.030, 0.069), (0.039, 0.059, -0.052), 1),
        box("LoadingPortInset", (0.038, 0.0025, 0.090), (0, -0.0212, -0.055), 8),
        box("TriggerGuardFront", (0.056, 0.010, 0.012), (0, -0.036, 0.040), 0),
        box("TriggerGuardRear", (0.056, 0.010, 0.012), (0, -0.036, 0.112), 0),
        box("TriggerGuardBottom", (0.056, 0.009, 0.070), (0, -0.067, 0.075), 0),
        box("Trigger", (0.009, 0.030, 0.009), (0, -0.040, 0.064), 5),
        cylinder("CrossBoltSafety", 0.007, 0.082, (0, -0.005, 0.112), 5, 16, "x"),
        cylinder("ReceiverPinFront", 0.005, 0.075, (0, 0.018, -0.101), 5, 16, "x"),
        cylinder("ReceiverPinRear", 0.005, 0.075, (0, 0.018, 0.064), 5, 16, "x"),
    ]
    add_rail(m, "ReceiverRail", 0.116, -0.025, 9, 5)
    nodes = [
        {"name": "ShotgunRuntime"},
        {"name": "WPN_Body"},
        {"name": "ART_core"},
        {"name": "WPN_Grip_R", "translation": [0.0, -0.010, 0.105]},
        {"name": "WPN_Support_L", "translation": [-0.018, 0.045, -0.345]},
        {"name": "WPN_Muzzle", "translation": [0.0, 0.091, -0.742]},
        {"name": "WPN_EjectionPort", "translation": [0.039, 0.060, -0.055]},
        {"name": "WPN_OpticSocket", "translation": [0.0, 0.127, -0.025]},
        {"name": "WPN_StockContact", "translation": [0.0, 0.030, 0.350]},
        {"name": "WPN_SightRear", "translation": [0.0, 0.137, 0.020]},
        {"name": "WPN_SightFront", "translation": [0.0, 0.137, -0.680]},
        {"name": "WPN_ShellLoadPort", "translation": [0.0, -0.023, -0.055]},
        {"name": "WPN_ShellInsert", "translation": [0.0, -0.060, 0.010]},
        {"name": "WPN_ShellGrip_L", "translation": [-0.018, -0.010, 0.0]},
        {"name": "WPN_Bolt"},
        {"name": "ART_bolt"},
        {"name": "WPN_Pump"},
        {"name": "ART_foreend"},
        {"name": "ART_furniture"},
        {"name": "ART_sights"},
        {"name": "ART_shell"},
    ]
    # Parent indices: root->body; body owns geometry and semantics; movable
    # nodes own their visual targets.
    nodes[0]["children"] = [1]
    nodes[1]["children"] = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 18, 19, 20]
    nodes[14]["children"] = [15]
    nodes[16]["children"] = [17]
    return m, nodes


def foreend_module() -> tuple[list[MeshData], list[dict]]:
    meshes = [
        cylinder("ForeendWalnut", 0.030, 0.205, (0, 0.035, -0.350), 2, 20),
        cylinder("ForeendHighlight", 0.0306, 0.150, (0, 0.035, -0.350), 3, 20),
    ]
    for i in range(7):
        meshes.append(cylinder(f"ForeendGroove{i:02d}", 0.0312, 0.004, (0, 0.035, -0.410 + i * 0.020), 2, 20))
    return meshes, [{"name": "ShotgunForeendModule"}]


def furniture_module() -> tuple[list[MeshData], list[dict]]:
    stock_outline = [
        (-0.015, 0.105),
        (0.045, 0.105),
        (0.070, 0.160),
        (0.075, 0.315),
        (-0.010, 0.342),
        (-0.065, 0.305),
        (-0.055, 0.205),
    ]
    grip_outline = [
        (-0.010, 0.098),
        (0.025, 0.090),
        (0.015, 0.155),
        (-0.055, 0.188),
        (-0.070, 0.160),
    ]
    meshes = [
        prism_yz("WalnutStock", 0.054, stock_outline, 2),
        prism_yz("WalnutGripNeck", 0.051, grip_outline, 3),
        box("ButtPad", (0.058, 0.092, 0.018), (0, 0.025, 0.347), 4),
        box("StockCombHighlight", (0.056, 0.012, 0.135), (0, 0.073, 0.225), 3),
    ]
    return meshes, [{"name": "ShotgunFurnitureModule"}]


def sights_module() -> tuple[list[MeshData], list[dict]]:
    meshes = [
        box("RearSightBase", (0.034, 0.011, 0.032), (0, 0.132, 0.020), 5),
        box("RearSightLeft", (0.007, 0.023, 0.009), (-0.011, 0.145, 0.018), 5),
        box("RearSightRight", (0.007, 0.023, 0.009), (0.011, 0.145, 0.018), 5),
        box("FrontSightBase", (0.030, 0.012, 0.030), (0, 0.111, -0.680), 5),
        box("FrontSightBlade", (0.005, 0.027, 0.013), (0, 0.128, -0.680), 5),
        cylinder("FrontSightBead", 0.004, 0.007, (0, 0.143, -0.680), 6, 14, "y"),
    ]
    return meshes, [{"name": "ShotgunSightsModule"}]


def shell_module() -> tuple[list[MeshData], list[dict]]:
    meshes = [
        cylinder("ShellHull", 0.0092, 0.050, (0, 0, -0.003), 7, 20),
        cylinder("ShellBrass", 0.0095, 0.012, (0, 0, 0.028), 6, 20),
        cylinder("ShellPrimer", 0.003, 0.0015, (0, 0, 0.0345), 5, 14),
    ]
    return meshes, [{"name": "ShotgunShellModule"}]


def pack_floats(values: Iterable[float]) -> bytes:
    values = list(values)
    return struct.pack("<" + "f" * len(values), *values)


def pack_uint(values: Iterable[int]) -> bytes:
    values = list(values)
    return struct.pack("<" + "I" * len(values), *values)


def write_gltf(path: Path, meshes: list[MeshData], semantic_nodes: list[dict]) -> dict:
    blob = bytearray()
    views: list[dict] = []
    accessors: list[dict] = []
    gltf_meshes: list[dict] = []
    nodes = [dict(n) for n in semantic_nodes]

    def append(data: bytes, target: int) -> int:
        while len(blob) % 4:
            blob.append(0)
        offset = len(blob)
        blob.extend(data)
        views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(data), "target": target})
        return len(views) - 1

    def accessor(view: int, component: int, count: int, kind: str, lo=None, hi=None) -> int:
        row = {"bufferView": view, "componentType": component, "count": count, "type": kind}
        if lo is not None:
            row["min"], row["max"] = lo, hi
        accessors.append(row)
        return len(accessors) - 1

    mesh_node_indices = []
    triangle_count = 0
    for mesh in meshes:
        flat_pos = [v for p in mesh.positions for v in p]
        flat_norm = [v for p in mesh.normals for v in p]
        flat_uv = [v for p in mesh.uvs for v in p]
        mins = [min(p[i] for p in mesh.positions) for i in range(3)]
        maxs = [max(p[i] for p in mesh.positions) for i in range(3)]
        pa = accessor(append(pack_floats(flat_pos), 34962), 5126, len(mesh.positions), "VEC3", mins, maxs)
        na = accessor(append(pack_floats(flat_norm), 34962), 5126, len(mesh.normals), "VEC3")
        ua = accessor(append(pack_floats(flat_uv), 34962), 5126, len(mesh.uvs), "VEC2")
        ia = accessor(append(pack_uint(mesh.indices), 34963), 5125, len(mesh.indices), "SCALAR", [min(mesh.indices)], [max(mesh.indices)])
        gltf_meshes.append({
            "name": mesh.name,
            "primitives": [{
                "attributes": {"POSITION": pa, "NORMAL": na, "TEXCOORD_0": ua},
                "indices": ia,
                "material": mesh.material,
                "mode": 4,
            }],
        })
        nodes.append({"name": mesh.name, "mesh": len(gltf_meshes) - 1})
        mesh_node_indices.append(len(nodes) - 1)
        triangle_count += len(mesh.indices) // 3

    if path.name == "core.gltf":
        # ART_core is node 2.
        nodes[2]["children"] = mesh_node_indices
    else:
        nodes[0]["children"] = mesh_node_indices

    materials = []
    images = []
    textures = []
    for material_index, (name, color, metallic, roughness) in enumerate(MATERIALS):
        png = texture_png(TEXTURE_KINDS[material_index])
        images.append({
            "name": TEXTURE_KINDS[material_index],
            "mimeType": "image/png",
            "uri": "data:image/png;base64," + base64.b64encode(png).decode("ascii"),
        })
        textures.append({"sampler": 0, "source": material_index})
        materials.append({
            "name": name,
            "pbrMetallicRoughness": {
                "baseColorFactor": [1, 1, 1, color[3]],
                "baseColorTexture": {"index": material_index},
                "metallicFactor": metallic,
                "roughnessFactor": roughness,
            },
            "doubleSided": False,
        })
    encoded = base64.b64encode(blob).decode("ascii")
    doc = {
        "asset": {"version": "2.0", "generator": "cqb-villa-breach build_realistic_shotgun.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": nodes,
        "meshes": gltf_meshes,
        "materials": materials,
        "images": images,
        "textures": textures,
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}],
        "buffers": [{"byteLength": len(blob), "uri": "data:application/octet-stream;base64," + encoded}],
        "bufferViews": views,
        "accessors": accessors,
    }
    path.write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    return {"meshes": len(meshes), "triangles": triangle_count, "bytes": path.stat().st_size}


ANCHORS = {
    "WPN_Grip_R": ("WPN_Body", [0.0, -0.010, 0.105]),
    "WPN_Support_L": ("WPN_Body", [-0.018, 0.045, -0.345]),
    "WPN_Muzzle": ("WPN_Body", [0.0, 0.091, -0.742]),
    "WPN_EjectionPort": ("WPN_Body", [0.039, 0.060, -0.055]),
    "WPN_OpticSocket": ("WPN_Body", [0.0, 0.127, -0.025]),
    "WPN_StockContact": ("WPN_Body", [0.0, 0.030, 0.350]),
    "WPN_SightRear": ("WPN_Body", [0.0, 0.137, 0.020]),
    "WPN_SightFront": ("WPN_Body", [0.0, 0.137, -0.680]),
    "WPN_ShellLoadPort": ("WPN_Body", [0.0, -0.023, -0.055]),
    "WPN_ShellInsert": ("WPN_Body", [0.0, -0.060, 0.010]),
    "WPN_ShellGrip_L": ("WPN_Body", [-0.018, -0.010, 0.0]),
    "WPN_Bolt": ("WPN_Body", [0, 0, 0]),
    "WPN_Pump": ("WPN_Body", [0, 0, 0]),
}


def write_interface(path: Path, totals: dict[str, dict]) -> None:
    contract = {
        "interface_version": "realism-shotgun-v1",
        "unit": "metre",
        "axes": {"runtime": "+X right, +Y up, -Z muzzle"},
        "root_transform": "identity / scale 1",
        "family": "shotgun",
        "weapon_id": "m870",
        "reference_direction": "traditional pump shotgun silhouette; original geometry; no trademarks",
        "capabilities": {
            "detachable_magazine": "not_applicable: fixed tubular magazine, per-shell loading",
            "tube_fed": True,
            "casing_ejection": True,
            "optic_socket": True,
            "stock_contact": True,
            "support_hand": True,
            "visible_pump": True,
            "visible_bolt": True,
        },
        "anchors": {
            name: {"parent": parent, "position": pos, "rotation_quaternion_xyzw": [0, 0, 0, 1]}
            for name, (parent, pos) in ANCHORS.items()
        },
        "modules": [
            {"file": "core.gltf", "target": "root"},
            {"file": "foreend.gltf", "target": "ART_foreend"},
            {"file": "furniture.gltf", "target": "ART_furniture"},
            {"file": "sights.gltf", "target": "ART_sights"},
            {"file": "shell.gltf", "target": "ART_shell"},
        ],
        "mesh_count": sum(v["meshes"] for v in totals.values()),
        "triangles": sum(v["triangles"] for v in totals.values()),
        "runtime_bounds_expected": {
            "min": [-0.05, -0.075, -0.755],
            "max": [0.05, 0.155, 0.365],
            "length_axis_z_m": 1.12,
        },
        "attachment_slots": {
            "optic": {
                "anchor": "WPN_OpticSocket",
                "default": "none",
                "compatible": ["none", "sq01_frameless", "sq02_thinframe"],
            }
        },
        "effects": {
            "muzzle_anchor": "WPN_Muzzle",
            "casing_ejection_anchor": "WPN_EjectionPort",
            "ejection_local_direction": [1, 0, 0],
        },
        "loading": {
            "type": "tube_per_shell",
            "capacity": 6,
            "load_port": "WPN_ShellLoadPort",
            "insert_target": "WPN_ShellInsert",
            "shell_hand_anchor": "WPN_ShellGrip_L",
            "commit_marker": "shell_insert",
            "box_magazine_contract": "not_applicable",
        },
        "motion": {
            "pump_node": "WPN_Pump",
            "bolt_node": "WPN_Bolt",
            "pump_travel_m": 0.105,
            "pump_local_axis": [0, 0, 1],
            "cycle_markers": {"unlock": 0.08, "rear": 0.18, "eject": 0.20, "forward": 0.34, "lock": 0.42},
        },
        "first_person": {
            "status": "adapter_ready_not_visually_accepted",
            "candidate_fov_deg": 72,
            "candidate_eye_relief_m": 0.145,
            "requires_dedicated_tube_reload": True,
            "ak_magazine_timeline_forbidden": True,
        },
        "source_and_rights": {
            "reference_files": ["1000034750.jpg", "1000034749.jpg"],
            "reference_committed": False,
            "statement": "User-supplied screenshots used only for visual direction. Generated geometry is original; no logos, inscriptions, third-party mesh, or texture is included.",
        },
    }
    path.write_text(json.dumps(contract, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    repo = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
    out = repo / "assets/models/weapons/realism_v1/shotgun"
    out.mkdir(parents=True, exist_ok=True)
    builders = {
        "core.gltf": core_module,
        "foreend.gltf": foreend_module,
        "furniture.gltf": furniture_module,
        "sights.gltf": sights_module,
        "shell.gltf": shell_module,
    }
    totals = {}
    for filename, builder in builders.items():
        meshes, nodes = builder()
        totals[filename] = write_gltf(out / filename, meshes, nodes)
    write_interface(out / "interface.json", totals)
    print(json.dumps({"output": str(out), "modules": totals}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())