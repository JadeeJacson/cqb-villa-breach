"""Material-only clothing candidate. Original geometry and skin payload is untouched."""
import argparse
import base64
import hashlib
import io
import json
import math
from pathlib import Path
from PIL import Image

def digest(b): return hashlib.sha256(b).hexdigest()

def weave():
    # Seamless fine linen-like texture. Moderate relief, not additional geometry.
    size=512
    height=[]
    for y in range(size):
        row=[]
        for x in range(size):
            u=2*math.pi*x/8; v=2*math.pi*y/8
            row.append(0.12*(math.sin(u)**2+math.sin(v)**2)+0.06*math.sin(u)*math.sin(v))
        height.append(row)
    image=Image.new("RGB",(size,size))
    for y in range(size):
        for x in range(size):
            dx=(height[y][(x+1)%size]-height[y][(x-1)%size])/2
            dy=(height[(y+1)%size][x]-height[(y-1)%size][x])/2
            n=math.sqrt(dx*dx+dy*dy+1)
            image.putpixel((x,y),tuple(round(255*(v/n+1)/2) for v in (-dx,dy,1)))
    out=io.BytesIO();image.save(out,format="PNG",optimize=True);return out.getvalue()

def build(source,output,profile):
    raw=source.read_bytes(); doc=json.loads(raw)
    assert len(doc["buffers"])==1
    b=base64.b64decode(doc["buffers"][0]["uri"].split(",",1)[1])
    assert len(b)==doc["buffers"][0]["byteLength"]
    normal=weave()
    start=(len(b)+3)&~3; data=b+b"\0"*(start-len(b))+normal
    view=len(doc["bufferViews"])
    doc["bufferViews"].append({"buffer":0,"byteOffset":start,"byteLength":len(normal)})
    image=len(doc["images"]);doc["images"].append({"bufferView":view,"mimeType":"image/png","name":"original_procedural_fine_weave"})
    tex=len(doc["textures"]);doc["textures"].append({"source":image,"sampler":doc["textures"][0]["sampler"]})
    assert len(doc["materials"])==1 and doc["materials"][0]["name"]=="Uniform_Slate"
    doc["materials"][0]["normalTexture"]={"index":tex,"scale":profile}
    doc["buffers"][0]={"byteLength":len(data),"uri":"data:application/octet-stream;base64,"+base64.b64encode(data).decode()}
    output.write_text(json.dumps(doc,separators=(",",":"),ensure_ascii=False))
    old=json.loads(raw)
    assert base64.b64decode(doc["buffers"][0]["uri"].split(",",1)[1])[:len(b)]==b
    for key in ("nodes","skins","meshes","accessors","scenes","scene","animations"):
        assert old.get(key)==doc.get(key),key
    assert old["bufferViews"]==doc["bufferViews"][:len(old["bufferViews"])]
    assert old["images"]==doc["images"][:len(old["images"])]
    assert old["textures"]==doc["textures"][:len(old["textures"])]
    assert old["materials"][0]["pbrMetallicRoughness"]==doc["materials"][0]["pbrMetallicRoughness"]
    return {"source":source.name,"source_sha256":digest(raw),"candidate_sha256":digest(output.read_bytes()),"source_bytes":len(raw),"candidate_bytes":output.stat().st_size,"original_buffer_sha256":digest(b),"normal_png_sha256":digest(normal),"normal_png_bytes":len(normal),"normal_scale":profile,"joint_count":len(doc["skins"][0]["joints"]),"geometry_skin_nodes_accessor_unchanged":True,"original_buffer_prefix_exact":True}

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--source",type=Path,required=True);ap.add_argument("--out",type=Path,required=True)
    args=ap.parse_args();args.out.mkdir(parents=True,exist_ok=True)
    manifest=json.loads((args.source/"manifest.json").read_text()); rows=[]
    for side in ("Left","Right"):
        name=f"02_Combat_Shirt_{side}.gltf"
        source = args.source / "parts" / name if (args.source / "parts" / name).is_file() else args.source / name
        match=next(x for x in manifest["modules"] if Path(x["path"]).name==name)
        assert digest(source.read_bytes())==match["sha256"] and source.stat().st_size==match["bytes"]
        for scale,label in [(0.35,"subtle"),(0.7,"medium")]:
            folder=args.out/label;folder.mkdir(exist_ok=True)
            rows.append(build(source,folder/name,scale))
    (args.out/"source-integrity.json").write_text(json.dumps(rows,indent=2))
    (args.out/"fine-weave.png").write_bytes(weave())
if __name__=="__main__":main()
