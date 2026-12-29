"""Metre-scale walnut UVs for 12 original decorative chair cylinders.

The default Blender cylinder atlas folds the cap circles into half a unit
square and spans an entire texture around every circumference, regardless of
radius. Preserve these seam locations and the original geometry; scale the
existing charts to the actual faceted perimeter, length, and radius.
"""
from __future__ import annotations
import argparse
import base64
import collections
import hashlib
import json
import math
from pathlib import Path
import struct
from repair_villa_lathe_uv import access,decode
from villa_bentwood_uv import transform

ROOT=Path(__file__).resolve().parents[2]
TILE=1.3
SOURCE="tools/art/build_villa_living.py"
HELPER="tools/art/villa_wood_rod_uv.py"
ORIGINAL={
 "armchair":"1fa0ab6b54a32b8bc87eeff69b8c5d7b79d6d65f7d52e1e66d83b07614fcf977",
 "dining_chair":"ec056ae16d40fba56d0211e12d6f0f2d758f0a1a2fdd309c2bc4b3241df09c1e",
}
TRIS={"armchair":2820,"dining_chair":2384}

def sha(b):return hashlib.sha256(b).hexdigest()
def subtract(a,b):return tuple(x-y for x,y in zip(a,b))
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def center(a,b):return tuple((x+y)*.5 for x,y in zip(a,b))

def rod_specs(asset):
    """Only the original freestanding furnishings, not architectural trim."""
    if asset=="armchair":
        yield from (((x*1.1,0,z*1.12),(x,.44,z),.023,16) for x in (-.31,.31) for z in (-.30,.28))
        yield from (((x,.41,.19),(x,.71,.23),.025,16) for x in (-.38,.38))
    elif asset=="dining_chair":
        yield from (((x*1.15,0,z*1.20),(x,.46,z),.018,16) for x in (-.20,.20) for z in (-.20,.20))
        yield from (((x,.45,.19),(x,.74,.25),.014,12) for x in (-.22,.22))
    else:raise ValueError("unrecognized decorative asset")

def rechart(uv,a,b,radius,sectors):
    u,v=uv
    c=center(a,b)
    # Stable prototype-local grain phase; neighboring legs do not all start on
    # the same texel. Existing repeat-enabled walnut texture is unchanged.
    pu=.25+.2*c[0]+.13*c[2]
    pv=.35+.21*c[1]+.07*c[2]
    if v<=.505:
        assert -1e-5<=u<=1.00001 and -1e-5<=v<=.50001
        perimeter=2*sectors*radius*math.sin(math.pi/sectors)
        return pu+u*perimeter/TILE,pv+v*2*math.dist(a,b)/TILE
    cx=.25 if u<.5 else .75
    assert abs(math.hypot(u-cx,v-.75)-.24)<2e-5
    # Keep the regular disk's planar scale. This is the existing walnut map,
    # not a new end-grain texture.
    return pu+(u-cx)*radius/(.24*TILE),pv+(v-.75)*radius/(.24*TILE)

def author_uv(ob,a,b,radius,sectors):
    """Apply to actual Blender's unmodified generated cylinder UV atlas."""
    mesh=ob.data;layer=mesh.uv_layers.active
    for loop in mesh.loops:
        old=layer.data[loop.index].uv
        u,v=rechart((old.x,1-old.y),a,b,radius,sectors)
        layer.data[loop.index].uv=(u,1-v)

def groups(positions,indices):
    keys=[tuple(round(x*1e6) for x in p) for p in positions]
    parents={k:k for k in keys}
    def find(k):
        while k!=parents[k]:
            parents[k]=parents[parents[k]];k=parents[k]
        return k
    for i in range(0,len(indices),3):
        a,b,c=[keys[j] for j in indices[i:i+3]]
        parents[find(b)]=find(a);parents[find(c)]=find(a)
    result=collections.defaultdict(list)
    for i in range(0,len(indices),3):result[find(keys[indices[i]])].append(i)
    return list(result.values()),keys

def selected_components(asset,positions,indices,node):
    """Pin each actual cylinder to a specific original authored endpoint pair."""
    components,keys=groups(positions,indices)
    def actual(p):
        return transform(p,node) if "rotation" in node else tuple(a+b for a,b in zip(p,node.get("translation",(0,0,0))))
    result=[];used=set()
    for a,b,r,n in rod_specs(asset):
        candidates=[]
        c=center(a,b)
        for j,component in enumerate(components):
            if j in used or len(component)!=4*n-4:continue
            verts={indices[i+k] for i in component for k in range(3)}
            weld={keys[v]:v for v in verts}
            if len(weld)!=2*n:continue
            pts=[actual(positions[v]) for v in weld.values()]
            centre=tuple(sum(p[k] for p in pts)/len(pts) for k in range(3))
            if math.dist(centre,c)>1e-5:continue
            length=math.dist(a,b);axis=tuple(d/length for d in subtract(b,a))
            for p in pts:
                v=subtract(p,c);h=dot(v,axis)
                assert abs(abs(h)-length/2)<2e-6
                normal=tuple(x-h*y for x,y in zip(v,axis))
                assert abs(math.sqrt(dot(normal,normal))-r)<2e-6
            candidates.append((j,component,verts,a,b,r,n))
        if len(candidates)!=1:raise ValueError(f"{asset}: unexpected rod topology at {c}")
        candidate,component,verts,a,b,r,n=candidates[0];used.add(candidate)
        result.append((component,verts,a,b,r,n))
    return result

def patch(data,asset):
    doc=json.loads(data);prefix,raw=decode(doc);buf=bytearray(raw)
    node,=[n for n in doc["nodes"] if n.get("name")==asset+"__VL_Walnut"]
    assert set(node)<={"name","mesh","translation","rotation","extras"}
    p,=doc["meshes"][node["mesh"]]["primitives"]
    a=p["attributes"];assert set(a)=={"POSITION","NORMAL","TEXCOORD_0"}
    positions,uv,index=(access(doc,raw,i) for i in (a["POSITION"],a["TEXCOORD_0"],p["indices"]))
    idx=[i[0] for i in index]
    components=selected_components(asset,positions,idx,node)
    accessor=doc["accessors"][a["TEXCOORD_0"]];view=doc["bufferViews"][accessor["bufferView"]]
    assert accessor["componentType"]==5126 and accessor["type"]=="VEC2" and "min" not in accessor and "max" not in accessor
    off=view.get("byteOffset",0)+accessor.get("byteOffset",0)
    stride=view.get("byteStride",8)
    all_verts=set();triangles=0
    for group,verts,a,b,r,n in components:
        assert not all_verts.intersection(verts)
        all_verts.update(verts);triangles+=len(group)
        sides=[j for j in verts if uv[j][1]<=.505]
        caps=verts-set(sides)
        assert len(sides)==2*(n+1) and len(caps)==2*n
        assert abs(min(uv[j][0] for j in sides))<1e-5 and abs(max(uv[j][0] for j in sides)-1)<1e-5
        assert abs(min(uv[j][1] for j in sides))<1e-5 and abs(max(uv[j][1] for j in sides)-.5)<1e-5
        for j in verts:
            buf[off+stride*j:off+stride*j+8]=struct.pack("<2f",*rechart(uv[j],a,b,r,n))
    doc["buffers"][0]["uri"]=prefix+","+base64.b64encode(buf).decode("ascii")
    output=(json.dumps(doc,ensure_ascii=False,separators=(",",":"),sort_keys=True)+"\n").encode()
    return output,{"rods":len(components),"triangles":triangles,"uv_vertices":len(all_verts)}

def apply(folder):
    man=folder/"manifest.json";manifest=json.loads(man.read_bytes())
    prior_record=manifest.get("wood_rod_uv_repair")
    staged=[];reports={}
    for asset,old_sha in ORIGINAL.items():
        file=folder/(asset+".gltf");data=file.read_bytes()
        row=next(r for r in manifest["assets"] if r["id"]==asset)
        assert sha(data)==row["sha256"] and len(data)==row["bytes"] and row["triangles"]==TRIS[asset]
        if prior_record is not None:
            assert prior_record["assets"][asset]["to_sha256"]==sha(data)
            continue
        assert sha(data)==old_sha,(asset,"unrecognized original asset")
        new,report=patch(data,asset)
        assert new!=data and len(new)==len(data)
        row["sha256"]=sha(new);row["bytes"]=len(new)
        reports[asset]={**report,"from_sha256":old_sha,"to_sha256":sha(new)}
        staged.append((file,new))
    if prior_record is not None:
        print("Wooden rod UVs already repaired");return
    for path in (SOURCE,HELPER):manifest["source_sha256"][path]=sha((ROOT/path).read_bytes())
    manifest["wood_rod_uv_repair"]={"tool":HELPER,"tool_sha256":sha(Path(__file__).read_bytes()),
        "geometry_origin":"Only original cylinder atlas UV coordinates rescaled. Existing positions, normals, indices, seam topology, material maps and authored placements remain.",
        "assets":reports}
    staged.append((man,(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n").encode()))
    for file,data in staged:
        temp=file.with_name(file.name+".wood-rod.tmp");temp.write_bytes(data);temp.replace(file)
    print(json.dumps(reports,indent=2))

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--directory",type=Path,default=ROOT/"assets/environment/villa_living")
    apply(p.parse_args().directory)
