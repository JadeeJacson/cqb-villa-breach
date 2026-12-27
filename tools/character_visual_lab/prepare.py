#!/usr/bin/env python3
"""Prepare a pinned CC0 neutral humanoid for a standalone visual gallery."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import urllib.request

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "artifacts" / "character_visual_lab"
CACHED = ROOT / "tools/open_effects_lab/runtime/ragdoll/demo/mannequin/mannequin.glb"
URL = "https://raw.githubusercontent.com/DanilKhmyrov/godot-active-ragdoll/09c62fdcc74f4706cad5a7a2a6d66fec1e53e99e/demo/mannequin/mannequin.glb"
EXPECTED = "8ce67624ba3bb4d2ca20a4ac188fe38ceaaab97e"
CLIPS = {"Idle_Loop", "Idle_Talking_Loop", "Walk_Loop", "Walk_Formal_Loop"}


def git_blob(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()


def neutral_glb(data, expected=EXPECTED, clips=CLIPS):
    if git_blob(data) != expected:
        raise ValueError("Mannequin source Git blob mismatch")
    magic, version, size = struct.unpack_from("<4sII", data)
    if (magic, version, size) != (b"glTF", 2, len(data)):
        raise ValueError("Invalid GLB source")
    length, tag = struct.unpack_from("<I4s", data, 12)
    if tag != b"JSON":
        raise ValueError("Missing GLB JSON")
    gltf = json.loads(data[20:20 + length])
    gltf["animations"] = [clip for clip in gltf["animations"] if clip["name"] in clips]
    if {clip["name"] for clip in gltf["animations"]} != clips:
        raise ValueError("Approved animation clips missing")
    # Retain only neutral clips in the public animation table. Compact the
    # buffers used by the selected mesh, skin and clips; no inactive payload.
    accessors = gltf["accessors"]
    used = set()
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            used.update(prim["attributes"].values())
            if "indices" in prim:
                used.add(prim["indices"])
            for target in prim.get("targets", []):
                used.update(target.values())
    for skin in gltf["skins"]:
        if "inverseBindMatrices" in skin:
            used.add(skin["inverseBindMatrices"])
    for clip in gltf["animations"]:
        for sampler in clip["samplers"]:
            used.update((sampler["input"], sampler["output"]))
    ordered = sorted(used)
    remap = {old: new for new, old in enumerate(ordered)}
    for mesh in gltf["meshes"]:
        for prim in mesh["primitives"]:
            prim["attributes"] = {key:remap[value] for key,value in prim["attributes"].items()}
            if "indices" in prim:
                prim["indices"] = remap[prim["indices"]]
            for target in prim.get("targets", []):
                for key,value in target.items():
                    target[key] = remap[value]
    for skin in gltf["skins"]:
        if "inverseBindMatrices" in skin:
            skin["inverseBindMatrices"] = remap[skin["inverseBindMatrices"]]
    for clip in gltf["animations"]:
        for sampler in clip["samplers"]:
            for key in ("input","output"):
                sampler[key] = remap[sampler[key]]
    gltf["accessors"] = [accessors[i] for i in ordered]
    if any("sparse" in accessor for accessor in gltf["accessors"]) or gltf.get("images") or len(gltf["buffers"]) != 1:
        raise ValueError("Unexpected source structure")
    binlen,bintag = struct.unpack_from("<I4s",data,20+length)
    if bintag != b"BIN\0":
        raise ValueError("Missing GLB BIN")
    source = data[28+length:28+length+binlen]
    views = gltf["bufferViews"]
    retained = sorted({acc["bufferView"] for acc in gltf["accessors"] if "bufferView" in acc})
    view_map = {old:new for new,old in enumerate(retained)}
    payload = bytearray()
    new_views = []
    for index in retained:
        view = dict(views[index])
        offset = view.get("byteOffset",0)
        payload.extend(b"\0" * (-len(payload)%4))
        view["byteOffset"] = len(payload)
        payload.extend(source[offset:offset+view["byteLength"]])
        new_views.append(view)
    for acc in gltf["accessors"]:
        if "bufferView" in acc:
            acc["bufferView"] = view_map[acc["bufferView"]]
    gltf["bufferViews"] = new_views
    gltf["buffers"][0]["byteLength"] = len(payload)
    payload.extend(b"\0" * (-len(payload)%4))
    document = json.dumps(gltf,separators=(",",":")).encode()
    document += b" " * (-len(document)%4)
    chunks = struct.pack("<I4s",len(document),b"JSON")+document+struct.pack("<I4s",len(payload),b"BIN\0")+payload
    return struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, help="Existing pinned mannequin.glb")
    args = parser.parse_args()
    if OUTPUT.exists():
        raise SystemExit("Output already exists; preserve it or move it aside before regenerating.")
    if args.source or CACHED.is_file():
        raw = (args.source or CACHED).read_bytes()
    else:
        with urllib.request.urlopen(URL, timeout=90) as response:
            raw = response.read(16*1024*1024 + 1)
        if len(raw)>16*1024*1024:
            raise ValueError("Unexpected source size")
    asset = neutral_glb(raw)
    OUTPUT.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT.parent,prefix=".character-stage-") as directory:
        staging=Path(directory)/"gallery"
        staging.mkdir()
        (staging/".gdignore").touch()
        (staging/"mannequin.glb").write_bytes(asset)
        (staging/"manifest.json").write_text(json.dumps({
            "source_git_blob":EXPECTED,"source_url":URL,"asset_sha256":hashlib.sha256(asset).hexdigest(),
            "clips":sorted(CLIPS),"source_bytes":len(raw),"asset_bytes":len(asset),
            "license":"CC0-1.0, Quaternius"},indent=2)+"\n",encoding="utf-8")
        staging.rename(OUTPUT)
    print(f"Prepared {len(asset):,} bytes at {OUTPUT}")


if __name__=="__main__":
    main()
