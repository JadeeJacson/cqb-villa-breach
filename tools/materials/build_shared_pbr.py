#!/usr/bin/env python3
"""Recreate shared PBR set from official ambientCG CC0 1K-JPG ZIPs.
No network side effects by default: pass the directory of downloaded source archives.
Requires Pillow. Output files are native Godot importable WebP.
"""
import argparse, hashlib, io, json, zipfile
from pathlib import Path
from PIL import Image

ASSETS = {
    "tile": ("Tiles078", 1024),
    "service_tile": ("Tiles085", 1024),
    "plaster": ("Plaster001", 768),
    "steel": ("Metal010", 512),
    "wood": ("Wood062", 768),
    "fabric": ("Fabric082A", 512),
    "cardboard": ("Cardboard001", 512),
    "concrete": ("Concrete026", 512),
}
def sha(data): return hashlib.sha256(data).hexdigest()
def image(archive, name, size, mode, default=None):
    names=[f for f in archive.namelist() if ("_"+name+".") in f]
    if not names:
        if default is None: raise ValueError("missing "+name)
        return Image.new(mode,(size,size),default)
    return Image.open(io.BytesIO(archive.read(names[0]))).convert(mode).resize((size,size),Image.Resampling.LANCZOS)
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    sources={}
    for key,(asset,size) in ASSETS.items():
        path=args.archives/(asset+".zip")
        if asset=="Plaster001" and not path.exists():path=args.archives/"plaster.zip"
        source=path.read_bytes()
        with zipfile.ZipFile(io.BytesIO(source)) as archive:
            base=image(archive,"Color",size,"RGB")
            normal=image(archive,"NormalGL",size,"RGB")
            rough=image(archive,"Roughness",size,"L")
            ao=image(archive,"AmbientOcclusion",size,"L",255)
            metal=image(archive,"Metalness",size,"L",0)
            # Packed ORM uses linear channels: AO/Roughness/Metalness.
            orm=Image.merge("RGB",(ao,rough,metal))
            files={}
            for name,tex,q in [("albedo",base,84),("normal",normal,92),("orm",orm,92)]:
                dest=args.output/(key+"_"+name+".webp")
                tex.save(dest,"WEBP",quality=q,method=6)
                files[dest.name]={"sha256":sha(dest.read_bytes()),"bytes":dest.stat().st_size}
            sources[key]={"asset":asset,"source_url":"https://ambientcg.com/a/"+asset,"download_url":"https://ambientcg.com/get?file="+asset+"_1K-JPG.zip","source_sha256":sha(source),"resolution":size,"files":files}
    (args.output/"manifest.json").write_text(json.dumps({"license":"CC0-1.0","license_url":"https://docs.ambientcg.com/license/","channels":"albedo sRGB, normal OpenGL, ORM linear RGB","sources":sources},ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
if __name__=="__main__":main()
