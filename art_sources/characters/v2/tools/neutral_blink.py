"""Append one native, opt-in eyelid morph to the checked neutral source head.
No rest vertices, textures, skins or animation channels are rewritten.
"""
import base64
import hashlib
import json
from pathlib import Path

TARGET = 'parts/00_Skin_HeadNeck.gltf'
BASE_SHA = '0e6350084481e3d76bb7370a213a8d05ef9f3435d0e400b3882b3e79fc88e477'
MARK = 'cqb_neutral_eyelids_v1'
SHAPE = 'NeutralBlink'
BANK = Path(__file__).resolve().parent.parent / 'neutral_blink' / 'shape-bank.json'

def encoded(doc):
    return json.dumps(doc,separators=(',',':'),ensure_ascii=False).encode()

def append(doc, bank):
    mesh=doc['meshes'][0]
    if mesh.get('weights') or mesh.get('extras',{}).get('targetNames') or any('targets' in p for p in mesh['primitives']):
        raise ValueError('Existing facial expressions must be reviewed, not overwritten')
    if bank.get('original_head_sha256')!=BASE_SHA or bank.get('version')!=1:
        raise ValueError('Unexpected eyelid bank')
    blob=bytearray()
    def view(raw):
        while len(blob)%4:blob.append(0)
        index=len(doc['bufferViews'])
        doc['bufferViews'].append({'buffer':len(doc['buffers']),'byteOffset':len(blob),'byteLength':len(raw)})
        blob.extend(raw);return index
    def sparse(key):
        b=bank[key];index=len(doc['accessors']);cnt=b['count']
        indices=base64.b64decode(b['indices'],validate=True);values=base64.b64decode(b['values'],validate=True)
        if not 1<=cnt<=bank['vertex_count'] or len(indices)!=2*cnt or len(values)!=12*cnt:
            raise ValueError('Invalid sparse lid data')
        doc['accessors'].append({'type':'VEC3','componentType':5126,'count':bank['vertex_count'],
            'min':b['min'],'max':b['max'],'sparse':{'count':cnt,'indices':{'bufferView':view(indices),'componentType':5123},'values':{'bufferView':view(values)}}})
        return index
    target={'POSITION':sparse('position'),'NORMAL':sparse('normal')}
    for prim in mesh['primitives']:
        count=doc['accessors'][prim['attributes']['POSITION']]['count']
        if doc['materials'][prim['material']]['name']=='Skin_PBR':
            if count!=bank['vertex_count']:raise ValueError('Wrong neutral head vertex count')
            prim['targets']=[target]
        else:
            # All primitives need the same target count. Leave lip vertices and
            # normals at their original values with an implicit zero accessor.
            zero=len(doc['accessors'])
            doc['accessors'].append({'type':'VEC3','componentType':5126,'count':count,'min':[0,0,0],'max':[0,0,0]})
            prim['targets']=[{'POSITION':zero,'NORMAL':zero}]
    doc['buffers'].append({'byteLength':len(blob),'uri':'data:application/octet-stream;base64,'+base64.b64encode(blob).decode()})
    mesh['weights']=[0.0]
    mesh.setdefault('extras',{})['targetNames']=[SHAPE]
    doc.setdefault('extras',{})[MARK]=1
    return doc

def apply_package(dest, entries, bank_file=BANK):
    row=next((e for e in entries if e['path']==TARGET),None)
    if row is None:return False
    path=Path(dest)/TARGET;raw=path.read_bytes();doc=json.loads(raw)
    if doc.get('extras',{}).get(MARK)==1:return False
    if hashlib.sha256(raw).hexdigest()!=BASE_SHA:
        return False   # other artists' heads do not opt in by matching a name
    result=encoded(append(doc,json.loads(Path(bank_file).read_bytes())))
    if len(result)>880000:raise ValueError('Neutral head exceeds package cap')
    path.write_bytes(result);row['bytes']=len(result);row['sha256']=hashlib.sha256(result).hexdigest()
    return True
