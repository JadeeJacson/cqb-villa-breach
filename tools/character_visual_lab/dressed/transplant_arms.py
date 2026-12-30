"""Copy only authored, ordinary arm rotations into the immutable art subset."""
import argparse, copy, hashlib, json, math, struct
from pathlib import Path
from extract_arms import parse

SOURCE_HASH = "fc28c563823c4a4226e2c013f42a8520e28c31efc5d20e3a2df54f4210c92c18"
BONES = {f"{part}_{side}" for side in ("l","r") for part in ("upperarm","lowerarm","hand")}
BONES |= {f"{digit}_{piece}_{side}" for side in ("l","r") for digit in ("index","middle","ring","pinky") for piece in ("01","02","03")}

def transplant(source, baked):
    if hashlib.sha256(source).hexdigest() != SOURCE_HASH:
        raise ValueError("Unexpected neutral source")
    target, binary = parse(source)
    exported, export_binary = parse(baked)
    source_nodes = {node["name"]: index for index,node in enumerate(target["nodes"])}
    baked_nodes = {node["name"]: index for index,node in enumerate(exported["nodes"])}
    def parent_names(doc):
        return {doc["nodes"][child]["name"]: node["name"] for node in doc["nodes"] for child in node.get("children",[])}
    reference_parents, exported_parents = parent_names(target),parent_names(exported)
    joint_names = {target["nodes"][index]["name"] for index in target["skins"][0]["joints"]}
    if joint_names != {exported["nodes"][index]["name"] for index in exported["skins"][0]["joints"]}:
        raise ValueError("Joint set changed")
    for name in joint_names:
        if reference_parents.get(name)!=exported_parents.get(name):
            raise ValueError("Bone parent changed: "+name)
        for key,default in (("translation",[0,0,0]),("scale",[1,1,1]),("rotation",[0,0,0,1])):
            original=target["nodes"][source_nodes[name]].get(key,default)
            candidate=exported["nodes"][baked_nodes[name]].get(key,default)
            error=max(abs(a-b) for a,b in zip(original,candidate))
            if key=="rotation":
                error=min(error,max(abs(a+b) for a,b in zip(original,candidate)))
            if error>1e-5: raise ValueError("Rest transform changed: "+name)
    payload=bytearray(binary)
    target["animations"]=[]
    copied={}
    def copy_accessor(index):
        if index in copied: return copied[index]
        acc=copy.deepcopy(exported["accessors"][index])
        view=copy.deepcopy(exported["bufferViews"][acc["bufferView"]])
        if view.get("buffer")!=0 or view.get("byteStride") or acc.get("sparse"):
            raise ValueError("Unexpected animation accessor")
        start=view.get("byteOffset",0)
        payload.extend(b"\0"*(-len(payload)%4))
        view["byteOffset"]=len(payload)
        payload.extend(export_binary[start:start+view["byteLength"]])
        acc["bufferView"]=len(target["bufferViews"])
        target["bufferViews"].append(view)
        copied[index]=len(target["accessors"])
        target["accessors"].append(acc)
        return copied[index]
    for original in exported["animations"]:
        if original["name"] not in ("OpenHandsIdle","OpenHandsLift"): raise ValueError("Unexpected clip")
        clip={"name":original["name"],"channels":[],"samplers":[]}
        seen=set()
        for channel in original["channels"]:
            name=exported["nodes"][channel["target"]["node"]]["name"]
            if name not in BONES or channel["target"]["path"]!="rotation": continue
            if name in seen: raise ValueError("Duplicate bone")
            seen.add(name)
            sampler=copy.deepcopy(original["samplers"][channel["sampler"]])
            for field in ("input","output"): sampler[field]=copy_accessor(sampler[field])
            clip["channels"].append({"sampler":len(clip["samplers"]),"target":{"node":source_nodes[name],"path":"rotation"}})
            clip["samplers"].append(sampler)
        if seen!=BONES: raise ValueError("Incomplete rotation channels")
        target["animations"].append(clip)
    if {clip["name"] for clip in target["animations"]}!={"OpenHandsIdle","OpenHandsLift"}:raise ValueError("Missing clips")
    target["buffers"][0]["byteLength"]=len(payload)
    payload.extend(b"\x00"*(-len(payload)%4))
    encoded=json.dumps(target,separators=(",",":")).encode()
    encoded+=b" "*(-len(encoded)%4)
    rest=struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(payload),b"BIN\0")+payload
    result=struct.pack("<4sII",b"glTF",2,12+len(rest))+rest
    assert parse(result)[1][:len(binary)]==binary
    return result,{"source_sha256":SOURCE_HASH,"sha256":hashlib.sha256(result).hexdigest(),"bytes":len(result),"unchanged_binary_prefix_bytes":len(binary),"joint_count":len(joint_names),"rotation_channels_per_clip":len(BONES),"clips":[clip["name"] for clip in target["animations"]]}

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("source","baked","output"):parser.add_argument("--"+name,type=Path,required=True)
    args=parser.parse_args()
    if args.output.exists():raise SystemExit("Refusing to overwrite output")
    result,report=transplant(args.source.read_bytes(),args.baked.read_bytes())
    args.output.write_bytes(result)
    args.output.with_suffix(".json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))
