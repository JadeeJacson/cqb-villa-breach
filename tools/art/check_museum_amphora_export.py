"""Compare the museum pottery's original and current *native* Godot GLBs at both real sizes."""
import argparse
import hashlib
import io
from pathlib import Path

import numpy as np
from PIL import Image
from check_villa_gallery_export import inspect


def handle_controls(export):
    parts, images, textures, samplers = export
    result={}
    def resolve(v):
        if isinstance(v, list):
            return [resolve(x) for x in v]
        if not isinstance(v, dict):
            return v
        out={k:resolve(val) for k,val in v.items() if k!="index"}
        if "index" in v:  # a TextureInfo in the existing handle PBR material
            texture=textures[v["index"]]
            out.update(image=hashlib.sha256(images[texture["source"]]).hexdigest(),
                       sampler=samplers[texture["sampler"]])
        return out
    for part, material in parts.values():
        if part[3] != 36: continue
        pos=np.frombuffer(dict(part[1])["POSITION"],"<f4").reshape(-1,3)
        side=int(np.sign(pos.mean(axis=0)[0]))
        assert side and side not in result
        result[side]=(part,resolve(material))
    assert set(result)=={-1,1}
    return result


def check(before, after, source):
    checks=0
    def gate(ok,label):
        nonlocal checks
        if not ok: raise ValueError(label)
        checks+=1
    for sample,h in [("catalog",.58),("exhibit",.4)]:
        old=inspect(before/(sample+".glb"));new=inspect(after/(sample+".glb"))
        gate(handle_controls(old)==handle_controls(new),sample+": handle geometry/transform/textures/material drift")
        parts,imgs,textures,samplers=new
        gate(len(old[0])==5 and len(parts)==3,"two painted bands replace raised rings")
        gate(sum(x[0][3] for x in old[0].values())==1016 and sum(x[0][3] for x in parts.values())==968,
             "unexpected all-visible triangle counts")
        part,mat=parts["PaintedEarthenware"]
        geom=dict(part[1]);p=np.frombuffer(geom["POSITION"],"<f4").reshape(-1,3)
        n=np.frombuffer(geom["NORMAL"],"<f4").reshape(-1,3);uv=np.frombuffer(geom["TEXCOORD_0"],"<f4").reshape(-1,2)
        elem=len(part[0])//(3*part[3])
        idx=np.frombuffer(part[0],{1:"u1",2:"<u2",4:"<u4"}[elem]).reshape(-1,3)
        tri=p[idx];mid=tri.mean(axis=1);face=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
        length=np.linalg.norm(face,axis=1)
        gate((length>1e-8).all(),"zero-area exported triangles")
        face/=length[:,None]
        gate((np.einsum("ij,ij->i",face,n[idx].mean(axis=1))>.05).all(),"exported CCW winding vs normals")
        radial=mid.copy();radial[:,1]=0;radial/=np.maximum(np.linalg.norm(radial,axis=1)[:,None],1e-9)
        dot=(face*radial).sum(axis=1);area=(mid[:,1]>.20*h)&(mid[:,1]<.83*h)
        inside=area&(dot<-.4);outside=area&(dot>.4);v=uv[idx][:,:,1].mean(axis=1)
        gate(inside.sum()>50 and (v[inside]>.81).all(),"inside receives plain clay")
        gate(outside.sum()>80 and np.max(abs(v[outside]-(.035+.735*mid[outside,1]/h)))<.003,
             "paint bands remain at intended physical height")
        gate(mat["name"]=="MuseumSpireSlip" and not mat.get("doubleSided",False) and
             mat["pbrMetallicRoughness"]["metallicFactor"]==0,"single-sided non-metallic earthenware")
        def embedded(key):
            tex=textures[mat["pbrMetallicRoughness"][key]["index"]]
            gate(samplers[tex["sampler"]]=={"minFilter":9987,"magFilter":9729,"wrapS":10497,"wrapT":10497},"trilinear wrap")
            return Image.open(io.BytesIO(imgs[tex["source"]])).convert("RGB")
        color=embedded("baseColorTexture");packed=embedded("metallicRoughnessTexture");rough=packed.getchannel("G")
        orig=Image.open(source/"reed_slip_color.jpg").convert("RGB")
        src=Image.open(source/"reed_slip_roughness.png").convert("L").resize(rough.size,Image.Resampling.BILINEAR)
        err=lambda a,b: np.mean(abs(np.asarray(a,dtype=float)-np.asarray(b,dtype=float)))
        color_err=err(color,orig);rough_err=err(rough,src)
        gate(color.size==orig.size and color_err<6,f"wrong native color field: {color_err:.2f}")
        gate(packed.size==orig.size and rough_err<6,f"wrong native roughness channel: {rough_err:.2f}")
        print(f"{sample}: native RGB MAE {color_err:.2f}/255, packed green roughness {rough_err:.2f}/255; left/right handle controls identical.")
    print(f"[MUSEUM-EXPORT] checks={checks} failed=0")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("before","after","source"):parser.add_argument(name,type=Path)
    a=parser.parse_args();check(a.before,a.after,a.source)
