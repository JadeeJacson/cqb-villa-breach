"""Independent generic knit hand-cover surface study; no equipment or gameplay."""
from __future__ import annotations
import argparse,copy,hashlib,io,json,struct
from collections import Counter
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SOURCE="f581f5591438be53bdc3be4babbf9ab28b8bd2e6be0a49423f855d6c39fbc544"
SIDE=2048

def digest(blob):return hashlib.sha256(blob).hexdigest()
def decode(blob):
    magic,ver,size=struct.unpack_from("<4sII",blob)
    assert (magic,ver,size)==(b"glTF",2,len(blob))
    n,kind=struct.unpack_from("<I4s",blob,12);assert kind==b"JSON"
    doc=json.loads(blob[20:20+n]);bn,btype=struct.unpack_from("<I4s",blob,20+n)
    assert btype==b"BIN\0" and 28+n+bn==len(blob)
    return doc,blob[28+n:]
def encode(doc,binary):
    j=json.dumps(doc,separators=(",",":"),ensure_ascii=False).encode()
    j+=b" "*(-len(j)%4);binary+=b"\0"*(-len(binary)%4)
    return struct.pack("<4sII",b"glTF",2,28+len(j)+len(binary))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(binary),b"BIN\0")+binary

def array(doc,binary,index):
    accessor=doc["accessors"][index];view=doc["bufferViews"][accessor["bufferView"]]
    dtype={5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}[accessor["componentType"]]
    components={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[accessor["type"]]
    dt=np.dtype(dtype);stride=view.get("byteStride",components*dt.itemsize)
    offset=view.get("byteOffset",0)+accessor.get("byteOffset",0)
    return np.ndarray((accessor["count"],components),dtype=dt,buffer=binary,offset=offset,strides=(stride,dt.itemsize)).copy()

def seam_mask(doc,binary,primitive):
    uv=array(doc,binary,primitive["attributes"]["TEXCOORD_0"])
    indices=array(doc,binary,primitive["indices"]).reshape(-1,3)
    pixels=np.rint(uv*(SIDE-1)).astype(int)
    edges=Counter()
    for i,j,k in indices:
        for left,right in ((i,j),(j,k),(k,i)):
            a,b=tuple(pixels[left]),tuple(pixels[right])
            if a!=b:edges[tuple(sorted((a,b)))]+=1
    image=Image.new("L",(SIDE,SIDE),0);dr=ImageDraw.Draw(image)
    boundary=[edge for edge,count in edges.items() if count==1]
    for a,b in boundary:dr.line([a,b],fill=255,width=4)
    mask=np.asarray(image.filter(ImageFilter.GaussianBlur(2.0)),dtype=np.float32)/255
    return mask,len(boundary)

def png(array):
    f=io.BytesIO();Image.fromarray(array).save(f,format="PNG",compress_level=7)
    return f.getvalue()

def maps(doc,binary,primitive,style,projection=None):
    rng=np.random.default_rng(274)
    y,x=np.indices((SIDE,SIDE),dtype=np.float32)
    x=x* (2*np.pi*310/SIDE);y=y*(2*np.pi*310/SIDE)
    weave=.55*np.sin(x+.38*np.sin(y))+.45*np.sin(y+.35*np.sin(x))
    variation=rng.normal(0,.13,(SIDE,SIDE)).astype(np.float32)
    seam,boundaries=seam_mask(doc,binary,primitive)
    if style=="plain":seam*=0
    # Dark slate everyday fabric, no skin/nail color. UV seams receive a slight
    # raised welt, not a fake decal representing a functional glove construction.
    light=1+.085*weave+.025*variation-.20*seam
    color=np.clip(np.array([57,64,73],dtype=np.float32)[None,None,:]*light[:,:,None],0,255)
    height=.35*weave+.05*variation+.65*seam
    if style=="panel":
        # Decorative cloth patches on the real UV hand islands. Coordinate
        # anchors were inspected on the actual E5 mesh UV atlas, not guessed
        # from hand pose; mirrored upper/lower panels are surface art only.
        gy,gx=np.indices((SIDE,SIDE),dtype=np.float32)
        gx*=1024/SIDE;gy*=1024/SIDE
        panel=np.zeros_like(gx);edge=np.zeros_like(gx)
        for cx,cy,rx,ry in [(439,876,22,25),(483,938,30,25),(706,876,22,25),(662,938,30,25)]:
            radial=np.sqrt(((gx-cx)/rx)**2+((gy-cy)/ry)**2)
            panel=np.maximum(panel,np.clip((1-radial)*8,0,1))
            edge=np.maximum(edge,np.exp(-((radial-1)/.055)**2))
        stitches=edge*(.55+.45*np.sin(gx*1.8+gy*1.8)**4)
        neutral=np.array([30,34,40],dtype=np.float32)[None,None,:]
        accent=np.array([43,48,54],dtype=np.float32)[None,None,:]
        color=(neutral*(1-panel[:,:,None])+accent*panel[:,:,None])*(1+.042*weave[:,:,None]+.012*variation[:,:,None])
        color+=np.array([10,10,11],dtype=np.float32)[None,None,:]*stitches[:,:,None]
        height=.17*weave+.028*variation+.28*seam+.5*edge
    if style.startswith("projected"):
        if projection is None:raise ValueError("missing actual UV projection")
        stroke=Image.new("L",(SIDE,SIDE),0);stitch=Image.new("L",(SIDE,SIDE),0)
        outer=ImageDraw.Draw(stroke);inner=ImageDraw.Draw(stitch)
        for curve in projection["projected_seams"]:
            for k,(left,right) in enumerate(zip(curve,curve[1:])):
                if left is None or right is None or np.linalg.norm(np.asarray(left)-np.asarray(right))>.018:continue
                a,b=tuple(np.rint(np.asarray(left)*(SIDE-1)).astype(int)),tuple(np.rint(np.asarray(right)*(SIDE-1)).astype(int))
                outer.line((a,b),fill=255,width=6 if style=="projected" else 4)
                if k%5<3:inner.line((a,b),fill=255,width=2)
        seam_face=np.asarray(stroke.filter(ImageFilter.GaussianBlur(1.25)),dtype=np.float32)/255
        stitch_face=np.asarray(stitch.filter(ImageFilter.GaussianBlur(.6)),dtype=np.float32)/255
        color=np.array([31,35,42],dtype=np.float32)[None,None,:]*(1+.045*weave[:,:,None]+.02*variation[:,:,None])
        color*=1-.20*seam_face[:,:,None]
        color+=np.array([29,31,34] if style=="projected" else [12,14,16],dtype=np.float32)[None,None,:]*stitch_face[:,:,None]
        height=.18*weave+.02*variation+.35*seam_face+.65*stitch_face
    color=np.clip(color,0,255).astype(np.uint8)
    dy,dx=np.gradient(height)
    nx=-dx*.22;ny=dy*.22;nz=np.ones_like(nx)
    normal=np.stack((nx,ny,nz),axis=-1);normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
    normal=np.clip((normal*.5+.5)*255,0,255).astype(np.uint8)
    rough=np.clip((.81+.025*weave+.025*seam)*255,0,255).astype(np.uint8)
    orm=np.stack((np.full_like(rough,255),rough,np.zeros_like(rough)),axis=-1)
    if style.startswith("projected"):
        # Only a small part of the original whole-body atlas is sampled by the
        # hand-only mesh. Retain generous mip-border dilation, blank the rest.
        uv=array(doc,binary,primitive["attributes"]["TEXCOORD_0"])
        indices=array(doc,binary,primitive["indices"]).reshape(-1,3)
        coverage=Image.new("L",(SIDE,SIDE),0);draw=ImageDraw.Draw(coverage)
        pixels=np.rint(uv*(SIDE-1)).astype(int)
        for tri in indices:draw.polygon([tuple(pixels[i]) for i in tri],fill=255)
        mask=np.asarray(coverage.filter(ImageFilter.MaxFilter(25)))>0
        color[~mask]=[31,35,42];normal[~mask]=[128,128,255];orm[~mask]=[255,207,0]
    return (png(color),png(normal),png(orm)),boundaries

def append_image(doc,buffer,name,data):
    padding=(-len(buffer))%4;buffer.extend(b"\0"*padding)
    offset=len(buffer);buffer.extend(data)
    view=len(doc["bufferViews"]);doc["bufferViews"].append({"buffer":0,"byteOffset":offset,"byteLength":len(data)})
    image=len(doc["images"]);doc["images"].append({"bufferView":view,"mimeType":"image/png","name":name})
    tex=len(doc["textures"]);doc["textures"].append({"sampler":0,"source":image})
    return tex
def build(source,style,projection=None):
    doc,original_bin=decode(source);result=copy.deepcopy(doc);buf=bytearray(original_bin)
    matches=[(i,m) for i,m in enumerate(doc["materials"]) if m.get("name")=="Human.body"]
    assert len(matches)==1
    mi,material=matches[0]
    primes=[p for mesh in doc["meshes"] for p in mesh["primitives"] if p.get("material")==mi]
    assert len(primes)==1
    images,boundaries=maps(doc,original_bin,primes[0],style,projection)
    ids=[append_image(result,buf,n,data) for n,data in zip(("generic_cloth_color","generic_cloth_normal","generic_cloth_roughness"),images)]
    material=copy.deepcopy(material)
    material["pbrMetallicRoughness"]={"baseColorTexture":{"index":ids[0]},"metallicFactor":0,"roughnessFactor":1,"metallicRoughnessTexture":{"index":ids[2]}}
    material["normalTexture"]={"index":ids[1],"scale":1}
    result["materials"][mi]=material
    shell_info=None
    if style=="projected-shell":
        # A small generic clothing clearance, welded across the UV splits.
        # No skin/joint/animation data changes; blended back to zero at cuff.
        primitive=primes[0];attrs=primitive["attributes"]
        positions=array(doc,original_bin,attrs["POSITION"])
        normals=array(doc,original_bin,attrs["NORMAL"])
        joints=array(doc,original_bin,attrs["JOINTS_0"]).astype(int)
        weights=array(doc,original_bin,attrs["WEIGHTS_0"])
        names=[doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]
        hand_ids=[i for i,n in enumerate(names) if n.startswith(("hand_","thumb_","index_","middle_","ring_","pinky_"))]
        hand_weight=np.sum(weights*np.isin(joints,hand_ids),axis=1)
        # Smooth blend reduces hidden sleeve/cuff profile displacement.
        influence=np.clip((hand_weight-.25)/.75,0,1)
        influence=influence*influence*(3-2*influence)
        grouping={}
        for index,position in enumerate(positions):grouping.setdefault(tuple(np.rint(position*1e6).astype(int)),[]).append(index)
        modified=positions.copy()
        for group in grouping.values():
            normal=normals[group].mean(axis=0);length=np.linalg.norm(normal)
            if length>1e-8:
                delta=normal/length*.00125*float(influence[group].mean())
                modified[group]+=delta
        moved=np.linalg.norm(modified-positions,axis=1)
        buf.extend(b"\0"*((-len(buf))%4));offset=len(buf);blob=modified.astype("<f4").tobytes();buf.extend(blob)
        view=len(result["bufferViews"]);result["bufferViews"].append({"buffer":0,"byteOffset":offset,"byteLength":len(blob),"target":34962})
        access=len(result["accessors"]);result["accessors"].append({"bufferView":view,"componentType":5126,"count":len(modified),"type":"VEC3","min":modified.min(axis=0).tolist(),"max":modified.max(axis=0).tolist()})
        meshindex=next(i for i,m in enumerate(doc["meshes"]) if any(p.get("material")==mi for p in m["primitives"]))
        result["meshes"][meshindex]["primitives"][0]["attributes"]["POSITION"]=access
        shell_info={"max_rest_displacement_m":float(moved.max()),"moved_vertex_records":int(np.count_nonzero(moved>1e-7)),"welded_position_groups":len(grouping),"topology_weights_UV_original":True}
    result["buffers"][0]["byteLength"]=len(buf)
    output=encode(result,bytes(buf))
    check,bin_out=decode(output)
    assert bin_out[:len(original_bin)]==original_bin
    restored=copy.deepcopy(check)
    for key in ("bufferViews","images","textures"):restored[key]=restored[key][:len(doc[key])]
    restored["materials"][mi]=doc["materials"][mi]
    if shell_info is not None:
        restored["meshes"]=doc["meshes"]
        restored["accessors"]=doc["accessors"]
    restored["buffers"]=doc["buffers"]
    assert restored==doc
    return output,{"source_sha256":digest(source),"output_sha256":digest(output),"output_bytes":len(output),"original_bin_prefix_bytes":len(original_bin),"original_bin_sha256":digest(original_bin),"original_geometry_skin_animation_unchanged":shell_info is None,"shell":shell_info,"surface_kind":"knit look over original hand geometry, not sewn garment mesh","uv_boundary_edges":boundaries,"texture_resolution":[SIDE,SIDE],"textures":[{"sha256":digest(v),"bytes":len(v)} for v in images]}

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("--source",type=Path,required=True);p.add_argument("--out",type=Path,required=True);p.add_argument("--profiles",nargs="+",choices=["plain","welt","panel","projected","projected-soft","projected-shell"],default=["plain","welt","panel"]);p.add_argument("--projection",type=Path);a=p.parse_args()
    source=a.source.read_bytes()
    if digest(source)!=SOURCE:raise ValueError("wrong pinned E5 independent hand asset")
    a.out.mkdir(parents=True,exist_ok=True)
    records={}
    for kind in a.profiles:
        blob,record=build(source,kind,json.loads(a.projection.read_text()) if a.projection else None);name=f"hands-cloth-{kind}.glb"
        (a.out/name).write_bytes(blob);records[name]=record
    (a.out/"manifest.json").write_text(json.dumps(records,indent=2)+"\n")
if __name__=="__main__":main()
