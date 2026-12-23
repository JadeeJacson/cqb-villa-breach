"""Check unchanged console pieces and the watertight artwork in native GLBs."""
import argparse
from collections import Counter, defaultdict
import io
import json
from pathlib import Path
import struct
import numpy as np
from PIL import Image,ImageChops,ImageStat
from check_villa_gallery_export import inspect

def read_glb(path):
    b=path.read_bytes()
    assert b[:4]==b"glTF" and struct.unpack_from("<I",b,4)[0]==2
    n=struct.unpack_from("<I",b,12)[0]
    d=json.loads(b[20:20+n]);raw=b[28+n:]
    return d,raw

def comparable(view,part):
    # Normalize texture refs to bytes plus sampler so unrelated material index
    # remapping cannot disguise changes to an otherwise identical surface.
    parts,images,textures,samplers=view
    geometry,material=parts[part]
    def resolve(value):
        if isinstance(value,list):return [resolve(x) for x in value]
        if isinstance(value,dict):
            if "index" in value and isinstance(value["index"],int):
                t=textures[value["index"]]
                return {"image":images[t["source"]],"sampler":samplers[t["sampler"]],
                        **{k:resolve(v) for k,v in value.items() if k!="index"}}
            return {k:resolve(v) for k,v in value.items()}
        return value
    return geometry,resolve(material)

def check(before,after,src):
    total=0
    def ck(label,ok):
        nonlocal total
        assert ok,label
        total+=1
    for room in ("entry_console","gallery_console","upper_console"):
        old=inspect(before/(room+".glb"));new=inspect(after/(room+".glb"))
        ck(room+" exact original nine mesh identities",len(old[0])==9 and old[0].keys()==new[0].keys())
        for part in old[0]:
            if room=="gallery_console" and part=="VL_Ceramic":continue
            ck(room+" "+part+" all attributes/material/transform unchanged",comparable(old,part)==comparable(new,part))
        if room=="gallery_console":
            b,n=old[0]["VL_Ceramic"],new[0]["VL_Ceramic"]
            ck("unchanged original vessel transform",b[0][2]==n[0][2])
            ck("one surface within triangle budget",b[0][-1]==444 and 1800<=n[0][-1]<=2200)
            data,raw=read_glb(after/(room+".glb"))
            node=next(x for x in data["nodes"] if x.get("name")=="sideboard__VL_Ceramic")
            prim,=data["meshes"][node["mesh"]]["primitives"]
            def arr(i):
                a=data["accessors"][i];view=data["bufferViews"][a["bufferView"]]
                dtype={5123:"<u2",5125:"<u4",5126:"<f4"}[a["componentType"]]
                width={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
                offset=a.get("byteOffset",0)+view.get("byteOffset",0)
                stride=view.get("byteStride",np.dtype(dtype).itemsize*width)
                return np.ndarray((a["count"],width),dtype=dtype,buffer=raw,offset=offset,strides=(stride,np.dtype(dtype).itemsize)).copy()
            xyz=arr(prim["attributes"]["POSITION"])
            normals=arr(prim["attributes"]["NORMAL"])
            uv=arr(prim["attributes"]["TEXCOORD_0"])
            faces=arr(prim["indices"]).reshape(-1,3)
            lo,hi=xyz.min(0),xyz.max(0);size=hi-lo
            ck("tabletop envelope fits the old 34.4cm dish footprint",.28<size[0]<.344 and .22<size[2]<.344 and .06<size[1]<.098)
            ck("ceramic foot sits on stone",abs(float(lo[1])+.003)<1e-5 and abs(float(lo[1])+node["translation"][1]-1.057)<1e-5)
            ck("exported finite arrays and normalized normals",np.isfinite(xyz).all() and np.isfinite(uv).all() and np.isfinite(normals).all() and np.allclose(np.linalg.norm(normals,axis=1),1,atol=2e-4))
            ck("complete UV coverage within unit chart",np.allclose(uv.min(0),0,atol=1e-5) and np.allclose(uv.max(0),1,atol=1e-5))
            face_xyz=xyz[faces]
            cr=np.cross(face_xyz[:,1]-face_xyz[:,0],face_xyz[:,2]-face_xyz[:,0])
            ck("no degenerate triangles",np.linalg.norm(cr,axis=1).min()>1e-8)
            ck("all glTF triangle winding follows the outward normals",np.min(np.sum(cr*normals[faces].mean(1),axis=1))>0)
            # Weld coincident position copies at the poles and longitudinal UV
            # seam. Every undirected edge must have exactly two opposing uses.
            _,weld=np.unique(np.round(xyz.astype(float),6),axis=0,return_inverse=True)
            directed=Counter((int(a),int(b)) for f in weld[faces] for a,b in zip(f,np.roll(f,-1)))
            closed=all(a!=b and num==1 and directed[b,a]==1 for (a,b),num in directed.items())
            ck("all welded edges have exactly one opposing use",closed)
            used=set(weld[faces].flat)
            ck("closed shell genus zero",len(used)-len(directed)//2+len(faces)==2)
            # For each non-pole seam pair, both normals agree and U wraps by 1.
            seam=defaultdict(list)
            for i,key in enumerate(weld):
                if uv[i,0]<1e-5 or uv[i,0]>.99999:seam[(int(key),round(float(uv[i,1]),5))].append(i)
            pairs=[ids for ids in seam.values() if len(ids)==2]
            ck("15 seam pairs with continuous normal",len(pairs)>=15 and all(np.linalg.norm(normals[i]-normals[j])<1e-4 for i,j in pairs))
            mat=n[1];pbr=mat["pbrMetallicRoughness"]
            ck("opaque dielectric with backface culling",pbr["metallicFactor"]==0 and not mat.get("doubleSided",False) and mat.get("alphaMode","OPAQUE")=="OPAQUE")
            for field,stem,channel in [("baseColorTexture","tide_color.png",None),("metallicRoughnessTexture","tide_roughness.png","G")]:
                _,images,tex,samp=new
                t=tex[pbr[field]["index"]]
                ck(field+" sampler has repeat and linear mip filter",samp[t["sampler"]]=={"magFilter":9729,"minFilter":9987,"wrapS":10497,"wrapT":10497})
                original=Image.open(src/stem).convert("L" if channel else "RGB")
                actual=Image.open(io.BytesIO(images[t["source"]])).convert("RGB")
                if channel:actual=actual.getchannel(channel)
                ck(field+" exact intended resolution",original.size==actual.size==(768,384))
                mae=sum(ImageStat.Stat(ImageChops.difference(original,actual)).mean)/len(original.getbands())
                ck(field+" actual texture matches authored source",mae<3)
                if channel:ck("measurably varied roughness",np.asarray(actual).min()<80 and np.asarray(actual).max()>170)
                print(f"{field}: MAE {mae:.3f}/255")
            print(f"Vessel faces {b[0][-1]} -> {n[0][-1]}, actual envelope {np.round(size*100,2)} cm")
    print(f"[TIDE-EXPORT] {total}/{total} independent checks; all other 26 production pieces unchanged.")

if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    for k in ("before","after","source"):ap.add_argument(k,type=Path)
    x=ap.parse_args()
    check(x.before,x.after,x.source)
