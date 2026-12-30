#!/usr/bin/env python3
"""Retain actual CC0 hands and ordinary shirt sleeves for a neutral art study."""
from argparse import ArgumentParser
from pathlib import Path
import copy,hashlib,json,struct

EXPECTED="cd43caec6c0d201631105e533b0972a1e3c8cd5338ffa8735d93fa76961918f0"

def parse(data):
    _,_,n=struct.unpack_from("<4sII",data)
    length,tag=struct.unpack_from("<I4s",data,12)
    if tag!=b"JSON":raise ValueError("Invalid GLB")
    doc=json.loads(data[20:20+length]);size,tag=struct.unpack_from("<I4s",data,20+length)
    if tag!=b"BIN\0" or n!=len(data):raise ValueError("Invalid GLB")
    return doc,data[28+length:28+length+size]

def extract(raw):
    if hashlib.sha256(raw).hexdigest()!=EXPECTED:raise ValueError("Only pinned dressed art source accepted")
    src,binary=parse(raw)
    result={k:copy.deepcopy(src[k]) for k in ("asset","nodes","scenes","scene","skins") if k in src}
    result.update(meshes=[],accessors=[],bufferViews=[],buffers=[{"byteLength":0}],materials=[],textures=[],images=[],samplers=[])
    payload=bytearray()
    def view(data,template=None):
        payload.extend(b"\0"*(-len(payload)%4))
        v=dict(template or {})
        v.update(buffer=0,byteOffset=len(payload),byteLength=len(data))
        payload.extend(data);result["bufferViews"].append(v);return len(result["bufferViews"])-1
    def source_bytes_for_view(ix):
        v=src["bufferViews"][ix]
        if v.get("buffer")!=0 or v.get("byteStride"):raise ValueError("Unexpected buffer layout")
        start=v.get("byteOffset",0)
        return binary[start:start+v["byteLength"]],v
    def acc_data(index):
        a=src["accessors"][index]
        if a.get("byteOffset",0) or a.get("sparse"):raise ValueError("Unexpected accessor layout")
        b,v=source_bytes_for_view(a["bufferView"]);return a,b,v
    def decoded(ix):
        a=src["accessors"][ix]
        fmt="<"+{5126:"f",5121:"B",5123:"H",5125:"I"}[a["componentType"]]*{"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        stride=struct.calcsize(fmt)
        if "bufferView" in a:
            data,v=source_bytes_for_view(a["bufferView"])
            offset=a.get("byteOffset",0)
            values=[struct.unpack_from(fmt,data,offset+i*stride) for i in range(a["count"])]
        else:
            values=[struct.unpack(fmt,b"\0"*stride)]*a["count"]
        if "sparse" in a:
            sparse=a["sparse"];indices=sparse["indices"];sv=sparse["values"]
            ifmt="<"+{5121:"B",5123:"H",5125:"I"}[indices["componentType"]];istride=struct.calcsize(ifmt)
            ib,_=source_bytes_for_view(indices["bufferView"]);vb,_=source_bytes_for_view(sv["bufferView"])
            for k in range(sparse["count"]):
                index=struct.unpack_from(ifmt,ib,indices.get("byteOffset",0)+k*istride)[0]
                values[index]=struct.unpack_from(fmt,vb,sv.get("byteOffset",0)+k*stride)
        return values,fmt
    def clone_accessor(index,selected=None,replacement=None):
        original=src["accessors"][index]
        if selected is None and replacement is None:
            a,raw,v=acc_data(index);a=copy.deepcopy(a)
        else:
            a=copy.deepcopy(original);v=src["bufferViews"][a["bufferView"]] if "bufferView" in a else {}
            values,fmt=decoded(index)
            items=[values[i] for i in selected] if selected is not None else replacement
            raw=b"".join(struct.pack(fmt,*row) for row in items);a["count"]=len(items)
            a.pop("sparse",None);a.pop("byteOffset",None)
            for prop,fn in (("min",min),("max",max)):
                if prop in a:a[prop]=[fn(row[j] for row in items) for j in range(len(items[0]))]
        a["bufferView"]=view(raw,v);result["accessors"].append(a);return len(result["accessors"])-1
    # exact original bind matrix data; all 53 names and hierarchy preserved
    for skin in result["skins"]:skin["inverseBindMatrices"]=clone_accessor(skin["inverseBindMatrices"])
    joint_names=[src["nodes"][i]["name"] for i in src["skins"][0]["joints"]]
    arms={i for i,n in enumerate(joint_names) if n.startswith(("clavicle_","upperarm_","lowerarm_","hand_","index_","middle_","ring_","pinky_","thumb_"))}
    material_map={};texture_map={};image_map={};sampler_map={}
    def texture(ix):
        if ix in texture_map:return texture_map[ix]
        t=copy.deepcopy(src["textures"][ix]);img_ix=t["source"]
        if img_ix not in image_map:
            im=copy.deepcopy(src["images"][img_ix]);data,v=source_bytes_for_view(im["bufferView"]);im["bufferView"]=view(data,v)
            image_map[img_ix]=len(result["images"]);result["images"].append(im)
        t["source"]=image_map[img_ix]
        if "sampler" in t:
            sam=t["sampler"]
            if sam not in sampler_map:
                sampler_map[sam]=len(result["samplers"]);result["samplers"].append(copy.deepcopy(src["samplers"][sam]))
            t["sampler"]=sampler_map[sam]
        texture_map[ix]=len(result["textures"]);result["textures"].append(t);return texture_map[ix]
    def material(ix):
        if ix in material_map:return material_map[ix]
        mat=copy.deepcopy(src["materials"][ix])
        if mat.get("extensions"):raise ValueError("Unexpected material extension")
        for entry in (mat,mat.get("pbrMetallicRoughness",{})):
            for key,value in entry.items():
                if key.endswith("Texture") and isinstance(value,dict) and "index" in value:
                    value["index"]=texture(value["index"])
        material_map[ix]=len(result["materials"]);result["materials"].append(mat);return material_map[ix]
    mesh_map={};report={}
    for i,m in enumerate(src["meshes"]):
        if m["name"] not in ("base.002","male_casualsuit01.001"):continue
        if len(m["primitives"])!=1:raise ValueError("Unexpected model topology")
        original=m["primitives"][0];at=original["attributes"]
        points,_=decoded(at["POSITION"]);joints,_=decoded(at["JOINTS_0"]);weights,_=decoded(at["WEIGHTS_0"])
        indices,_=decoded(original["indices"]);indices=[n[0] for n in indices]
        if m["name"]=="base.002":
            active=[abs(point[0])>.3 for point in points]
        else:
            active=[sum(w for j,w in zip(js,ws) if j in arms)>=.65 for js,ws in zip(joints,weights)]
        triangles=[tuple(indices[k:k+3]) for k in range(0,len(indices),3)]
        chosen=[tri for tri in triangles if (all(active[v] for v in tri) if m["name"]=="base.002" else any(active[v] for v in tri))]
        if m["name"]=="base.002" and len(chosen)!=6472:raise ValueError("Unexpected hand component topology")
        unique=sorted({v for tri in chosen for v in tri});mapping={old:new for new,old in enumerate(unique)}
        ni=[(mapping[v],) for tri in chosen for v in tri]
        p=copy.deepcopy(original)
        p["attributes"]={key:clone_accessor(index,selected=unique) for key,index in at.items()}
        p["indices"]=clone_accessor(original["indices"],replacement=ni)
        p["material"]=material(original["material"])
        if "targets" in original:
            p["targets"]=[{key:clone_accessor(index,selected=unique) for key,index in target.items()} for target in original["targets"]]
        mesh_map[i]=len(result["meshes"])
        retained={"name":m["name"],"primitives":[p]}
        for key in ("weights","extras"):
            if key in m:retained[key]=copy.deepcopy(m[key])
        result["meshes"].append(retained)
        report[m["name"]]={"source_triangles":len(triangles),"retained_triangles":len(chosen),"retained_vertex_records":len(unique)}
    for node in result["nodes"]:
        if "mesh" in node:
            index=node["mesh"]
            if index in mesh_map:node["mesh"]=mesh_map[index]
            else:node.pop("mesh");node.pop("skin",None)
    result["buffers"][0]["byteLength"]=len(payload)
    payload.extend(b"\0"*(-len(payload)%4));encoded=json.dumps(result,separators=(",",":")).encode();encoded+=b" "*(-len(encoded)%4)
    rest=struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(payload),b"BIN\0")+payload
    glb=struct.pack("<4sII",b"glTF",2,12+len(rest))+rest
    return glb,{"source_sha256":EXPECTED,"candidate_sha256":hashlib.sha256(glb).hexdigest(),"bytes":len(glb),"meshes":report,"texture_count":len(result["images"]),"joint_count":len(joint_names)}

if __name__=="__main__":
    p=ArgumentParser(description=__doc__);p.add_argument("--source",type=Path,required=True);p.add_argument("--output",type=Path,required=True);a=p.parse_args()
    if a.output.exists():raise SystemExit("Output exists; not overwriting")
    result,report=extract(a.source.read_bytes());a.output.write_bytes(result);a.output.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
