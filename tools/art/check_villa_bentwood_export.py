"""Independent source and native export verification for both chair versions."""
import argparse
import collections
from pathlib import Path
import json
import numpy as np
from check_villa_gallery_export import inspect
from repair_villa_lathe_uv import access,decode
from villa_bentwood_uv import back_triangles, patch, sha

def check(before,after):
    checks=0
    def ck(ok,label):
        nonlocal checks
        assert ok,label
        checks+=1
    files=[d/"dining_chair.gltf" for d in (before,after)]
    source=[f.read_bytes() for f in files]
    docs=[json.loads(b) for b in source]
    raw=[decode(doc)[1] for doc in docs]
    for d in docs:d.pop("buffers");d.pop("bufferViews");d.pop("accessors")
    ck(docs[0]==docs[1],"exact source material slots, nodes, transforms and mesh metadata")
    old,new=[json.loads(b) for b in source]
    nodes=[next(n for n in d["nodes"] if n["name"]=="dining_chair__VL_Walnut") for d in (old,new)]
    primitives=[d["meshes"][n["mesh"]]["primitives"][0] for d,n in zip((old,new),nodes)]
    def fields(d,b,p):
        return {k:np.array(access(d,b,v)) for k,v in dict(p["attributes"],index=p["indices"]).items()}
    a,b=[fields(d,r,p) for d,r,p in zip((old,new),raw,primitives)]
    ia,ib=[f["index"].ravel() for f in (a,b)]
    ck(len(ia)==len(ib)==1620*3,"same exact source walnut triangle count")
    for key in ("POSITION","NORMAL"):
        ck(np.array_equal(a[key][ia],b[key][ib]),"source per indexed corner "+key+" exact")
    target=back_triangles(a["POSITION"],ia)
    ck(target==back_triangles(b["POSITION"],ib),"exact source curved shell triangle offsets")
    corners={i+j for i in target for j in range(3)}
    other=sorted(set(range(len(ia)))-corners)
    ck(np.array_equal(ia[other],ib[other]),"all other walnut indices byte-equivalent")
    ck(np.array_equal(a["TEXCOORD_0"][ia[other]],b["TEXCOORD_0"][ib[other]]),"all other walnut UV exact")
    ck(len(b["POSITION"])-len(a["POSITION"])==128,"128 UV-only split vertices")
    def report(f,i):
        v=f["POSITION"][i].reshape(-1,3,3);u=f["TEXCOORD_0"][i].reshape(-1,3,2)
        physical=np.linalg.norm(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]),axis=1)
        delta=u[:,1:]-u[:,:1];uv=np.abs(delta[:,0,0]*delta[:,1,1]-delta[:,0,1]*delta[:,1,0])
        ratio=uv*1.3**2/physical
        return int((uv<1e-10).sum()),int((ratio<.35).sum()),float(ratio.min()),float(ratio.max())
    t=sorted(corners)
    base,finish=report(a,ia[t]),report(b,ib[t])
    ck(base[:2]==(116,336) and finish[:2]==(0,0),"all failed source back charts repaired")
    ck(.5<finish[2]<finish[3]<1.4,"physical-density range")
    ck(patch(source[1])[0]==source[1],"idempotent exact runtime repair")
    for j,p in enumerate(old["meshes"]):
        if j==nodes[0]["mesh"]:continue
        q=new["meshes"][j]
        for op,np_ in zip(p["primitives"],q["primitives"]):
            x,y=fields(old,raw[0],op),fields(new,raw[1],np_)
            ck(x.keys()==y.keys() and all(np.array_equal(x[k],y[k]) for k in x),"unselected source mesh arrays unchanged")
    for d,fp in zip((before,after),source):
        manifest=json.loads((d/"manifest.json").read_text())
        row=next(r for r in manifest["assets"] if r["id"]=="dining_chair")
        ck(row["sha256"]==sha(fp) and row["bytes"]==len(fp) and row["triangles"]==2384,"exact asset manifest record")
    m0,m1=[json.loads((d/"manifest.json").read_text()) for d in (before,after)]
    ck([a for a in m0["assets"] if a["id"]!="dining_chair"]==[a for a in m1["assets"] if a["id"]!="dining_chair"],"all other 30 asset manifest entries exact")
    native=[inspect(p/"chair.glb") for p in (before,after)]
    ck(native[0][0].keys()==native[1][0].keys()=={"VL_Walnut","VL_Brass","VL_FabricOlive"},"native actual three material meshes")
    ck(native[0][1:]==native[1][1:] and len(native[0][1])==6,"all six real PBR image payloads, samplers and texture references exact")
    for name in ("VL_Brass","VL_FabricOlive"):
        ck(native[0][0][name]==native[1][0][name],"native "+name+" exact")
    (o,om),(n,nm)=[v[0]["VL_Walnut"] for v in native]
    ck(om==nm and o[2]==n[2] and o[-1]==n[-1]==1620,"native walnut material, transform and triangles exact")
    def native_arrays(p):
        d=dict(p[1]);v=np.frombuffer(d["POSITION"],"<f4").reshape(-1,3)
        index_type={p[-1]*3:"u1",p[-1]*6:"<u2",p[-1]*12:"<u4"}[len(p[0])]
        idx=np.frombuffer(p[0],index_type).astype(int).reshape(-1,3)
        return v,np.frombuffer(d["NORMAL"],"<f4").reshape(-1,3),np.frombuffer(d["TEXCOORD_0"],"<f4").reshape(-1,2),np.frombuffer(d["TANGENT"],"<f4").reshape(-1,4),idx
    op,on,ou,ot,oi=native_arrays(o);np_,nn,nu,nt,ni=native_arrays(n)
    old_shell={i//3 for i in back_triangles(op,oi.ravel())}
    new_shell={i//3 for i in back_triangles(np_,ni.ravel())}
    ck(len(old_shell)==len(new_shell)==864,"native shell survives export")
    # Godot may reorder the indexed triangles after UV splits. Match by the
    # actual oriented corners (cyclic rotation allowed, reversed winding not)
    # rather than trusting identical array order. Import compression is lossy.
    old_tri=op[oi];new_tri=np_[ni];centroids=new_tri.mean(1)
    unused=set(range(len(ni)));max_p=max_n=max_uv=max_tan=0.
    for k,tri in enumerate(old_tri):
        matches=[]
        for j in np.flatnonzero(np.max(np.abs(centroids-tri.mean(0)),axis=1)<3e-5):
            j=int(j)
            if j not in unused or (k in old_shell)!=(j in new_shell):continue
            for shift in range(3):
                indices=np.roll(ni[j],shift);err=float(np.abs(tri-np_[indices]).max())
                if err<3e-5:matches.append((err,j,indices))
        assert len(matches)==1,("ambiguous/missing original triangle",k,len(matches))
        err,j,indices=matches[0];unused.remove(j);max_p=max(max_p,err)
        max_n=max(max_n,float(np.abs(on[oi[k]]-nn[indices]).max()))
        if k not in old_shell:
            max_uv=max(max_uv,float(np.abs(ou[oi[k]]-nu[indices]).max()))
            max_tan=max(max_tan,float(np.abs(ot[oi[k]]-nt[indices]).max()))
    ck(not unused and max_p<3e-5,"all native oriented triangles preserved within compression tolerance")
    ck(max_n<.0005,"all native corner normals within compression tolerance")
    ck(max_uv<.00015 and max_tan<.0005,"untouched native walnut UV and tangents within compression tolerance")
    ck(np.isfinite(nt).all(),"all rebuilt native tangents finite")
    d={"POSITION":np_,"TEXCOORD_0":nu}
    r=report(d,ni[sorted(new_shell)].ravel())
    ck(r[:2]==(0,0) and r[2]>.5 and r[3]<1.4,"native metric and no UV collapse persist")
    print("Source back charts:",base,"->",finish)
    print("Native back charts:",r)
    print("Native vertex-position/normal/unselected UV/tangent max component differences:",max_p,max_n,max_uv,max_tan)
    print(f"[BENTWOOD-EXPORT] {checks}/{checks} independent checks")
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("before","after"):p.add_argument(k,type=Path)
    a=p.parse_args();check(a.before,a.after)
