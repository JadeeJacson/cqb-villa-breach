"""Compose the two accepted independent art-material candidates without recompressing geometry."""
import argparse
import copy
import hashlib
import json
import struct
from pathlib import Path

from skin_micro_surface import parse

SKIN_HASH="25679bb1a4b0ba12500ee7ab00ba9523164bce50dafcc982c6ec35257ee37971"
EYE_HASH="34e68c1b8eeec84b95ccdc2126434c92517c006fa5fe09791a4ec02da95dd521"
BASE_HASH="cd43caec6c0d201631105e533b0972a1e3c8cd5338ffa8735d93fa76961918f0"
ORIGINAL_BYTES=21235496


def compose(skin:bytes, eyes:bytes):
    if hashlib.sha256(skin).hexdigest()!=SKIN_HASH or hashlib.sha256(eyes).hexdigest()!=EYE_HASH:
        raise ValueError("Expected the exact E1 and E2 independent candidates")
    skin_doc,skin_bin=parse(skin)
    eye_doc,eye_bin=parse(eyes)
    allowed_differences={"materials","bufferViews","images","textures","buffers"}
    if {k:v for k,v in skin_doc.items() if k not in allowed_differences}!={k:v for k,v in eye_doc.items() if k not in allowed_differences}:
        raise ValueError("Source ordinary pose, skin, mesh or accessor differs")
    for name in ("bufferViews","images","textures"):
        if skin_doc[name][:len(eye_doc[name])]!=eye_doc[name]:
            raise ValueError("Original texture or buffer references differ")
    if skin_bin[:len(eye_bin)]!=eye_bin:
        raise ValueError("Original conservative source bytes differ")
    changed=copy.deepcopy(skin_doc)
    target_indices=[i for i,m in enumerate(changed["materials"]) if m.get("name")=="Human.low-poly"]
    if len(target_indices)!=1:raise ValueError("Expected one named eye material")
    index=target_indices[0]
    target=changed["materials"][index]
    source=eye_doc["materials"][index]
    if target["pbrMetallicRoughness"]["roughnessFactor"]!=0.699999988079071 or source["pbrMetallicRoughness"]["roughnessFactor"]!=0.24:
        raise ValueError("Unexpected source eye parameter")
    target["pbrMetallicRoughness"]["roughnessFactor"]=source["pbrMetallicRoughness"]["roughnessFactor"]
    if target!=source:
        raise ValueError("Unexpected eye material disagreement")
    if any(m!=skin_doc["materials"][i] for i,m in enumerate(changed["materials"]) if i!=index):
        raise ValueError("Only eye material may change")
    document=json.dumps(changed,separators=(",",":")).encode()
    document+=b" "*(-len(document)%4)
    chunks=struct.pack("<I4s",len(document),b"JSON")+document+struct.pack("<I4s",len(skin_bin),b"BIN\0")+skin_bin
    result=struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks
    after,binary=parse(result)
    assert binary==skin_bin and after==changed
    assert all(after[k]==skin_doc[k] for k in skin_doc if k!="materials")
    return result,{
        "source_conservative_sha256":BASE_HASH,"skin_sha256":SKIN_HASH,"eye_sha256":EYE_HASH,
        "output_sha256":hashlib.sha256(result).hexdigest(),"bytes":len(result),
        "original_d2b_bytes":ORIGINAL_BYTES,"reduction_percent":100*(1-len(result)/ORIGINAL_BYTES),
        "skin_binary_bytes_unchanged":len(skin_bin),"original_conservative_binary_prefix_bytes":len(eye_bin),
        "only_changed_material":"Human.low-poly","roughness":0.24,"geometry_animation_unchanged":True,
    }


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skin",type=Path,required=True)
    parser.add_argument("--eyes",type=Path,required=True)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    if args.output.exists() or args.output.with_suffix(".json").exists():raise SystemExit("Refuse overwrite")
    result,report=compose(args.skin.read_bytes(),args.eyes.read_bytes())
    args.output.write_bytes(result)
    args.output.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
if __name__=="__main__":
    main()
