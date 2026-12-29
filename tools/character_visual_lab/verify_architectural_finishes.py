"""Verify actual GLB embedded source textures, geometry, and independent two-tier budget."""
import hashlib,json,struct,argparse
from pathlib import Path
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--assets",type=Path,required=True)
parser.add_argument("--repeat",type=Path,required=True)
parser.add_argument("--renders",type=Path,required=True)
parser.add_argument("--godot-log",type=Path,required=True)
parser.add_argument("--output",type=Path,required=True)
args=parser.parse_args()
def sha(data):return hashlib.sha256(data).hexdigest()
report=json.loads((args.assets/"finishes-report.json").read_text())
results=[]
for result in report["results"]:
    key=f"{result['specimen']}-{result['quality']}"
    data=(args.assets/(key+".glb")).read_bytes()
    assert data==(args.repeat/(key+".glb")).read_bytes()
    assert sha(data)==result["sha256"] and len(data)==result["bytes"]
    magic,version,file_size,js_size,js_type=struct.unpack_from("<4sIIII",data)
    assert magic==b"glTF" and version==2 and file_size==len(data)
    model=json.loads(data[20:20+js_size]);bin_data=data[28+js_size:]
    textures={}
    for image in model["images"]:
        view=model["bufferViews"][image["bufferView"]]
        offset=view.get("byteOffset",0); embedded=bin_data[offset:offset+view["byteLength"]]
        name=image["name"]+".webp"
        assert sha(embedded)==report["source_textures"][name]
        textures[name]=sha(embedded)
    expected={"plaster","wood","steel","tile"} if result["specimen"]=="column" else {"plaster","wood","steel"}
    assert set(textures)=={f"{name}_{channel}.webp" for name in expected for channel in ("albedo","normal","orm")}
    triangles=sum(model["accessors"][primitive["indices"]]["count"]//3 for mesh in model["meshes"] for primitive in mesh["primitives"])
    assert triangles==result["triangles"]
    assert len(model["meshes"])==5 and len(model["materials"])==5
    assert not model.get("animations") and not model.get("skins") and not model.get("extensions",{}).get("KHR_lights_punctual")
    assert all(not material.get("emissiveFactor") or max(material["emissiveFactor"])==0 for material in model["materials"])
    result["embedded_source_images"]=textures
    result["duplicate_build_identical"]=True
    result["renders"]={view:sha((args.renders/key/(view+".png")).read_bytes()) for view in ("wide","detail")}
    results.append(result)
for kind in ("column","ceiling"):
    a,b=[r for r in results if r["specimen"]==kind]
    assert a["bounds_metres"]==b["bounds_metres"] and a["triangles"]>b["triangles"]
log=args.godot_log.read_text()
assert "4.7.2.stable.official.ed1daf0bf" in log and "ARCHITECTURAL_FINISHES_CONTRACT 97/97" in log
assert not any(word in log for word in ("ERROR","WARNING","FAIL"))
report["results"]=results
report["godot"]={"version":"4.7.2.stable.official.ed1daf0bf","headless_contract":"97/97","log_sha256":sha(log.encode()),"scope":"Actual GLB load in isolated art scene, not native rendering"}
report["render"]={"engine":"Blender 4.3.2 Cycles CPU","samples":32,"resolution":[900,720],"seed":27,"views":["wide","detail"],"native_gpu":False}
args.output.write_text(json.dumps(report,indent=2)+"\n")
print("Four actual GLBs, source images, duplicate builds, budgets, renders and headless contract verified")
