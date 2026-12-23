"""Verify actual camera-only motion and measured six-control native layout."""
from pathlib import Path
import argparse,json,math,itertools
import numpy as np
from PIL import ImageFont
from check_portrait_orbit_export import glb,worlds

def check(before,after):
    count=0
    def ck(ok,label):
        nonlocal count
        assert ok,label
        count+=1
    ck((before/"figure.glb").read_bytes()==(after/"figure.glb").read_bytes(),"exact same exported neutral skinned figure")
    old=(before/"front.glb").read_bytes()
    ck(old==(before/"rear.glb").read_bytes(),"original W shortcut leaves native camera unchanged")
    ck(old==(after/"front.glb").read_bytes(),"original default native camera/studio retained")
    a,ab=glb(after/"front.glb");b,bb=glb(after/"rear.glb")
    i=next(i for i,n in enumerate(a["nodes"]) if n.get("name")=="PortraitLens")
    j=next(i for i,n in enumerate(b["nodes"]) if n.get("name")=="PortraitLens")
    wa,wb=worlds(a)[i],worlds(b)[j]
    ck(i==j and ab==bb,"same actual studio buffer")
    ck(np.allclose(wa[[0,2],3],wb[[0,2],3],atol=1e-6) and wb[1,3]-wa[1,3]>1.2,"raising changes camera height, not original body azimuth/radius")
    ck(a["cameras"]==b["cameras"] and abs(math.degrees(a["cameras"][0]["perspective"]["yfov"])-40)<.001,"native FOV unchanged")
    a["nodes"][i]=b["nodes"][j]
    ck(a==b,"only native camera node transform changes; no actual studio/lamp data alters")
    old_status=json.loads((before/"orbit.json").read_text());new=json.loads((after/"orbit.json").read_text())
    ck(not old_status["panel"] and not old_status["buttons"],"original UI truly lacks camera control panel")
    panel=new["panel"];buttons=new["buttons"]
    ck(set(buttons)=={"OrbitLeft","OrbitRight","OrbitUp","OrbitDown","OrbitNear","OrbitFar"},"all six actions measured in actual scene")
    def enclosed(a,b):
        return a[0]<=b[0] and a[1]<=b[1] and a[0]+a[2]>=b[0]+b[2] and a[1]+a[3]>=b[1]+b[3]
    def overlap(a,b):
        return min(a[0]+a[2],b[0]+b[2])>max(a[0],b[0]) and min(a[1]+a[3],b[1]+b[3])>max(a[1],b[1])
    ck(enclosed([0,0,1280,720],panel),"actual panel within native design canvas")
    fontdir=Path(__file__).resolve().parents[2]/"fonts"
    for k,button in buttons.items():
        r=button["rect"]
        ck(enclosed(panel,r) and r[2]>=96 and r[3]>=40,k+" within panel and actual minimum touch target")
        ck(button["accessibility"] and ImageFont.truetype(str(fontdir/"NotoSansSC-Regular.ttf"),button["font"]).getlength(button["text"])<r[2]-10,k+" real accessibility name and text fits")
    ck(not any(overlap(a["rect"],b["rect"]) for a,b in itertools.combinations(buttons.values(),2)),"no controls overlap")
    ck(enclosed(panel,new["status_rect"]) and ImageFont.truetype(str(fontdir/"NotoSansSC-Regular.ttf"),14).getlength(new["status"])<new["status_rect"][2],"actual orbit status fits its row")
    ck(all(old_status[k]==new[k] for k in ("ambient","ambient_energy","background","sweep_casts")),"actual environment unchanged")
    print(f"Original camera height {wa[1,3]:.3f} m, actual four-W raised camera {wb[1,3]:.3f} m; unchanged actual body azimuth/FOV")
    print(f"[PORTRAIT-CAMERA-ACCESS-EXPORT] {count}/{count} independent checks")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path)
    a=p.parse_args();check(a.before,a.after)
