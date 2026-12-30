#!/usr/bin/env python3
"""Replace only ordinary garment geometry; preserve original motion, materials and all other parts."""
from argparse import ArgumentParser
import hashlib,json,struct
from pathlib import Path

EXPECTED="5c65e52f1bc17e4d9e2991331d26f049657d2810769dd5e504d2712616887fbc"
GARMENT={"male_casualsuit01.001"}

def parse(data):
    magic,version,size=struct.unpack_from("<4sII",data)
    if (magic,version,size)!=(b"glTF",2,len(data)):raise ValueError("Invalid GLB")
    n,tag=struct.unpack_from("<I4s",data,12)
    if tag!=b"JSON":raise ValueError("Wrong JSON tag")
    j=json.loads(data[20:20+n]);size,tag=struct.unpack_from("<I4s",data,20+n)
    if tag!=b"BIN\0":raise ValueError("Wrong binary tag")
    return j,data[28+n:28+n+size]

def splice(source,baked):
    if hashlib.sha256(source).hexdigest()!=EXPECTED:raise ValueError("Only tested conservative source accepted")
    old,binary=parse(source);new,nbinary=parse(baked)
    names=lambda x:[x["nodes"][i]["name"] for i in x["skins"][0]["joints"]]
    if names(old)!=names(new) or len(names(old))!=53:raise ValueError("Skin joint order changed")
    joints=names(old)
    en={n["name"]:n for n in new["nodes"]}
    if {n["name"] for n in old["nodes"]}!=set(en):raise ValueError("Node set changed")
    for n in old["nodes"]:
        other=en[n["name"]]
        for key,default in (("translation",[0,0,0]),("rotation",[0,0,0,1]),("scale",[1,1,1])):
            a,b=n.get(key,default),other.get(key,default)
            if key=="rotation" and sum(x*y for x,y in zip(a,b))<0:b=[-x for x in b]
            if max(abs(x-y) for x,y in zip(a,b))>1e-5:raise ValueError("Rest transform mismatch")
    original_views=[dict(x) for x in old["bufferViews"]]
    replaced={};counts={}
    old_meshes={m["name"]:m for m in old["meshes"]}
    new_meshes={m["name"]:m for m in new["meshes"]}
    if old_meshes.keys()!=new_meshes.keys():raise ValueError("Mesh names mismatch")

    def data_for(doc,data,idx):
        acc=doc["accessors"][idx];view=doc["bufferViews"][acc["bufferView"]]
        if view.get("buffer")!=0 or view.get("byteStride") or acc.get("byteOffset",0) or acc.get("sparse"):
            raise ValueError("Unexpected accessor layout")
        return data[view.get("byteOffset",0):view.get("byteOffset",0)+view["byteLength"]]

    def valid_weights(doc,data,primitive):
        attributes=primitive["attributes"]
        ix=attributes["JOINTS_0"];weights=attributes["WEIGHTS_0"]
        ac=doc["accessors"][ix];wc=doc["accessors"][weights]
        fmt="<4B" if ac["componentType"]==5121 else "<4H" if ac["componentType"]==5123 else None
        if not fmt or wc["componentType"]!=5126 or ac["count"]!=wc["count"]:raise ValueError("Unexpected skin data")
        for j,w in zip(struct.iter_unpack(fmt,data_for(doc,data,ix)),struct.iter_unpack("<4f",data_for(doc,data,weights)),strict=True):
            if min(w)<0 or abs(sum(w)-1)>1e-4 or any(i>=len(joints) for i,weight in zip(j,w) if weight>0):
                raise ValueError("Invalid normalized garment weights")
        return ac["count"]

    for name in sorted(GARMENT):
        a,b=old_meshes[name],new_meshes[name]
        if len(a["primitives"])!=1 or len(b["primitives"])!=1:raise ValueError("Unexpected garment surfaces")
        p,q=a["primitives"][0],b["primitives"][0]
        if p["attributes"].keys()!=q["attributes"].keys():raise ValueError("Attribute set changed")
        av,bv=valid_weights(old,binary,p),valid_weights(new,nbinary,q)
        old_tri=old["accessors"][p["indices"]]["count"]//3
        new_tri=new["accessors"][q["indices"]]["count"]//3
        if not 0<new_tri<old_tri:raise ValueError("No useful reduction")
        counts[name]={"old_vertices":av,"new_vertices":bv,"old_triangles":old_tri,"new_triangles":new_tri}
        pairs=[(p["indices"],q["indices"])]+[(p["attributes"][key],q["attributes"][key]) for key in p["attributes"]]
        for ai,bi in pairs:
            original=old["accessors"][ai];candidate=dict(new["accessors"][bi])
            view=original["bufferView"]
            if sum(ac.get("bufferView")==view for ac in old["accessors"])!=1 or any(im.get("bufferView")==view for im in old["images"]):
                raise ValueError("Shared original bufferView")
            data=data_for(new,nbinary,bi)
            candidate["bufferView"]=view
            old["accessors"][ai]=candidate
            replaced[view]=data
    payload=bytearray()
    for i,view in enumerate(old["bufferViews"]):
        orig=original_views[i]
        offset=orig.get("byteOffset",0);data=binary[offset:offset+orig["byteLength"]]
        chunk=replaced.get(i,data)
        payload.extend(b"\0"*(-len(payload)%4))
        view["byteOffset"]=len(payload);view["byteLength"]=len(chunk)
        payload.extend(chunk)
        if i not in replaced:assert payload[view["byteOffset"]:view["byteOffset"]+len(data)]==data
    old["buffers"][0]["byteLength"]=len(payload)
    payload.extend(b"\0"*(-len(payload)%4));encoded=json.dumps(old,separators=(",",":")).encode();encoded+=b" "*(-len(encoded)%4)
    chunks=struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(payload),b"BIN\0")+payload
    result=struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks
    return result,{"source_sha256":EXPECTED,"candidate_sha256":hashlib.sha256(result).hexdigest(),"original_bytes":len(source),"candidate_bytes":len(result),"replaced_views":len(replaced),"untouched_views":len(old["bufferViews"])-len(replaced),"skin_joints":len(joints),"meshes":counts,"all_other_view_bytes_equal":True}

if __name__=="__main__":
    p=ArgumentParser(description=__doc__);p.add_argument("--source",type=Path,required=True);p.add_argument("--baked",type=Path,required=True);p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    if a.output.exists():raise SystemExit("Output exists; not overwriting")
    data,report=splice(a.source.read_bytes(),a.baked.read_bytes());a.output.write_bytes(data)
    a.output.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
