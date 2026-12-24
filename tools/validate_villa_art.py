#!/usr/bin/env python3
"""Fail-closed source/resource/budget gate. Does NOT certify aesthetic quality/FPS."""
from __future__ import annotations
import argparse
import base64
import hashlib
import io
import json
import math
import re
import struct
from pathlib import Path
from PIL import Image
from validate_level_assets import inspect, PREFIX

ROOT = Path(__file__).resolve().parents[1]
SOURCE_PATHS = {'data/levels/villa_living_wing.json', 'data/art/villa_texture_sources.json',
                'tools/art/build_villa_living.py', 'tools/art/villa_book_layout.py', 'tools/art/villa_cushion_panels.py', 'tools/art/villa_bentwood_uv.py', 'tools/art/villa_wood_rod_uv.py', 'tools/art/prepare_villa_textures.py', 'tools/art/embed_gltf.py'}
SIZE = {5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}
CHANNELS = {'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
FORMAT = {5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}


def read_accessor(doc: dict, raw: bytes, index: int) -> list[tuple]:
    if type(index) is not int or not 0 <= index < len(doc.get('accessors',[])):
        raise ValueError('invalid accessor index')
    a=doc['accessors'][index]
    if a.get('sparse') or a.get('componentType') not in SIZE or a.get('type') not in CHANNELS:
        raise ValueError('unsupported/sparse accessor')
    n=a.get('count');vi=a.get('bufferView')
    if type(n) is not int or n<=0 or type(vi) is not int or not 0<=vi<len(doc['bufferViews']):
        raise ValueError('invalid accessor count/view')
    v=doc['bufferViews'][vi];offset=a.get('byteOffset',0)
    element=SIZE[a['componentType']]*CHANNELS[a['type']];stride=v.get('byteStride',element)
    if type(offset) is not int or type(stride) is not int or offset<0 or stride<element or offset+(n-1)*stride+element>v['byteLength']:
        raise ValueError('accessor out of bufferView bounds')
    start=v.get('byteOffset',0)+offset
    fmt='<'+FORMAT[a['componentType']]*CHANNELS[a['type']]
    values=[struct.unpack_from(fmt,raw,start+i*stride) for i in range(n)]
    if a['componentType']==5126 and not all(math.isfinite(x) for row in values for x in row):
        raise ValueError('nonfinite geometry')
    return values


def inspect_geometry(doc: dict, expected_names: set[str]) -> dict:
    result=inspect(doc,expected_names)
    raw=base64.b64decode(doc['buffers'][0]['uri'][len(PREFIX):],validate=True)
    triangles=0;primitives=0
    for mesh in doc['meshes']:
        for p in mesh['primitives']:
            if p.get('mode',4)!=4:
                raise ValueError('nontriangle primitive')
            positions=read_accessor(doc,raw,p['attributes']['POSITION'])
            if doc['accessors'][p['attributes']['POSITION']]['type']!='VEC3':
                raise ValueError('POSITION not VEC3')
            indices=[v[0] for v in read_accessor(doc,raw,p['indices'])] if 'indices' in p else list(range(len(positions)))
            if len(indices)%3 or any(type(i) is not int or i<0 or i>=len(positions) for i in indices):
                raise ValueError('invalid triangle indices')
            if 'NORMAL' in p['attributes']:
                normal=read_accessor(doc,raw,p['attributes']['NORMAL'])
                if len(normal)!=len(positions) or any(abs(sum(x*x for x in row)-1)> .04 for row in normal):
                    raise ValueError('invalid vertex normals')
            triangles+=len(indices)//3;primitives+=1
    result.update(triangles=triangles,primitives=primitives)
    return result


def inspect_pbr(doc: dict, family: str) -> dict:
    raw=base64.b64decode(doc['buffers'][0]['uri'][len(PREFIX):],validate=True)
    materials=doc.get('materials',[])
    found=[m for m in materials if m.get('name')=='VL_Catalog_'+family]
    if len(found)!=1:
        raise ValueError('missing unique PBR catalog material')
    m=found[0];pbr=m.get('pbrMetallicRoughness',{})
    roles={'color':pbr.get('baseColorTexture'), 'normal':m.get('normalTexture'), 'orm':pbr.get('metallicRoughnessTexture')}
    result={}
    for role,tex in roles.items():
        if not isinstance(tex,dict) or type(tex.get('index')) is not int or not 0<=tex['index']<len(doc.get('textures',[])):
            raise ValueError('missing/invalid PBR role: '+role)
        texture=doc['textures'][tex['index']];source=texture.get('source')
        if type(source) is not int or not 0<=source<len(doc.get('images',[])):
            raise ValueError('invalid image reference')
        image=doc['images'][source];view=doc['bufferViews'][image['bufferView']]
        start=view.get('byteOffset',0);data=raw[start:start+view['byteLength']]
        with Image.open(io.BytesIO(data)) as im:
            target=1024 if role=='color' else 512
            if im.size!=(target,target) or im.mode not in ['RGB','RGBA']:
                raise ValueError('wrong PBR resolution/channels: '+role)
            result[role]={'size':list(im.size),'image_format':im.format,'bytes':len(data)}
    # Every exporter-reused texture sampler is equivalent, so its warning about
    # the first tex-image node does not conceal different wrap/filter settings.
    samplers=doc.get('samplers',[])
    if samplers and any(s != samplers[0] for s in samplers):
        raise ValueError('inconsistent PBR samplers')
    return result


def inspect_embedded_import(text: str) -> None:
    # Actual Godot 4.7.2 GLTFState enum: 0 discards, 1 extracts, 2 BasisU,
    # 3 uncompressed. This project explicitly requires self-contained BasisU.
    modes = re.findall(r"(?m)^gltf/embedded_image_handling=(\d+)\s*$", text)
    if modes != ['2']:
        raise ValueError('PBR import must embed BasisU, not discard/extract/uncompressed')


def inspect_runtime_files(folder: Path, asset_files: set[str]) -> None:
    expected = {'manifest.json'} | asset_files | {name + '.import' for name in asset_files}
    extra = sorted(p.name for p in folder.iterdir() if p.is_file() and p.name not in expected)
    if extra:
        raise ValueError('unexpected runtime sidecars: ' + ', '.join(extra))


def validate(root: Path) -> dict:
    spec=json.loads((root/'data/levels/villa_living_wing.json').read_text(encoding="utf-8"))
    folder=root/'assets/environment/villa_living'
    manifest=json.loads((folder/'manifest.json').read_text(encoding="utf-8"))
    sources=manifest.get('source_sha256',{})
    if set(sources)!=SOURCE_PATHS:
        raise ValueError('source fingerprint coverage mismatch')
    for path,digest in sources.items():
        if hashlib.sha256((root/path).read_bytes()).hexdigest()!=digest:
            raise ValueError('source fingerprint mismatch: '+path)
    provenance=json.loads((root/'data/art/villa_texture_sources.json').read_text(encoding="utf-8"))
    if provenance.get('license_authority')!='https://polyhaven.com/license' or len(provenance.get('maps',[]))!=15:
        raise ValueError('incomplete CC0 source provenance')
    texture_roles={(r['family'],r['role']) for r in provenance['maps']}
    if texture_roles!={(f,r) for f in ['oak','walnut','linen','stone','plaster'] for r in ['color','normal','orm']}:
        raise ValueError('source PBR role coverage mismatch')
    if any(r.get('license')!='CC0-1.0' or not r.get('source_url','').startswith('https://dl.polyhaven.org/') for r in provenance['maps']):
        raise ValueError('unverified license/source')
    entries=manifest.get('assets',[]);models={};pbr={}
    inspect_runtime_files(folder,{e['file'] for e in entries})
    for e in entries:
        if e['id'] in models or e['file']!=e['id']+'.gltf' or '/' in e['file'] or '..' in e['file']:
            raise ValueError('duplicate/unsafe asset entry')
        path=folder/e['file'];raw=path.read_bytes()
        if len(raw)!=e['bytes'] or hashlib.sha256(raw).hexdigest()!=e['sha256']:
            raise ValueError('asset fingerprint mismatch: '+e['id'])
        if len(raw)>spec['budget']['gltf_file_bytes']:
            raise ValueError('asset size budget exceeded')
        expected={e['id']+'__'+r['id'] for r in spec['geometry'] if r['group']==e['id']} if e['id'] in ['shell','surfaces'] else set()
        doc=json.loads(raw);metrics=inspect_geometry(doc,expected)
        if any(metrics[k]!=e[k] for k in ['triangles','meshes','nodes','primitives']):
            raise ValueError('claimed metrics differ from actual geometry: '+e['id'])
        if e['type']=='material_library':
            inspect_embedded_import((folder/(e['file']+'.import')).read_text(encoding="utf-8"))
            pbr[e['id']]=inspect_pbr(doc,e['id'].removeprefix('material_'))
        elif doc.get('images'):
            raise ValueError('geometry duplicates shared images')
        models[e['id']]=metrics
    if {p.name for p in folder.glob('*.gltf')}!={e['file'] for e in entries}:
        raise ValueError('unlisted/stale generated runtime asset')
    required=[*spec['visual_groups'],spec['dynamic_door']['visual'],*[i['asset'] for i in spec['instances']]]
    if any(k not in models for k in required) or len(pbr)!=5:
        raise ValueError('missing required runtime asset/catalog')
    tri=sum(models[k]['triangles'] for k in required)
    mesh=sum(models[k]['meshes'] for k in required)
    if tri>spec['budget']['instanced_triangles'] or mesh>spec['budget']['mesh_instances']:
        raise ValueError('instanced geometry budget exceeded')
    shadows=sum(l['shadow'] for l in spec['lighting'])
    if shadows>spec['budget']['shadow_world_lights']:
        raise ValueError('world-shadow light budget exceeded')
    return {'assets':len(entries),'pbr_families':len(pbr),'instanced_triangles':tri,'mesh_instances':mesh,
            'shadow_world_lights':shadows,'runtime_bytes':sum(e['bytes'] for e in entries),
            'embedded_image_import':'BasisU, no external texture source sidecars','shared_texture_roles':pbr,'visual_acceptance':'not_assessed','target_hardware_fps':'not_measured'}

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project',type=Path,default=ROOT)
    parser.add_argument('--report',type=Path)
    args=parser.parse_args()
    try:result=validate(args.project)
    except (ValueError,KeyError,OSError,TypeError) as e:
        print('[VILLA-ASSET] FAIL',e);raise SystemExit(1)
    if args.report:args.report.write_text(json.dumps(result,indent=2)+'\n')
    print('[VILLA-ASSET] PASS',json.dumps({k:v for k,v in result.items() if k!='shared_texture_roles'},sort_keys=True))
