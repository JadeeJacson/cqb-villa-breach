"""Check shipped sources and repeat the guarded edit from a known original sofa."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import struct
import tempfile
from villa_cushion_panels import make
from repair_villa_sofa_cushions import patch,SOURCE_SHA
from build_sofa_cushion_weaves import make as dyes
ROOT=Path(__file__).resolve().parents[2]
def run(previous):
    root=ROOT/'assets/environment/villa_living';raw=(root/'sofa.gltf').read_bytes();doc=json.loads(raw)
    m=json.loads((root/'manifest.json').read_bytes());h=lambda b:hashlib.sha256(b).hexdigest()
    r=next(a for a in m['assets'] if a['id']=='sofa');c=0
    def ck(ok,label):
        nonlocal c
        c+=1
        if not ok:raise AssertionError(label)
    ck(r['sha256']==h(raw) and r['bytes']==len(raw) and r['triangles']==8804,"live manifest agrees")
    ck(m['sewn_sofa_cushions']['source_sha256']==SOURCE_SHA and m['sewn_sofa_cushions']['target_sha256']==h(raw),"live migration provenance")
    for key in ('tools/art/villa_cushion_panels.py','tools/art/build_villa_living.py'):
        ck(m['source_sha256'][key]==h((ROOT/key).read_bytes()),"current authoring source hash "+key)
    ck(patch(raw)==raw,"idempotent recognized current asset")
    def view(d,i):
        buf=base64.b64decode(d['buffers'][0]['uri'].split(',')[1]);q=d['bufferViews'][d['accessors'][i]['bufferView']]
        return buf[q['byteOffset']:q['byteOffset']+q['byteLength']]
    for style,node in enumerate(doc['nodes'][-2:]):
        p,n,uv,fc=make(style);q=doc['meshes'][node['mesh']]['primitives'][0];a=q['attributes']
        for i,fmt,data in [(a['POSITION'],'<3f',p),(a['NORMAL'],'<3f',n),(a['TEXCOORD_0'],'<2f',uv),(q['indices'],'<3H',fc)]:
            ck(view(doc,i)==b''.join(struct.pack(fmt,*v) for v in data),"checked-in raw mesh equals canonical author data")
    with tempfile.TemporaryDirectory() as tmp:
        dyes(Path(tmp))
        for name in ('olive_woven.jpg','rust_woven.jpg'):
            ck((Path(tmp)/name).read_bytes()==(ROOT/'assets/environment/villa_cushions'/name).read_bytes(),"repeat exact source artwork "+name)
    if previous:
        before=previous.read_bytes();old=json.loads(before)
        ck(h(before)==SOURCE_SHA and patch(before)==raw,"guarded migration exactly reconstructs shipped glTF")
        ck(old['nodes']==doc['nodes'] and old['materials']==doc['materials'] and old['meshes']==doc['meshes'],"no changed source transforms, material slots or primitive registry")
        for node in doc['nodes'][:-2]:
            q=doc['meshes'][node['mesh']]['primitives'][0]
            for i in list(q['attributes'].values())+[q['indices']]:
                ck(view(old,i)==view(doc,i),"all other original source attribute bytes unchanged")
    print(f"[SOFA-SOURCE] checks={c} failed=0")
if __name__=="__main__":
    a=argparse.ArgumentParser(description=__doc__);a.add_argument("--original",type=Path);run(a.parse_args().original)
