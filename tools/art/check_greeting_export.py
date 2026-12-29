"""Check the three *actual* CPU-skinned GLBs: stable topology/materials and foot/head/other-hand pose.
The first argument is the native 0 s export from the earlier neutral resting study.
No image comparison, physics assertion or renderer-performance claim is made.
"""
import argparse
import json
import math
import struct
from pathlib import Path


def unpack_glb(path):
    raw = path.read_bytes()
    if raw[:4] != b"glTF" or struct.unpack_from("<I", raw, 4)[0] != 2:
        raise ValueError("expected a glTF 2 binary: " + str(path))
    size, = struct.unpack_from("<I", raw, 12)
    data = json.loads(raw[20:20 + size])
    buf = raw[28 + size:]
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

    def attr(index):
        a = data["accessors"][index]
        v = data["bufferViews"][a["bufferView"]]
        width_bytes = width[a["type"]] * {5121: 1, 5123: 2, 5125: 4, 5126: 4}[a["componentType"]]
        offset = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = v.get("byteStride", width_bytes)
        return b"".join(buf[i:i + width_bytes] for i in range(offset, offset + stride * a["count"], stride))

    positions, topology = {}, {}
    for node in data["nodes"]:
        if "mesh" not in node:
            continue
        for j, prim in enumerate(data["meshes"][node["mesh"]]["primitives"]):
            key = (node["name"], j)
            positions[key] = tuple(struct.iter_unpack("<fff", attr(prim["attributes"]["POSITION"])))
            topology[key] = (attr(prim["indices"]), attr(prim["attributes"]["TEXCOORD_0"]),
                             prim["material"], prim["mode"], sorted(prim["attributes"]))
    images = []
    for image in data["images"]:
        v = data["bufferViews"][image["bufferView"]]
        start = v.get("byteOffset", 0)
        images.append(buf[start:start + v["byteLength"]])
    assert len(set(k[0] for k in positions)) == 9
    return positions, (topology, data["materials"], images, data["nodes"])


def check(reference, directory):
    baseline, controls = unpack_glb(reference)
    frames = [unpack_glb(directory / (name + ".glb")) for name in ("hello-rest", "hello-left", "hello-right")]
    for positions, rest in frames:
        assert rest == controls, "indices, UVs, scene, materials or source images changed"
        assert set(positions) == set(baseline)
        for key, vertices in positions.items():
            assert len(vertices) == len(baseline[key])
            assert all(all(map(math.isfinite, xyz)) for xyz in vertices)
    maximum = lambda first, second: max(math.dist(a, b) for a, b in zip(first, second))
    start, a, b = [f[0] for f in frames]
    entry = max(maximum(start[k], baseline[k]) for k in baseline)
    assert entry < .00001, "does not join the original skinned neutral pose"
    protected = [k for k in baseline if k[0] in {"Combat_Trousers", "Equipment_BoneBound__Pants_Charcoal"}]
    assert len(protected) == 2
    fixed = max(maximum(p[k], baseline[k]) for k in protected for p in (a, b))
    # HeadNeck includes a narrow collar seam at the shoulder. Its original
    # skin weights intentionally follow that shoulder; do not mistake it for
    # the face. Separately bound this seam, and protect everything above it.
    collar_displacements = []
    for k in [key for key in baseline if key[0] == "Skin_HeadNeck"]:
        for rest, left, right in zip(baseline[k], a[k], b[k]):
            distance = max(math.dist(rest, left), math.dist(rest, right))
            if rest[1] >= 1.55:
                fixed = max(fixed, distance)
            else:
                collar_displacements.append(distance)
    assert fixed < .00001, "face or trouser silhouette changed"
    assert max(collar_displacements) < .035, "neck/shoulder seam stretched more than 3.5 cm"
    glove = ("Articulated_Gloves", 0)
    motion = [max(math.dist(r, x), math.dist(r, y)) for r, x, y in zip(start[glove], a[glove], b[glove])]
    # This mesh contains both gloves. Count at rest without relying on vertex order or handedness.
    still = sum(d < .00001 for d in motion)
    raised = sum(d > .45 for d in motion)
    assert still / len(motion) > .35 and raised / len(motion) > .35, "expected only the greeting hand to rise"
    arc = maximum(a[glove], b[glove])
    assert arc > .085, "side-to-side movement is too small on the visible glove"
    print(f"Native GLBs: {len(controls[1])} materials; {len(controls[2])} images; {len(baseline)} surfaces; "
          f"entry {entry:.8f} m; fixed face/trousers {fixed:.8f} m; "
          f"unchanged / raised glove vertices {still} / {raised} of {len(motion)}; glove arc {arc:.4f} m")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    check(args.reference, args.directory)
