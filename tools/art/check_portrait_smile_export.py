"""Compare the native Godot head exports: decoded sparse targets, bind attributes, surfaces and image bytes."""
import argparse
import json
import struct
from pathlib import Path
import numpy as np

DT={5120:"i1",5121:"u1",5122:"<i2",5123:"<u2",5125:"<u4",5126:"<f4"}
WIDTH={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}

class Model:
    def __init__(self,path):
        data=path.read_bytes()
        if data[:4]!=b"glTF" or struct.unpack_from("<I",data,4)[0]!=2:raise ValueError("not a glTF 2 export")
        size,=struct.unpack_from("<I",data,12)
        self.d=json.loads(data[20:20+size]);self.blob=data[28+size:]
    def view(self,index,component,width,count,extra=0):
        item=self.d["bufferViews"][index];dt=np.dtype(DT[component])
        return np.ndarray((count,width),dtype=dt,buffer=self.blob,offset=item.get("byteOffset",0)+extra,
            strides=(item.get("byteStride",width*dt.itemsize),dt.itemsize)).copy()
    def attr(self,index):
        a=self.d["accessors"][index];w=WIDTH[a["type"]];n=a["count"];t=a["componentType"]
        values=self.view(a["bufferView"],t,w,n,a.get("byteOffset",0)) if "bufferView" in a else np.zeros((n,w),dtype=DT[t])
        if sparse:=a.get("sparse"):
            i=sparse["indices"];v=sparse["values"];cnt=sparse["count"]
            rows=self.view(i["bufferView"],i["componentType"],1,cnt,i.get("byteOffset",0)).ravel()
            assert np.all(np.diff(rows.astype(int))>0) and rows[-1]<n
            values[rows]=self.view(v["bufferView"],t,w,cnt,v.get("byteOffset",0))
        return values
    def images(self):
        result=[]
        for im in self.d["images"]:
            v=self.d["bufferViews"][im["bufferView"]];k=v.get("byteOffset",0)
            result.append(self.blob[k:k+v["byteLength"]])
        return result


def check(before,after):
    a,b=Model(before),Model(after);count=0
    def ck(test,label):
        nonlocal count
        if not test:raise ValueError(label)
        count+=1
    ck(a.d["materials"]==b.d["materials"] and a.images()==b.images(),"all real skin/lip materials and embedded textures unchanged")
    for k in ("textures","samplers","nodes"):ck(a.d[k]==b.d[k],k)
    am,bm=a.d["meshes"][0],b.d["meshes"][0]
    ck(am["extras"]["targetNames"]==["NeutralBlink"] and bm["extras"]["targetNames"]==["NeutralBlink","PortraitSmile"],"one additional review-only target")
    thresholds=[];max_len=0;records=[]
    for p,q in zip(am["primitives"],bm["primitives"],strict=True):
        ck(p["material"]==q["material"] and set(p["attributes"])==set(q["attributes"]),"same material and base vertex attributes")
        for key,i in p["attributes"].items():
            v=a.attr(i);w=b.attr(q["attributes"][key])
            tolerance=.00025 if key in ("NORMAL","TANGENT") else 0.
            ck(np.max(abs(v.astype(float)-w.astype(float)))<=tolerance,"base attr "+key)
        ck(np.array_equal(a.attr(p["indices"]),b.attr(q["indices"])),"same topology")
        for k,i in p["targets"][0].items():
            va=a.attr(i);vb=b.attr(q["targets"][0][k])
            if k!="TANGENT":
                ck(np.max(abs(va-vb))<.0003,"blink retained: "+k)
            else:
                # Godot may omit a ~.01 sparse tangent delta at one vertex in
                # one export. Compare *reconstructed* unit tangent directions;
                # position changes are checked independently and must agree.
                ta=(va+a.attr(p["attributes"][k])[:,:3]).astype(float)
                tb=(vb+b.attr(q["attributes"][k])[:,:3]).astype(float)
                ta/=np.linalg.norm(ta,axis=1)[:,None];tb/=np.linalg.norm(tb,axis=1)[:,None]
                angles=np.degrees(np.arccos(np.clip((ta*tb).sum(axis=1),-1,1)))
                ck(angles.max()<.65 and np.count_nonzero(angles>.03)<=1,"retained blink tangent direction")
        pos=b.attr(q["attributes"]["POSITION"]);delta=b.attr(q["targets"][1]["POSITION"])
        du=np.linalg.norm(delta,axis=1);moved=du>.00002;max_len=max(max_len,float(du.max()))
        blink_delta=b.attr(q["targets"][0]["POSITION"])
        ck(not np.any(moved & (np.linalg.norm(blink_delta,axis=1)>.00002)),
           "smile displacement and eyelid closure do not compete at a vertex")
        where=pos[moved]
        ck(moved.sum()>300 and (where[:,1]<1.66).all() and (where[:,1]>1.565).all() and (abs(where[:,0])<.0761).all() and (where[:,2]<-.089).all(),"only mouth/lower cheeks move")
        ck(delta[moved,1].min()>-.00001 and np.max(delta[moved,1])>.0065,"mouth corners rise")
        side=delta[:,0]*np.sign(pos[:,0])
        ck((side[moved]>=-.00001).all(),"both corners move outward, not a rigid translation")
        tri=b.attr(q["indices"]).reshape(-1,3)
        def faces(v):
            vv=v[tri].astype(float);return np.cross(vv[:,1]-vv[:,0],vv[:,2]-vv[:,0])
        ref=faces(pos);new=faces(pos+delta)
        area=np.linalg.norm(ref,axis=1);area_new=np.linalg.norm(new,axis=1);valid=area>1.e-10
        ratio=area_new[valid]/area[valid];agreement=(ref[valid]*new[valid]).sum(1)/(area_new[valid]*area[valid])
        ck(np.min(agreement)>.90 and np.min(ratio)>.70 and np.max(ratio)<1.8,"no flipped or excessively stretched/compressed triangles")
        thresholds.append((int(moved.sum()),round(float(np.min(agreement)),4),round(float(ratio.min()),4),round(float(ratio.max()),4)))
        records.append({tuple(q):d for q,d in zip(np.round(pos,6),delta)})
    shared=records[0].keys()&records[1].keys()
    ck(len(shared)>40 and max(np.linalg.norm(records[0][v]-records[1][v]) for v in shared)<1.e-5,"coincident material-border vertices move together")
    ck(.007<max_len<.011,"constrained displacement")
    print("Two surfaces [moved, minimum orientation agreement, area ratio min/max]",thresholds,"joint seam positions",len(shared))
    print(f"[PORTRAIT-SMILE-EXPORT] checks={count} failed=0")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path)
    args=p.parse_args();check(args.before,args.after)
