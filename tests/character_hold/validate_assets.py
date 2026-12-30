#!/usr/bin/env python3
"""Verify generated manifests and unchanged garment geometry independently of flags."""
from pathlib import Path
import base64
import hashlib
import importlib.util
import json
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("garment", ROOT / "art_sources/characters/wardrobe/build_garment.py")
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)

def load(path):
    doc = json.loads(path.read_text(encoding="utf-8"))
    binary = base64.b64decode(doc["buffers"][0]["uri"].split(",", 1)[1])
    arrays, faces = g.source_arrays(doc, binary)
    return doc, binary, arrays, faces

def main():
    hold = ROOT / "assets/characters/hold"
    manifest = json.loads((hold / "manifest.json").read_text(encoding="utf-8"))
    checks = 0
    assert len(manifest["modules"]) == 13
    for row in manifest["modules"]:
        path = hold / row["path"]
        data = path.read_bytes()
        assert len(data) == row["bytes"] and hashlib.sha256(data).hexdigest() == row["sha256"], row["node"]
    checks += 1
    for name in ["02_Combat_Shirt_Left.gltf", "02_Combat_Shirt_Right.gltf"]:
        source, source_b, src, faces = load(ROOT / "assets/characters/wardrobe/parts" / name)
        dest, dest_b, dst, new_faces = load(hold / "parts" / name)
        used = np.unique(faces)
        for key in src:
            if key not in ["JOINTS_0", "WEIGHTS_0"]:
                assert np.array_equal(src[key][used], dst[key]), (name, key, "geometry changed")
        assert np.array_equal(used[new_faces], faces), "Topology changed"
        assert source["nodes"] == dest["nodes"], "Bone hierarchy changed"
        assert np.array_equal(g.read(source, source_b, source["skins"][0]["inverseBindMatrices"]),
                              g.read(dest, dest_b, dest["skins"][0]["inverseBindMatrices"])), "Bind table changed"
        w = dst["WEIGHTS_0"]
        assert w.shape[1] == 8 and np.isfinite(w).all() and (w >= 0).all()
        assert np.max(np.abs(w.sum(axis=1) - 1)) < .001
        outside = np.linalg.norm(src["POSITION"][used] - [0.18, 1.37, .06], axis=1) > .12
        assert np.array_equal(dst["JOINTS_0"][outside], src["JOINTS_0"][used][outside])
        assert np.array_equal(w[outside], src["WEIGHTS_0"][used][outside]), "Nonlocal weight edit"
        checks += 1
    animation_manifest = json.loads((hold / "animations.json").read_text(encoding="utf-8"))
    assert len(animation_manifest["clips"]) == 10
    for row in animation_manifest["clips"].values():
        assert hashlib.sha256((hold / row["path"]).read_bytes()).hexdigest() == row["sha256"]
    checks += 1
    print("HOLD_ASSET_CHECK_DONE checks=%d failures=0" % checks)

if __name__ == "__main__":
    main()