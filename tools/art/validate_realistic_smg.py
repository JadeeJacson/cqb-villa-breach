"""Static validator for the self-contained realistic SMG glTF modules."""
import base64, json, math, struct, sys
from pathlib import Path
root=Path(sys.argv[1] if len(sys.argv)>1 else '.').resolve()
folder=root/'assets/models/weapons/realism_v1/smg'
contract=json.loads((folder/'interface.json').read_text(encoding="utf-8"))
fail=[]; modules={}; total_mesh=total_tri=0
required=['WPN_Body','WPN_Grip_R','WPN_Muzzle','WPN_Magazine','WPN_Magwell','WPN_MagazineSeated','WPN_MagazineOut','WPN_MagazineGrip','WPN_EjectionPort','WPN_OpticSocket','WPN_ChargeHandle','WPN_StockContact','WPN_Support_L','WPN_SightRear','WPN_SightFront']
if contract.get('interface_version')!='realism-smg-v1': fail.append('interface namespace')
for label in required:
    if label not in contract.get('anchors',{}) and label not in ['WPN_Body','WPN_Magazine','WPN_ChargeHandle']: fail.append('contract missing '+label)
ctype={5121:('B',1),5123:('H',2),5125:('I',4),5126:('f',4)}
comps={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
for name in contract['modules']:
    p=folder/name; doc=json.loads(p.read_text(encoding="utf-8")); blob=base64.b64decode(doc['buffers'][0]['uri'].split(',',1)[1]); nodes={n.get('name') for n in doc.get('nodes',[])}
    if name=='core.gltf':
        for label in ['WPN_Body','WPN_Magazine','WPN_ChargeHandle']+list(contract['anchors']):
            if label not in nodes: fail.append('core node missing '+label)
    tris=0; zero=0; meshes=len(doc.get('meshes',[]))
    for mesh in doc.get('meshes',[]):
        for prim in mesh.get('primitives',[]):
            ia=doc['accessors'][prim['indices']]; pa=doc['accessors'][prim['attributes']['POSITION']]
            iv=doc['bufferViews'][ia['bufferView']]; pv=doc['bufferViews'][pa['bufferView']]
            if ia['count']%3: fail.append(name+' index count')
            fmt,isz=ctype[ia['componentType']]; ioff=iv.get('byteOffset',0)+ia.get('byteOffset',0); istride=iv.get('byteStride',isz)
            idx=[struct.unpack_from('<'+fmt,blob,ioff+i*istride)[0] for i in range(ia['count'])]
            poff=pv.get('byteOffset',0)+pa.get('byteOffset',0); pstride=pv.get('byteStride',12)
            pos=[struct.unpack_from('<fff',blob,poff+i*pstride) for i in range(pa['count'])]
            for i in range(0,len(idx),3):
                a,b,c=(pos[idx[i]],pos[idx[i+1]],pos[idx[i+2]])
                ab=(b[0]-a[0],b[1]-a[1],b[2]-a[2]); ac=(c[0]-a[0],c[1]-a[1],c[2]-a[2])
                cr=(ab[1]*ac[2]-ab[2]*ac[1],ab[2]*ac[0]-ab[0]*ac[2],ab[0]*ac[1]-ab[1]*ac[0])
                if sum(v*v for v in cr)<1e-20: zero+=1
            tris += len(idx)//3
            if 'NORMAL' not in prim['attributes'] or 'TEXCOORD_0' not in prim['attributes']: fail.append(name+' missing normal/uv')
    if zero: fail.append(f'{name} zero-area {zero}')
    modules[name]={'meshes':meshes,'triangles':tris,'bytes':p.stat().st_size,'zero_area':zero}
    total_mesh+=meshes; total_tri+=tris
if total_mesh!=contract['mesh_count']: fail.append('mesh total mismatch')
if total_tri!=contract['triangles']: fail.append('triangle total mismatch')
report={'checks':'self-contained JSON/buffers, nodes, indexed triangles, zero area, normals, UV, contract totals','failures':fail,'mesh_count':total_mesh,'triangles':total_tri,'modules':modules}
out=Path(sys.argv[2]) if len(sys.argv)>2 else root/'smg-static-validation.json'; out.write_text(json.dumps(report,indent=2))
print(f'SMG_STATIC_DONE meshes={total_mesh} triangles={total_tri} failures={len(fail)}')
for f in fail: print('FAIL',f)
raise SystemExit(1 if fail else 0)
