"""Independently inspect actual before/after Godot GLBs at both clock placements."""
import argparse
import io
import json
import struct
from pathlib import Path
import numpy as np
from PIL import Image

class Clock:
    def __init__(self,path):
        buf=path.read_bytes()
        assert buf[:4]==b"glTF" and struct.unpack_from("<I",buf,4)[0]==2
        size=struct.unpack_from("<I",buf,12)[0]
        self.data=json.loads(buf[20:20+size]);self.bin=buf[28+size:]
        self.parts={}
        def walk(i,base):
            n=self.data["nodes"][i]
            x,y,z,w=n.get("rotation",[0,0,0,1])
            r=np.array([[1-2*(y*y+z*z),2*(x*y-w*z),2*(x*z+w*y)],
                        [2*(x*y+w*z),1-2*(x*x+z*z),2*(y*z-w*x)],
                        [2*(x*z-w*y),2*(y*z+w*x),1-2*(x*x+y*y)]])
            t=np.eye(4);t[:3,:3]=r*np.array(n.get("scale",[1,1,1]));t[:3,3]=n.get("translation",[0,0,0])
            if "matrix" in n:t=np.reshape(n["matrix"],(4,4)).T
            t=base@t
            if "mesh" in n:
                p,=self.data["meshes"][n["mesh"]]["primitives"]
                v=self.array(p["attributes"]["POSITION"])
                self.parts[n["name"]]=(p,v@t[:3,:3].T+t[:3,3])
            for child in n.get("children",[]):walk(child,t)
        for root in self.data["scenes"][0]["nodes"]:walk(root,np.eye(4))
    def array(self,i):
        a=self.data["accessors"][i];b=self.data["bufferViews"][a["bufferView"]]
        dt=np.dtype({5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}[a["componentType"]])
        k={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        return np.ndarray((a["count"],k),dt,self.bin,b.get("byteOffset",0)+a.get("byteOffset",0),
                          (b.get("byteStride",k*dt.itemsize),dt.itemsize)).copy()
    def mat(self,key):return self.data["materials"][self.parts[key][0]["material"]]
    def rgb(self,key):
        idx=self.mat(key)["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        tex=self.data["textures"][idx];v=self.data["bufferViews"][self.data["images"][tex["source"]]["bufferView"]]
        o=v.get("byteOffset",0);im=Image.open(io.BytesIO(self.bin[o:o+v["byteLength"]])).convert("RGB")
        return np.array(im),self.data["samplers"][tex["sampler"]]
    def count(self):return sum(len(self.array(p["indices"]))//3 for p,v in self.parts.values())

def check(before,after,source):
    checks=0
    def ck(value,why):
        nonlocal checks
        checks+=1
        if not value:raise AssertionError(why)
    src=np.array(Image.open(source).convert("RGB"))
    for kind,num,old_count,new_count,radius in [("catalog",22,836,792,.1425),("archive",4,312,504,.1665)]:
        a,b=Clock(before/(kind+".glb")),Clock(after/(kind+".glb"))
        ck(len(a.parts)==num and len(b.parts)==7,"native drawing parts")
        ck((a.count(),b.count())==(old_count,new_count),"actual native triangles")
        dial,pos=b.parts["PrintedDial"]
        ck(len(b.array(dial["indices"]))==64*3 and abs(np.max(np.hypot(pos[:,0],pos[:,1]))-radius)<.00001,"new printable disk radius and triangles")
        uv=b.array(dial["attributes"]["TEXCOORD_0"])
        ck(np.allclose(uv[:,0],.5+pos[:,0]/(2*radius),atol=.0001) and np.allclose(uv[:,1],.5-pos[:,1]/(2*radius),atol=.0001),"upright, not mirrored or inverted")
        pixels,sampler=b.rgb("PrintedDial")
        ck(pixels.shape==(512,512,3) and np.array_equal(pixels,src),"actual native pixels exactly match original print")
        ck(sampler=={"minFilter":9987,"magFilter":9729,"wrapS":33071,"wrapT":33071},"clamped trilinear minification")
        material=b.mat("PrintedDial")
        ck(material.get("alphaMode","OPAQUE")=="OPAQUE" and not material.get("doubleSided") and "emissiveFactor" not in material,"opaque single-sided matte card")
        ck(abs(material["pbrMetallicRoughness"]["roughnessFactor"]-.87)<.001,"paper not glossy")
        prev=pos[:,2].max();gaps=[]
        for hand in ("Hour","Minute","Second","HandBoss"):
            xyz=b.parts[hand][1]
            gaps.append((xyz[:,2].min()-prev)*1000)
            ck(gaps[-1]>.28,kind+" actual native layers intersect: "+hand)
            prev=xyz[:,2].max()
        if kind=="catalog":
            keys=list(a.parts)
            former=a.parts[keys[2]][1]
            prior_rim=max(np.hypot(*a.parts[keys[0]][1][:,:2].T))
            overhang=(np.max(np.hypot(former[:,0],former[:,1]))-prior_rim)*1000
            ck(overhang>12,"before really protruded")
            new_rim=np.hypot(*b.parts["ClockBezel"][1][:,:2].T)
            ck(abs(new_rim.max()-prior_rim)<.00001,"both real meshes reach the same outer radius")
            inset=new_rim.min()*np.cos(np.pi/28)-radius*234/256
            ck(inset>.002,"minute chapter ring clears the projected wood opening")
            print(f"New minute chapter ring clears projected wood by {1000*inset:.2f} mm.")
            ck(np.array_equal(a.rgb(keys[0])[0],b.rgb("ClockBezel")[0]),"original veneer pixels preserved")
            ck(a.mat(keys[1])==b.mat("ClockCase"),"original dark backing material preserved")
            print(f"Catalogue original corner overhang: {overhang:.2f} mm.")
        else:
            for key in ["ClockRim","ClockFace"]:
                ck(a.mat(key)==b.mat(key),"existing room materials retained")
                ck(np.allclose(a.parts[key][1].min(0),b.parts[key][1].min(0),atol=.00001) and np.allclose(a.parts[key][1].max(0),b.parts[key][1].max(0),atol=.00001),"original bounds")
        print(f"{kind}: {num} -> 7 parts, {old_count} -> {new_count} triangles, min actual layer clearance {min(gaps):.3f} mm")
    print(f"[CLOCK-GLB] checks={checks} failed=0")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path);p.add_argument("source",type=Path)
    a=p.parse_args();check(a.before,a.after,a.source)
