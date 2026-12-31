"""Split a self-contained FPS GLB into a standard .gltf and byte-identical buffers.

Usage: python tools/art/pack_fps_viewmodel.py input.glb assets/fps/pistol/g17_v2.gltf
Geometry, textures and motion can then be updated separately. Godot imports the
.gltf directly. No external decoders or runtime assembly step are required.
"""
import argparse
import copy
import json
import struct
from pathlib import Path


def pack(source: Path, target: Path) -> None:
    with source.open("rb") as stream:
        magic, version, length, size, kind = struct.unpack("<4sIII4s", stream.read(20))
        if (magic, version, length, kind) != (b"glTF", 2, source.stat().st_size, b"JSON"):
            raise ValueError("Expected a GLB 2.0 file")
        data = json.loads(stream.read(size))
        size, kind = struct.unpack("<I4s", stream.read(8))
        binary = stream.read()
    if kind != b"BIN\0" or size != len(binary) or len(data["buffers"]) != 1:
        raise ValueError("Expected a single embedded BIN chunk")
    if data.get("extensionsRequired") or "uri" in data["buffers"][0] or any(
        "uri" in image for image in data.get("images", [])
    ):
        raise ValueError("Expected a self-contained uncompressed viewmodel")
    original = copy.deepcopy(data["bufferViews"])
    groups = ["weapon", "arms", "textures", "motion"]
    output = [bytearray() for _ in groups]
    labels = {}

    def label(accessor, group):
        view = data["accessors"][accessor]["bufferView"]
        labels.setdefault(view, group)

    for mesh in data["meshes"]:
        group = "arms" if mesh.get("name", "").startswith(("Forearm", "Hand", "Thumb", "Finger", "Index")) else "weapon"
        for primitive in mesh["primitives"]:
            for idx in primitive["attributes"].values():
                label(idx, group)
            if "indices" in primitive:
                label(primitive["indices"], group)
    for image in data.get("images", []):
        labels[image["bufferView"]] = "textures"
    for clip in data.get("animations", []):
        for sampler in clip["samplers"]:
            label(sampler["input"], "motion")
            label(sampler["output"], "motion")
    for idx, view in enumerate(data["bufferViews"]):
        if view["buffer"] != 0 or "extensions" in view:
            raise ValueError("Unexpected source buffer view")
        pos = view.get("byteOffset", 0)
        length = view["byteLength"]
        if pos < 0 or pos + length > len(binary) or pos % 4:
            raise ValueError("Invalid or unaligned view offset")
        number = groups.index(labels.get(idx, "weapon"))
        dst = output[number]
        dst.extend(b"\0" * (-len(dst) % 4))
        view.update(buffer=number, byteOffset=len(dst))
        dst.extend(binary[pos:pos + length])
    data["buffers"] = []
    target.parent.mkdir(parents=True, exist_ok=True)
    for idx, buf in enumerate(output):
        if not buf:
            continue
        for view in data["bufferViews"]:
            if view["buffer"] == idx:
                view["buffer"] = len(data["buffers"])
        filename = f"{target.stem}_{groups[idx]}.bin"
        (target.parent / filename).write_bytes(buf)
        data["buffers"].append({"uri": filename, "byteLength": len(buf)})
    target.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    result = json.loads(target.read_text(encoding="utf-8"))
    blobs = [(target.parent / buf["uri"]).read_bytes() for buf in result["buffers"]]
    for src, dst in zip(original, result["bufferViews"], strict=True):
        a, b, n = src.get("byteOffset", 0), dst["byteOffset"], src["byteLength"]
        if binary[a:a + n] != blobs[dst["buffer"]][b:b + n]:
            raise ValueError("Repacked view differs from source")
    print(f"Verified {len(original)} buffer views in {len(blobs)} files")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("target", type=Path)
    options = parser.parse_args()
    if options.target.suffix != ".gltf":
        parser.error("Output path must end in .gltf")
    pack(options.source, options.target)
