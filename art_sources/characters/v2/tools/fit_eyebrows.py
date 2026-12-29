"""Fit only the existing eyebrow strip to the authored skinned face.
Do not move any bones, eyes, skin surface, equipment surface, or animation.
"""
from pathlib import Path
import base64, collections, hashlib, json, math, struct

MARK='cqb_eyebrow_surface_fit'
VERSION=1

class TextGltf:
    def __init__(self,path):
        self.path=Path(path); self.doc=json.loads(self.path.read_text())
        self.data=[bytearray(base64.b64decode(x['uri'].split(',',1)[1])) for x in self.doc['buffers']]
    def accessor(self,index):
        a=self.doc['accessors'][index]; v=self.doc['bufferViews'][a['bufferView']]
        fmt={5121:'B',5123:'H',5125:'I',5126:'f'}[a['componentType']]
        width={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
        fmt='<'+fmt*width;packed=struct.calcsize(fmt)
        start=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',packed)
        return a, self.data[v['buffer']], fmt, start,stride
    def read(self,index):
        a,b,fmt,start,stride=self.accessor(index)
        return [struct.unpack_from(fmt,b,start+i*stride) for i in range(a['count'])]
    def write(self,index,rows):
        a,b,fmt,start,stride=self.accessor(index)
        assert len(rows)==a['count']
        for i,r in enumerate(rows):struct.pack_into(fmt,b,start+i*stride,*r)
        # Bounds must describe the quantized values actually stored in glTF.
        actual=self.read(index)
        if 'min'in a:a['min']=[min(r[j]for r in actual)for j in range(len(actual[0]))]
        if 'max'in a:a['max']=[max(r[j]for r in actual)for j in range(len(actual[0]))]
    def primitive(self,name):
        rows=[p for m in self.doc['meshes']for p in m['primitives'] if self.doc['materials'][p['material']]['name']==name]
        if len(rows)!=1:raise ValueError(f'Expected exactly one {name} primitive, got {len(rows)}')
        return rows[0]
    def joints(self):
        return [self.doc['nodes'][i]['name'] for i in self.doc['skins'][0]['joints']]
    def encoded(self):
        for row,data in zip(self.doc['buffers'],self.data):
            row['uri']=row['uri'].split(',',1)[0]+','+base64.b64encode(data).decode()
        return json.dumps(self.doc,separators=(',',':'),ensure_ascii=False).encode()

def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def unit(a):
    length=math.sqrt(sum(x*x for x in a))
    return tuple(x/length for x in a) if length>1e-12 else (0.,0.,-1.)

def surface_finder(head):
    prim=head.primitive('Skin_PBR')
    vertices=head.read(prim['attributes']['POSITION']);joints=head.read(prim['attributes']['JOINTS_0']);weights=head.read(prim['attributes']['WEIGHTS_0'])
    ids=[x[0]for x in head.read(prim['indices'])]
    tris=[]
    for i in range(0,len(ids),3):
        a,b,c=ids[i:i+3];p,q,r=vertices[a],vertices[b],vertices[c]
        u=sub(q,p);v=sub(r,p)
        det=u[0]*v[1]-u[1]*v[0]
        if abs(det)<1e-12:continue
        tris.append((p,u,v,det,(a,b,c),min(p[0],q[0],r[0]),max(p[0],q[0],r[0]),min(p[1],q[1],r[1]),max(p[1],q[1],r[1])))
    def find(x,y):
        best=None
        for p,u,v,det,ids,lo,hi,bot,top in tris:
            if not (lo-1e-6<=x<=hi+1e-6 and bot-1e-6<=y<=top+1e-6):continue
            dx=x-p[0];dy=y-p[1]
            s=(dx*v[1]-dy*v[0])/det;t=(dy*u[0]-dx*u[1])/det
            if s < -1e-6 or t < -1e-6 or s+t>1+1e-6:continue
            z=p[2]+s*u[2]+t*v[2]
            if best is None or z<best[0]:
                coefficients=(max(0.,1-s-t),max(0.,s),max(0.,t))
                accum=collections.defaultdict(float)
                for index,k in zip(ids,coefficients):
                    for j,w in zip(joints[index],weights[index]):accum[j]+=k*w
                ranked=sorted(((j,w)for j,w in accum.items() if w>1e-8),key=lambda row:(-row[1],row[0]))
                if sum(w for _,w in ranked[4:])>.01:raise ValueError('Excess skin influence would be lost')
                ranked=ranked[:4];total=sum(w for _,w in ranked)
                js=[j for j,w in ranked];ws=[w/total for j,w in ranked]
                best=(z,tuple(js+[0]*(4-len(js))),tuple(ws+[0.]*(4-len(ws))))
        if best is None:raise ValueError(f'Brow has no donor skin at {x:.6f},{y:.6f}')
        return best
    return find

def fit(head_path,details_path):
    head=TextGltf(head_path);details=TextGltf(details_path)
    if details.doc.get('extras',{}).get(MARK)==VERSION:return False
    if head.joints()!=details.joints():raise ValueError('Face/detail joint tables differ')
    find=surface_finder(head);prim=details.primitive('Eyebrow');attrs=prim['attributes']
    old=details.read(attrs['POSITION'])
    new=[None]*len(old);new_joints=[None]*len(old);new_weights=[None]*len(old);before=[]
    for sign in [-1,1]:
        # The source tube generator uses five six-sided cross-section rings.
        order=sorted([i for i,(x,y,z)in enumerate(old) if sign*x>0],key=lambda i:abs(old[i][0]))
        eye_prim=details.primitive('Eye_Sclera')
        eye=[r for r in details.read(eye_prim['attributes']['POSITION']) if r[0]*sign>0]
        ex=(min(abs(p[0])for p in eye)+max(abs(p[0])for p in eye))/2
        ey=(min(p[1]for p in eye)+max(p[1]for p in eye))/2
        radius=(max(p[1]for p in eye)-min(p[1]for p in eye))/2
        # A rounded, asymmetric brow arch, tapered toward the temple; its width and
        # height scale with this avatar's authored eye globe, not world distances.
        arc_x=(-1.30,-.62,.12,.85,1.58)
        arc_y=(1.28,1.45,1.54,1.42,1.16)
        taper=(.68,1.0,.86,.58,.22)
        if len(order)!=30:raise ValueError('Unexpected authored brow topology; re-evaluate art fit')
        for k in range(5):
            ring=order[k*6:k*6+6]
            center=tuple(sum(old[i][axis]for i in ring)/6 for axis in range(3))
            center_x=sign*(ex+radius*arc_x[k])
            center_y=ey+radius*arc_y[k]
            for i in ring:
                x0,y0,z0=old[i]
                old_surface,_,_=find(x0,y0)
                before.append(z0-old_surface)
                x=center_x+(x0-center[0])*.65*taper[k]
                y=center_y+(y0-center[1])*taper[k]
                surface,joints,weights=find(x,y)
                # Preserve a small cross-section, all just above the donor skin.
                # The sub-millimetre lift avoids interrupted eyebrows after skinning.
                new[i]=(x,y,surface-.00078+(z0-center[2])*.20*taper[k])
                new_joints[i]=joints;new_weights[i]=weights
    if min(before)<0.003:raise ValueError('Unexpected already-visible/unfitted brow; inspect before refitting')
    indices=[x[0]for x in details.read(prim['indices'])]
    # Rebuild only eyebrow vertex normals after the conforming transform.
    accumulated=[[0.,0.,0.]for _ in new]
    for i in range(0,len(indices),3):
        a,b,c=indices[i:i+3];n=cross(sub(new[b],new[a]),sub(new[c],new[a]))
        for index in (a,b,c):
            for axis in range(3):accumulated[index][axis]+=n[axis]
    normals=[unit(v)for v in accumulated]
    details.write(attrs['POSITION'],new)
    details.write(attrs['NORMAL'],normals)
    details.write(attrs['JOINTS_0'],new_joints)
    details.write(attrs['WEIGHTS_0'],new_weights)
    details.doc.setdefault('extras',{})[MARK]=VERSION
    details.path.write_bytes(details.encoded())
    print('BROW_SURFACE_FIT vertices=',len(new),'old_behind_m=',round(min(before),6),round(max(before),6))
    return True

def fit_package(dest,entries):
    primary=next(x for x in entries if x['node']=='Skin_HeadNeck')
    detail=next(x for x in entries if x['node']=='Equipment_BoneBound')
    path=Path(dest)/detail['path']
    if fit(Path(dest)/primary['path'],path):
        result=path.read_bytes()
        if len(result)>880000:raise ValueError(f'Fitted face detail module exceeds delivery cap: {path}')
        detail['bytes']=len(result);detail['sha256']=hashlib.sha256(result).hexdigest()

if __name__=='__main__':
    import argparse
    parser=argparse.ArgumentParser()
    parser.add_argument('head',type=Path);parser.add_argument('details',type=Path)
    a=parser.parse_args();fit(a.head,a.details)
