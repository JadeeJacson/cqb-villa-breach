"""Independently trace studio-only occlusion to actual exported mesh vertices."""
import argparse
import json
from pathlib import Path
import numpy as np
from check_portrait_studio_export import glb

def local(node):
    if "matrix" in node:return np.array(node["matrix"],float).reshape(4,4).T
    x,y,z,w=node.get("rotation",[0,0,0,1])
    r=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],
                [2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],
                [2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
    mat=np.eye(4);mat[:3,:3]=r@np.diag(node.get("scale",[1,1,1]))
    mat[:3,3]=node.get("translation",[0,0,0])
    return mat

def worlds(data):
    result={}
    def visit(i,parent):
        node=data["nodes"][i]
        actual=parent@local(node)
        result[i]=actual
        for child in node.get("children",[]):visit(child,actual)
    for i in data["scenes"][data.get("scene",0)]["nodes"]:visit(i,np.eye(4))
    return result

def read_array(data,blob,i):
    a=data["accessors"][i];v=data["bufferViews"][a["bufferView"]]
    dt=np.dtype({5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}[a["componentType"]])
    n={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
    start=v.get("byteOffset",0)+a.get("byteOffset",0)
    stride=v.get("byteStride",dt.itemsize*n)
    return np.ndarray((a["count"],n),dtype=dt,buffer=blob,offset=start,strides=(stride,dt.itemsize)).copy()

def transform(pos,matrix):
    return pos@matrix[:3,:3].T+matrix[:3,3]
def studio_pair(path):
    d,b=glb(path);w=worlds(d)
    index={n["name"]:(i,n) for i,n in enumerate(d["nodes"])}
    i,n=index["PortraitBackdrop"]
    primitive,=d["meshes"][n["mesh"]]["primitives"]
    raw=read_array(d,b,primitive["attributes"]["POSITION"])
    tri=read_array(d,b,primitive["indices"]).reshape(-1,3)
    return d,b,index,w[index["PortraitLens"][0]][:3,3],transform(raw,w[i])[tri],raw,tri
def occluded(cam,points,triangles):
    # Segment parameter t=0 camera, 1 sampled character vertex. This check
    # considers the actual two-sided studio mesh, not actor self-occlusion.
    direction=points-cam;hit=np.zeros(len(points),dtype=bool)
    for p0,p1,p2 in triangles:
        edge1=p1-p0;edge2=p2-p0
        h=np.cross(direction,edge2);det=h@edge1;valid=np.abs(det)>1e-10
        inv=np.divide(1,det,where=valid,out=np.zeros_like(det))
        s=cam-p0;u=(h@s)*inv;q=np.cross(s,edge1)
        v=(direction@q)*inv;t=np.dot(edge2,q)*inv
        hit|=valid&(u>=-1e-9)&(v>=-1e-9)&(u+v<=1+1e-9)&(t>1e-6)&(t<1-1e-6)
    return int(hit.sum())

def check(before,after):
    count=0
    def ck(ok,label):
        nonlocal count
        assert ok,label
        count+=1
    old_figure,new_figure=before/"figure.glb",after/"figure.glb"
    ck(old_figure.read_bytes()==new_figure.read_bytes(),"the exact same native frozen character, every mesh and texture byte")
    d,b=glb(new_figure);w=worlds(d)
    points=np.concatenate([transform(read_array(d,b,p["attributes"]["POSITION"]),w[i]) for i,n in enumerate(d["nodes"]) if "mesh" in n for p in d["meshes"][n["mesh"]]["primitives"]])
    ck(len(points)>10000 and np.isfinite(points).all(),"substantial finite actual render vertex cloud")
    modes=[json.loads((folder/"orbit.json").read_text()) for folder in [before,after]]
    for key in ("ambient","ambient_energy","background","rays"):
        ck(modes[0][key]==modes[1][key],key+" invariant")
    ck(modes[0]["blocked"]>0 and modes[0]["blocked_states"]>0 and modes[1]["blocked"]==modes[1]["blocked_states"]==0,"native measured ray obstruction resolved")
    ck(modes[0]["sweep_casts"] and not modes[1]["sweep_casts"],"artist-only backdrop does not cast moving shadow")
    for name in ("front","rear"):
        old=studio_pair(before/(name+".glb"));new=studio_pair(after/(name+".glb"))
        od,ob,oi,oc,ot,ov,of=old
        nd,nb,ni,nc,nt,nv,nf=new
        ck(oi["PortraitLens"][1]==ni["PortraitLens"][1] and od["cameras"]==nd["cameras"],name+" identical actual camera")
        ck(od["extensions"]==nd["extensions"] and all(oi[lamp][1]==ni[lamp][1] for lamp in ("PortraitKey","PortraitFill","PortraitRim")),name+" identical actual lamp rig")
        ck(od["materials"]==nd["materials"] and np.array_equal(ov,nv) and np.array_equal(of,nf),name+" same studio surface data")
        a=occluded(oc,points,ot);z=occluded(nc,points,nt)
        ck(z==0,name+" repaired sweep is behind every exported figure vertex")
        ck(a>len(points)*.95 if name=="rear" else a==0,name+" baseline visual obstruction reproduced")
        print(f"{name}: actual exported vertex rays blocked {a:,}/{len(points):,} → {z:,}/{len(points):,}")
    print(f"[PORTRAIT-ORBIT-EXPORT] {count}/{count} independent checks")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path)
    args=p.parse_args();check(args.before,args.after)
