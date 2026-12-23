"""Measure independent native rest/gust snapshots of the existing Villa garden tree."""
import argparse
import hashlib
import json
import struct
from pathlib import Path
import numpy as np

class Tree:
    def __init__(self,path):
        raw=path.read_bytes()
        if raw[:4]!=b"glTF" or struct.unpack_from("<I",raw,8)[0]!=len(raw):raise ValueError("not a full GLB")
        n=struct.unpack_from("<I",raw,12)[0];self.doc=json.loads(raw[20:20+n]);self.buf=raw[28+n:]
        self.parts={self.doc["materials"][p["material"]]["name"]:p for mesh in self.doc["meshes"] for p in mesh["primitives"]}
    def arr(self,i):
        a=self.doc["accessors"][i];v=self.doc["bufferViews"][a["bufferView"]]
        dt=np.dtype({5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}[a["componentType"]]);k={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        return np.ndarray((a["count"],k),dt,self.buf,a.get("byteOffset",0)+v.get("byteOffset",0),(v.get("byteStride",k*dt.itemsize),dt.itemsize)).copy()
    def attr(self,mat,a):return self.arr(self.parts[mat]["attributes"][a]).astype(float)
    def icons(self):
        result=[]
        for im in self.doc["images"]:
            v=self.doc["bufferViews"][im["bufferView"]];off=v.get("byteOffset",0)
            result.append(hashlib.sha256(self.buf[off:off+v["byteLength"]]).hexdigest())
        return result

def verify(folder,baseline):
    checks=0
    def ck(ok,msg):
        nonlocal checks
        checks+=1
        if not ok:raise AssertionError(msg)
    rest=Tree(folder/"rest.glb")
    if baseline:
        ck(baseline.read_bytes()==(folder/"rest.glb").read_bytes(),"undisturbed real rest is byte-identical to previous stage")
    leaves={"VL_VeinedLeaf":130,"VL_VeinedLeafLight":66}
    fixed={"VL_CeramicDark","VL_Soil","VL_Walnut"}
    ck(set(rest.parts)==fixed|set(leaves) and len(rest.icons())==8,"original five surfaces / eight images")
    ck(sum(rest.arr(p["indices"]).size//3 for p in rest.parts.values())==6540,"entire real tree triangle budget")
    ck(all(np.allclose(n["scale"],[1.55]*3,atol=.000001) for n in rest.doc["nodes"] if "mesh" in n),"real shared uniform scale")
    poses={m:[] for m in leaves}
    for name in ("gust-a","gust-b"):
        current=Tree(folder/(name+".glb"));ck(set(current.parts)==set(rest.parts),"same five surfaces")
        ck(rest.doc["nodes"]==current.doc["nodes"] and rest.doc["materials"]==current.doc["materials"],"all transforms and production materials unchanged")
        ck(rest.icons()==current.icons(),"original eight embedded image payloads unchanged")
        for m in rest.parts:
            ck(rest.parts[m]["attributes"].keys()==current.parts[m]["attributes"].keys(),m+" original attributes")
            indices=rest.arr(rest.parts[m]["indices"]).reshape(-1,3)
            ck(np.array_equal(indices,current.arr(current.parts[m]["indices"]).reshape(-1,3)),m+" same topology")
            if m in fixed:
                for attr in rest.parts[m]["attributes"]:
                    ck(np.array_equal(rest.attr(m,attr),current.attr(m,attr)),m+" truly static "+attr)
                continue
            uv=rest.attr(m,"TEXCOORD_0");p=rest.attr(m,"POSITION");q=current.attr(m,"POSITION")
            ck(np.array_equal(uv,current.attr(m,"TEXCOORD_0")),m+" same vein coordinates")
            # Infer leaf membership from actual indexed triangle edges (no assumed vertex order).
            uf=list(range(len(uv)))
            def find(i):
                while i!=uf[i]:
                    uf[i]=uf[uf[i]];i=uf[i]
                return i
            for a,b,c in indices:
                r=find(a);uf[find(b)]=r;uf[find(c)]=r
            groups={}
            for i in range(len(uv)):groups.setdefault(find(i),[]).append(i)
            ck(len(groups)==leaves[m] and all(len(g)==25 for g in groups.values()),m+" exact independent source blades")
            base_idx=[];tip_idx=[]
            for g in groups.values():
                g=np.array(g);bottom=g[uv[g,1]>.999];top=g[uv[g,1]<.001]
                if len(bottom)!=2 or len(top)!=2 or not np.array_equal(p[bottom[0]],p[bottom[1]]) or not np.array_equal(p[top[0]],p[top[1]]):raise AssertionError("ambiguous roots/tips")
                base_idx.extend(bottom);tip_idx.append(top[0])
            axis=p[tip_idx]-p[np.array(base_idx)[::2]]
            ck((axis[:,1]>0).all() and np.linalg.norm(axis,axis=1).min()>.179 and np.linalg.norm(axis,axis=1).max()<.221,"real blade base identified at lower petiole")
            ck(np.array_equal(p[base_idx],q[base_idx]),"all 2 × roots pinned")
            ds=(q[tip_idx]-p[tip_idx])*1.55
            poses[m].append(ds)
            delta=np.linalg.norm(ds,axis=1)
            ck(.008<delta.mean()<.025 and .018<delta.max()<.034,"measured mean and peak placed-tip movement")
            ck(np.max(np.linalg.norm(p-q,axis=1))*1.55<.034,"entire mesh displacement bounded, including rims")
            ns=current.attr(m,"NORMAL");t=current.attr(m,"TANGENT")
            ck(np.isfinite(ns).all() and np.isfinite(t).all() and np.isfinite(q).all() and np.max(abs(np.linalg.norm(ns,axis=1)-1))<.0001 and np.max(abs(np.linalg.norm(t[:,:3],axis=1)-1))<.0001,"normalized finite light frames")
            ck(np.max(abs((ns*t[:,:3]).sum(1)))<.04 and np.array_equal(np.sign(rest.attr(m,"TANGENT")[:,3]),np.sign(t[:,3])),"tangent/normal near orthogonality and handedness")
            edges=indices[:,[0,1,1,2,2,0]].reshape(-1,2)
            length=lambda v:np.linalg.norm(v[edges[:,0]]-v[edges[:,1]],axis=1)
            strain=np.max(np.abs(length(q)/length(p)-1))
            ck(strain<.05,"actual worst relative edge strain below 5%, not a uniform translation")
            print(f"{name} {m}: {leaves[m]} tips, avg={delta.mean()*1000:.3f} mm, max={delta.max()*1000:.3f} mm, worst |edge strain|={strain*100:.3f}%")
    for m,(a,b) in poses.items():
        ck((a*b).sum(1).mean()<-.00008 and np.linalg.norm(a-b,axis=1).mean()>.023,"two independently sampled poses actually reverse")
    print(f"[CANOPY-GLB] checks={checks} failed=0")
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("folder",type=Path);p.add_argument("--baseline",type=Path)
    a=p.parse_args();verify(a.folder,a.baseline)
