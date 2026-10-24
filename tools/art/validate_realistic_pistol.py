"""Validate exported game exterior; not a visual, FPS-hand-fit or hardware test."""
import base64,io,json,math,struct,sys
from pathlib import Path
from PIL import Image

class Audit:
    def __init__(self):self.checks=0;self.errors=[]
    def check(self,ok,why):
        self.checks+=1
        if not ok:self.errors.append(why)

def data(doc,index,buffers):
    a=doc['accessors'][index];v=doc['bufferViews'][a['bufferView']]
    types={5120:('b',1),5121:('B',1),5122:('h',2),5123:('H',2),5125:('I',4),5126:('f',4)}
    fmt,size=types[a['componentType']];width={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
    offset=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',size*width)
    return [struct.unpack_from('<'+fmt*width,buffers[v['buffer']],offset+i*stride) for i in range(a['count'])]

def validate(doc, audit):
    buffers=[]
    for b in doc.get('buffers',[]):
        audit.check(b['uri'].startswith('data:'),'buffer not embedded')
        raw=base64.b64decode(b['uri'].split(',',1)[1],validate=True);buffers.append(raw)
        audit.check(len(raw)==b['byteLength'],'buffer size mismatch')
    for i in doc.get('images',[]):
        raw=base64.b64decode(i['uri'].split(',',1)[1],validate=True)
        im=Image.open(io.BytesIO(raw));im.load();audit.check(im.width>0,'image decode')
    for v in doc.get('bufferViews',[]):audit.check(v.get('byteOffset',0)+v['byteLength']<=len(buffers[v['buffer']]),'bufferView outside buffer')
    tris=0
    for m in doc.get('meshes',[]):
        for p in m['primitives']:
            audit.check(p.get('mode',4)==4,'not triangles')
            pos=data(doc,p['attributes']['POSITION'],buffers)
            norm=data(doc,p['attributes']['NORMAL'],buffers)
            uv=data(doc,p['attributes']['TEXCOORD_0'],buffers)
            ix=[x[0] for x in data(doc,p['indices'],buffers)]
            audit.check(len(pos)==len(norm)==len(uv),'attribute count')
            audit.check(all(math.isfinite(x) for row in pos+norm+uv for x in row),'nonfinite attribute')
            audit.check(all(abs(sum(x*x for x in row)-1)<0.02 for row in norm),'normal not unit')
            audit.check(len(ix)%3==0 and all(0<=x<len(pos) for x in ix),'invalid triangle index')
            if not all(0<=x<len(pos) for x in ix):continue
            for i in range(0,len(ix),3):
                a,b,c=(pos[ix[i+j]] for j in range(3));u=[b[k]-a[k] for k in range(3)];v=[c[k]-a[k] for k in range(3)]
                cross=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
                audit.check(sum(x*x for x in cross)>1e-24,'zero-area triangle in '+m['name']);tris+=1
    return tris

def run(root):
    folder=root/'assets/models/weapons/realism_v1/pistol';a=Audit();tot=0
    for stem in ['core','slide','barrel','magazine']:tot+=validate(json.loads((folder/(stem+'.gltf')).read_text(encoding="utf-8")),a)
    d=json.loads((folder/'core.gltf').read_text(encoding="utf-8"));nodes=d['nodes'];named={n.get('name'):i for i,n in enumerate(nodes)}
    contract=json.loads((folder/'interface.json').read_text(encoding="utf-8"))
    parents={c:i for i,n in enumerate(nodes) for c in n.get('children',[])}
    for name,row in contract['anchors'].items():
        a.check(name in named,'missing anchor '+name)
        if name not in named:continue
        i=named[name];n=nodes[i];a.check(nodes[parents[i]]['name']==row['parent'],'wrong anchor parent '+name)
        a.check(all(abs(x-y)<1e-7 for x,y in zip(n.get('translation',[0,0,0]),row['position'])),'anchor position '+name)
        a.check(n.get('scale',[1,1,1])==[1,1,1],'anchor scale '+name)
    for n in ['WPN_Body','WPN_Slide','WPN_Barrel']:
        a.check(nodes[named[n]].get('translation',[0,0,0])==[0,0,0] and nodes[named[n]].get('scale',[1,1,1])==[1,1,1],'identity '+n)
    a.check('WPN_StockContact' not in named,'fake stock contact')
    a.check(tot==contract['triangles'],'triangle stats mismatch')
    return a,tot
if __name__=='__main__':
    a,tri=run(Path(sys.argv[1]));report={'checks':a.checks,'failed':len(a.errors),'triangles':tri,'errors':a.errors,'scope':'static geometry/contract only'}
    print(json.dumps(report,ensure_ascii=False))
    sys.exit(bool(a.errors))
