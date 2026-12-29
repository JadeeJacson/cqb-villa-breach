#!/usr/bin/env python3
"""Transfer only ordinary body animation channels to the exact D2a original GLB."""
from argparse import ArgumentParser
import hashlib
import json
import struct
from pathlib import Path

EXPECTED="add076e560d40b86ddbdc979b0aafc6477a1c4f9bca7c14f4edfbc53216da474"
CLIPS={"Idle","Walk","Walk_Formal"}
BODY={"pelvis","spine_01","spine_02","spine_03","neck_01","head"}|{f"{part}_{side}" for side in ("l","r") for part in ("clavicle","upperarm","lowerarm","hand","thigh","calf","foot","ball")}

FINGERS={f"{digit}_{part}_{side}" for digit in ("index","middle","ring","pinky") for part in ("01","02","03") for side in ("l","r")}

def parse(data):
    magic,version,size=struct.unpack_from("<4sII",data)
    if (magic,version,size)!=(b"glTF",2,len(data)):raise ValueError("Invalid GLB")
    n,tag=struct.unpack_from("<I4s",data,12)
    if tag!=b"JSON":raise ValueError("No JSON")
    doc=json.loads(data[20:20+n])
    length,tag=struct.unpack_from("<I4s",data,20+n)
    if tag!=b"BIN\0":raise ValueError("No binary buffer")
    return doc,bytearray(data[28+n:28+n+length])

def preserve(base_data,baked_data):
    if hashlib.sha256(base_data).hexdigest()!=EXPECTED:
        raise ValueError("Only exact D2a asset accepted")
    base,payload=parse(base_data);baked,anim_data=parse(baked_data)
    if base.get("animations") or {a["name"] for a in baked["animations"]}!=CLIPS:
        raise ValueError("Unexpected animation inventory")
    base_names={node["name"]:i for i,node in enumerate(base["nodes"])}
    new_names={node["name"]:i for i,node in enumerate(baked["nodes"])}
    if len(base_names)!=len(base["nodes"]) or base_names.keys()!=new_names.keys():
        raise ValueError("Node inventory mismatch")
    max_diff={"translation":0.0,"rotation":0.0,"scale":0.0}
    for name,i in base_names.items():
        a,b=base["nodes"][i],baked["nodes"][new_names[name]]
        if {base["nodes"][x]["name"] for x in a.get("children",[])}!={baked["nodes"][x]["name"] for x in b.get("children",[])}:
            raise ValueError("Skeleton hierarchy mismatch")
        for prop,default in (("translation",[0,0,0]),("rotation",[0,0,0,1]),("scale",[1,1,1])):
            av,bv=a.get(prop,default),b.get(prop,default)
            if prop=="rotation" and sum(x*y for x,y in zip(av,bv))<0:
                bv=[-x for x in bv]
            error=max(abs(x-y) for x,y in zip(av,bv))
            max_diff[prop]=max(error,max_diff[prop])
            if error>1e-5:raise ValueError("Baked rest transform mismatch")
    initial=bytes(payload)
    acc_map={};view_map={}
    def accessor(idx):
        if idx in acc_map:return acc_map[idx]
        orig=dict(baked["accessors"][idx])
        if "sparse" in orig or "bufferView" not in orig:raise ValueError("Unexpected animation accessor")
        v_idx=orig["bufferView"]
        if v_idx not in view_map:
            view=dict(baked["bufferViews"][v_idx]);offset=view.get("byteOffset",0)
            if view["buffer"]!=0:raise ValueError("Unexpected animation buffer")
            payload.extend(b"\0"*(-len(payload)%4));view["byteOffset"]=len(payload)
            payload.extend(anim_data[offset:offset+view["byteLength"]])
            view_map[v_idx]=len(base["bufferViews"]);base["bufferViews"].append(view)
        orig["bufferView"]=view_map[v_idx]
        acc_map[idx]=len(base["accessors"]);base["accessors"].append(orig)
        return acc_map[idx]
    base["animations"]=[]
    for clip in baked["animations"]:
        new={"name":clip["name"],"channels":[],"samplers":[]}
        for channel in clip["channels"]:
            target=channel["target"];name=baked["nodes"][target["node"]]["name"];path=target["path"]
            if not (path=="rotation" and name in (BODY|FINGERS) or path=="translation" and name=="pelvis"):
                continue
            sampler=dict(clip["samplers"][channel["sampler"]])
            for key in ("input","output"):sampler[key]=accessor(sampler[key])
            new["channels"].append({"sampler":len(new["samplers"]),"target":{"node":base_names[name],"path":path}})
            new["samplers"].append(sampler)
        if len(new["channels"])!=len(BODY)+len(FINGERS)+1:
            raise ValueError("Missing body channels")
        base["animations"].append(new)
    assert bytes(payload[:len(initial)])==initial
    base["buffers"][0]["byteLength"]=len(payload)
    payload.extend(b"\0"*(-len(payload)%4))
    encoded=json.dumps(base,separators=(",",":")).encode()
    encoded+=b" "*(-len(encoded)%4)
    chunks=struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(payload),b"BIN\0")+payload
    result=struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks
    return result,{"source_sha256":EXPECTED,"motion_asset_sha256":hashlib.sha256(result).hexdigest(),"original_binary_prefix_identical":True,"original_bytes":len(base_data),"candidate_bytes":len(result),"max_rest_difference":max_diff,"animation_channels":{a["name"]:len(a["channels"]) for a in base["animations"]}}

if __name__=="__main__":
    parser=ArgumentParser(description=__doc__)
    parser.add_argument("--base",type=Path,required=True);parser.add_argument("--baked",type=Path,required=True);parser.add_argument("--out",type=Path,required=True)
    args=parser.parse_args()
    if args.out.exists():raise SystemExit("Output exists; not overwriting.")
    result,report=preserve(args.base.read_bytes(),args.baked.read_bytes())
    args.out.write_bytes(result)
    args.out.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
