#!/usr/bin/env python3
"""Fail-closed structural gate for M0 assets. NOT a visual/nav acceptance oracle."""
from __future__ import annotations
import argparse
import base64
import hashlib
import json
import sys
from pathlib import Path

PREFIX='data:application/octet-stream;base64,'


def inspect(doc: dict, expected_names: set[str]) -> dict:
    if not isinstance(doc,dict) or not isinstance(doc.get('asset'),dict) or doc['asset'].get('version')!='2.0':
        raise ValueError('not glTF 2.0')
    buffers=doc.get('buffers',[])
    if len(buffers)!=1 or not isinstance(buffers[0],dict):
        raise ValueError('one self-contained buffer required')
    uri=buffers[0].get('uri','')
    if not isinstance(uri,str) or not uri.startswith(PREFIX):
        raise ValueError('external/missing buffers not allowed')
    raw=base64.b64decode(uri[len(PREFIX):],validate=True)
    if type(buffers[0].get('byteLength')) is not int or len(raw)!=buffers[0]['byteLength']:
        raise ValueError('buffer length mismatch')
    nodes=doc.get('nodes',[])
    meshes=doc.get('meshes',[])
    if not isinstance(nodes,list) or not isinstance(meshes,list) or not nodes or not meshes or not all(isinstance(n,dict) for n in nodes) or not all(isinstance(m,dict) for m in meshes):
        raise ValueError('empty scene/mesh import cannot pass')
    names=[n.get('name','') for n in nodes]
    if len(names)!=len(set(names)) or not expected_names.issubset(set(names)):
        raise ValueError('duplicate/missing authoring node names')
    roots=doc.get('scenes',[])
    index=doc.get('scene',0)
    if not isinstance(roots,list) or type(index)is not int or index<0 or index>=len(roots) or not isinstance(roots[index],dict) or not isinstance(roots[index].get('nodes'),list) or not roots[index]['nodes']:
        raise ValueError('missing active scene')
    visited=set()
    active=set()
    def visit(i):
        if type(i)is not int or i<0 or i>=len(nodes):
            raise ValueError('invalid child/root index')
        if i in active or i in visited:
            raise ValueError('cycle or multiple-parent node')
        active.add(i)
        for child in nodes[i].get('children',[]): visit(child)
        active.remove(i)
        visited.add(i)
    for i in roots[index]['nodes']: visit(i)
    if visited!=set(range(len(nodes))):
        raise ValueError('unreachable nodes in export')
    views=doc.get('bufferViews',[])
    for view in views:
        offset=view.get('byteOffset',0)
        length=view.get('byteLength',0)
        if view.get('buffer')!=0 or type(offset)is not int or type(length)is not int or offset<0 or length<=0 or offset+length>len(raw):
            raise ValueError('invalid/out-of-bounds bufferView')
    accessors=doc.get('accessors',[])
    for mesh in meshes:
        primitives=mesh.get('primitives',[])
        if not primitives: raise ValueError('empty mesh primitive list')
        for primitive in primitives:
            ai=primitive.get('attributes',{}).get('POSITION')
            if type(ai)is not int or ai<0 or ai>=len(accessors) or accessors[ai].get('count',0)<3:
                raise ValueError('missing/empty POSITION accessor')
    for image in doc.get('images',[]):
        if 'uri' in image: raise ValueError('unversioned external image')
    return dict(meshes=len(meshes),nodes=len(nodes),buffer_bytes=len(raw),required_nodes=len(expected_names))


def validate(root: Path) -> dict:
    spec=json.loads((root/'data/levels/m0_room_stair.json').read_text(encoding="utf-8"))
    directory=root/'assets/environment/m0'
    path=directory/'room_stair.gltf'
    manifest=json.loads((directory/'manifest.json').read_text(encoding="utf-8"))
    if manifest.get('sha256')!=hashlib.sha256(path.read_bytes()).hexdigest():
        raise ValueError('runtime asset fingerprint mismatch')
    sources=manifest.get('source_sha256',{})
    expected={'data/levels/m0_room_stair.json','tools/art/build_m0_sample.py','tools/art/embed_gltf.py'}
    if not isinstance(sources,dict) or set(sources)!=expected:
        raise ValueError('unexpected/missing source paths')
    for relative,digest in sources.items():
        if hashlib.sha256((root/relative).read_bytes()).hexdigest()!=digest:
            raise ValueError('source fingerprint mismatch: '+relative)
    if len(manifest.get('source_sha256',{}))!=3:
        raise ValueError('missing reproducible source fingerprints')
    return inspect(json.loads(path.read_text(encoding="utf-8")),{r['id'] for r in spec['geometry']})


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project',type=Path,default=Path(__file__).resolve().parents[1])
    args=parser.parse_args()
    try:
        result=validate(args.project)
    except (ValueError,KeyError,OSError,TypeError) as error:
        print('[LEVEL-ASSET] FAIL',error)
        sys.exit(1)
    print('[LEVEL-ASSET] PASS',json.dumps(result,sort_keys=True))
