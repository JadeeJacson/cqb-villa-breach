"""Compare real Godot exports: only the brass chart and its surface response may change."""
import argparse
import hashlib
import io
import json
import struct
from pathlib import Path
import numpy as np
from PIL import Image


def unpack(path):
    raw=path.read_bytes();assert raw[:4]==b'glTF' and struct.unpack_from('<I',raw,4)[0]==2
    length,=struct.unpack_from('<I',raw,12);d=json.loads(raw[20:20+length]);buf=raw[28+length:]
    def acc(i):
        a=d['accessors'][i];v=d['bufferViews'][a['bufferView']]
        w={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]*{5121:1,5123:2,5125:4,5126:4}[a['componentType']]
        o=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',w)
        return b''.join(buf[j:j+w]for j in range(o,o+stride*a['count'],stride))
    parts={}
    for n in d['nodes']:
        if 'mesh' not in n:continue
        p,=d['meshes'][n['mesh']]['primitives'];attrs=p['attributes']
        h=hashlib.sha256();h.update(acc(p['indices']))
        for k,i in sorted(attrs.items()):h.update(k.encode());h.update(acc(i))
        trans={k:v for k,v in n.items() if k not in ('mesh','name')}
        parts[n['name']]=(trans,h.hexdigest(),d['materials'][p['material']],d['accessors'][p['indices']]['count']//3)
    def img(info):
        tex=d['textures'][info['index']];im=d['images'][tex['source']];v=d['bufferViews'][im['bufferView']]
        o=v.get('byteOffset',0)
        return np.array(Image.open(io.BytesIO(buf[o:o+v['byteLength']])).convert('RGB')),d['samplers'][tex['sampler']]
    return parts,img


def check(before,after,finish):
    a,_=unpack(before);b,read=unpack(after);assert a.keys()==b.keys() and len(a)==3
    key=next(k for k in b if k.endswith('__VL_Brass'))
    assert all(a[k]==b[k] for k in b if k!=key), 'other mesh attributes, light diffuser, material or transforms changed'
    assert a[key][0]==b[key][0] and a[key][3]==b[key][3]==960
    src=a[key][2]['pbrMetallicRoughness'];mat=b[key][2];dst=mat['pbrMetallicRoughness']
    assert src['baseColorFactor']==dst['baseColorFactor'] and .88<dst['metallicFactor']<.91
    assert 'emissiveFactor' not in mat and mat.get('alphaMode','OPAQUE')=='OPAQUE'
    pack,sampler=read(dst['metallicRoughnessTexture']);normal,ns=read(mat['normalTexture'])
    assert sampler==ns=={'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}
    assert pack.shape==normal.shape==(512,512,3) and (pack[:,:,0]==255).all() and (pack[:,:,2]==255).all()
    rough=pack[:,:,1].astype(float);x=np.array(Image.open(finish/'turned_roughness.png')).astype(float)
    ny=normal[:,:,1].astype(float);y=np.array(Image.open(finish/'turned_normal.png'))[:,:,1].astype(float)
    re=np.abs(rough-x).mean();ne=np.abs(ny-y).mean()
    assert rough.std()>8 and re<4.5 and ne<4 and normal[:,:,2].min()>221
    assert .10<=mat['normalTexture']['scale']<=.17
    print(f"Native fixture: two control meshes/materials unchanged, 960 shade triangles, source tint intact. "
          f"Packed roughness G={rough.min()/255:.3f}..{rough.max()/255:.3f}, MAE {re:.2f}/255; "
          f"normal G MAE {ne:.2f}/255, strength {mat['normalTexture']['scale']:.2f}.")


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for name in ['before','after','finish']:p.add_argument(name,type=Path)
    a=p.parse_args();check(a.before,a.after,a.finish)
