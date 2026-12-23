"""Retrofit normalized leaf UVs and discard only zero-area authored tip faces.

The production Villa's lanceolate leaves are independent 27-vertex components:
nine rings, each with two margins and a midrib. No meaningful face position or
normal, leaf silhouette, placement, stem, material slot or transform changes.
"""
from __future__ import annotations
import argparse
import base64
import collections
import hashlib
import json
import math
from pathlib import Path
import struct

TARGETS={
    "plant_large":{"VL_LeafLight":66,"VL_Leaf":130},
    "garden_tree":{"VL_LeafLight":66,"VL_Leaf":130},
    "garden":{"VL_LeafLight":24,"VL_Leaf":46},
    "dining_props":{"VL_LeafLight":12},
}
FMT={5121:"B",5123:"H",5125:"I",5126:"f"}
N={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}

def access(doc,buf,i):
    a=doc["accessors"][i];v=doc["bufferViews"][a["bufferView"]]
    fmt="<"+FMT[a["componentType"]]*N[a["type"]];size=struct.calcsize(fmt)
    start=v.get("byteOffset",0)+a.get("byteOffset",0)
    assert not a.get("sparse") and v.get("buffer",0)==0
    return [struct.unpack_from(fmt,buf,start+j*v.get("byteStride",size)) for j in range(a["count"])]

def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def norm2(a):return dot(a,a)
def degenerate(p,a,b,c):return norm2(cross(sub(p[b],p[a]),sub(p[c],p[a])))<1e-15

def verify_uv(positions,uv,indices,n):
    if len(positions)!=n*27 or len(uv)!=len(positions) or len(indices)!=n*28*3:
        raise ValueError("Unexpected corrected leaf component/triangle count")
    if any(not 0<=u<=1 or not 0<=v<=1 for u,v in uv):
        raise ValueError("Leaf UVs outside the normalised chart")
    for j in range(0,len(indices),3):
        a,b,c=indices[j:j+3]
        x,y=sub(uv[b],uv[a]),sub(uv[c],uv[a])
        if degenerate(positions,a,b,c) or abs(x[0]*y[1]-x[1]*y[0])<1e-10:
            raise ValueError("Remaining zero-area geometry or UV triangle")

def remap(positions,indices,n):
    if len(positions)!=n*27 or len(indices)!=n*32*3:
        raise ValueError("Not the authored 9-ring leaf geometry")
    parent=list(range(len(positions)))
    def root(k):
        while parent[k]!=k:
            parent[k]=parent[parent[k]]
            k=parent[k]
        return k
    for j in range(0,len(indices),3):
        a,b,c=indices[j:j+3]
        parent[root(a)]=root(b);parent[root(a)]=root(c)
    groups=collections.defaultdict(list)
    for j in range(len(positions)):groups[root(j)].append(j)
    if len(groups)!=n or any(len(x)!=27 for x in groups.values()):
        raise ValueError("An unexpected leaf connectivity or mixed stem component")
    uv=[None]*len(positions)
    for group in groups.values():
        j,k=max(((j,k) for j in group for k in group),key=lambda pair:norm2(sub(positions[pair[0]],positions[pair[1]])))
        if positions[j][1]>positions[k][1]:j,k=k,j
        start=positions[j];direction=sub(positions[k],start)
        length2=norm2(direction)
        if direction[1]<.01 or length2<.005:
            raise ValueError("Unexpected leaf base, tip or orientation")
        side=(-direction[2],0,direction[0])
        rows=collections.defaultdict(list)
        for i in group:
            t=dot(sub(positions[i],start),direction)/length2
            r=round(t*8)
            if not 0<=r<=8 or abs(t*8-r)>.001:
                raise ValueError("Leaf vertices do not correspond to authored longitudinal rings")
            rows[r].append(i)
        if set(rows)!=set(range(9)) or any(len(x)!=3 for x in rows.values()):
            raise ValueError("Unexpected leaf rows")
        for r,items in rows.items():
            for k,i in enumerate(sorted(items,key=lambda j:dot(positions[j],side))):
                uv[i]=(.5 if r in (0,8) else k*.5,1.0-r/8.0)
    retained=[];removed=collections.Counter()
    for j in range(0,len(indices),3):
        a,b,c=indices[j:j+3]
        if degenerate(positions,a,b,c):
            # Only coincident endpoints may be removed; never discard a real
            # narrow/small leaf triangle in a different geometry asset.
            if min(norm2(sub(positions[x],positions[y])) for x,y in ((a,b),(a,c),(b,c)))>1e-12:
                raise ValueError("Zero-area face is not a coincident leaf tip")
            removed[root(a)]+=1
        else:
            retained.extend((a,b,c))
    if set(removed)!=set(groups) or any(c!=4 for c in removed.values()):
        raise ValueError("Expected precisely four collapsed tip faces per leaf")
    verify_uv(positions,uv,retained,n)
    return uv,retained

def patch(data,asset):
    doc=json.loads(data)
    assert len(doc["buffers"])==1
    prefix,encoded=doc["buffers"][0]["uri"].split(",",1)
    buf=base64.b64decode(encoded)
    replacements={};added_views=[];reports={}
    for material,n in TARGETS[asset].items():
        name=asset+"__"+material
        nodes=[x for x in doc["nodes"] if x.get("name")==name]
        if len(nodes)!=1:
            raise ValueError("Missing or ambiguous authored leaf node "+name)
        primitive,=doc["meshes"][nodes[0]["mesh"]]["primitives"]
        attr=primitive["attributes"]
        if set(attr) not in ({"POSITION","NORMAL"},{"POSITION","NORMAL","TEXCOORD_0"}):
            raise ValueError("Non-leaf attributes in "+name)
        p=access(doc,buf,attr["POSITION"]);idx=[x[0] for x in access(doc,buf,primitive["indices"])]
        if "TEXCOORD_0" in attr:
            verify_uv(p,access(doc,buf,attr["TEXCOORD_0"]),idx,n)
            continue
        uv,kept=remap(p,idx,n)
        a=doc["accessors"][primitive["indices"]];v=doc["bufferViews"][a["bufferView"]]
        fmt="<"+FMT[a["componentType"]]
        if a.get("byteOffset",0)!=0 or v.get("byteStride",struct.calcsize(fmt))!=struct.calcsize(fmt):
            raise ValueError("Unsupported index buffer layout")
        replacements[a["bufferView"]]=b"".join(struct.pack(fmt,x) for x in kept)
        a["count"]=len(kept)
        if "min" in a:a["min"]=[min(kept)]
        if "max" in a:a["max"]=[max(kept)]
        attr["TEXCOORD_0"]=len(doc["accessors"])
        index=len(doc["bufferViews"])+len(added_views)
        doc["accessors"].append({"bufferView":index,"componentType":5126,"count":len(uv),
            "type":"VEC2","min":[0,0],"max":[1,1]})
        added_views.append(b"".join(struct.pack("<2f",*v) for v in uv))
        reports[name]={"leaves":n,"triangles_before":len(idx)//3,"triangles_after":len(kept)//3,
            "removed_zero_area":(len(idx)-len(kept))//3,"vertices":len(p)}
    if not reports:return data,reports
    rebuilt=bytearray();prior_end=0
    for i,v in sorted(enumerate(doc["bufferViews"]),key=lambda pair:pair[1].get("byteOffset",0)):
        off=v.get("byteOffset",0);ln=v["byteLength"]
        assert off>=prior_end and off+ln<=len(buf)
        prior_end=off+ln
        rebuilt.extend(b"\0"*(-len(rebuilt)%4))
        contents=replacements.get(i,buf[off:off+ln])
        v["byteOffset"]=len(rebuilt);v["byteLength"]=len(contents)
        rebuilt.extend(contents)
    for contents in added_views:
        rebuilt.extend(b"\0"*(-len(rebuilt)%4))
        doc["bufferViews"].append({"buffer":0,"byteOffset":len(rebuilt),"byteLength":len(contents),"target":34962})
        rebuilt.extend(contents)
    rebuilt.extend(b"\0"*(-len(rebuilt)%4))
    doc["buffers"][0]["byteLength"]=len(rebuilt)
    doc["buffers"][0]["uri"]=prefix+","+base64.b64encode(rebuilt).decode("ascii")
    return json.dumps(doc,ensure_ascii=False,separators=(",",":")).encode()+b"\n",reports

def apply(directory):
    manifest_path=directory/"manifest.json"
    manifest=json.loads(manifest_path.read_text(encoding="utf-8"))
    records={r["id"]:r for r in manifest["assets"]}
    staged=[];reports={}
    for name in TARGETS:
        p=directory/(name+".gltf")
        row=records[name]
        data=p.read_bytes();old_sha=hashlib.sha256(data).hexdigest()
        if old_sha!=row["sha256"] or len(data)!=row["bytes"]:
            raise ValueError(f"{name}: original asset fingerprint does not match manifest")
        output,report=patch(data,name)
        again,_=patch(output,name)
        if again!=output:raise ValueError("Leaf UV retrofit is not idempotent")
        if output!=data:
            row["sha256"]=hashlib.sha256(output).hexdigest()
            row["bytes"]=len(output)
            row["triangles"]-=sum(r["removed_zero_area"] for r in report.values())
            staged.append((p,output))
            reports[name]={"from_sha256":old_sha,"to_sha256":row["sha256"],"meshes":report}
    if not staged:
        print("VILLA_LEAF_UV: already corrected")
        return
    manifest["leaf_uv_finish"]={
        "tool":"tools/art/repair_villa_leaf_uv.py",
        "tool_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "geometry_origin":"Original Villa lanceolate leaves; valid indexed corners unchanged, coincident tip faces removed",
        "assets":reports}
    staged.append((manifest_path,(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n").encode()))
    for p,data in staged:
        tmp=p.with_name(p.name+".leaf-uv.tmp")
        tmp.write_bytes(data);tmp.replace(p)
    print(json.dumps(reports,indent=2))

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory",type=Path,default=Path(__file__).resolve().parents[2]/"assets/environment/villa_living")
    apply(parser.parse_args().directory)
