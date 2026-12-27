"""Independent procedural skin surface study with original photographed albedo intact."""
import argparse, hashlib, io, json, struct
from pathlib import Path
import numpy as np
from PIL import Image

SOURCES={
"cd43caec6c0d201631105e533b0972a1e3c8cd5338ffa8735d93fa76961918f0":"body",
"307c7c4a00bf1f1efa1693e15d2ad5ee6fd0c678691459cf4a10be248bc4646e":"arms",
}
PROFILES={"subtle":(0.045,0.48,0.035,512,16),"medium":(0.12,0.48,0.085,512,16),"fine":(0.026,0.49,0.018,1024,64),"fine_compact":(0.026,0.49,0.018,512,64)}
def parse(raw):
    magic,version,total=struct.unpack_from("<4sII",raw)
    if magic!=b"glTF" or version!=2 or total!=len(raw):raise ValueError("Invalid GLB")
    n,t=struct.unpack_from("<I4s",raw,12)
    if t!=b"JSON":raise ValueError("Invalid JSON")
    m,t=struct.unpack_from("<I4s",raw,20+n)
    if t!=b"BIN\0" or 28+n+m!=len(raw):raise ValueError("Invalid BIN")
    return json.loads(raw[20:20+n]),raw[28+n:]
def png_bytes(array):
    f=io.BytesIO();Image.fromarray(array).save(f,format="PNG",compress_level=9);return f.getvalue()
def maps(profile):
    amplitude,roughness,variation,size,coarse_size=PROFILES[profile]
    rng=np.random.default_rng(67231)
    # Seeded isotropic pores and broad irregular roughness, art not measured skin data.
    fine=rng.normal(0,1,(size,size))
    smooth=(fine+np.roll(fine,1,0)+np.roll(fine,-1,0)+np.roll(fine,1,1)+np.roll(fine,-1,1))/5
    dy=(np.roll(smooth,-1,0)-np.roll(smooth,1,0))*amplitude
    dx=(np.roll(smooth,-1,1)-np.roll(smooth,1,1))*amplitude
    z=np.ones_like(dx)
    normal=np.stack((-dx,dy,z),axis=-1)
    normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
    # Bilinearly upsample a low-frequency field with periodic padding.
    coarse=rng.random((coarse_size,coarse_size))
    tile=np.pad(coarse,((1,1),(1,1)),mode="wrap")
    pad=size//coarse_size
    broad=np.asarray(Image.fromarray(np.uint8(tile*255)).resize((size+2*pad,size+2*pad),Image.Resampling.BICUBIC),dtype=np.float32)[pad:-pad,pad:-pad]/255.0
    rough=np.clip(roughness+variation*(2*broad-1)+0.015*smooth,0.38,0.65)
    # glTF metallic/roughness texture channels: G roughness, B metalness.
    packed=np.stack((np.full_like(rough,255),rough*255,np.zeros_like(rough)),axis=-1)
    return png_bytes(np.uint8(np.rint((normal*.5+.5)*255))),png_bytes(np.uint8(np.rint(packed))),{
        "roughness_min":float(rough.min()),"roughness_max":float(rough.max()),
        "roughness_average":float(rough.mean()),"normal_xy_amplitude":float(np.max(np.abs(normal[:,:,:2])))
    }
def build(raw,profile):
    tag=hashlib.sha256(raw).hexdigest()
    if tag not in SOURCES:raise ValueError("Only pinned independently reviewed CC0 art sources accepted")
    doc,binary=parse(raw)
    target=[m for m in doc["materials"] if m.get("name")=="Human.body"]
    if len(target)!=1 or target[0].get("normalTexture"):raise ValueError("Expected single original skin material")
    material=target[0]; pbr=material["pbrMetallicRoughness"]
    assert pbr["metallicFactor"]==0 and pbr["roughnessFactor"]==0.5
    normal,roughness,metrics=maps(profile)
    payload=bytearray(binary)
    sampler=doc["textures"][pbr["baseColorTexture"]["index"]].get("sampler")
    def append_image(name,image):
        payload.extend(b"\0"*(-len(payload)%4))
        doc["bufferViews"].append({"buffer":0,"byteOffset":len(payload),"byteLength":len(image)})
        payload.extend(image)
        doc["images"].append({"bufferView":len(doc["bufferViews"])-1,"mimeType":"image/png","name":name})
        texture={"source":len(doc["images"])-1}
        if sampler is not None: texture["sampler"]=sampler
        doc["textures"].append(texture)
        return len(doc["textures"])-1
    material["normalTexture"]={"index":append_image("Procedural skin micro normal",normal)}
    pbr["metallicRoughnessTexture"]={"index":append_image("Procedural skin roughness",roughness)}
    pbr["roughnessFactor"]=1
    doc["buffers"][0]["byteLength"]=len(payload)
    payload.extend(b"\0"*(-len(payload)%4))
    encoded=json.dumps(doc,separators=(",",":")).encode()
    encoded+=b" "*(-len(encoded)%4)
    rest=struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(payload),b"BIN\0")+payload
    result=struct.pack("<4sII",b"glTF",2,len(rest)+12)+rest
    after,after_bin=parse(result)
    assert after_bin[:len(binary)]==binary
    original,_=parse(raw)
    for key in ["nodes","meshes","skins","animations","accessors","scenes"]:
        assert original.get(key)==after.get(key)
    for previous,current in zip(original["materials"],after["materials"]):
        if previous.get("name")!="Human.body":
            assert previous==current
    for name in ("images","textures","bufferViews"):
        assert original[name]==after[name][:len(original[name])]
    report={"source_sha256":tag,"output_sha256":hashlib.sha256(result).hexdigest(),"profile":profile,"source_bytes":len(raw),"output_bytes":len(result),"original_binary_prefix_bytes":len(binary),"normal_texture_bytes":len(normal),"roughness_texture_bytes":len(roughness),"map_size":[PROFILES[profile][3]]*2,"seed":67231,"geometry_animations_original":True,**metrics}
    return result,report
if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",required=True,type=Path)
    parser.add_argument("--profile",choices=PROFILES,required=True)
    parser.add_argument("--output",required=True,type=Path)
    args=parser.parse_args()
    if args.output.exists():raise SystemExit("Refuse existing output")
    data,report=build(args.source.read_bytes(),args.profile)
    args.output.write_bytes(data)
    args.output.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
