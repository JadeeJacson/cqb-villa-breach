"""Independent comparison of actual neutral/greeting bone and skin exports."""
from pathlib import Path
import argparse,json,numpy as np
from check_greeting_export import unpack_glb

def check(before,after):
    count=0
    def ck(ok,label):
        nonlocal count
        assert ok,label
        count+=1
    a=json.loads((before/"bones.json").read_text());b=json.loads((after/"bones.json").read_text())
    for pose in ("rest","open"):
        sides=("L","R") if pose=="rest" else ("L",)
        wanted={f"finger{d}-{j}.{s}" for s in sides for d in range(2,6) for j in range(1,4)}
        ck(set(a[pose])==set(b[pose]) and len(a[pose])==164,pose+" all original bones present")
        moved=set()
        for name in a[pose]:
            o,n=a[pose][name],b[pose][name]
            op,np_=np.array(o["p"]),np.array(n["p"]);oq,nq=np.array(o["q"]),np.array(n["q"])
            angle=2*np.degrees(np.arccos(np.clip(abs(np.dot(oq/np.linalg.norm(oq),nq/np.linalg.norm(nq))),-1,1)))
            delta=np.linalg.norm(op-np_)
            if delta>1e-6 or angle>.001:moved.add(name)
            if name in wanted and "-1." in name:
                ck(delta<1e-6,name+" knuckle stays at same location")
        ck(moved==wanted,pose+" only intended 24 or 12 finger joint transforms change")
        for s in sides:
            for d in range(2,6):
                def bend(row):
                    p=[np.array(row[f"finger{d}-{j}.{s}"]["p"]) for j in range(1,4)]
                    v=p[1]-p[0];w=p[2]-p[1]
                    return float(np.degrees(np.arccos(np.clip(v@w/(np.linalg.norm(v)*np.linalg.norm(w)),-1,1))))
                old,new=bend(a[pose]),bend(b[pose])
                ck(new>18 and new<38 and new-old>9,f"{pose} {s} finger {d} more natural moderate bend")
                print(f"{pose} {s} {d}: {old:.2f} -> {new:.2f} degrees")
        o,oc=unpack_glb(before/(pose+".glb"));n,nc=unpack_glb(after/(pose+".glb"))
        ck(oc==nc and o.keys()==n.keys() and len(o)==17,pose+" same native topology, UVs, materials, all images and node transforms")
        changed={}
        for key in o:
            av,bv=np.array(o[key]),np.array(n[key])
            delta=np.linalg.norm(bv-av,axis=1)
            mask=delta>.00015
            if not mask.any():continue
            changed[key]=(av[mask],delta[mask])
        ck(set(changed)=={("Articulated_Gloves",0),("Equipment_BoneBound__Matte_Polymer",0)},pose+" only glove and its attached visual patches change")
        hand,dist=changed[("Articulated_Gloves",0)]
        patches,small=changed[("Equipment_BoneBound__Matte_Polymer",0)]
        ck(0.016<dist.max()<.04 and len(hand)>1000,pose+" measured visible soft hand motion without exaggerated movement")
        ck(small.max()<.004 and len(patches)>300,pose+" attached decorative details follow the same bones")
        ck(hand[:,1].min()>.67 and hand[:,1].max()<.94 and patches[:,1].min()>.67 and patches[:,1].max()<.94,pose+" changed skin vertices strictly within resting hand height")
        if pose=="open":
            raised=np.array(o[("Articulated_Gloves",0)])[:,1]>1.4
            ck(raised.sum()>1000 and np.max(np.linalg.norm(np.array(n[("Articulated_Gloves",0)])[raised]-np.array(o[("Articulated_Gloves",0)])[raised],axis=1))<.00008,"the original raised, open hand's actual skinned vertices are unchanged")
        print(f"{pose}: {len(hand)} glove vertices changed (max {dist.max()*100:.3f} cm), {len(patches)} attached details (max {small.max()*1000:.3f} mm)")
    print(f"[NEUTRAL-DIGIT-EXPORT] {count}/{count} independent checks")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path)
    a=p.parse_args();check(a.before,a.after)
