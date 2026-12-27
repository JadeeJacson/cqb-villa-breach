"""Build an optional shared-file glTF art package from exact independent E6–E8 GLBs."""
import argparse,hashlib,json,struct
from pathlib import Path

EXPECTED={
 "retail-counter-high":"84466770b6e0887608d897910f9fe73422d11007fcaf474f0f0b10e7f213fbb1",
 "retail-counter-low":"719fa567f902093f060291d998aaf68112ff58fb0c6587506af3e01288913d6e",
 "column-high":"6e40aa68adcc40972585bb22ff656bedf22cccfb320dc2abeeb1710e399b6940",
 "column-low":"5f47c71fc636915cc37c76046ecf1236324336ad285011093c31fa19e5179ef8",
 "ceiling-high":"e117d8bb50025fea0c8c37219e9a7a2cfb1b27b73cf2fef803631af18e2e41a4",
 "ceiling-low":"efe59506c58ae4aec7916da138d36197c4cfa506f2fd16408515b780229c4ae3",
 "bench-neutral-high":"bf83adba2f315e4864087c9199e674befa7c4c2b5dea9ef4c7e4b2d9ae6612e0",
 "bench-neutral-low":"4d5f09640aad1190f647db6c4812889aaf902ea0d83da3f45b451e0c667cadf9",
 "bench-sage-high":"26303060eda2da30e6414006c4255bd86ed42ac609b59dc80ac165a3774011ab",
 "bench-sage-low":"03de7ce031d5a76bbe7a42124ba5f43902a429f1cb38566c36b9d7972a1c4a27",
}

def sha(data):return hashlib.sha256(data).hexdigest()

def parse_glb(data):
    magic,ver,length,n,tag=struct.unpack_from("<4sIIII",data)
    if (magic,ver,length,tag)!=(b"glTF",2,len(data),0x4e4f534a):raise ValueError("Unexpected GLB")
    bin_size,bin_tag=struct.unpack_from("<II",data,20+n)
    if bin_tag!=0x004e4942 or 28+n+bin_size!=len(data):raise ValueError("Unexpected binary chunk")
    model=json.loads(data[20:20+n]);binary=data[28+n:]
    if len(model["buffers"])!=1 or "uri" in model["buffers"][0]:raise ValueError("Expected one embedded buffer")
    return model,binary

def get_view(view,blob):
    if view.get("buffer")!=0 or view.get("byteOffset",0)+view["byteLength"]>len(blob):
        raise ValueError("Unexpected buffer view")
    offset=view.get("byteOffset",0)
    return blob[offset:offset+view["byteLength"]]

def write_content(root,kind,blob,suffix):
    path=root/kind/(sha(blob)+suffix)
    path.parent.mkdir(parents=True,exist_ok=True)
    if path.exists():
        if path.read_bytes()!=blob:raise ValueError("Content hash conflict")
    else:path.write_bytes(blob)
    return path.relative_to(root).as_posix()

def externalize(path,name,root,manifest):
    source=path.read_bytes()
    if sha(source)!=EXPECTED[name]:raise ValueError("Unexpected source "+name)
    model,blob=parse_glb(source)
    if set(model.get("extensionsUsed",[]))!={"EXT_texture_webp"} or model.get("extensions") or any("extensions" in v for v in model["bufferViews"]):
        raise ValueError("Unexpected extension in frozen art asset")
    old_views=model["bufferViews"]
    images=model["images"]
    image_indices={i["bufferView"] for i in images}
    accessor_indices={a["bufferView"] for a in model["accessors"] if "bufferView" in a}
    if image_indices & accessor_indices or any("sparse" in a for a in model["accessors"]):raise ValueError("Shared or sparse image/geometry view")
    if image_indices|accessor_indices!=set(range(len(old_views))):raise ValueError("Unknown buffer view consumer")

    # Externalize each exact encoded image. Never decode, re-encode or alter a source image.
    image_records=[]
    for img in images:
        idx=img.pop("bufferView")
        if img["mimeType"]!="image/webp":raise ValueError("Expected source WebP")
        content=get_view(old_views[idx],blob);digest=sha(content)
        key=img["name"]+".webp"
        if manifest[key]!=digest:raise ValueError("Texture source digest mismatch: "+key)
        img["uri"]=write_content(root,"images",content,".webp")
        image_records.append({"name":key,"sha256":digest,"bytes":len(content)})

    # Preserve each of the actual geometry view's bytes and layout-related metadata.
    # The original accessor descriptor only changes bufferView index if necessary.
    new_bytes=bytearray();new_views=[];remap={}
    for idx,view in enumerate(old_views):
        if idx in image_indices:continue
        raw=get_view(view,blob)
        new_bytes.extend(b"\0"*((-len(new_bytes))%4))
        new_view={**view,"byteOffset":len(new_bytes)}
        remap[idx]=len(new_views);new_views.append(new_view)
        new_bytes.extend(raw)
    new_bytes.extend(b"\0"*((-len(new_bytes))%4))
    for a in model["accessors"]:
        if "bufferView" in a:a["bufferView"]=remap[a["bufferView"]]
    model["bufferViews"]=new_views
    model["buffers"]=[{"byteLength":len(new_bytes),"uri":write_content(root,"buffers",new_bytes,".bin")}]
    gltf=root/(name+".gltf")
    gltf.write_text(json.dumps(model,separators=(",",":"),ensure_ascii=True)+"\n")
    # Read back every buffer view / image from the generated package, by its real URI.
    result=json.loads(gltf.read_text())
    result_binary=(root/result["buffers"][0]["uri"]).read_bytes()
    for before,after in remap.items():
        assert get_view(old_views[before],blob)==get_view(result["bufferViews"][after],result_binary)
    for old,new in zip(image_records,result["images"]):
        actual=(root/new["uri"]).read_bytes()
        assert len(actual)==old["bytes"] and sha(actual)==old["sha256"]
    original,_=parse_glb(source)
    for field in ("asset","extensionsUsed","extensionsRequired","scene","scenes","nodes","materials","meshes","textures","samplers"):
        assert original[field]==result[field],field
    for a,b in zip(original["accessors"],result["accessors"]):
        expected=dict(a)
        if "bufferView" in expected:expected["bufferView"]=remap[expected["bufferView"]]
        assert expected==b
    triangles=sum(original["accessors"][p["indices"]]["count"]//3 for mesh in original["meshes"] for p in mesh["primitives"])
    return {"asset":name,"source_sha256":sha(source),"source_bytes":len(source),
            "gltf_sha256":sha(gltf.read_bytes()),"gltf_bytes":gltf.stat().st_size,"triangles":triangles,
            "geometry_buffer_sha256":sha(result_binary),"geometry_buffer_bytes":len(result_binary),
            "embedded_images":image_records,"preserved_geometry_views":len(remap)}

def build(counter,architecture,bench,out,manifest_path,evidence_path):
    if out.exists() and any(out.iterdir()):raise ValueError("Output directory must be empty")
    out.mkdir(parents=True,exist_ok=True)
    manifest_data=json.loads(manifest_path.read_text())
    manifest={key:v["sha256"] for source in manifest_data["sources"].values() for key,v in source["files"].items()}
    files={}
    for quality in ("high","low"):
        files[f"retail-counter-{quality}"]=counter/f"retail-counter-{quality}.glb"
        for kind in ("column","ceiling"):files[f"{kind}-{quality}"]=architecture/f"{kind}-{quality}.glb"
        for color in ("neutral","sage"):files[f"bench-{color}-{quality}"]=bench/color/f"upholstered-bench-{quality}.glb"
    results=[externalize(files[name],name,out,manifest) for name in sorted(files)]
    source_bytes=sum(r["source_bytes"] for r in results)
    image_bytes=sum(i["bytes"] for r in results for i in r["embedded_images"])
    unique_image_bytes=sum(p.stat().st_size for p in (out/"images").glob("*.webp"))
    geometry_bytes=sum(r["geometry_buffer_bytes"] for r in results)
    unique_geometry_bytes=sum(p.stat().st_size for p in (out/"buffers").glob("*.bin"))
    gltf_bytes=sum(r["gltf_bytes"] for r in results)
    package_bytes=unique_image_bytes+unique_geometry_bytes+gltf_bytes
    evidence={"scope":"Frozen ten independent art GLBs; uncompressed file accounting only, no GPU/FPS measurement",
              "source_glb_bytes":source_bytes,"source_image_occurrences":sum(len(r["embedded_images"]) for r in results),
              "source_embedded_image_bytes":image_bytes,"unique_image_count":len(list((out/"images").glob("*.webp"))),
              "unique_image_bytes":unique_image_bytes,"image_redundancy_bytes":image_bytes-unique_image_bytes,
              "geometry_buffer_occurrence_bytes":geometry_bytes,"unique_geometry_buffer_count":len(list((out/"buffers").glob("*.bin"))),
              "unique_geometry_buffer_bytes":unique_geometry_bytes,"geometry_redundancy_bytes":geometry_bytes-unique_geometry_bytes,
              "gltf_json_bytes":gltf_bytes,"shared_package_bytes":package_bytes,
              "uncompressed_file_reduction_pct":100*(1-package_bytes/source_bytes),"assets":results}
    evidence_path.write_text(json.dumps(evidence,indent=2)+"\n")
    print(json.dumps({k:v for k,v in evidence.items() if k!="assets"},indent=2))

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for arg in ("counter","architecture","bench","out","manifest","evidence"):
        parser.add_argument("--"+arg,type=Path,required=True)
    a=parser.parse_args();build(a.counter,a.architecture,a.bench,a.out,a.manifest,a.evidence)
