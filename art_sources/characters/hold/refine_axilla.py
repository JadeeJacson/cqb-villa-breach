#!/usr/bin/env python3
"""Smooth a local garment skin field on welded vertices; preserve geometry."""
from pathlib import Path
import base64
import hashlib
import importlib.util
import json
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location(
    "garment_author", ROOT / "art_sources/characters/wardrobe/build_garment.py"
)
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
g.TARGET = ROOT / "assets/characters/hold"
(g.TARGET / "parts").mkdir(exist_ok=True)
EXPECTED = {
    "02_Combat_Shirt_Left.gltf": "9f43a12c2a5f673fdc067e2f402eb05b8cdbee1fd4a7988bddbfb671de29753f",
    "02_Combat_Shirt_Right.gltf": "dff24f7681fa8788332e614692079ed7504ccebdedc4d862a75ac5c6ccc70fd0",
}
items = []
for name, sha in EXPECTED.items():
    raw = (ROOT / "assets/characters/wardrobe/parts" / name).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == sha, "Changed source garment"
    doc = json.loads(raw)
    binary = base64.b64decode(doc["buffers"][0]["uri"].split(",")[1])
    arrays, faces = g.source_arrays(doc, binary)
    items.append((name, doc, binary, arrays, faces))
arrays = {
    key: np.concatenate([item[3][key] for item in items])
    for key in items[0][3]
}
vertices = arrays["POSITION"]
_, first, inverse = np.unique(
    np.round(vertices, 6), axis=0, return_index=True, return_inverse=True
)
points = vertices[first]
full = np.zeros((len(vertices), 164))
for k in range(8):
    np.add.at(
        full,
        (np.arange(len(vertices)), arrays["JOINTS_0"][:, k]),
        arrays["WEIGHTS_0"][:, k],
    )
weights = full[first].copy()
original = weights.copy()
faces = np.concatenate([items[0][4], items[1][4] + len(items[0][3]["POSITION"])])
welded_faces = inverse[faces]
edges = np.sort(
    np.concatenate(
        [welded_faces[:, [0, 1]], welded_faces[:, [1, 2]], welded_faces[:, [2, 0]]]
    ),
    axis=1,
)
edges = np.unique(edges[edges[:, 0] != edges[:, 1]], axis=0)
edges = np.r_[edges, edges[:, ::-1]]
strength = 1 / np.maximum(
    np.sum((points[edges[:, 0]] - points[edges[:, 1]]) ** 2, axis=1), 1e-6
)
degree = np.bincount(edges[:, 0], weights=strength, minlength=len(points))
assert np.all(degree > 0), "Unexpected isolated garment vertices"
distance = np.linalg.norm(points - np.array([0.18, 1.37, 0.06]), axis=1)
blend = 0.65 * np.exp(-((distance / 0.075) ** 2))
blend[distance > 0.12] = 0
for _ in range(4):
    average = np.zeros_like(weights)
    np.add.at(average, edges[:, 0], weights[edges[:, 1]] * strength[:, None])
    average /= degree[:, None]
    weights = (1 - blend[:, None]) * weights + blend[:, None] * average
indices = np.argsort(-weights, axis=1, kind="stable")[:, :8]
values = np.take_along_axis(weights, indices, axis=1)
values /= values.sum(axis=1, keepdims=True)
changed = blend[inverse] > 0
new_joints = arrays["JOINTS_0"].copy()
new_weights = arrays["WEIGHTS_0"].copy()
new_joints[changed] = indices[inverse][changed]
new_weights[changed] = values[inverse][changed]
manifest = json.loads((g.TARGET / "manifest.json").read_text(encoding="utf-8"))
offset = 0
for name, doc, binary, arr, face in items:
    length = len(arr["POSITION"])
    arr["JOINTS_0"] = new_joints[offset : offset + length]
    arr["WEIGHTS_0"] = new_weights[offset : offset + length]
    offset += length
    node = name.removesuffix(".gltf")[3:]
    row = g.write_module(doc, binary, arr, face, node, name)
    for i, entry in enumerate(manifest["modules"]):
        if entry["node"] == node:
            manifest["modules"][i] = row
(g.TARGET / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
report = {
    "source_sha256": EXPECTED,
    "geometry_changed": False,
    "welded_seam_shared": True,
    "region_center_m": [0.18, 1.37, 0.06],
    "region_radius_m": 0.12,
    "max_weight_l1_delta": float(np.abs(weights - original).sum(axis=1).max()),
    "affected_source_vertices": int(changed.sum()),
    "iterations": 4,
}
(g.TARGET / "skin-refinement.json").write_text(json.dumps(report, indent=2) + "\n")
print("HOLD_SKIN_REFINE_DONE", json.dumps(report))