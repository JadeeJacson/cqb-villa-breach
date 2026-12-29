"""Inspect actual native furnished sofa GLBs, including geometry and original textures."""
import argparse
import io
from pathlib import Path
import numpy as np
from PIL import Image
from native_material_glb import MaterialGLB

def surface_map(doc):return {m["name"]:m for m in doc.doc["materials"]}
def tex(doc,index):
    return doc.doc["textures"][index["index"]]["source"]
def channel(doc,id):
    v=doc.doc["bufferViews"][doc.doc['images'][id]['bufferView']]
    return Image.open(io.BytesIO(doc.buf[v['byteOffset']:v['byteOffset']+v['byteLength']])).convert("RGB")
def check(before,after):
    old=MaterialGLB(before);new=MaterialGLB(after);c=0
    def ck(ok,label):
        nonlocal c
        c+=1
        if not ok:raise AssertionError(label)
    fixed=set(("VL_Walnut","VL_Brass","VL_FabricOat","VL_Seam"))
    pairs={"VL_FabricOlive":"VL_FernLinen","VL_FabricRust":"VL_LozengeLinen"}
    ck(set(old.parts)==fixed|set(pairs) and set(new.parts)==fixed|set(pairs.values()),"same six actual draw surfaces")
    ck(old.doc["nodes"]==new.doc["nodes"] and old.doc['samplers']==new.doc['samplers'],"all real node poses and sampling policies identical")
    om=surface_map(old);nm=surface_map(new)
    for name in sorted(fixed):
        a,b=old.parts[name],new.parts[name]
        ck(om[name]==nm[name],"untouched production material "+name)
        ck(np.array_equal(old.arr(a["indices"]),new.arr(b["indices"])),"untouched exact triangles "+name)
        for attr in a["attributes"]:
            ck(np.array_equal(old.attr(name,attr),new.attr(name,attr)),"untouched positions/normals/tangent/UV "+name+" "+attr)
        for k in ("baseColorTexture","metallicRoughnessTexture"):
            if k in om[name]["pbrMetallicRoughness"]:
                ck(old.images()[tex(old,om[name]["pbrMetallicRoughness"][k])]==new.images()[tex(new,nm[name]["pbrMetallicRoughness"][k])],"untouched actual maps "+name+k)
    def total(doc):return sum(doc.arr(p['indices']).size//3 for p in doc.parts.values())
    ck(total(old)==8860 and total(new)==8804,"complete sofa triangles decreased by 56")
    designs=[]
    for a,b in pairs.items():
        k=om[a];j=nm[b];op=k["pbrMetallicRoughness"];npbr=j["pbrMetallicRoughness"]
        orig=old.attr(a,"POSITION");now=new.attr(b,"POSITION")
        ck(np.all(np.abs(np.ptp(now,axis=0)-np.ptp(orig,axis=0))<[.020,.020,.006]),"new cover stays within the original size class")
        faces=new.arr(new.parts[b]['indices']).reshape(-1,3);sf=now[faces]
        normal=np.cross(sf[:,1]-sf[:,0],sf[:,2]-sf[:,0]);area=np.linalg.norm(normal,axis=1)/2
        srcf=orig[old.arr(old.parts[a]['indices']).reshape(-1,3)]
        old_area=np.linalg.norm(np.cross(srcf[:,1]-srcf[:,0],srcf[:,2]-srcf[:,0]),axis=1)/2
        ck(len(faces)==560 and len(srcf)==588 and area.min()>2e-5 and area.max()*1e4<23 and old_area.max()*1e4>520,"flat 524 cm² triangle replaced by actual smaller curved panels")
        unique,ids=np.unique(np.round(now,5),axis=0,return_inverse=True)
        edges=ids[faces[:,[0,1,1,2,2,0]]].reshape(-1,2)
        both,counts=np.unique(np.sort(edges,axis=1),axis=0,return_counts=True)
        ck(len(unique)==282 and len(both)==840 and np.all(counts==2) and len(unique)-len(both)+len(faces)==2,"each body is a closed manifold including UV seams")
        directed,ds=np.unique(edges,axis=0,return_counts=True)
        ck(len(directed)==2*len(both) and np.all(ds==1),"consistent opposite winding on every shared edge")
        vol=np.sum(np.sum(sf.mean(1)*normal,axis=1))/6
        ck(.011<vol<.018,"positive outward closed volume")
        ns=new.attr(b,"NORMAL");ts=new.attr(b,"TANGENT");uv=new.attr(b,"TEXCOORD_0")
        ck(np.min((normal*ns[faces].mean(1)).sum(1)/np.maximum(1e-20,np.linalg.norm(normal,axis=1)))>.65,"outward lighting normals across faces and sewn edge")
        ck(np.max(abs(np.linalg.norm(ns,axis=1)-1))<.0002 and np.max(abs(np.linalg.norm(ts[:,:3],axis=1)-1))<.0002 and np.max(abs((ns*ts[:,:3]).sum(1)))<.0002,"finite orthonormal shading bases")
        fu=uv[faces];x=fu[:,1]-fu[:,0];y=fu[:,2]-fu[:,0];det=x[:,0]*y[:,1]-x[:,1]*y[:,0]
        ck(np.min(abs(det))>5e-5,"noncollapsed cloth UV, including narrow welt")
        r=np.linalg.norm(now[:,:2],axis=1);core=now[r<.09,2];corner=now[r>.22,2]
        ck(np.ptp(core)>.133 and np.max(abs(corner))<.027 and len(core)>=8,"stuffed crown, compact corners")
        idx=tex(new,npbr['baseColorTexture']);im=channel(new,idx);designs.append(new.images()[idx])
        ck(im.size==(512,512) and new.images()[idx]!=old.images()[tex(old,op['baseColorTexture'])] and npbr['metallicFactor']==0,"purpose-dyed small nonmetallic linen")
        ck(old.images()[tex(old,k['normalTexture'])]==new.images()[tex(new,j['normalTexture'])] and k['normalTexture']['scale']==j['normalTexture']['scale']==.5,"same fiber normals/strength")
        # Godot packs the actual shared ORM into a newly sized glTF image when
        # the base-color map is smaller. Do not claim the packed bytes match.
        oi=channel(old,tex(old,op['metallicRoughnessTexture']));ni=channel(new,tex(new,npbr['metallicRoughnessTexture']))
        diff=np.abs(np.asarray(oi.resize(ni.size),dtype=float)-np.asarray(ni,dtype=float)).mean((0,1))
        ck(oi.size==(1024,1024) and ni.size==(512,512) and max(diff[:2])<2.0 and tex(new,j['occlusionTexture'])==tex(new,npbr['metallicRoughnessTexture']),"exported existing roughness and AO preserved after resize")
        print(f"{b}: {len(unique)} welded vertices, {len(faces)} triangles, max area {old_area.max()*1e4:.2f} → {area.max()*1e4:.2f} cm²; crown {np.ptp(core)*1000:.2f} mm; sampled corner |z| ≤ {max(abs(corner))*1000:.2f} mm; closed volume {vol*1000:.2f} L")
    ck(len(set(designs))==2,"distinguishable actual dye image payloads")
    print(f"[SOFA-GLB] checks={c} failed=0")
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("before",type=Path);p.add_argument("after",type=Path);a=p.parse_args();check(a.before,a.after)
