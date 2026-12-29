"""Compare both exact source glTF binary payloads and native Godot floor GLBs."""
import argparse
from pathlib import Path
import json
import math
import numpy as np
from check_villa_gallery_export import inspect
from repair_villa_lathe_uv import access,decode

ANCHORS={
    "FloorLiving":(-4,1),"FloorDining":(-4,1),
    "FloorEntry":(-2,6.5),"FloorGallery":(-2,6.5),"FloorLower":(-2,6.5),
    "FloorUpperGallery":(3,-3.9),"FloorUpper":(3,-3.9),
}
SEAMS=[("FloorLiving","FloorDining"),("FloorEntry","FloorGallery"),("FloorGallery","FloorLower"),("FloorUpperGallery","FloorUpper")]
TILE=3.2

def check(before,after):
    checks=0
    def ck(ok,label):
        nonlocal checks
        assert ok,label
        checks+=1
    old=json.loads((before/"surfaces.gltf").read_text());new=json.loads((after/"surfaces.gltf").read_text())
    _,ob=decode(old);_,nb=decode(new)
    for d in [old,new]:d["buffers"][0]["uri"]=""
    ck(old==new and len(ob)==len(nb),"source metadata, buffer layout, geometry and all nodes remain")
    allowed=set()
    def span(i,j):
        accessor=old["accessors"][i];view=old["bufferViews"][accessor["bufferView"]]
        size={"VEC2":8,"VEC3":12}[accessor["type"]]
        start=view.get("byteOffset",0)+accessor.get("byteOffset",0)+j*view.get("byteStride",size)
        return range(start,start+size)
    for node in old["nodes"]:
        name=node["name"].split("__")[-1]
        p,=old["meshes"][node["mesh"]]["primitives"];a=p["attributes"]
        xyz=np.array(access(old,ob,a["POSITION"]))
        idx=np.array(access(old,ob,p["indices"])).reshape(-1,3)
        top=np.unique(idx[np.all(np.isclose(xyz[idx,1],xyz[:,1].max()),axis=1)])
        ck(len(top)==4,name+" only four top corners")
        for i in top:
            for key in ("NORMAL","TEXCOORD_0"):allowed.update(span(a[key],int(i)))
        uv=np.array(access(new,nb,a["TEXCOORD_0"]))
        normal=np.array(access(new,nb,a["NORMAL"]))
        phase=uv[top]-(xyz[top][:,[0,2]]+np.array(node["translation"])[[0,2]])/TILE
        ck(np.allclose(phase,[0,1]-np.array(ANCHORS[name])/TILE,atol=1e-7),name+" exact authoring installation phase")
        ck(np.all(normal[top]==[0,1,0]),name+" exact planar source normals")
    delta={i for i,(a,b) in enumerate(zip(ob,nb)) if a!=b}
    ck(bool(delta) and delta<=allowed,"changed binary bytes are within the 28 authorized UV-normal pairs only")
    old_glb=inspect(before/"floors.glb");new_glb=inspect(after/"floors.glb")
    ck(old_glb[0].keys()==new_glb[0].keys()==ANCHORS.keys(),"all seven real floors exported")
    ck(old_glb[1]==new_glb[1] and len(new_glb[1])==6,"six actual PBR image payloads byte-identical")
    ck(old_glb[2:]==new_glb[2:],"all texture references and samplers identical")
    phases=[{},{}];max_tilt=0.;max_quantization=0.
    for name in ANCHORS:
        o,n=old_glb[0][name],new_glb[0][name]
        ck(o[1]==n[1] and o[0][2]==n[0][2],name+" material and actual transform unchanged")
        oa,na=(dict(part[0][1]) for part in (o,n))
        ck(o[0][0]==n[0][0] and oa["POSITION"]==na["POSITION"] and n[0][-1]==12,name+" exact native index and position data")
        vertices=np.frombuffer(oa["POSITION"],"<f4").reshape(-1,3)
        idx=np.frombuffer(o[0][0],{36:"u1",72:"<u2",144:"<u4"}[len(o[0][0])]).reshape(-1,3)
        top=np.unique(idx[np.all(np.isclose(vertices[idx,1],vertices[:,1].max()),axis=1)])
        sides=[j for j in range(len(vertices)) if j not in top]
        ck(len(top)==4,name+" unique native top corners")
        for field in ("NORMAL","TANGENT"):
            ck(np.array_equal(np.frombuffer(oa[field],"<f4").reshape(len(vertices),-1)[sides],np.frombuffer(na[field],"<f4").reshape(len(vertices),-1)[sides]),name+" side/bottom "+field+" unchanged")
        old_uv=np.frombuffer(oa["TEXCOORD_0"],"<f4").reshape(-1,2);new_uv=np.frombuffer(na["TEXCOORD_0"],"<f4").reshape(-1,2)
        quant=float(np.abs(old_uv[sides]-new_uv[sides]).max());max_quantization=max(max_quantization,quant)
        ck(quant<.00015,name+" unchanged non-top UV within native mesh compression tolerance")
        normals=np.frombuffer(na["NORMAL"],"<f4").reshape(-1,3)
        tangents=np.frombuffer(na["TANGENT"],"<f4").reshape(-1,4)
        ck(np.allclose(normals[top],[0,1,0],atol=.0002) and np.allclose(np.abs(tangents[top,:3]),[1,0,0],atol=.0002),name+" native coherent normal and tangent")
        old_normals=np.frombuffer(oa["NORMAL"],"<f4").reshape(-1,3)
        max_tilt=max(max_tilt,float(np.degrees(np.arccos(np.clip(old_normals[top,1],-1,1))).max()))
        origin=np.array(n[0][2].get("translation",[0,0,0]))[[0,2]]
        for k,uv in enumerate([old_uv,new_uv]):
            phases[k][name]=(uv[top]-(vertices[top][:,[0,2]]+origin)/TILE).mean(0)
        ck(np.allclose(phases[1][name],[0,1]-np.array(ANCHORS[name])/TILE,atol=.00015),name+" native phase matches installation")
    for a,b in SEAMS:
        def error(phase):
            v=phase[a]-phase[b];return float(np.linalg.norm((v+.5)%1-.5))
        x,y=error(phases[0]),error(phases[1])
        ck(x>.20 and y<.00015,a+" / "+b+" wrapped phase seam removed")
        print(f"{a} / {b}: phase mismatch {x:.6f} -> {y:.6f} tile cycles")
    print(f"Maximum old top normal tilt {max_tilt:.4f}°; new planar. Native side UV quantization max {max_quantization:.7f}; source side bytes exact.")
    print(f"[FLOOR-CHARTS-EXPORT] {checks}/{checks} independent checks")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path)
    a=p.parse_args();check(a.before,a.after)
