#!/usr/bin/env python3
"""Verify deterministic neutral extraction against the exact pinned source."""
import argparse
import json
from pathlib import Path
import struct
from prepare import CLIPS, CACHED, OUTPUT, neutral_glb


def decode(data):
    length = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20+length]), data[28+length:]


def payload(doc, binary, index):
    accessor = doc["accessors"][index]
    view = doc["bufferViews"][accessor["bufferView"]]
    start = view.get("byteOffset", 0)
    return (binary[start:start+view["byteLength"]], accessor.get("byteOffset",0),
            accessor["count"], accessor["type"], accessor["componentType"])


def audit(raw, filtered):
    if neutral_glb(raw) != filtered:
        raise ValueError("Generated asset differs from deterministic extraction")
    try:
        neutral_glb(raw[:-1])
    except ValueError:
        pass
    else:
        raise ValueError("Source hash guard accepted altered source")
    old, old_bin = decode(raw)
    new, new_bin = decode(filtered)
    checks = 0
    def same(source, target):
        nonlocal checks
        if payload(old, old_bin, source) != payload(new,new_bin,target):
            raise ValueError("Source accessor payload differs")
        checks += 1
    if old["nodes"] != new["nodes"] or old["materials"] != new["materials"]:
        raise ValueError("Node or material structure differs")
    if {clip["name"] for clip in new["animations"]} != CLIPS:
        raise ValueError("Unexpected animation inventory")
    for before,after in zip(old["meshes"],new["meshes"],strict=True):
        for source,target in zip(before["primitives"],after["primitives"],strict=True):
            for name,index in source["attributes"].items():
                same(index,target["attributes"][name])
            same(source["indices"],target["indices"])
    for source,target in zip(old["skins"],new["skins"],strict=True):
        if source["joints"] != target["joints"]:
            raise ValueError("Skin joint list differs")
        same(source["inverseBindMatrices"],target["inverseBindMatrices"])
    for clip in new["animations"]:
        source = next(item for item in old["animations"] if item["name"]==clip["name"])
        if source["channels"] != clip["channels"]:
            raise ValueError("Animation channels differ")
        for before,after in zip(source["samplers"],clip["samplers"],strict=True):
            if before.get("interpolation") != after.get("interpolation"):
                raise ValueError("Animation interpolation differs")
            same(before["input"],after["input"])
            same(before["output"],after["output"])
    return {"source_bytes":len(raw),"filtered_bytes":len(filtered),
            "identical_accessor_payloads":checks,
            "triangles":sum(new["accessors"][prim["indices"]]["count"]//3 for mesh in new["meshes"] for prim in mesh["primitives"]),
            "joints":len(new["skins"][0]["joints"]), "clips":sorted(CLIPS)}


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",type=Path,default=CACHED)
    args=parser.parse_args()
    result=audit(args.source.read_bytes(),(OUTPUT/"mannequin.glb").read_bytes())
    print(json.dumps(result,indent=2))
