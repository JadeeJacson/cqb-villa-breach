"""Check known native curtain exports, actual half fade, exact close pose."""
import argparse,json
from pathlib import Path
import numpy as np
from check_villa_gallery_export import inspect

def check(before,after):
    count=0
    def ck(ok,label):
        nonlocal count
        assert ok,label
        count+=1
    original=[before/(x+".glb") for x in ("near","half","far")]
    current=[after/(x+".glb") for x in ("near","half","far")]
    close=original[0].read_bytes()
    ck(all(p.read_bytes()==close for p in original),"baseline same animated geometry at three distances")
    ck(current[0].read_bytes()==close,"new nearby native pose entirely byte-identical")
    old=json.loads((before/"weights.json").read_text());new=json.loads((after/"weights.json").read_text())
    ck(old["near"]==new["near"] and np.allclose(new["half"],np.array(new["near"])*.5,atol=1e-6),"actual Godot shape weights half at intermediate distance")
    ck(not old["stock"] and new["stock"] and new["far"]==[0,0],"after four distant curtains use original draw mesh")
    ck(old["source_shadow"] and new["source_shadow"] and old["source_lods"]==new["source_lods"]==4,"real source has optimized shadow mesh and four imported LOD levels")
    docs=[inspect(p) for p in current];near,mid,far=[d[0]["VL_Curtain"] for d in docs]
    ck(all(d[0].keys()==docs[0][0].keys() for d in docs) and len(docs[0][0])==3,"same 3 visible native prop pieces")
    ck(all(d[1:]==docs[0][1:] for d in docs),"all actual texture payloads and samplers unchanged")
    for k in ("VL_BlackMetal","VL_Brass"):
        ck(all(d[0][k]==docs[0][0][k] for d in docs),k+" unchanged at every distance")
    ck(all(q[0][0]==near[0][0] and q[0][2:]==near[0][2:] and q[1]==near[1] for q in (mid,far)),"same fabric indices, transform, material and triangle count")
    ck(all(dict(q[0][1])["TEXCOORD_0"]==dict(near[0][1])["TEXCOORD_0"] for q in (mid,far)),"all actual fabric UV bytes unchanged")
    positions=[np.frombuffer(dict(q[0][1])["POSITION"],"<f4").reshape(-1,3) for q in (near,mid,far)]
    a,b,c=positions
    ck(len(a)==len(b)==len(c)==old["vertices"]==new["vertices"]==1425,"all source cloth vertices present")
    delta=a-c;half=b-c
    peak=float(np.linalg.norm(delta,axis=1).max());middle=float(np.linalg.norm(half,axis=1).max())
    error=float(np.linalg.norm(half-.5*delta,axis=1).max())
    ck(.015<peak<.035 and error<1e-6 and abs(middle-peak*.5)<1e-6,"actual native vertex displacement fades to one half")
    top=c[:,1]>c[:,1].max()-.005
    ck(top.any() and np.array_equal(a[top],c[top]) and np.array_equal(b[top],c[top]),"sewn top edge exact at all distances")
    for q in (near,mid,far):
        normals=np.frombuffer(dict(q[0][1])["NORMAL"],"<f4").reshape(-1,3)
        ck(np.isfinite(normals).all() and np.allclose(np.linalg.norm(normals,axis=1),1,atol=.01),"native normals remain finite and unit length")
    print(f"Native near peak {peak*1000:.4f} mm, midpoint {middle*1000:.4f} mm, interpolation error {error*1000:.8f} mm; far stock zero.")
    print(f"[CURTAIN-DISTANCE-EXPORT] {count}/{count} checks; close GLB byte-identical.")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path);a=p.parse_args()
    check(a.before,a.after)
