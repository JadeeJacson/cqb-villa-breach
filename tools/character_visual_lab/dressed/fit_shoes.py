#!/usr/bin/env python3
"""Local cosmetic correction of the D1 ordinary shoe/sock overlap."""
from argparse import ArgumentParser
import hashlib
import json
import math
from pathlib import Path
from statistics import median
import struct

ROOT=Path(__file__).resolve().parents[3]
BASE=ROOT/"artifacts/character_dressed_lab"
EXPECTED="f50dfbb10ba24cd7141943c3e71f3b1a7c58cd184a42c8c22b2271054abf3972"

def parse_glb(data):
    magic,version,length=struct.unpack_from("<4sII",data)
    if (magic,version,length)!=(b"glTF",2,len(data)):
        raise ValueError("Not GLB 2")
    count,tag=struct.unpack_from("<I4s",data,12)
    if tag!=b"JSON":
        raise ValueError("No JSON")
    doc=json.loads(data[20:20+count])
    n,tag=struct.unpack_from("<I4s",data,20+count)
    if tag!=b"BIN\0":
        raise ValueError("No BIN")
    return doc,bytearray(data[28+count:28+count+n])

def fit(data):
    if hashlib.sha256(data).hexdigest()!=EXPECTED:
        raise ValueError("Unexpected D1 source: only tested source permitted")
    doc,buf=parse_glb(data)
    baseline=bytes(buf)
    mesh=next(m for m in doc["meshes"] if m["name"]=="shoes02.001")
    p=mesh["primitives"][0]
    if len(mesh["primitives"])!=1:
        raise ValueError("Unexpected shoe mesh")
    pos=doc["accessors"][p["attributes"]["POSITION"]]
    normal=doc["accessors"][p["attributes"]["NORMAL"]]
    def offset(acc):
        v=doc["bufferViews"][acc["bufferView"]]
        if (acc["componentType"],acc["type"],acc["count"])!=(5126,"VEC3",1738) or v.get("byteStride",12)!=12:
            raise ValueError("Unexpected accessor layout")
        return v.get("byteOffset",0)+acc.get("byteOffset",0)
    po,no=offset(pos),offset(normal)
    points=[struct.unpack_from("<3f",buf,po+12*i) for i in range(pos["count"])]
    centers={}
    for sign in (-1,1):
        high=[(x,z) for x,y,z in points if x*sign>0 and y>.16]
        centers[sign]=(median(v[0] for v in high),median(v[1] for v in high))
    changed=0;max_move=0.0
    for index,(x,y,z) in enumerate(points):
        if y<=.09:
            continue
        cx,cz=centers[1 if x>=0 else -1]
        t=max(0.0,min(1.0,(y-.09)/.07))
        smooth=t*t*(3-2*t)
        scale=1-.35*smooth
        derivative= -.35*6*t*(1-t)/.07
        nx,ny,nz=struct.unpack_from("<3f",buf,no+12*index)
        xnew=cx+scale*(x-cx)
        znew=cz+scale*(z-cz)
        max_move=max(max_move,math.hypot(xnew-x,znew-z))
        struct.pack_into("<3f",buf,po+12*index,xnew,y,znew)
        # inverse-transpose normal of the local smooth taper
        transformed=(nx/scale,ny-derivative*((x-cx)*nx+(z-cz)*nz)/scale,nz/scale)
        length=math.sqrt(sum(v*v for v in transformed))
        if not length:
            raise ValueError("Degenerate source normal")
        struct.pack_into("<3f",buf,no+12*index,*(v/length for v in transformed))
        changed+=1
    for begin,end in [(0,po),(po+12*len(points),no),(no+12*len(points),len(buf))]:
        if buf[begin:end]!=baseline[begin:end]:
            raise AssertionError("Unrelated GLB accessor changed")
    final_points=[struct.unpack_from("<3f",buf,po+12*i) for i in range(len(points))]
    pos["min"]=[min(v[j] for v in final_points) for j in range(3)]
    pos["max"]=[max(v[j] for v in final_points) for j in range(3)]
    material=next(m for m in doc["materials"] if m["name"]=="Human.shoes02")
    old_rough=material["pbrMetallicRoughness"]["roughnessFactor"]
    material["pbrMetallicRoughness"]["roughnessFactor"]=.58
    encoded=json.dumps(doc,separators=(",",":")).encode()
    encoded+=b" "*(-len(encoded)%4)
    chunks=struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(buf),b"BIN\0")+buf
    result=struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks
    return result,{"source_sha256":EXPECTED,"candidate_sha256":hashlib.sha256(result).hexdigest(),"changed_upper_vertices":changed,
                   "untouched_lower_vertices":len(points)-changed,"max_displacement_m":max_move,"old_shoe_roughness":old_rough,
                   "new_shoe_roughness":.58,"all_unrelated_bin_ranges_equal":True,"centers":centers}

if __name__=="__main__":
    parser=ArgumentParser(description=__doc__)
    parser.add_argument("--source",type=Path,default=BASE/"human-opaque.glb")
    parser.add_argument("--output",type=Path,default=BASE/"human-fitted.glb")
    args=parser.parse_args()
    if args.output.exists():raise SystemExit("Output exists; not overwriting.")
    output,report=fit(args.source.read_bytes())
    args.output.write_bytes(output)
    args.output.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
