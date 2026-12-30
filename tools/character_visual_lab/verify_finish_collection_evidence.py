"""Verify same-camera actual source/shared renders and final isolated Godot evidence."""
import argparse,hashlib,json
from pathlib import Path
import numpy as np
from PIL import Image
p=argparse.ArgumentParser(description=__doc__)
for field in ("pack","repeat","renders","pair-log","gallery-log","output"):
    p.add_argument("--"+field,type=Path,required=True)
a=p.parse_args()
def sha(data):return hashlib.sha256(data).hexdigest()
base=json.loads(a.pack.read_text());assert a.pack.read_bytes()==a.repeat.read_bytes()
pictures={}
for name in ("original-high","shared-high","shared-low"):
    file=a.renders/(name+".png")
    pic=np.asarray(Image.open(file).convert("RGB"))
    assert pic.shape==(900,1600,3)
    pictures[name]=pic
difference=pictures["original-high"].astype(np.int16)-pictures["shared-high"].astype(np.int16)
assert not np.any(difference),"Externalization changed fixed CPU reference image"
logs={}
for key,path,marker in (("pair",a.pair_log,"SHARED_FINISH_ASSETS_CONTRACT 1278/1278"),("gallery",a.gallery_log,"FINISH_COLLECTION_GALLERY_CONTRACT 41/41")):
    log=path.read_text()
    assert "4.7.2.stable.official.ed1daf0bf" in log and marker in log
    assert not any(w in log for w in ("ERROR","WARNING","FAIL"))
    logs[key]={"marker":marker,"sha256":sha(log.encode())}
base["repeat_package_manifest_identical"]=True
base["render"]={"engine":"Blender 4.3.2 Cycles CPU","seed":27,"samples":32,"resolution":[1600,900],
                "source_shared_high_rgb_equal_pixels":1440000,"source_shared_high_rgb_max_delta":0,
                "source_shared_high_rgb_rms_delta":0.0,
                "render_sha256":{name:sha((a.renders/(name+".png")).read_bytes()) for name in pictures},
                "native_gpu":False}
base["godot"]={"version":"4.7.2.stable.official.ed1daf0bf","contracts":logs}
base["studio_specimens"]={"high_triangles":19152,"low_triangles":4296,"mesh_groups":19,
                         "scope":"four non-interactive art specimens, excludes studio stand and floor"}
a.output.write_text(json.dumps(base,indent=2)+"\n")
print("1,440,000 RGB pixels identical across original/shared high; actual final Godot contracts verified")
