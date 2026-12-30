"""Verify the actual generated GLB files, source textures, palettes and repeatability."""
import argparse,hashlib,json,struct
from pathlib import Path
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--neutral",type=Path,required=True)
parser.add_argument("--sage",type=Path,required=True)
parser.add_argument("--repeat",type=Path,required=True)
parser.add_argument("--neutral-renders",type=Path,required=True)
parser.add_argument("--sage-renders",type=Path,required=True)
parser.add_argument("--godot-log",type=Path,required=True)
parser.add_argument("--output",type=Path,required=True)
args=parser.parse_args()
def sha(data):return hashlib.sha256(data).hexdigest()
def parse(data):
    magic,version,size,n,tag=struct.unpack_from("<4sIIII",data)
    assert magic==b"glTF" and version==2 and size==len(data)
    return json.loads(data[20:20+n]),data[28+n:]
def fabric(model):
    return next(m["pbrMetallicRoughness"] for m in model["materials"] if "Fabric082A" in m["name"])
neutral=json.loads((args.neutral/"bench-report.json").read_text())
sage=json.loads((args.sage/"bench-report.json").read_text())
expected=sage["source_textures"]
assert neutral["source_textures"]==expected
results=[]
for palette,folder,report,renders in (("neutral",args.neutral,neutral,args.neutral_renders),("sage",args.sage,sage,args.sage_renders)):
    for result in report["results"]:
        filename=f"upholstered-bench-{result['quality']}.glb"
        data=(folder/filename).read_bytes()
        assert sha(data)==result["sha256"] and len(data)==result["bytes"]
        model,bin_data=parse(data)
        assert len(model["meshes"])==len(model["materials"])==5
        triangles=sum(model["accessors"][p["indices"]]["count"]//3 for mesh in model["meshes"] for p in mesh["primitives"])
        assert triangles==result["triangles"]
        assert not model.get("animations") and not model.get("skins")
        assert not model.get("extensions",{}).get("KHR_lights_punctual")
        assert all(not m.get("emissiveFactor") or max(m["emissiveFactor"])==0 for m in model["materials"])
        textures={}
        for image in model["images"]:
            view=model["bufferViews"][image["bufferView"]]
            offset=view.get("byteOffset",0)
            textures[image["name"]+".webp"]=sha(bin_data[offset:offset+view["byteLength"]])
        assert textures==expected
        assert (args.repeat/palette/filename).read_bytes()==data
        if palette=="sage":
            original,original_bin=parse((args.neutral/filename).read_bytes())
            assert original_bin==bin_data
            assert fabric(model).pop("baseColorFactor")==[.42,.55,.48,1.]
            assert model==original,"Sage must change only one baseColorFactor"
        else:
            assert fabric(model).get("baseColorFactor",[1,1,1,1])==[1,1,1,1]
        result["palette"]=palette
        result["embedded_source_images"]=textures
        result["repeat_identical"]=True
        result["renders"]={view:sha((renders/Path(filename).stem/(view+".png")).read_bytes()) for view in ("wide","detail")}
        results.append(result)
assert all(r["bounds_metres"]==results[0]["bounds_metres"] for r in results)
log=args.godot_log.read_text()
assert "4.7.2.stable.official.ed1daf0bf" in log and "UPHOLSTERED_BENCH_ART_CONTRACT 104/104" in log
assert not any(word in log for word in ("ERROR","WARNING","FAIL"))
evidence={"source_textures":expected,"results":results,"palette_ab":"only textile baseColorFactor; BIN and all other GLB JSON identical","render":{"engine":"Blender 4.3.2 Cycles CPU","resolution":[1000,720],"samples":48,"seed":27,"native_gpu":False},"godot":{"version":"4.7.2.stable.official.ed1daf0bf","headless_contract":"104/104","log_sha256":sha(log.encode()),"scope":"actual independent gallery asset load, not native rendering"}}
args.output.write_text(json.dumps(evidence,indent=2)+"\n")
print("Verified four independent variants, all actual source textures, identical BIN between palettes, duplicate builds, eight renders and engine contract")
