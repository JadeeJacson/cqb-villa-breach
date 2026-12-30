"""Independent ordinary portrait eye/hair scalar material alternatives."""
import argparse,hashlib,json,struct
from pathlib import Path
from skin_micro_surface import parse

SOURCE="cd43caec6c0d201631105e533b0972a1e3c8cd5338ffa8735d93fa76961918f0"
PROFILES={
    "eye_24":("Human.low-poly",{"roughnessFactor":0.24},{}),
    "eye_40":("Human.low-poly",{"roughnessFactor":0.4},{}),
    "hair_matte":("Human.short01",{"roughnessFactor":0.85},{}),
    "hair_mask20":("Human.short01",{},{"alphaMode":"MASK","alphaCutoff":0.2}),
}
def build(raw,profile):
    if hashlib.sha256(raw).hexdigest()!=SOURCE:raise ValueError("Only pinned ordinary portrait art source accepted")
    original,binary=parse(raw)
    doc,_=parse(raw)
    name,pbr,fields=PROFILES[profile]
    materials=[material for material in doc["materials"] if material.get("name")==name]
    if len(materials)!=1:raise ValueError("Missing named source material")
    material=materials[0]
    material["pbrMetallicRoughness"].update(pbr)
    material.update(fields)
    encoded=json.dumps(doc,separators=(",",":")).encode()
    encoded+=b" "*(-len(encoded)%4)
    body=struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(binary),b"BIN\0")+binary
    result=struct.pack("<4sII",b"glTF",2,12+len(body))+body
    after,data=parse(result)
    assert data==binary
    assert {k:v for k,v in original.items() if k!="materials"}=={k:v for k,v in after.items() if k!="materials"}
    for previous,current in zip(original["materials"],after["materials"]):
        if previous.get("name")!=name:assert previous==current
    return result,{"source_sha256":SOURCE,"candidate_sha256":hashlib.sha256(result).hexdigest(),"profile":profile,"bytes":len(result),"unchanged_bin_bytes":len(binary),"material":name,"pbr":pbr,"fields":fields}
if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source",type=Path,required=True)
    parser.add_argument("--profile",choices=PROFILES,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    if args.output.exists():raise SystemExit("Refuse existing output")
    data,report=build(args.source.read_bytes(),args.profile)
    args.output.write_bytes(data)
    args.output.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
