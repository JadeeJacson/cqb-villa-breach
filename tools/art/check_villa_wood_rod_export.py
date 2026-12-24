"""Independent unchanged-geometry and directional-size checks from exact glTF/GLBs."""
import argparse
import json
from pathlib import Path
import numpy as np
from repair_villa_lathe_uv import access,decode
from check_villa_gallery_export import inspect
from villa_wood_rod_uv import ORIGINAL,groups,selected_components,sha
EXPECTED={"armchair":(6,360,396),"dining_chair":(6,328,364)}

def metric(pos,uv,tri):
    p=pos[tri];q=uv[tri]
    v=p[:,1:]-p[:,:1];u=q[:,1:]-q[:,:1]
    area3=np.linalg.norm(np.cross(v[:,0],v[:,1]),axis=1)
    area2=np.abs(u[:,0,0]*u[:,1,1]-u[:,0,1]*u[:,1,0])*1.3**2
    edge3=np.linalg.norm(p-np.roll(p,1,axis=1),axis=2)
    edge2=np.linalg.norm(q-np.roll(q,1,axis=1),axis=2)*1.3
    assert (area3>0).all() and (edge3>0).all()
    return area2/area3,edge2/edge3

def check(before,after):
    checks=0
    def ck(ok,label):
        nonlocal checks
        assert ok,label
        checks+=1
    mans=[json.loads((d/"manifest.json").read_text()) for d in (before,after)]
    ck([r for r in mans[0]["assets"] if r["id"] not in ORIGINAL]==[r for r in mans[1]["assets"] if r["id"] not in ORIGINAL],"all other 29 asset entries exact")
    for name,(count,faces,vertices) in EXPECTED.items():
        src=[(d/(name+".gltf")).read_bytes() for d in (before,after)]
        docs=list(map(json.loads,src));buf=[decode(d)[1] for d in docs]
        ck(sha(src[0])==ORIGINAL[name] and len(src[0])==len(src[1]),name+" original pinned source and identical payload length")
        for k,d in enumerate(docs):
            row=next(r for r in mans[k]["assets"] if r["id"]==name)
            ck(row["sha256"]==sha(src[k]) and row["bytes"]==len(src[k]),name+" correct manifest fingerprint")
            d["buffers"][0]["uri"]=""
        ck(docs[0]==docs[1] and len(buf[0])==len(buf[1]),name+" all JSON geometry metadata, index/vertex counts, transforms and materials identical")
        d=docs[0];node=next(n for n in d["nodes"] if n.get("name")==name+"__VL_Walnut")
        prim,=d["meshes"][node["mesh"]]["primitives"];fields=prim["attributes"]
        idx=np.array(access(d,buf[0],prim["indices"])).ravel()
        pos=np.array(access(d,buf[0],fields["POSITION"]))
        old_uv,new_uv=[np.array(access(d,b,fields["TEXCOORD_0"])) for b in buf]
        targets=selected_components(name,pos,idx,node)
        selected={j for group,verts,*_ in targets for j in verts}
        tris=sorted(i//3 for group,*_ in targets for i in group)
        ck((len(targets),len(tris),len(selected))==(count,faces,vertices),name+" exact original authored endpoints and topology")
        ac=d["accessors"][fields["TEXCOORD_0"]];view=d["bufferViews"][ac["bufferView"]]
        start=ac.get("byteOffset",0)+view.get("byteOffset",0);stride=view.get("byteStride",8)
        allowed={start+j*stride+k for j in selected for k in range(8)}
        delta={j for j,(a,b) in enumerate(zip(*buf)) if a!=b}
        ck(bool(delta) and delta<=allowed,name+" binary differences solely in selected rod UV bytes")
        old_area,old_edge=metric(pos,old_uv,idx.reshape(-1,3)[tris])
        new_area,new_edge=metric(pos,new_uv,idx.reshape(-1,3)[tris])
        ck(np.all((old_area<.85)|(old_area>1.15)),name+" every original rod triangle failed metre density")
        ck(np.max(np.abs(new_area-1))<.001 and np.max(np.abs(new_edge-1))<.001,name+" both independent source area and directional edge sizes exact")
        native=[inspect(d/(name+".glb")) for d in (before,after)]
        ck(native[0][0].keys()==native[1][0].keys(),name+" native real mesh names exact")
        ck(native[0][1:]==native[1][1:],name+" all actual PBR image bytes, texture references and samplers exact")
        for material in native[0][0]:
            if material!="VL_Walnut":
                ck(native[0][0][material]==native[1][0][material],name+" untouched "+material+" native mesh/material exact")
        (o,om),(n,nm)=[v[0]["VL_Walnut"] for v in native]
        ck(om==nm and o[2]==n[2] and o[-1]==n[-1] and o[0]==n[0],name+" native material, transform, oriented indices and triangle count exact")
        oa,na=dict(o[1]),dict(n[1])
        ck(oa["POSITION"]==na["POSITION"],name+" byte-exact native positions")
        v=np.frombuffer(oa["POSITION"],"<f4").reshape(-1,3)
        dtype={o[-1]*3:"u1",o[-1]*6:"<u2",o[-1]*12:"<u4"}[len(o[0])]
        ix=np.frombuffer(o[0],dtype).astype(int)
        glb_groups,keys=groups(v,ix)
        glb_selected=[g for g in glb_groups if len(g) in (44,60) and len({keys[ix[k+j]] for k in g for j in range(3)})==(len(g)+4)//2]
        t=sorted(i//3 for g in glb_selected for i in g)
        vs={ix[i+j] for g in glb_selected for i in g for j in range(3)}
        ck(len(glb_selected)==count and len(t)==faces and len(vs)==vertices,name+" exact native rod sections")
        other=sorted(set(range(len(v)))-vs)
        u0,u1=[np.frombuffer(a["TEXCOORD_0"],"<f4").reshape(-1,2) for a in (oa,na)]
        norm0,norm1=[np.frombuffer(a["NORMAL"],"<f4").reshape(-1,3) for a in (oa,na)]
        tan0,tan1=[np.frombuffer(a["TANGENT"],"<f4").reshape(-1,4) for a in (oa,na)]
        uv_err=float(np.abs(u0[other]-u1[other]).max())
        normal_err=float(np.abs(norm0-norm1).max())
        tan_err=float(np.abs(tan0[other]-tan1[other]).max())
        ck(uv_err<.00015 and normal_err<.0006 and tan_err<.0006,name+" original unselected UV and tangents, all normals within native compression tolerance")
        ck(np.isfinite(tan1).all(),name+" valid generated native tangent frame")
        old_a,old_e=metric(v,u0,ix.reshape(-1,3)[t])
        new_a,new_e=metric(v,u1,ix.reshape(-1,3)[t])
        ck(np.all((old_a<.85)|(old_a>1.15)) and np.max(np.abs(new_a-1))<.15,name+" native area metric restored")
        ck(np.max(np.abs(new_e-1))<.10,name+" native directional texture dimensions restored")
        print(name, "rod faces",faces,"native area",float(old_a.min()),float(old_a.max()),"->",float(new_a.min()),float(new_a.max()),
              "native edge scale",float(new_e.min()),float(new_e.max()),"nonselected UV / normals / tangents error",uv_err,normal_err,tan_err)
    print(f"[WOOD-RODS-EXPORT] {checks}/{checks} independent checks")
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("before","after"):p.add_argument(name,type=Path)
    a=p.parse_args();check(a.before,a.after)
