#!/usr/bin/env python3
"""Validate real garment files, fixed base, bind identity and build reproducibility."""
import argparse
import base64
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import numpy as np
ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('garment_build',ROOT/'art_sources/characters/wardrobe/build_garment.py')
g=importlib.util.module_from_spec(spec);spec.loader.exec_module(g)
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--asset-root',type=Path,default=ROOT/'assets/characters/wardrobe')
parser.add_argument('--report',required=True,type=Path)
parser.add_argument('--rebuild-check',action='store_true')
args=parser.parse_args();results=[]
def check(label,value):
    results.append({'check':label,'passed':bool(value)})
    print('PASS' if value else 'FAIL',label)
base=json.loads((g.SOURCE/'manifest.json').read_text(encoding="utf-8"));manifest=json.loads((args.asset_root/'manifest.json').read_text(encoding="utf-8"))
check('explicit isolated 13-module variant',manifest.get('expected_meshes')==13 and len(manifest['modules'])==13)
module_names={m['node']for m in manifest['modules']}
check('separate left/right refined shirt',{'Combat_Shirt_Left','Combat_Shirt_Right'}<=module_names)
check('actual rolled garment edges', 'Garment_Edge_Details' in module_names)
for name,sha in g.EXPECTED.items():
    check('original '+name+' unchanged',hashlib.sha256((g.SOURCE/'parts'/name).read_bytes()).hexdigest()==sha)
source_doc,source_binary=g.load('02_Combat_Shirt.gltf')
reference_bind=g.read(source_doc,source_binary,source_doc['skins'][0]['inverseBindMatrices'])
triangles={};bytes_total=0
for entry in manifest['modules']:
    file=args.asset_root/entry['path'];data=file.read_bytes()
    check(entry['node']+' bytes/hash',len(data)==entry['bytes'] and hashlib.sha256(data).hexdigest()==entry['sha256'])
    if entry['node']not in ['Combat_Shirt_Left','Combat_Shirt_Right','Combat_Trousers','Garment_Edge_Details']:continue
    doc=json.loads(data);binary=base64.b64decode(doc['buffers'][0]['uri'].split(',')[1]);a,f=g.source_arrays(doc,binary)
    check(entry['node']+' same rig hierarchy/rest',all(doc['nodes'][i]==source_doc['nodes'][i]for i in source_doc['skins'][0]['joints']))
    bind=g.read(doc,binary,doc['skins'][0]['inverseBindMatrices'])
    check(entry['node']+' exact inverse bind',np.array_equal(bind,reference_bind))
    check(entry['node']+' finite vertices',np.all(np.isfinite(a['POSITION'])))
    check(entry['node']+' unit normals',np.all(abs(np.linalg.norm(a['NORMAL'],axis=1)-1)<.002))
    check(entry['node']+' valid indices',int(f.min())>=0 and int(f.max())<len(a['POSITION']))
    check(entry['node']+' normalized skin weights',np.all(abs(a['WEIGHTS_0'].sum(1)-1)<.0001) and np.all(a['WEIGHTS_0']>=0) and np.all(a['JOINTS_0']<164))
    ref_doc,ref_bin=g.load('03_Combat_Trousers.gltf' if entry['node']=='Combat_Trousers' else '02_Combat_Shirt.gltf')
    def texture_payload(d,b):
        im=d['images'][0];view=d['bufferViews'][im['bufferView']];begin=view.get('byteOffset',0);return b[begin:begin+view['byteLength']]
    check(entry['node']+' original albedo PNG retained',texture_payload(doc,binary)==texture_payload(ref_doc,ref_bin))
    check(entry['node']+' eight-influence export',a['JOINTS_0'].shape[1]==8 and a['WEIGHTS_0'].shape[1]==8)
    triangles[entry['node']]=len(f);bytes_total+=len(data)
check('shirt has real refined triangles',triangles.get('Combat_Shirt_Left',0)+triangles.get('Combat_Shirt_Right',0)==19160)
check('trousers have real refined triangles',triangles.get('Combat_Trousers',0)==10416)
check('edges have actual 3D faces',triangles.get('Garment_Edge_Details',0)>=500)
if args.rebuild_check:
    old_target=g.TARGET
    with tempfile.TemporaryDirectory() as td:
        g.TARGET=Path(td)/'rebuilt';g.build()
        produced={p.name:hashlib.sha256(p.read_bytes()).hexdigest()for p in (g.TARGET/'parts').glob('*.gltf')}
        existing={p.name:hashlib.sha256(p.read_bytes()).hexdigest()for p in (args.asset_root/'parts').glob('*.gltf')}
        check('clean deterministic rebuild',produced==existing)
    g.TARGET=old_target
# Real negative fixture: a changed committed input must be rejected before authoring.
old_source=g.SOURCE
with tempfile.TemporaryDirectory() as td:
    g.SOURCE=Path(td);(g.SOURCE/'parts').mkdir()
    n='02_Combat_Shirt.gltf';(g.SOURCE/'parts'/n).write_bytes((old_source/'parts'/n).read_bytes()+b'\n')
    rejected=False
    try:g.load(n)
    except ValueError:rejected=True
    check('changed base asset rejected',rejected)
g.SOURCE=old_source
failed=sum(not r['passed']for r in results)
args.report.parent.mkdir(parents=True,exist_ok=True)
args.report.write_text(json.dumps({'checks':len(results),'failures':failed,'derived_asset_bytes':bytes_total,'triangles':triangles,'results':results},indent=2))
print('GARMENT_ASSET_DONE checks=%d failures=%d'%(len(results),failed))
raise SystemExit(int(failed>0))
