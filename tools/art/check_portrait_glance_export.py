"""Check Godot's native centered, two sideways and restored facial surfaces."""
import argparse
import hashlib
import json
import struct
from pathlib import Path
import numpy as np

class Face:
    def __init__(self,path):
        raw=path.read_bytes();assert raw[:4]==b"glTF"
        n=struct.unpack_from("<I",raw,12)[0];self.data=json.loads(raw[20:20+n]);self.buf=raw[28+n:]
        self.parts={self.data["materials"][p["material"]]["name"]:p for m in self.data["meshes"] for p in m["primitives"]}
    def arr(self,i):
        a=self.data["accessors"][i];v=self.data["bufferViews"][a["bufferView"]]
        dt=np.dtype({5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}[a["componentType"]])
        k={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        return np.ndarray((a["count"],k),dt,self.buf,a.get("byteOffset",0)+v.get("byteOffset",0),(v.get("byteStride",k*dt.itemsize),dt.itemsize)).copy()
    def v(self,name,attr):return self.arr(self.parts[name]["attributes"][attr]).astype(float)
    def pics(self):
        def one(im):
            view=self.data["bufferViews"][im["bufferView"]];off=view.get("byteOffset",0)
            return hashlib.sha256(self.buf[off:off+view["byteLength"]]).hexdigest()
        return [one(im) for im in self.data["images"]]

def check(folder):
    refs=Face(folder/"center.glb");restored=Face(folder/"center-return.glb");count=0
    def ck(ok,label):
        nonlocal count
        count+=1
        if not ok:raise AssertionError(label)
    names={"Skin_PBR","Lip","Eyebrow","Eye_Sclera","Eye_Iris","Eye_Pupil"}
    eye=("Eye_Sclera","Eye_Iris","Eye_Pupil")
    ck(refs.parts.keys()==names and len(refs.pics())==6,"actual six textured face surfaces")
    ck((folder/"center.glb").read_bytes()==(folder/"center-return.glb").read_bytes(),"restored face exactly matches the original actual GLB")
    skin_weights=np.array(json.loads((folder/"eye-weighted-skin.json").read_bytes()))
    base_pos=refs.v("Skin_PBR","POSITION")
    # Assign by real exported coordinates, not by a presumed common ordering.
    nearest=np.linalg.norm(base_pos[:,None,:]-skin_weights[None,:,:3],axis=2)
    eye_skin=nearest.min(1)<.0000007
    ck(len(skin_weights)==98 and eye_skin.sum()==98 and nearest.min(0).max()<.0000007 and 0<skin_weights[:,3].min()<=skin_weights[:,3].max()<.11,"native ledger matches 98 eye-influenced skin vertices and their original small weights")
    offsets=[]
    for side in ("side-a","side-b"):
        other=Face(folder/(side+".glb"))
        ck(other.parts.keys()==names and refs.pics()==other.pics(),"all original six surface/texture sets")
        ck(refs.data["materials"]==other.data["materials"] and refs.data["nodes"]==other.data["nodes"],"material values and native module transforms not changed")
        for mat in names:
            a,b=refs.parts[mat],other.parts[mat]
            ck(np.array_equal(refs.arr(a["indices"]),other.arr(b["indices"])),"same triangles "+mat)
            ck(np.array_equal(refs.v(mat,"TEXCOORD_0"),other.v(mat,"TEXCOORD_0")),"same original UV "+mat)
            if mat=="Skin_PBR":
                delta=np.linalg.norm(refs.v(mat,"POSITION")-other.v(mat,"POSITION"),axis=1)
                ck(np.array_equal(delta>.000001,eye_skin) and delta.max()<.00055,"only the original eye-influenced skin shifts; under 0.55 mm")
                for attr in ("NORMAL","TANGENT"):
                    ck(np.array_equal(refs.v(mat,attr)[~eye_skin],other.v(mat,attr)[~eye_skin]),"unweighted skin frames stable "+attr)
                print(f"{side}: originally eye-weighted skin = {eye_skin.sum()}/{len(eye_skin)} vertices, peak {delta.max()*1000:.3f} mm")
            elif mat not in eye:
                for attr in a["attributes"]:
                    ck(np.array_equal(refs.v(mat,attr),other.v(mat,attr)),mat+" not moved or relit: "+attr)
        rots=[];angles=[];shifts=[];max_radial=0.0
        for sign in [-1,1]:
            sphere=refs.v("Eye_Sclera","POSITION");sphere=sphere[sphere[:,0]*sign>0];pivot=(sphere.min(0)+sphere.max(0))/2
            before=[];after=[];norms=[];after_norms=[]
            for mat in eye:
                ref=refs.v(mat,"POSITION");mask=ref[:,0]*sign>0
                p=ref[mask];q=other.v(mat,"POSITION")[mask];before.append(p-pivot);after.append(q-pivot)
                norms.append(refs.v(mat,"NORMAL")[mask]);after_norms.append(other.v(mat,"NORMAL")[mask])
                if mat=="Eye_Pupil":shifts.append((q-p).mean(0)*1000)
                max_radial=max(max_radial,np.max(abs(np.linalg.norm(q-pivot,axis=1)-np.linalg.norm(p-pivot,axis=1))))
            p=np.concatenate(before);q=np.concatenate(after);u,_,vt=np.linalg.svd(p.T@q);r=u@vt
            normal_delta=np.max(np.linalg.norm(np.concatenate(norms)@r-np.concatenate(after_norms),axis=1))
            ck(np.max(np.linalg.norm(p@r-q,axis=1))<.000002 and np.linalg.det(r)>.99999,"all three eye surfaces are one rigid centered rotation")
            ck(normal_delta<.0003,"actual normals turn with the eye surface")
            rots.append(r);angles.append(np.degrees(np.arccos(np.clip((np.trace(r)-1)/2,-1,1))))
        ck(max_radial<.000001,"eye-centred radius of every vertex stable")
        ck(np.max(abs(rots[0]-rots[1]))<.00003 and all(15.95<a<16.15 for a in angles),"matching bounded left/right rotations")
        ck(np.linalg.norm(shifts[0]-shifts[1])<.04,"pupils move naturally together")
        avg=np.array(shifts).mean(0);offsets.append(avg)
        ck(2.9<abs(avg[0])<4.4 and abs(avg[1])<.55,"readable, limited sideways pupil shift")
        print(f"{side}: both-eye rigid angle {angles[0]:.3f}° / {angles[1]:.3f}°; mean pupil offset [{avg[0]:.3f}, {avg[1]:.3f}, {avg[2]:.3f}] mm; max radial drift {max_radial*1000:.5f} mm")
    ck(offsets[0][0]*offsets[1][0]<0 and abs(abs(offsets[0][0])-abs(offsets[1][0]))<.04,"symmetric opposite gestures, not one repeated image")
    print(f"[GLANCE-GLB] checks={count} failed=0")
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("folder",type=Path);check(p.parse_args().folder)
