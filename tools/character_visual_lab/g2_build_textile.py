"""Deterministic, non-periodic visual textile surface for existing wardrobe modules."""
import argparse,base64,hashlib,io,json
from pathlib import Path
import numpy as np
from PIL import Image

def sha(data): return hashlib.sha256(data).hexdigest()

def png(arr):
    out=io.BytesIO();Image.fromarray(arr.astype(np.uint8)).save(out,format="PNG",optimize=True);return out.getvalue()

def field(rng,n,sx,sy):
    freq=np.fft.fftfreq(n);x,y=np.meshgrid(freq,freq)
    filt=np.exp(-2*np.pi**2*(sx*sx*x*x+sy*sy*y*y))
    a=np.fft.ifft2(np.fft.fft2(rng.standard_normal((n,n)))*filt).real
    return (a-a.mean())/max(a.std(),1e-9)

def make_maps(original,level,n=512):
    # Random overlapping warp/weft fibers, not a sine grid. Periodic boundary
    # only removes texture-edge discontinuity; no repeating interior cell.
    rng=np.random.default_rng(1987)
    fine=.42*field(rng,n,1.35,.5)+.42*field(rng,n,.5,1.35)
    micro=.16*field(rng,n,.65,.65)
    irregular=field(rng,n,4.5,5.5)
    broad=field(rng,n,13,15)
    h=.13*(fine+micro)+.06*irregular
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))/2
    dy=(np.roll(h,-1,0)-np.roll(h,1,0))/2
    normals=np.stack((-dx,dy,np.ones_like(dx)),axis=-1)
    normals/=np.linalg.norm(normals,axis=-1,keepdims=True)
    norm=png(np.clip(np.round((normals+1)*127.5),0,255))
    # Preserve original average color and hue while adding restrained luminance variation.
    base=np.array(Image.open(io.BytesIO(original)).convert("RGB").resize((n,n),Image.Resampling.LANCZOS),dtype=float)
    detail=.58*fine+.18*micro+.23*irregular+.08*broad
    variation=np.clip(detail*.12*level,-.24,.24);variation-=variation.mean()
    color=np.clip(np.round(base*(1+variation[...,None])),0,255)
    # Report the actual RGB means (source and derived) for color consistency.
    return png(color),norm,{"source_rgb_mean":base.mean((0,1)).tolist(),"derived_rgb_mean":color.mean((0,1)).tolist(),"normal_xy_std":(normals[:,:,:2]*127.5).std((0,1)).tolist()}

def build(source,output,level,shared=False):
    original=source.read_bytes();old=json.loads(original);doc=json.loads(original)
    assert len(doc["buffers"])==1 and len(doc["materials"])==1
    material=doc["materials"][0];assert material["name"]=="Uniform_Slate"
    buf=base64.b64decode(doc["buffers"][0]["uri"].split(",",1)[1]);assert len(buf)==doc["buffers"][0]["byteLength"]
    tex_i=material["pbrMetallicRoughness"]["baseColorTexture"]["index"];tex=doc["textures"][tex_i]
    image=doc["images"][tex["source"]];view=doc["bufferViews"][image["bufferView"]]
    start=view.get("byteOffset",0);orig_png=buf[start:start+view["byteLength"]]
    color,normal,stats=make_maps(orig_png,level)
    updated=buf
    def append(data,name):
        nonlocal updated
        ii=len(doc["images"])
        if shared:
            filename=f"{name}-{sha(data)[:16]}.png"
            target=output.parent/filename
            if target.exists():
                assert target.read_bytes()==data
            else:
                target.write_bytes(data)
            doc["images"].append({"uri":filename,"name":name})
        else:
            aligned=(len(updated)+3)&~3
            updated+=b"\0"*(aligned-len(updated))+data
            vi=len(doc["bufferViews"]);doc["bufferViews"].append({"buffer":0,"byteOffset":aligned,"byteLength":len(data)})
            doc["images"].append({"bufferView":vi,"mimeType":"image/png","name":name})
        ti=len(doc["textures"]);doc["textures"].append({"source":ii,"sampler":tex["sampler"]})
        return ti
    material["pbrMetallicRoughness"]["baseColorTexture"]={"index":append(color,"textile_luminance")}
    material["normalTexture"]={"index":append(normal,"textile_micro_normal"),"scale":.48*level}
    doc["buffers"][0]={"byteLength":len(updated),"uri":"data:application/octet-stream;base64,"+base64.b64encode(updated).decode()}
    output.write_text(json.dumps(doc,separators=(",",":"),ensure_ascii=False))
    for field_name in ("nodes","skins","meshes","accessors","scenes","scene","animations"):
        assert doc.get(field_name)==old.get(field_name)
    for field_name in ("bufferViews","images","textures"):
        assert doc[field_name][:len(old[field_name])]==old[field_name]
    assert updated[:len(buf)]==buf
    assert material["pbrMetallicRoughness"]["roughnessFactor"]==old["materials"][0]["pbrMetallicRoughness"]["roughnessFactor"]
    assert material["pbrMetallicRoughness"]["metallicFactor"]==old["materials"][0]["pbrMetallicRoughness"]["metallicFactor"]
    return {"original":source.name,"source_sha256":sha(original),"candidate_sha256":sha(output.read_bytes()),"original_bytes":len(original),"candidate_bytes":output.stat().st_size,"original_buffer_sha256":sha(buf),"original_texture_sha256":sha(orig_png),"new_colour_sha256":sha(color),"new_normal_sha256":sha(normal),"level":level,"shared_texture_files":shared,"original_buffer_prefix_exact":True,"geometry_rig_unchanged":True,"joint_count":len(doc["skins"][0]["joints"]),**stats}

def main():
    ap=argparse.ArgumentParser();ap.add_argument("--source",type=Path,required=True);ap.add_argument("--out",type=Path,required=True);ap.add_argument("--shared",action="store_true");args=ap.parse_args()
    manifest=json.loads((args.source/"manifest.json").read_text());args.out.mkdir(parents=True,exist_ok=True)
    rows=[]
    for side in ("Left","Right"):
        name=f"02_Combat_Shirt_{side}.gltf";source=args.source/"parts"/name if (args.source/"parts"/name).is_file() else args.source/name
        record=next(x for x in manifest["modules"] if Path(x["path"]).name==name)
        assert sha(source.read_bytes())==record["sha256"] and source.stat().st_size==record["bytes"]
        for name_level,level in [("fine",.75),("visible",1.5)]:
            out=args.out/name_level;out.mkdir(exist_ok=True)
            rows.append(build(source,out/name,level,shared=args.shared))
    (args.out/"integrity.json").write_text(json.dumps(rows,indent=2))
if __name__=="__main__":main()
