"""Physical-size curved plywood UV charts for the existing Villa dining chair.

The source authoring function and the narrow repair of the original exported
mesh share one mapping. No positions, normals, physical geometry, material
settings or placements are authored here. The original 1.3 m walnut tile
continues along the curved shell, and the thin edge has its own surface chart.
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
from repair_villa_lathe_uv import access,decode,FMT,N,f32

ROOT=Path(__file__).resolve().parents[2]
ORIGINAL="8cdc0457cd747361c90b21ea5b0023257c03774e6fd09b43b679c996c5149a82"
SOURCE="tools/art/build_villa_living.py"
HELPER="tools/art/villa_bentwood_uv.py"
TILE=1.3

def sha(b):return hashlib.sha256(b).hexdigest()

def curve_coords(point):
    """Runtime axes: x along width, y up, z out from the original chair.

    Use arc length on the original ellipse, slant-height, and an approximate
    signed normal-depth coordinate. The broad faces use the first two; the
    thin edges use depth instead of collapsing it onto the broad face.
    """
    x,y,z=point
    angle=math.asin(max(-1.,min(1.,x/.325)))
    # Simpson integral of the authored ellipse's arc-speed, anchored at centre.
    step=angle/32
    speed=lambda a:math.hypot(.325*math.cos(a),.235*math.sin(a))
    s=step/3*sum((1 if i in (0,32) else 4 if i%2 else 2)*speed(step*i) for i in range(33))
    slope=-.235/.325*math.tan(angle)
    depth=(z-(.10+.235*math.cos(angle)+(y-.64)*.22))/math.sqrt(1+slope*slope+.22**2)
    height=.75+(y-.75)*math.sqrt(1+.22**2)
    return s,height,depth

def area_normal(points):
    # Polygon (or triangle) vector area in the unfolded 3D chart coordinates.
    return tuple(sum(a[(i+1)%3]*b[(i+2)%3]-a[(i+2)%3]*b[(i+1)%3]
                     for a,b in zip(points,points[1:]+points[:1])) for i in range(3))

def chart(points):
    q=list(map(curve_coords,points))
    axis=max(range(3),key=lambda i:abs(area_normal(q)[i]))
    # Lay the upper/lower and left/right rim at the adjacent grain phase.
    # Their depth gets its own texture dimension rather than a zero-width UV.
    side=1 if sum(v[0] for v in q)>=0 else -1
    upper=sum(v[1] for v in q)/len(q)>.75
    edge_s=curve_coords((side*.325*math.sin(.96),.75,.3))[0]
    edge_h=.75+(.11 if upper else -.11)*math.sqrt(1+.22**2)
    if axis==0:
        return [((edge_s+side*d)/TILE,1-h/TILE) for s,h,d in q]
    if axis==1:
        return [(s/TILE,1-(edge_h+(d if upper else -d))/TILE) for s,h,d in q]
    return [(s/TILE,1-h/TILE) for s,h,d in q]

def author_uv(ob):
    """Apply after the existing solidify and bevel, without editing the mesh."""
    mesh=ob.data
    layer=mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        pts=[]
        for i in face.loop_indices:
            co=mesh.vertices[mesh.loops[i].vertex_index].co
            pts.append((co.x,co.z,-co.y))
        for i,(u,v) in zip(face.loop_indices,chart(pts)):
            layer.data[i].uv=(u,1-v) # Blender's V is flipped on glTF export.

def transform(point,node):
    x,y,z,w=node["rotation"]
    cross=lambda a,b:(a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
    q=(x,y,z);v=cross(q,point)
    # Standard unit-quaternion rotation, expanded without dependencies.
    c=cross(q,tuple(a+w*b for a,b in zip(v,point)))
    return tuple(a+2*b+t for a,b,t in zip(point,c,node["translation"]))

def back_triangles(positions,indices):
    """Identify the original connected plywood shell by welded topology."""
    keys=[tuple(round(x*1e6) for x in p) for p in positions]
    parents={k:k for k in keys}
    def find(k):
        while k!=parents[k]:
            parents[k]=parents[parents[k]];k=parents[k]
        return k
    for i in range(0,len(indices),3):
        a,b,c=[keys[j] for j in indices[i:i+3]]
        parents[find(b)]=find(a);parents[find(c)]=find(a)
    groups=collections.defaultdict(list)
    for i in range(0,len(indices),3):
        groups[find(keys[indices[i]])].append(i)
    selected=[g for g in groups.values() if len(g)==864 and len({keys[j] for i in g for j in indices[i:i+3]})==434]
    if len(selected)!=1:raise ValueError("expected one exact curved plywood shell")
    return selected[0]

def uv_area(uv):
    a,b,c=uv
    return abs((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]))

def patch(data):
    doc=json.loads(data);prefix,buf=decode(doc)
    node,=[n for n in doc["nodes"] if n.get("name")=="dining_chair__VL_Walnut"]
    assert set(node)=={"name","mesh","translation","rotation","extras"}
    prim,=doc["meshes"][node["mesh"]]["primitives"]
    a=prim["attributes"];assert set(a)=={"POSITION","NORMAL","TEXCOORD_0"}
    fields=[a[k] for k in ("POSITION","NORMAL","TEXCOORD_0")]+[prim["indices"]]
    positions,normals,uv,index=(access(doc,buf,i) for i in fields)
    indices=[v[0] for v in index]
    selected=back_triangles(positions,indices)
    corners={i+j for i in selected for j in range(3)}
    verts={indices[i] for i in corners}
    assert not verts.intersection(indices[i] for i in range(len(indices)) if i not in corners)
    actual={i:transform(positions[i],node) for i in verts}
    assert all(.63<p[1]<.87 and -.27<p[0]<.27 and .22<p[2]<.40 for p in actual.values())
    desired=[uv[j] for j in indices]
    for i in selected:
        target=chart([actual[j] for j in indices[i:i+3]])
        desired[i:i+3]=[tuple(map(f32,x)) for x in target]
    old=sum(uv_area([uv[j] for j in indices[i:i+3]])<1e-10 for i in selected)
    new=sum(uv_area(desired[i:i+3])<1e-10 for i in selected)
    assert new==0
    if all(u==uv[j] for j,u in zip(indices,desired)):
        return data,{"triangles":len(selected),"collapsed_before":old,"collapsed_after":new,"extra_vertices":0}
    mapping={};choices=collections.defaultdict(set)
    for j,u in zip(indices,desired):choices[j].add(u)
    p2=list(positions);n2=list(normals);uv2=list(uv)
    for j,options in sorted(choices.items()):
        first=uv[j] if uv[j] in options else min(options)
        uv2[j]=first;mapping[(j,first)]=j
        for x in sorted(options-{first}):
            mapping[(j,x)]=len(p2);p2.append(positions[j]);n2.append(normals[j]);uv2.append(x)
    i2=[mapping[(j,u)] for j,u in zip(indices,desired)]
    assert [p2[j] for j in i2]==[positions[j] for j in indices]
    assert [n2[j] for j in i2]==[normals[j] for j in indices]
    assert all(i2[i]==indices[i] and uv2[i2[i]]==uv[indices[i]] for i in range(len(indices)) if i not in corners)
    changed={}
    for field,values in zip(fields,(p2,n2,uv2,[(i,) for i in i2])):
        ac=doc["accessors"][field];view=doc["bufferViews"][ac["bufferView"]]
        fmt="<"+FMT[ac["componentType"]]*N[ac["type"]]
        assert ac.get("byteOffset",0)==0 and view.get("byteStride",struct.calcsize(fmt))==struct.calcsize(fmt)
        changed[ac["bufferView"]]=b"".join(struct.pack(fmt,*v) for v in values)
        ac["count"]=len(values)
        if "min" in ac:ac["min"]=[min(x) for x in zip(*values)]
        if "max" in ac:ac["max"]=[max(x) for x in zip(*values)]
    rebuilt=bytearray();end=0
    for j,v in sorted(enumerate(doc["bufferViews"]),key=lambda e:e[1].get("byteOffset",0)):
        off=v.get("byteOffset",0);ln=v["byteLength"]
        assert off>=end and off+ln<=len(buf)
        end=off+ln
        rebuilt.extend(b"\0"*(-len(rebuilt)%4))
        payload=changed.get(j,buf[off:end]);v["byteOffset"]=len(rebuilt);v["byteLength"]=len(payload)
        rebuilt.extend(payload)
    rebuilt.extend(b"\0"*(-len(rebuilt)%4))
    doc["buffers"][0]["byteLength"]=len(rebuilt)
    doc["buffers"][0]["uri"]=prefix+","+base64.b64encode(rebuilt).decode("ascii")
    output=(json.dumps(doc,ensure_ascii=False,separators=(",",":"),sort_keys=True)+"\n").encode()
    return output,{"triangles":len(selected),"collapsed_before":old,"collapsed_after":new,"extra_vertices":len(p2)-len(positions)}

def apply(folder):
    file=folder/"dining_chair.gltf";man=folder/"manifest.json"
    prior=file.read_bytes();manifest=json.loads(man.read_bytes())
    row=next(r for r in manifest["assets"] if r["id"]=="dining_chair")
    assert sha(prior)==row["sha256"] and len(prior)==row["bytes"] and row["triangles"]==2384
    new,report=patch(prior)
    if sha(prior)!=ORIGINAL:
        assert prior==new and manifest["bentwood_uv_repair"]["to_sha256"]==sha(prior)
        print("Bentwood UV already repaired");return
    assert report["collapsed_before"]==116 and new!=prior and patch(new)[0]==new
    row["sha256"]=sha(new);row["bytes"]=len(new)
    for path in (SOURCE,HELPER):manifest["source_sha256"][path]=sha((ROOT/path).read_bytes())
    manifest["bentwood_uv_repair"]={"tool":HELPER,"tool_sha256":sha(Path(__file__).read_bytes()),
        "from_sha256":sha(prior),"to_sha256":sha(new),
        "geometry_origin":"Original bentwood shell and all triangle-corner positions and normals preserved. Rechart UV only; split shared corners where a rim island requires it.",
        **report}
    for path,body in [(file,new),(man,(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n").encode())]:
        temp=path.with_name(path.name+".bentwood.tmp");temp.write_bytes(body);temp.replace(path)
    print(json.dumps(report,indent=2))

if __name__=="__main__":
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("--directory",type=Path,default=ROOT/"assets/environment/villa_living")
    apply(args.parse_args().directory)
