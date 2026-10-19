#!/usr/bin/env python3
"""Deterministic geometry authoring from the committed CC0-derived V2 garments.
No Blender/MPFB install is required for this derived, isolated study. Not a cloth simulator.
Retains the original rig/rest/inverse binds. Players load standard baked glTF, not Python.
"""
import argparse
import base64
import copy
import hashlib
import json
import math
from pathlib import Path
import numpy as np
ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / 'assets/characters/v2'
TARGET = ROOT / 'assets/characters/wardrobe'
DT = {5121: np.dtype('u1'), 5123: np.dtype('<u2'), 5125: np.dtype('<u4'), 5126: np.dtype('<f4')}
SIZE = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
EXPECTED = {'02_Combat_Shirt.gltf':'1e25829e19007d15c3f02e56e5193c1d5cbc0ced7ed1c8c12dad6c08b0089e40',
            '03_Combat_Trousers.gltf':'5084507af5a6b072d62615d5a6fb74f17d9ac3bd88cb22c96210949278b7271e'}

def load(name):
    data = (SOURCE/'parts'/name).read_bytes()
    if hashlib.sha256(data).hexdigest() != EXPECTED[name]:
        raise ValueError('Changed input garment: '+name)
    doc = json.loads(data)
    return doc, base64.b64decode(doc['buffers'][0]['uri'].split(',')[1])

def read(doc, binary, index):
    a = doc['accessors'][index]; v = doc['bufferViews'][a['bufferView']]
    return np.frombuffer(binary, dtype=DT[a['componentType']], count=a['count']*SIZE[a['type']],
                         offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],-1).copy()

def source_arrays(doc, binary):
    p = doc['meshes'][0]['primitives'][0]
    return {k:read(doc,binary,v) for k,v in p['attributes'].items()},read(doc,binary,p['indices']).reshape(-1,3)

def bone_positions(doc):
    parents = {c:i for i,n in enumerate(doc['nodes']) for c in n.get('children',[])}
    def matrix(i):
        n=doc['nodes'][i]
        m=np.array(n.get('matrix',np.eye(4).T.flatten()),dtype=float).reshape(4,4).T
        if 'translation' in n: m[:3,3]=n['translation']
        if 'rotation' in n:
            x,y,z,w=n['rotation']
            m[:3,:3]=[[1-2*y*y-2*z*z,2*x*y-2*z*w,2*x*z+2*y*w],
                       [2*x*y+2*z*w,1-2*x*x-2*z*z,2*y*z-2*x*w],
                       [2*x*z-2*y*w,2*y*z+2*x*w,1-2*x*x-2*y*y]]
        if 'scale' in n: m[:3,:3]*=n['scale']
        return matrix(parents[i])@m if i in parents else m
    return {n['name']:matrix(i)[:3,3] for i,n in enumerate(doc['nodes']) if 'name' in n}

def subdivide(arrays, faces):
    """One linear split, retaining UV seams and <=4 normalized skin influences."""
    work={k:list(a.astype(float)) for k,a in arrays.items()}; edges={}
    def midpoint(a,b):
        key=tuple(sorted((int(a),int(b))))
        if key in edges:return edges[key]
        i=len(work['POSITION']);edges[key]=i
        for k in work:
            if k not in ['JOINTS_0','WEIGHTS_0']:work[k].append((arrays[k][a]+arrays[k][b])*0.5)
        combined={}
        for index in [a,b]:
            for joint,weight in zip(arrays['JOINTS_0'][index],arrays['WEIGHTS_0'][index]):
                combined[int(joint)]=combined.get(int(joint),0)+float(weight)*0.5
        ranked=sorted(combined.items(),key=lambda x:(-x[1],x[0]))[:4]
        ranked += [(0,0)]*(4-len(ranked)); total=sum(w for _,w in ranked)
        work['JOINTS_0'].append(np.array([j for j,_ in ranked],dtype=float))
        work['WEIGHTS_0'].append(np.array([w/total for _,w in ranked]))
        return i
    triangles=[]
    for a,b,c in faces:
        ab,bc,ca=midpoint(a,b),midpoint(b,c),midpoint(c,a)
        triangles.extend([[a,ab,ca],[ab,b,bc],[ca,bc,c],[ab,bc,ca]])
    result={k:np.array(v,dtype='<u2' if k=='JOINTS_0' else '<f4') for k,v in work.items()}
    return result,np.array(triangles,dtype='<u2')

def normals(vertices,faces):
    accum=np.zeros_like(vertices,dtype=float)
    cross=np.cross(vertices[faces[:,1]]-vertices[faces[:,0]],vertices[faces[:,2]]-vertices[faces[:,0]])
    for c in range(3):np.add.at(accum,faces[:,c],cross)
    # Smooth UV duplicates together; preserve positional continuity across the shirt split.
    _,inverse=np.unique(np.round(vertices,6),axis=0,return_inverse=True)
    welded=np.zeros((inverse.max()+1,3));np.add.at(welded,inverse,accum);accum=welded[inverse]
    accum/=np.maximum(np.linalg.norm(accum,axis=1,keepdims=True),1e-12)
    return accum.astype('<f4')

def limb_coordinates(vertices,start,end):
    axis=end-start; length=np.linalg.norm(axis); axis=axis/length
    u=np.cross(axis,np.array([0.,0.,1.]));u/=np.linalg.norm(u);v=np.cross(axis,u)
    offset=vertices-start
    return offset@axis/length,np.arctan2(offset@v,offset@u)

def ridge(t,angle,center,width,amplitude,phase=0.,skew=0.04):
    offset=t-center-skew*np.sin(angle+phase)
    profile=np.exp(-(offset/width)**2)-.32*np.exp(-((offset-width*1.45)/(width*.85))**2)
    return amplitude*profile*(0.6+0.4*np.cos(angle-phase))**2

def garment_weights(arrays,faces,doc,garment):
    """Continuous 2-bone chain interpolation + torso blend, <=4 influences.
    Avoid the small-edge discontinuities in the original body-derived garment weights.
    Skeleton/rest/binds are not edited; only this variant's cloth skin is authored.
    """
    vertices=arrays['POSITION'].astype(float);positions=bone_positions(doc)
    names=[doc['nodes'][i]['name']for i in doc['skins'][0]['joints']];lookup={n:i for i,n in enumerate(names)}
    weights=np.zeros((len(vertices),164),dtype=float)
    def chain(bones):
        points=np.array([positions[n]for n in bones]);segments=points[1:]-points[:-1]
        lengths=np.linalg.norm(segments,axis=1);cumulative=np.r_[0.,np.cumsum(lengths)]
        # A nearest-segment projection has discontinuous Voronoi jumps on the inside
        # of the bent rest elbow. Project to the whole limb axis instead.
        axis=points[-1]-points[0];axis/=np.linalg.norm(axis)
        distance=(vertices-points[0])@axis
        centers=np.r_[((points[:-1]+points[1:])*.5-points[0])@axis,(points[-1]-points[0])@axis+.015]
        result=np.zeros((len(vertices),164))
        for row,t in enumerate(distance):
            i=int(np.clip(np.searchsorted(centers,t)-1,0,len(centers)-2));blend=float(np.clip((t-centers[i])/(centers[i+1]-centers[i]),0,1))
            result[row,lookup[bones[i]]]=1-blend;result[row,lookup[bones[i+1]]]=blend
        return result
    if garment=='trousers':
        left=chain(['upperleg01.L','upperleg02.L','lowerleg01.L','lowerleg02.L','foot.L'])
        right=chain(['upperleg01.R','upperleg02.R','lowerleg01.R','lowerleg02.R','foot.R'])
        legs=np.where((vertices[:,0]<0)[:,None],left,right)
        cross=np.clip((vertices[:,0]+.10)/.20,0,1);cross=cross*cross*(3-2*cross)
        hips=np.zeros_like(weights)
        hips[:,lookup['upperleg01.L']]=1-cross
        hips[:,lookup['upperleg01.R']]=cross
        groin=np.clip((vertices[:,1]-.72)/.10,0,1);groin=groin*groin*(3-2*groin)
        weights=legs*(1-groin[:,None])+hips*groin[:,None]
        belt=np.clip((vertices[:,1]-.89)/.11,0,1);belt=belt*belt*(3-2*belt)
        weights*=1-belt[:,None];weights[:,lookup['pelvis']]+=belt
        indices=np.argsort(-weights,axis=1,kind='stable')[:,:4]
        values=np.take_along_axis(weights,indices,axis=1);values/=values.sum(1,keepdims=True)
        arrays['JOINTS_0']=indices.astype('<u2');arrays['WEIGHTS_0']=values.astype('<f4')
        return
    for side in ['L','R']:
        side_mask=vertices[:,0]<0 if side=='L' else vertices[:,0]>=0
        if garment=='shirt':
            bones=['upperarm01.'+side,'upperarm02.'+side,'lowerarm01.'+side,'lowerarm02.'+side,'wrist.'+side]
            relevant=np.array([n.endswith('.'+side) and n.startswith(('upperarm','lowerarm','wrist','shoulder'))for n in names])
            blend=np.clip((abs(vertices[:,0])-.11)/.17,0,1)
            blend=blend*blend*(3-2*blend)
        else:
            bones=['upperleg01.'+side,'upperleg02.'+side,'lowerleg01.'+side,'lowerleg02.'+side,'foot.'+side]
            blend=np.ones(len(vertices))
            crotch=np.clip(abs(vertices[:,0])/.080,0,1)
            crotch=crotch*crotch*(3-2*crotch)
            hip=np.clip((vertices[:,1]-.70)/.10,0,1)
            blend=1-hip*(1-crotch)
        # Smooth the semantic torso/limb mask across welded topology, not top-4 selection.
        _,first,inverse=np.unique(np.round(vertices,6),axis=0,return_index=True,return_inverse=True)
        count=np.bincount(inverse);field=np.bincount(inverse,weights=blend)/count
        edge=np.sort(np.concatenate([inverse[faces[:,[0,1]]],inverse[faces[:,[1,2]]],inverse[faces[:,[2,0]]]]),axis=1)
        edge=np.unique(edge,axis=0);edges=np.r_[edge,edge[:,::-1]];degree=np.bincount(edges[:,0],minlength=len(field))
        for _ in range(0):
            neighbors=np.bincount(edges[:,0],weights=field[edges[:,1]],minlength=len(field))
            field=.65*field+.35*neighbors/np.maximum(degree,1)
        blend=np.clip(field[inverse],0,1)*side_mask
        weights+=chain(bones)*blend[:,None]
    remainder=np.maximum(0,1-weights.sum(1))
    if garment=='trousers':weights[:,lookup['pelvis']]+=remainder
    else:
        spine=['spine05','spine04','spine03','spine02','spine01']
        ys=np.array([positions[n][1]for n in spine])
        for row,y in enumerate(vertices[:,1]):
            i=int(np.clip(np.searchsorted(ys,y)-1,0,len(spine)-2));blend=float(np.clip((y-ys[i])/(ys[i+1]-ys[i]),0,1))
            weights[row,lookup[spine[i]]]+=remainder[row]*(1-blend)
            weights[row,lookup[spine[i+1]]]+=remainder[row]*blend
    indices=np.argsort(-weights,axis=1,kind='stable')[:,:4]
    values=np.take_along_axis(weights,indices,axis=1);values/=values.sum(1,keepdims=True)
    arrays['JOINTS_0']=indices.astype('<u2');arrays['WEIGHTS_0']=values.astype('<f4')

def sculpt(arrays,faces,doc,garment):
    v=arrays['POSITION'].astype(float); n=arrays['NORMAL'].astype(float)
    n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-12)
    positions=bone_positions(doc); joint_names=[doc['nodes'][i]['name'] for i in doc['skins'][0]['joints']]
    def influence(prefixes):
        ok=np.array([any(name.startswith(p) for p in prefixes) for name in joint_names])
        return np.sum(ok[arrays['JOINTS_0']]*arrays['WEIGHTS_0'],axis=1)
    displacement=np.full(len(v),0.0035 if garment=='shirt' else 0.005)
    if garment=='shirt':
        for side in ['L','R']:
            arm=influence(['upperarm01.'+side,'upperarm02.'+side])
            fore=influence(['lowerarm01.'+side,'lowerarm02.'+side,'wrist.'+side])
            t,a=limb_coordinates(v,positions['upperarm01.'+side],positions['lowerarm01.'+side])
            phase=0.3 if side=='L' else -0.25
            displacement+=arm*(0.002+ridge(t,a,.24,.11,.0035,phase,.09)+ridge(t,a,.72,.065,.009,phase,.08)+ridge(t,a,.90,.045,.007,phase+.8,.06))
            t,a=limb_coordinates(v,positions['lowerarm01.'+side],positions['wrist.'+side])
            displacement+=fore*(0.001+ridge(t,a,.18,.065,.007,phase,.06)+ridge(t,a,.71,.055,.005,phase+.7,.05)+ridge(t,a,.87,.045,.006,phase,.035))
        torso=influence(['spine','breast'])
        t=(v[:,1]-1.08)/.23;a=np.arctan2(v[:,2]-.015,v[:,0])
        displacement+=torso*(ridge(t,a,.12,.075,.006,0.,.1)+ridge(t,a,.31,.07,.005,1.,.15))
    else:
        for side in ['L','R']:
            thigh=influence(['upperleg01.'+side,'upperleg02.'+side])
            shin=influence(['lowerleg01.'+side,'lowerleg02.'+side])
            phase=.4 if side=='L' else -.3
            t,a=limb_coordinates(v,positions['upperleg01.'+side],positions['lowerleg01.'+side])
            displacement+=thigh*(0.0015+ridge(t,a,.21,.06,.006,phase,.11)+ridge(t,a,.79,.045,.008,phase,.06)+ridge(t,a,.91,.035,.007,phase+.6,.04))
            t,a=limb_coordinates(v,positions['lowerleg01.'+side],positions['foot.'+side])
            displacement+=shin*(ridge(t,a,.10,.045,.0065,phase,.03)+ridge(t,a,.23,.045,.003,phase+.7,.06)+ridge(t,a,.68,.045,.006,phase,.05)+ridge(t,a,.79,.035,.006,phase+.8,.04))
    displacement=np.maximum(displacement,0.0005)
    oldcross=np.cross(v[faces[:,1]]-v[faces[:,0]],v[faces[:,2]]-v[faces[:,0]])
    oldarea=np.linalg.norm(oldcross,axis=1);valid=oldarea>1e-10
    requested=displacement.copy()
    # A normal offset can collapse the original tight armpit/crotch concavity.
    # Constrain local offsets instead of accepting flipped faces or changing the rig.
    for iteration in range(32):
        candidate=(v+n*displacement[:,None]).astype('<f4')
        cross=np.cross(candidate[faces[:,1]]-candidate[faces[:,0]],candidate[faces[:,2]]-candidate[faces[:,0]])
        bad=valid & ((np.sum(oldcross*cross,axis=1)<=0) | (np.linalg.norm(cross,axis=1)<oldarea*.25))
        if not np.any(bad):break
        touched=np.unique(faces[bad]);displacement[touched]*=.5
        # Reduce the one-ring transition too; avoid introducing a sharp ring at the guard.
        neighbors=np.unique(faces[np.any(np.isin(faces,touched),axis=1)])
        displacement[np.setdiff1d(neighbors,touched)]*=.85
    arrays['POSITION']=(v+n*displacement[:,None]).astype('<f4')
    arrays['NORMAL']=normals(arrays['POSITION'],faces)
    newv=arrays['POSITION'];newcross=np.cross(newv[faces[:,1]]-newv[faces[:,0]],newv[faces[:,2]]-newv[faces[:,0]])
    flip=int(np.sum(np.sum(oldcross[valid]*newcross[valid],axis=1)<=0))
    if np.any(np.linalg.norm(newcross[valid],axis=1)<oldarea[valid]*.25):raise ValueError('Collapsed garment faces')
    report={'vertices':len(v),'triangles':len(faces),'min_ease_m':float(displacement.min()),'max_ease_fold_m':float(displacement.max()),'reversed_faces':flip,'locally_constrained_vertices':int(np.sum(displacement<requested*.99)),'constraint_iterations':iteration}
    if flip:raise ValueError('Fold inverted original faces')
    if displacement.max()>.022:raise ValueError('Excessive garment displacement')
    return report

def write_module(doc,binary,arrays,faces,name,filename):
    d=copy.deepcopy(doc);data=bytearray();views=[];access=[]
    def append(a,typ,component,target=None,bounds=False):
        while len(data)%4:data.append(0)
        start=len(data);data.extend(np.asarray(a,dtype=DT[component]).tobytes());view={'buffer':0,'byteOffset':start,'byteLength':len(data)-start}
        if target:view['target']=target
        views.append(view);acc={'bufferView':len(views)-1,'componentType':component,'count':len(a),'type':typ}
        if bounds:acc.update(min=np.min(a,axis=0).tolist(),max=np.max(a,axis=0).tolist())
        access.append(acc);return len(access)-1
    binds=read(doc,binary,doc['skins'][0]['inverseBindMatrices'])
    d['skins'][0]['inverseBindMatrices']=append(binds,'MAT4',5126)
    used=np.unique(faces);mapping=np.full(len(arrays['POSITION']),-1,dtype=int);mapping[used]=np.arange(len(used))
    attrs={}
    for k,a in arrays.items():attrs[k]=append(a[used],{2:'VEC2',3:'VEC3',4:'VEC4'}[a.shape[1]],5123 if k=='JOINTS_0' else 5126,34962,k=='POSITION')
    indices=append(mapping[faces].reshape(-1,1),'SCALAR',5123,34963)
    for im in d.get('images',[]):
        old=doc['bufferViews'][im['bufferView']];raw=binary[old.get('byteOffset',0):old.get('byteOffset',0)+old['byteLength']]
        while len(data)%4:data.append(0)
        start=len(data);data.extend(raw);views.append({'buffer':0,'byteOffset':start,'byteLength':len(raw)});im['bufferView']=len(views)-1
    d['meshes']=[{'name':name,'primitives':[{'attributes':attrs,'indices':indices,'material':0}]}]
    for n in d['nodes']:
        if 'mesh' in n:n['mesh']=0;n['name']=name
    d['bufferViews']=views;d['accessors']=access;d['buffers']=[{'byteLength':len(data),'uri':'data:application/octet-stream;base64,'+base64.b64encode(data).decode()}]
    d['asset']['generator']='CQB isolated garment authoring v1; source MPFB CC0-derived V2; skeleton preserved'
    d.pop('animations',None)
    p=TARGET/'parts'/filename;p.write_text(json.dumps(d,separators=(',',':'))+'\n')
    return {'path':'parts/'+filename,'node':name,'source_mesh':name,'primary':False,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}

def details(doc,arrays,source_faces):
    pos=bone_positions(doc);verts=[];uv=[];faces=[];joint=[];weights=[]
    def add(v,tex,reference=None):
        nearest=int(np.argmin(np.sum((arrays['POSITION']-(v if reference is None else reference))**2,axis=1)))
        verts.append(v);uv.append(tex);joint.append(arrays['JOINTS_0'][nearest]);weights.append(arrays['WEIGHTS_0'][nearest]);return len(verts)-1
    def band(center,axis,rx,rz,width,segments=32,opening=0.):
        axis=np.array(axis,dtype=float);axis/=np.linalg.norm(axis)
        u=np.cross(axis,[0,0,1.]);u/=np.linalg.norm(u);z=np.cross(axis,u)
        rings=[]
        # A real closed rolled edge; not a painted stripe or alpha decal.
        profile=[(-width*.5,-.001),(-width*.5,.002),(width*.5,.002),(width*.5,-.001)]
        for along,radius in profile:
            row=[]
            for i in range(segments+1):
                t=opening+(2*math.pi-2*opening)*i/segments
                v=center+axis*along+u*(rx+radius)*math.sin(t)+z*(rz+radius)*math.cos(t)
                row.append(add(v,[i/segments,along/width+.5],center+u*rx*math.sin(t)+z*rz*math.cos(t)))
            rings.append(row)
        for r in range(4):
            nxt=(r+1)%4
            for i in range(segments):
                a,b,c,e=rings[r][i],rings[r][i+1],rings[nxt][i],rings[nxt][i+1]
                faces.extend([[a,b,c],[b,e,c]])
        if opening:
            for end in [0,segments]:
                a,b,c,e=[row[end]for row in rings];faces.extend([[a,c,b],[a,e,c]])
    # Find the actual welded sleeve opening instead of guessing a cylinder radius.
    _,first,inverse=np.unique(np.round(arrays['POSITION'],6),axis=0,return_index=True,return_inverse=True)
    wf=inverse[source_faces];edges=np.sort(np.concatenate([wf[:,[0,1]],wf[:,[1,2]],wf[:,[2,0]]]),axis=1)
    unique,counts=np.unique(edges,axis=0,return_counts=True)
    boundary=first[np.unique(unique[counts==1])]
    for side in ['L','R']:
        axis=pos['lowerarm01.'+side]-pos['wrist.'+side];axis/=np.linalg.norm(axis)
        u=np.cross(axis,[0,0,1.]);u/=np.linalg.norm(u);z=np.cross(axis,u)
        points=arrays['POSITION'][boundary];near=np.linalg.norm(points-pos['wrist.'+side],axis=1)<.105
        ids=boundary[near]
        if len(ids)<8:raise ValueError('Missing actual sleeve opening')
        angles=np.arctan2((arrays['POSITION'][ids]-pos['wrist.'+side])@u,(arrays['POSITION'][ids]-pos['wrist.'+side])@z)
        ids=ids[np.argsort(angles)];rings=[]
        for along,outward in [(0.,0.),(0.,.003),(.027,.003),(.027,0.)]:
            rings.append([add(arrays['POSITION'][i]+axis*along+arrays['NORMAL'][i]*outward,[j/len(ids),along/.027],arrays['POSITION'][i])for j,i in enumerate(ids)])
        for r in range(4):
            nr=(r+1)%4
            for i in range(len(ids)):
                j=(i+1)%len(ids);a,b,c,e=rings[r][i],rings[r][j],rings[nr][i],rings[nr][j]
                faces.extend([[a,b,c],[b,e,c]])
    # Open-front stand collar: cloth edge has actual 3mm thickness, no new headgear.
    band(np.array([0.,1.523,-.013]),np.array([0.,1.,0.]),.080,.066,.038,40,.48)
    a={'POSITION':np.asarray(verts,dtype='<f4'),'NORMAL':np.zeros((len(verts),3),dtype='<f4'),'TEXCOORD_0':np.asarray(uv,dtype='<f4'),'JOINTS_0':np.asarray(joint,dtype='<u2'),'WEIGHTS_0':np.asarray(weights,dtype='<f4')}
    f=np.asarray(faces,dtype='<u2')[:,[0,2,1]];a['NORMAL']=normals(a['POSITION'],f)
    return a,f

def build():
    (TARGET/'parts').mkdir(parents=True,exist_ok=True)
    outputs=[];reports={};shirts=None
    for filename,kind in [('02_Combat_Shirt.gltf','shirt'),('03_Combat_Trousers.gltf','trousers')]:
        d,b=load(filename);a,f=source_arrays(d,b);a,f=subdivide(a,f);reports[kind]=sculpt(a,f,d,kind);garment_weights(a,f,d,kind)
        if kind=='shirt':
            shirts=(d,b,copy.deepcopy(a),f);left=np.mean(a['POSITION'][f][:,:,0],axis=1)<0
            outputs.append(write_module(d,b,a,f[left],'Combat_Shirt_Left','02_Combat_Shirt_Left.gltf'))
            outputs.append(write_module(d,b,a,f[~left],'Combat_Shirt_Right','02_Combat_Shirt_Right.gltf'))
        else:outputs.append(write_module(d,b,a,f,'Combat_Trousers','03_Combat_Trousers.gltf'))
    d,b,a,f=shirts;detail_a,detail_f=details(d,a,f);outputs.append(write_module(d,b,detail_a,detail_f,'Garment_Edge_Details','11_Garment_Edge_Details.gltf'))
    manifest=json.loads((SOURCE/'manifest.json').read_text());modules=[]
    for m in manifest['modules']:
        if m['node']=='Combat_Shirt':modules+=outputs[:2]
        elif m['node']=='Combat_Trousers':modules.append(outputs[2])
        else:m['path']='../v2/'+m['path'];modules.append(m)
    modules.append(outputs[3]);manifest.update(modules=modules,expected_meshes=len(modules),name='M3 isolated garment shape study',source_variant='../v2',garment_reports=reports)
    (TARGET/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    result={'input_sha256':EXPECTED,'garments':reports,'detail_vertices':len(detail_a['POSITION']),'detail_triangles':len(detail_f),'modules':outputs,'expected_bones':164,'expected_meshes':len(modules),'source_assets_unchanged':True}
    (TARGET/'build_report.json').write_text(json.dumps(result,indent=2)+'\n')
    print('GARMENT_BUILD_DONE',json.dumps(reports),'details',len(detail_f),'modules',len(modules))
if __name__=='__main__':
    build()
