#!/usr/bin/env python3
"""Derive Stage-03 sleeve weights only; preserve geometry, rest, animation, gloves.
Usage: build_cuff_skin.py SOURCE_GLTF OUTPUT_GLTF REPORT_JSON
The cuff follows distal forearm rigidly for its last 55mm; C1 blend to the authored
forearm skin over the preceding 65mm. No bone origins, scales or poses change.
"""
import base64,hashlib,json,pathlib,sys
import numpy as np

def build(source,output,report):
    raw=pathlib.Path(source).read_bytes();d=json.loads(raw)
    assert len(d['buffers'])==1 and d['buffers'][0]['uri'].startswith('data:')
    buf=bytearray(base64.b64decode(d['buffers'][0]['uri'].split(',',1)[1]));before=bytes(buf)
    types={5121:np.dtype('u1'),5123:np.dtype('<u2'),5126:np.dtype('<f4')};sizes={'VEC3':3,'VEC4':4,'MAT4':16}
    def access(i):
        a=d['accessors'][i];v=d['bufferViews'][a['bufferView']];n=sizes[a['type']];dt=types[a['componentType']]
        assert 'sparse' not in a and v.get('byteStride',n*dt.itemsize)==n*dt.itemsize
        return np.ndarray((a['count'],n),dt,buf,v.get('byteOffset',0)+a.get('byteOffset',0))
    skin=d['skins'][0];names=[d['nodes'][i].get('name','') for i in skin['joints']]
    ib=access(skin['inverseBindMatrices']).copy().reshape(-1,4,4).transpose(0,2,1)
    bind=np.linalg.inv(ib.astype(float));mi=next(x for x in d['nodes'] if x.get('name')=='FPS_Sleeves')['mesh']
    attrs=d['meshes'][mi]['primitives'][0]['attributes'];v=access(attrs['POSITION']).copy();j=access(attrs['JOINTS_0']);w=access(attrs['WEIGHTS_0'])
    original_j=j.copy();original_w=w.copy();counts={}
    # Membership comes from original skin, never from posed/collapsed geometry.
    for side in ['R','L']:
        wi=names.index('wrist.'+side);ei=names.index('lowerarm01.'+side);anchor=names.index('lowerarm02.'+side)
        axis=bind[wi,:3,3]-bind[ei,:3,3];axis/=np.linalg.norm(axis)
        axial=(v-bind[wi,:3,3])@axis
        belongs=np.array([any(float(weight)>0 and names[int(joint)].endswith('.'+side) for joint,weight in zip(js,ws)) for js,ws in zip(original_j,original_w)])
        u=np.clip((axial+.120)/.065,0,1);blend=u*u*(3-2*u);mask=belongs&(blend>0)
        for idx in np.where(mask)[0]:
            weights={int(b):float(x)*(1-float(blend[idx])) for b,x in zip(original_j[idx],original_w[idx]) if x>0}
            weights[anchor]=weights.get(anchor,0)+float(blend[idx])
            keep=sorted(weights.items(),key=lambda kv:-kv[1])[:4];total=sum(x for _,x in keep)
            j[idx]=0;w[idx]=0
            for k,(b,x) in enumerate(keep):j[idx,k]=b;w[idx,k]=x/total
        counts[side]={'changed_vertices':int(mask.sum()),'rigid_cuff_vertices':int((belongs&(blend>=1)).sum())}
    assert np.all(np.isfinite(w)) and np.all(w>=0) and np.allclose(w.sum(1),1,atol=1e-6)
    allowed=set()
    for key in ['JOINTS_0','WEIGHTS_0']:
        a=d['accessors'][attrs[key]];bv=d['bufferViews'][a['bufferView']];off=bv.get('byteOffset',0)+a.get('byteOffset',0);length=access(attrs[key]).nbytes;allowed.update(range(off,off+length))
    assert all(a==b or i in allowed for i,(a,b) in enumerate(zip(before,buf))), 'non-weight byte modified'
    d['buffers'][0]['uri']='data:application/octet-stream;base64,'+base64.b64encode(buf).decode()
    out=pathlib.Path(output);out.parent.mkdir(parents=True,exist_ok=True);out.write_text(json.dumps(d,separators=(',',':')))
    result={'format':'cqb-cuff-weight-derivation-v1','source':str(source),'source_sha256':hashlib.sha256(raw).hexdigest(),'output_sha256':hashlib.sha256(out.read_bytes()).hexdigest(),'counts':counts,'rigid_anchor':'lowerarm02','rigid_last_mm':55,'transition_mm':65,'changed_binary_channels':['FPS_Sleeves.JOINTS_0','FPS_Sleeves.WEIGHTS_0'],'all_other_binary_bytes_unchanged':True,'rest_nodes_animations_unchanged':True}
    pathlib.Path(report).write_text(json.dumps(result,indent=2));print(json.dumps(result))
if __name__=='__main__':build(*sys.argv[1:])
