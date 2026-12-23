"""Compare a parent and current *native* lotus GLB; only the ceramic mesh may change.
This reads accessor bytes respecting stride and offsets, material textures and
physics extensions; it does not infer what the result looks like in the engine.
"""
from pathlib import Path
import argparse,hashlib,json,struct
GIT_PARENT="5a95a97f6c89551d9df743dafc70e194ac7dcdcd"
SIZE={5121:1,5123:2,5125:4,5126:4}
WIDTH={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}
def read(path):
    raw=path.read_bytes()
    if raw[:4]!=b"glTF" or struct.unpack_from("<I",raw,4)[0]!=2:raise ValueError("expected glTF 2 GLB")
    js,=struct.unpack_from("<I",raw,12);d=json.loads(raw[20:20+js]);buf=raw[28+js:]
    def acc(i):
        a=d["accessors"][i];v=d["bufferViews"][a["bufferView"]]
        size=SIZE[a["componentType"]]*WIDTH[a["type"]]
        stride=v.get("byteStride",size);start=v.get("byteOffset",0)+a.get("byteOffset",0)
        return b"".join(buf[start+j*stride:start+j*stride+size] for j in range(a["count"]))
    controls=hashlib.sha256();images=hashlib.sha256()
    for m in d["meshes"][1:]:
        for p in m["primitives"]:
            controls.update(acc(p["indices"]))
            for k,i in sorted(p["attributes"].items()): controls.update(k.encode());controls.update(acc(i))
    for im in d["images"]:
        v=d["bufferViews"][im["bufferView"]];off=v.get("byteOffset",0)
        images.update(buf[off:off+v["byteLength"]])
    nodes=[{k:v for k,v in n.items() if k!="name"} for n in d["nodes"]]
    return {"controls":controls.hexdigest(),"images":images.hexdigest(),
            "materials":d["materials"],"nodes":nodes,"physics":d.get("extensions",{}),
            "shell_triangles":d["accessors"][d["meshes"][0]["primitives"][0]["indices"]]["count"]//3}
def check(before,after):
    a,b=read(before),read(after)
    for key in ("controls","images","materials","nodes","physics"):
        if a[key]!=b[key]:raise ValueError(f"{key}: unexpected out-of-scope change")
    if a["shell_triangles"]!=378 or b["shell_triangles"]!=400:raise ValueError("unexpected shell topology/count")
    print("GLB controls, all textures, all materials, node transforms and collider match;",
          "other mesh data",b["controls"],"images",b["images"])
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path)
    args=p.parse_args();check(args.before,args.after)
