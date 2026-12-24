"""Independent actual plant mesh, texture and transform comparison."""
from pathlib import Path
import argparse,json
import numpy as np
from check_portrait_orbit_export import glb,worlds,read_array,transform
def stripped(d):
    d=json.loads(json.dumps(d))
    for image in d.get("images",[]):image.pop("name",None)
    return d
def check(before,after):
    count=0
    def ck(ok,label):
        nonlocal count
        assert ok,label
        count+=1
    old=[glb(before/(k+".glb")) for k in ("near","half","far")]
    new=[glb(after/(k+".glb")) for k in ("near","half","far")]
    ck(all(stripped(d)==stripped(old[0][0]) and b==old[0][1] for d,b in old),"original distant plant kept same local gust")
    ck(stripped(old[0][0])==stripped(new[0][0]) and old[0][1]==new[0][1],"near exact asset geometry, materials, pixels and transforms preserved; only generated image labels may differ")
    dn,bn=new[0];dm,bm=new[1];df,bf=new[2]
    ck(bn==bm==bf,"same native meshes and original PBR image bytes at all distances")
    canonical=stripped(df)
    for value in [dn,dm]:
        d=stripped(value);d["nodes"]=canonical["nodes"]
        ck(d==canonical,"only native placed draw node transforms vary")
    w=[worlds(d) for d,_ in new]
    changed=[];max_move=0.;mid_move=0.;max_angle_error=0.
    for i,node in enumerate(df["nodes"]):
        if "mesh" not in node:continue
        a,b,c=(m[i] for m in w)
        if np.allclose(a,c,atol=1e-7):continue
        changed.append(i)
        # Node rotations on foliage; no other visual geometry is edited.
        def angle(a,c):
            da=np.linalg.norm(a[:3,:3],axis=0);dc=np.linalg.norm(c[:3,:3],axis=0)
            r=(a[:3,:3]/da)@(c[:3,:3]/dc).T
            return np.arccos(np.clip((np.trace(r)-1)/2,-1,1))
        near_ang=angle(a,c);half_ang=angle(b,c)
        max_angle_error=max(max_angle_error,abs(half_ang-near_ang*.5))
        p=df["meshes"][node["mesh"]]["primitives"][0]
        pos=read_array(df,bf,p["attributes"]["POSITION"])
        aa,bb,cc=(transform(pos,m) for m in [a,b,c])
        max_move=max(max_move,float(np.linalg.norm(aa-cc,axis=1).max()))
        mid_move=max(mid_move,float(np.linalg.norm(bb-cc,axis=1).max()))
    ck(len(changed)==13,"all and only the thirteen actual broadleaf render pieces move")
    ck(max_angle_error<.0001,"all emitted leaf transforms go to half their original rotation at midpoint")
    ck(max_move>.001 and max_move<.025 and abs(mid_move/max_move-.5)<.02,"real geometry displacement shrinks smoothly to original")
    a=json.loads((before/"plants.json").read_text());b=json.loads((after/"plants.json").read_text())
    ck(a.keys()==b.keys() and sum(x["leaves"] for x in b.values())==56,"five actual factory plant families and 56 leaves")
    for name in a:
        ck(abs(a[name]["peak_rad"]-b[name]["peak_rad"])<.000001 and a[name]["half_error_rad"]>.005 and b[name]["half_error_rad"]<.000002,name+" exact near behavior; far fade independently measured")
    print(f"Native broadleaf leaves: {len(changed)}, near peak {max_move*1000:.3f} mm, halfway peak {mid_move*1000:.3f} mm, angle error {max_angle_error:.8f} rad")
    print(f"[PLANT-WIND-DISTANCE-EXPORT] {count}/{count} checks")
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("before",type=Path);p.add_argument("after",type=Path);a=p.parse_args();check(a.before,a.after)
