"""Apply the two sewn covers to the original small Villa sofa glTF, and nothing else."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import struct
from villa_cushion_panels import make
SOURCE_SHA="6a6adca12e47ad9be7f9083b748f0b6f93f268a42a20a885c42c5e655b8e2270"
def patch(raw):
    doc=json.loads(raw);buf=doc["buffers"][0];prefix,encoded=buf["uri"].split(",",1);binary=base64.b64decode(encoded)
    targets={"sofa__VL_FabricOlive":0,"sofa__VL_FabricRust":1}
    prims={n["name"]:doc["meshes"][n["mesh"]]["primitives"][0] for n in doc["nodes"]}
    known=hashlib.sha256(raw).hexdigest()==SOURCE_SHA
    changed={};layout=dict(VEC3=3,VEC2=2,SCALAR=1)
    for node,style in targets.items():
        pr=prims[node];attrs=pr['attributes']
        if set(attrs)!={"POSITION","NORMAL","TEXCOORD_0"}:raise ValueError("unexpected source attributes")
        pos,n,uv,tris=make(style)
        for i,items in [(attrs['POSITION'],pos),(attrs['NORMAL'],n),(attrs['TEXCOORD_0'],uv),(pr['indices'],[(x,) for face in tris for x in face])]:
            a=doc['accessors'][i];v=doc['bufferViews'][a['bufferView']]
            fmt="<"+{5123:'H',5126:'f'}[a['componentType']]*layout[a['type']]
            if a.get('byteOffset',0)!=0 or v.get('byteStride',struct.calcsize(fmt))!=struct.calcsize(fmt):raise ValueError("expected packed source arrays")
            data=b''.join(struct.pack(fmt,*row) for row in items)
            if a['bufferView'] in changed and changed[a['bufferView']]!=data:raise ValueError("inconsistent shared index topology")
            if not known and binary[v['byteOffset']:v['byteOffset']+v['byteLength']]!=data:raise ValueError("unsupported input; use the Blender authoring route")
            changed[a['bufferView']]=data;a['count']=len(items)
            if 'min' in a:a['min']=[min(values) for values in zip(*struct.iter_unpack(fmt,data))]
            if 'max' in a:a['max']=[max(values) for values in zip(*struct.iter_unpack(fmt,data))]
    # Preserve every unmodified primitive's actual attribute bytes, bindings,
    # original node names, rotations and placement. Repack aligned views.
    if not known:return raw
    out=bytearray()
    for i,v in sorted(enumerate(doc['bufferViews']),key=lambda e:e[1].get('byteOffset',0)):
        old=v['byteOffset'];part=changed.get(i,binary[old:old+v['byteLength']]);out.extend(bytes(-len(out)%4))
        v.update(byteOffset=len(out),byteLength=len(part));out.extend(part)
    out.extend(bytes(-len(out)%4));buf.update(uri=prefix+','+base64.b64encode(out).decode(),byteLength=len(out))
    return json.dumps(doc,ensure_ascii=False,separators=(',',':')).encode()+b'\n'
def apply(directory):
    p=directory/'sofa.gltf';mf=directory/'manifest.json';raw=p.read_bytes();d=json.loads(mf.read_bytes())
    row=next(r for r in d['assets'] if r['id']=='sofa');digest=lambda b:hashlib.sha256(b).hexdigest()
    if row['sha256']!=digest(raw) or row['bytes']!=len(raw):raise ValueError("unexpected sofa manifest or input")
    if 'sewn_sofa_cushions' in d:
        if d['sewn_sofa_cushions']['source_sha256']!=SOURCE_SHA or d['sewn_sofa_cushions']['target_sha256']!=row['sha256'] or patch(raw)!=raw:raise ValueError("unknown previous revision")
        return
    if digest(raw)!=SOURCE_SHA or row['triangles']!=8860:raise ValueError("not the original sofa")
    new=patch(raw)
    row.update(bytes=len(new),sha256=digest(new),triangles=8860-2*(588-560))
    d['sewn_sofa_cushions']=dict(source_sha256=SOURCE_SHA,target_sha256=row['sha256'],per_cover_triangles_before=588,per_cover_triangles_after=560,tool='tools/art/repair_villa_sofa_cushions.py')
    for name in ['villa_cushion_panels.py','build_villa_living.py']:
        d['source_sha256']['tools/art/'+name]=digest(Path(__file__).with_name(name).read_bytes())
    for target,content in [(p,new),(mf,(json.dumps(d,ensure_ascii=False,indent=2)+'\n').encode())]:
        tmp=target.with_suffix(target.suffix+'.cushion-tmp');tmp.write_bytes(content);tmp.replace(target)
    print(row['id'],row['sha256'],row['triangles'])
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--directory',type=Path,default=Path(__file__).resolve().parents[2]/'assets/environment/villa_living')
    apply(parser.parse_args().directory)
