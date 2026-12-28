"""Create optional matching noninteractive costume colorways for two verified art GLBs."""
import argparse
import copy
import hashlib
import json
from pathlib import Path
import struct

SOURCES={
    "body":("human-motion-near-art.glb","22148468204ba1d4af04adffb33be41f21bb7dc40ce9c89109d406589937f06c"),
    "arms":("human-arms-skin-fine.glb","f581f5591438be53bdc3be4babbf9ab28b8bd2e6be0a49423f855d6c39fbc544"),
}
CLOTH_HASH="9fbcf4e838bd67f03c5d27a406d46b5d597d4b045f3b3bf267b2fffd98bf95ff"
PROFILES={
    "warm-slate":[1.0,.94,.66,1.0],
    "graphite":[.78,.65,.49,1.0],
}
def sha(blob): return hashlib.sha256(blob).hexdigest()

def decode(blob):
    magic,version,total=struct.unpack_from("<4sII",blob)
    if (magic,version,total)!=(b"glTF",2,len(blob)):raise ValueError("wrong GLB")
    length,kind=struct.unpack_from("<I4s",blob,12)
    if kind!=b"JSON":raise ValueError("missing JSON")
    offset=20+length
    binlen,binkind=struct.unpack_from("<I4s",blob,offset)
    if binkind!=b"BIN\0" or offset+8+binlen!=len(blob):raise ValueError("wrong BIN")
    return json.loads(blob[20:offset]),blob[offset+8:]

def encode(doc,binary):
    raw=json.dumps(doc,separators=(",",":"),ensure_ascii=False).encode("utf-8")
    raw+=b" "*(-len(raw)%4)
    return struct.pack("<4sII",b"glTF",2,28+len(raw)+len(binary))+struct.pack("<I4s",len(raw),b"JSON")+raw+struct.pack("<I4s",len(binary),b"BIN\0")+binary

def build(source,profile):
    doc,binary=decode(source)
    result=copy.deepcopy(doc)
    matches=[i for i,m in enumerate(result["materials"]) if m.get("name")=="Human.male_casualsuit01"]
    if len(matches)!=1:raise ValueError("expected one shared costume material")
    m=matches[0]
    pbr=result["materials"][m]["pbrMetallicRoughness"]
    source_texture=doc["textures"][pbr["baseColorTexture"]["index"]]
    image=doc["images"][source_texture["source"]]
    view=doc["bufferViews"][image["bufferView"]]
    offset=view.get("byteOffset",0)
    if sha(binary[offset:offset+view["byteLength"]])!=CLOTH_HASH:raise ValueError("wrong shared source cloth")
    if pbr.get("baseColorFactor",[1,1,1,1])!=[1,1,1,1]:raise ValueError("unexpected original factor")
    pbr["baseColorFactor"]=PROFILES[profile]
    output=encode(result,binary)
    actual,actual_binary=decode(output)
    restored=copy.deepcopy(actual)
    del restored["materials"][m]["pbrMetallicRoughness"]["baseColorFactor"]
    if actual_binary!=binary or restored!=doc:raise ValueError("non-color data changed")
    return output,{"source_sha256":sha(source),"output_sha256":sha(output),"file_bytes":len(output),"source_bytes":len(source),"bin_sha256":sha(binary),"bin_bytes":len(binary),"material_index":m,"original_texture_sha256":CLOTH_HASH,"linear_factor":PROFILES[profile]}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-dir",type=Path,required=True)
    parser.add_argument("--out",type=Path,required=True)
    args=parser.parse_args()
    args.out.mkdir(parents=True,exist_ok=True)
    records={}
    for kind,(name,expected) in SOURCES.items():
        source=(args.source_dir/name).read_bytes()
        if sha(source)!=expected:raise ValueError(f"wrong pinned {kind} source")
        for profile in PROFILES:
            output,record=build(source,profile)
            if output!=build(source,profile)[0]:raise ValueError("nonrepeatable file")
            file=f"{kind}-{profile}.glb"
            (args.out/file).write_bytes(output)
            records[file]=record
    (args.out/"colorway-manifest.json").write_text(json.dumps(records,indent=2)+"\n")
if __name__=="__main__":main()
