#!/usr/bin/env python3
"""Independent file/texture-budget alternatives; original mesh and animations unchanged."""
from argparse import ArgumentParser
import hashlib,io,json,math,struct
from pathlib import Path
from PIL import Image,ImageChops,ImageStat

ROOT=Path(__file__).resolve().parents[3]
BASE=ROOT/"artifacts/character_dressed_lab"
EXPECTED="abd528bdbe74357f00de2a2628295065a9855bcc5525aa31fa4530be6b484174"
OPAQUE={"male_casualsuit01_diffuse","shoes02_diffuse","tongue01_diffuse","young_lightskinned_male_diffuse3"}
ALPHA_COMPACT={"short01_diffuse","teeth"}

def parse(data):
    magic,version,size=struct.unpack_from("<4sII",data)
    if (magic,version,size)!=(b"glTF",2,len(data)):raise ValueError("Invalid GLB")
    n,tag=struct.unpack_from("<I4s",data,12)
    if tag!=b"JSON":raise ValueError("Invalid JSON chunk")
    doc=json.loads(data[20:20+n]);length,tag=struct.unpack_from("<I4s",data,20+n)
    if tag!=b"BIN\0":raise ValueError("Invalid BIN chunk")
    return doc,data[28+n:28+n+length]

def pack(data,profile):
    if hashlib.sha256(data).hexdigest()!=EXPECTED:raise ValueError("Only exact D2b motion candidate accepted")
    if profile not in {"conservative","compact"}:raise ValueError("Unknown profile")
    doc,binary=parse(data)
    image_views={image["bufferView"] for image in doc["images"]}
    if len(image_views)!=len(doc["images"]) or any(acc.get("bufferView") in image_views for acc in doc["accessors"]):
        raise ValueError("Unexpected shared image/geometry buffer view")
    changes={}
    report=[]
    original_pixels=0;candidate_pixels=0
    for image in doc["images"]:
        index=image["bufferView"]
        view=doc["bufferViews"][index]
        offset=view.get("byteOffset",0)
        raw=binary[offset:offset+view["byteLength"]]
        source=Image.open(io.BytesIO(raw));source.load()
        name=image["name"]
        original_pixels+=source.width*source.height
        target=source.copy()
        encoding="unchanged"
        new=raw
        if name in OPAQUE:
            if "A" in source.getbands() and source.getchannel("A").getextrema()!=(255,255):
                raise ValueError("Opaque texture contains non-opaque pixels")
            target=source.convert("RGB")
            if profile=="compact" and name=="tongue01_diffuse":
                target.thumbnail((512,512),Image.Resampling.LANCZOS)
            stream=io.BytesIO();target.save(stream,format="JPEG",quality=95,subsampling=0,optimize=True)
            new=stream.getvalue();image["mimeType"]="image/jpeg";encoding="JPEG95-444"
        elif name in ALPHA_COMPACT and profile=="compact":
            if source.mode!="RGBA":raise ValueError("Expected alpha texture")
            target.thumbnail((1024,1024),Image.Resampling.LANCZOS)
            stream=io.BytesIO();target.save(stream,format="PNG",optimize=True)
            new=stream.getvalue();image["mimeType"]="image/png";encoding="PNG-alpha-resize"
        if new!=raw:changes[index]=new
        candidate_pixels+=target.width*target.height
        decoded=Image.open(io.BytesIO(new)).convert(source.mode)
        test=decoded.resize(source.size,Image.Resampling.LANCZOS)
        diff=ImageChops.difference(source,test)
        rms=ImageStat.Stat(diff).rms
        rgb_rms=math.sqrt(sum(v*v for v in rms[:3])/3)
        psnr=round(20*math.log10(255/rgb_rms),3) if rgb_rms else None
        report.append({"name":name,"source_size":source.size,"candidate_size":decoded.size,"source_bytes":len(raw),"candidate_bytes":len(new),"encoding":encoding,"rgb_psnr_db":psnr,"alpha_rms":rms[3] if len(rms)==4 else None,"source_sha256":hashlib.sha256(raw).hexdigest(),"candidate_sha256":hashlib.sha256(new).hexdigest()})
    # Repack views without touching any non-image bytes.
    original_views=[dict(v) for v in doc["bufferViews"]]
    payload=bytearray()
    for index,view in enumerate(doc["bufferViews"]):
        before=original_views[index];offset=before.get("byteOffset",0)
        raw=binary[offset:offset+before["byteLength"]]
        chunk=changes.get(index,raw)
        payload.extend(b"\0"*(-len(payload)%4))
        view["byteOffset"]=len(payload);view["byteLength"]=len(chunk)
        payload.extend(chunk)
        if index not in changes:assert payload[view["byteOffset"]:view["byteOffset"]+len(raw)]==raw
    doc["buffers"][0]["byteLength"]=len(payload)
    payload.extend(b"\0"*(-len(payload)%4))
    encoded=json.dumps(doc,separators=(",",":")).encode()
    encoded+=b" "*(-len(encoded)%4)
    chunks=struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(payload),b"BIN\0")+payload
    result=struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks
    return result,{"profile":profile,"source_sha256":EXPECTED,"candidate_sha256":hashlib.sha256(result).hexdigest(),"source_bytes":len(data),"candidate_bytes":len(result),"source_texture_pixels":original_pixels,"candidate_texture_pixels":candidate_pixels,"changed_image_views":len(changes),"all_non_image_view_payloads_equal":True,"images":report}

if __name__=="__main__":
    p=ArgumentParser(description=__doc__)
    p.add_argument("--source",type=Path,default=BASE/"human-motion.glb")
    p.add_argument("--profile",choices=("conservative","compact"),required=True)
    p.add_argument("--output",type=Path)
    a=p.parse_args()
    output=a.output or BASE/f"human-motion-{a.profile}.glb"
    if output.exists():raise SystemExit("Output exists; not overwriting")
    result,report=pack(a.source.read_bytes(),a.profile)
    output.write_bytes(result)
    output.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(f"{a.profile}: {report['source_bytes']:,} -> {report['candidate_bytes']:,} B; {report['source_texture_pixels']:,} -> {report['candidate_texture_pixels']:,} source pixels")
