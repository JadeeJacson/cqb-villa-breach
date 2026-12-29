"""Correct the texture coordinates of selected original Villa lathe meshes.

This operates on the already-authored embedded text glTF, not on a replacement
model. Preserve every indexed corner's position and normal, all triangle counts,
scene nodes, transforms, and material slots. Only split vertices when a UV
seam or a planar cap requires different corner UV coordinates.
"""
from __future__ import annotations
import base64
import collections
import hashlib
import json
import struct
from pathlib import Path

TARGETS = {
    "coffee_table": {"coffee_table__VL_Walnut": (112, 2, 1.3)},
    "side_table": {"side_table__VL_Walnut": (160, 1, 1.3),
                   "side_table__VL_Stone": (160, 1, 3.2)},
    "floor_lamp": {"floor_lamp__VL_FabricOat": (240, 1, .65)},
}
FMT = {5126: "f", 5125: "I", 5123: "H", 5121: "B"}
N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]

def geometry_key(p):
    return tuple(round(v * 1e6) for v in p)

def access(doc, buf, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    fmt = "<" + FMT[a["componentType"]] * N[a["type"]]
    size = struct.calcsize(fmt)
    offset = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    assert not a.get("sparse") and v.get("buffer",0)==0
    stride = v.get("byteStride", size)
    return [struct.unpack_from(fmt,buf,offset+j*stride) for j in range(a["count"])]

def decode(doc):
    assert len(doc["buffers"])==1
    uri=doc["buffers"][0]["uri"]
    prefix,encoded=uri.split(",",1)
    return prefix,base64.b64decode(encoded)

def triangulated_uv_report(uv, idx):
    collapse = 0
    for j in range(0,len(idx),3):
        a,b,c=(uv[i] for i in idx[j:j+3])
        if abs((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])) < 1e-10:
            collapse += 1
    return collapse

def remap(positions, normals, uv, idx, component_size, expected_components, tile):
    keys=[geometry_key(p) for p in positions]
    parent={k:k for k in keys}
    def root(k):
        while parent[k]!=k:
            parent[k]=parent[parent[k]]
            k=parent[k]
        return k
    def union(a,b):
        parent[root(a)]=root(b)
    for i in range(0,len(idx),3):
        a,b,c=(keys[j] for j in idx[i:i+3])
        union(a,b)
        union(a,c)
    groups=collections.defaultdict(set)
    for k in parent:
        groups[root(k)].add(k)
    selected=[k for k,g in groups.items() if len(g)==component_size]
    if len(selected)!=expected_components:
        raise ValueError(f"Expected {expected_components} authored lathe components with {component_size} welded points; got {len(selected)}")
    centres={k:tuple((min(p[d] for p in groups[k])+max(p[d] for p in groups[k]))/(2e6) for d in (0,2)) for k in selected}
    desired=[]
    caps=seams=0
    for j in range(0,len(idx),3):
        tri=idx[j:j+3]
        group=root(keys[tri[0]])
        old=[uv[q] for q in tri]
        if group not in centres:
            desired.extend(old)
            continue
        p=[positions[q] for q in tri]
        if max(v[1] for v in p)-min(v[1] for v in p) < 1e-7:
            # Horizontal caps use planar metre UVs. Blender's export flips V.
            cx,cz=centres[group]
            new=[(f32((v[0]-cx)/tile),f32(1.0+(v[2]-cz)/tile)) for v in p]
            if new!=old: caps+=1
            desired.extend(new)
        elif max(v[0] for v in old)-min(v[0] for v in old) > .5:
            # Roll the seam forward from 0 to 1; preserve vertical coordinates.
            seams+=1
            desired.extend((f32(v[0]+1.0) if v[0]<.5 else v[0],v[1]) for v in old)
        else:
            desired.extend(old)
    p2=list(positions);n2=list(normals);uv2=list(uv);new_idx=[]
    choices=collections.defaultdict(set)
    for j,v in zip(idx,desired):
        choices[j].add(v)
    mapping={}
    for j,options in sorted(choices.items()):
        # Keep the original index (and old UV if still needed); split only when
        # the same position/normal must carry two distinct corner UVs.
        base=uv[j] if uv[j] in options else min(options)
        uv2[j]=base;mapping[(j,base)]=j
        for option in sorted(options-{base}):
            mapping[(j,option)]=len(p2)
            p2.append(positions[j]);n2.append(normals[j]);uv2.append(option)
    for j,v in zip(idx,desired):new_idx.append(mapping[(j,v)])
    assert [p2[j] for j in new_idx]==[positions[j] for j in idx]
    assert [n2[j] for j in new_idx]==[normals[j] for j in idx]
    return p2,n2,uv2,new_idx,{"caps_repaired":caps,"seams_repaired":seams,"extra_vertices":len(p2)-len(positions),
        "collapsed_before":triangulated_uv_report(uv,idx),"collapsed_after":triangulated_uv_report(uv2,new_idx)}

def patch(source: bytes, asset: str):
    doc=json.loads(source);prefix,buf=decode(doc)
    changes={};reports={}
    for name,(size,count,tile) in TARGETS[asset].items():
        matches=[n for n in doc["nodes"] if n.get("name")==name]
        if len(matches)!=1:
            raise ValueError(f"{asset}: expected a single authored node {name}")
        node=matches[0]
        primitive,=doc["meshes"][node["mesh"]]["primitives"]
        assert set(primitive["attributes"])=={"POSITION","NORMAL","TEXCOORD_0"}
        fields=[primitive["attributes"][x] for x in ("POSITION","NORMAL","TEXCOORD_0")]+[primitive["indices"]]
        pos,norm,uv,index=(access(doc,buf,i) for i in fields)
        old_idx=[x[0] for x in index]
        p,n,u,idx,report=remap(pos,norm,uv,old_idx,size,count,tile)
        if report["collapsed_after"]!=0:
            raise ValueError(f"{name}: remaining collapsed UV triangles {report}")
        reports[name]=report
        if not report["caps_repaired"] and not report["seams_repaired"]:
            continue
        for field,values in zip(fields,(p,n,u,[(i,) for i in idx])):
            a=doc["accessors"][field];view=doc["bufferViews"][a["bufferView"]]
            fmt="<"+FMT[a["componentType"]]*N[a["type"]]
            assert a.get("byteOffset",0)==0 and view.get("byteStride",struct.calcsize(fmt))==struct.calcsize(fmt)
            changes[a["bufferView"]]=b"".join(struct.pack(fmt,*val) for val in values)
            a["count"]=len(values)
            if "min" in a:a["min"]=[min(x) for x in zip(*values)]
            if "max" in a:a["max"]=[max(x) for x in zip(*values)]
    if not changes:
        return source,reports
    # The original asset stores noninterleaved, nonoverlapping views. Repack
    # with four-byte buffer alignment, leaving every untouched view byte exact.
    rebuilt=bytearray();prior_end=0
    for i,v in sorted(enumerate(doc["bufferViews"]),key=lambda pair:pair[1].get("byteOffset",0)):
        off=v.get("byteOffset",0);ln=v["byteLength"]
        assert off>=prior_end and off+ln<=len(buf)
        prior_end=off+ln
        rebuilt.extend(b"\0"*(-len(rebuilt)%4))
        contents=changes.get(i,buf[off:off+ln])
        v["byteOffset"]=len(rebuilt);v["byteLength"]=len(contents)
        rebuilt.extend(contents)
    rebuilt.extend(b"\0"*(-len(rebuilt)%4))
    doc["buffers"][0]["uri"]=prefix+","+base64.b64encode(rebuilt).decode("ascii")
    doc["buffers"][0]["byteLength"]=len(rebuilt)
    data=json.dumps(doc,ensure_ascii=False,separators=(",",":")).encode()+b"\n"
    return data,reports

def apply(directory: Path):
    """Prepare all outputs and check manifest fingerprints before writing any."""
    manifest_path=directory/"manifest.json"
    manifest=json.loads(manifest_path.read_text(encoding="utf-8"))
    records={row["id"]:row for row in manifest["assets"]}
    staged=[]
    reports={}
    for name in TARGETS:
        p=directory/(name+".gltf")
        data=p.read_bytes()
        row=records[name]
        old_hash=hashlib.sha256(data).hexdigest()
        if old_hash!=row["sha256"] or len(data)!=row["bytes"]:
            raise ValueError(f"{name}: original file does not match the Villa asset manifest")
        corrected,report=patch(data,name)
        again,_=patch(corrected,name)
        if again!=corrected:
            raise RuntimeError(f"{name}: UV repair is not idempotent")
        if corrected!=data:
            row["sha256"]=hashlib.sha256(corrected).hexdigest()
            row["bytes"]=len(corrected)
            staged.append((p,corrected))
            reports[name]={"from_sha256":old_hash,"to_sha256":row["sha256"],"meshes":report}
    if not staged:
        print("VILLA_LATHE_UV: already corrected")
        return
    manifest["lathe_uv_repair"]={
        "tool":"tools/art/repair_villa_lathe_uv.py",
        "tool_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "geometry_origin":"Original authored glTF; positions, normals, triangles and node transforms preserved",
        "assets":reports,
    }
    # Each temporary file is beside its destination. The validated manifest is
    # written last; a failed/interrupted run is rejected on the next read.
    staged.append((manifest_path,(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n").encode("utf-8")))
    for p,data in staged:
        tmp=p.with_name(p.name+".uv-repair.tmp")
        tmp.write_bytes(data)
        tmp.replace(p)
    print(json.dumps(reports,ensure_ascii=False,indent=2))

if __name__=="__main__":
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory",type=Path,
        default=Path(__file__).resolve().parents[2]/"assets/environment/villa_living")
    args=parser.parse_args()
    apply(args.directory)
