"""Surgical repair of the seven already authored floor slabs, not a rebuild.

Only the unique four top vertices of each un-bevelled rectangular piece may
change UV and normal. No other binary bytes or structural glTF data are touched.
"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import struct
from repair_villa_lathe_uv import access, decode

ROOT=Path(__file__).resolve().parents[2]
ANCHORS={
    "FloorLiving":(-4,1),"FloorDining":(-4,1),
    "FloorEntry":(-2,6.5),"FloorGallery":(-2,6.5),"FloorLower":(-2,6.5),
    "FloorUpperGallery":(3,-3.9),"FloorUpper":(3,-3.9),
}
SOURCE_SHA="97e6784bccc1f2edc2d616bde13fca777ebd49940eb00ffcc8f48c2dc275b807"
SOURCE_SCRIPT="tools/art/build_villa_living.py"
TILE=3.2
def sha(data):return hashlib.sha256(data).hexdigest()
def location(doc,i,j):
    a=doc["accessors"][i];v=doc["bufferViews"][a["bufferView"]]
    assert a["componentType"]==5126 and v.get("buffer",0)==0
    width={"VEC2":8,"VEC3":12}[a["type"]]
    return v.get("byteOffset",0)+a.get("byteOffset",0)+j*v.get("byteStride",width)
def repair(data):
    doc=json.loads(data);prefix,raw=decode(doc)
    buf=bytearray(raw)
    seen=set();reports={}
    for node in doc["nodes"]:
        name=node["name"].removeprefix("surfaces__")
        assert name in ANCHORS and name not in seen and set(node)<= {"name","mesh","translation","extras"},name
        seen.add(name)
        p,=doc["meshes"][node["mesh"]]["primitives"]
        a=p["attributes"];assert set(a)=={"POSITION","NORMAL","TEXCOORD_0"}
        positions=access(doc,raw,a["POSITION"]);uv=access(doc,raw,a["TEXCOORD_0"])
        idx=[v[0] for v in access(doc,raw,p["indices"])]
        assert len(idx)==36
        top_y=max(p[1] for p in positions)
        top=[];other=[]
        for i in range(0,len(idx),3):
            tri=idx[i:i+3]
            (top if all(abs(positions[j][1]-top_y)<1e-5 for j in tri) else other).extend(tri)
        vertices=set(top)
        assert len(top)==6 and len(vertices)==4 and not vertices.intersection(other),name
        ax,az=ANCHORS[name];ox,_,oz=node["translation"]
        changed=0
        for j in vertices:
            x,_,z=positions[j]
            target=((x+ox-ax)/TILE,1+(z+oz-az)/TILE)
            # Reject surprise authoring charts instead of repurposing them.
            old=(x/TILE,1+z/TILE)
            assert all(abs(u-v)<1e-5 for u,v in zip(uv[j],old)) or all(abs(u-v)<1e-5 for u,v in zip(uv[j],target)),name
            new_uv=struct.pack("<2f",*target)
            off=location(doc,a["TEXCOORD_0"],j)
            if buf[off:off+8]!=new_uv:changed+=1
            buf[off:off+8]=new_uv
            off=location(doc,a["NORMAL"],j)
            buf[off:off+12]=struct.pack("<3f",0,1,0)
        reports[name]={"top_vertices":len(vertices),"phase_changed_vertices":changed,"anchor_xz":[ax,az]}
    assert seen==set(ANCHORS)
    doc["buffers"][0]["uri"]=prefix+","+base64.b64encode(buf).decode("ascii")
    return (json.dumps(doc,ensure_ascii=False,separators=(",",":"),sort_keys=True)+"\n").encode(),reports

def apply(folder):
    file=folder/"surfaces.gltf";manifest_path=folder/"manifest.json"
    prior=file.read_bytes();manifest=json.loads(manifest_path.read_bytes())
    row=next(r for r in manifest["assets"] if r["id"]=="surfaces")
    assert sha(prior)==row["sha256"] and len(prior)==row["bytes"] and row["triangles"]==84
    new,report=repair(prior)
    if sha(prior)!=SOURCE_SHA:
        assert prior==new and manifest["floor_top_chart_repair"]["to_sha256"]==sha(prior)
        print("Floor charts are already repaired");return
    row["sha256"]=sha(new);row["bytes"]=len(new)
    manifest["source_sha256"][SOURCE_SCRIPT]=sha((ROOT/SOURCE_SCRIPT).read_bytes())
    manifest["floor_top_chart_repair"]={
        "tool":"tools/art/repair_villa_floor_charts.py",
        "tool_sha256":sha(Path(__file__).read_bytes()),
        "from_sha256":sha(prior),"to_sha256":sha(new),
        "geometry_origin":"Original floor indices, positions, transforms and sides preserved. Only four top vertex UV/normal pairs per slab updated.",
        "floors":report,
    }
    # Validate staged JSON before replacing the narrow pair of files.
    for path,body in [(file,new),(manifest_path,(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n").encode())]:
        temporary=path.with_name(path.name+".floor-chart.tmp");temporary.write_bytes(body);temporary.replace(path)
    print(json.dumps(report,indent=2))

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--directory",type=Path,default=ROOT/"assets/environment/villa_living")
    apply(p.parse_args().directory)
