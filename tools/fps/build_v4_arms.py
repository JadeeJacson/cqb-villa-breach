#!/usr/bin/env python3
"""Build NEW FPS-only clothing and glove topology, retaining the FPS bind rig/clip.
Not a subdivision or texture replacement of v3. Parametric volumes are sampled, remeshed,
and assigned fresh local skin weights. Run from repository root; --dump is the rest rig dump.
"""
import argparse,base64,copy,hashlib,io,json,pathlib
import numpy as np
from scipy.ndimage import gaussian_filter
from skimage.measure import marching_cubes
import trimesh
from PIL import Image
from handlib import Rig,m34
ROOT=pathlib.Path(__file__).resolve().parents[2]
def norm(v):return v/max(np.linalg.norm(v),1e-12)
def ellipsoid(P,c,axes,r):
 q=(P-c)@axes;return (np.linalg.norm(q/np.array(r),axis=1)-1)*min(r)
def capsule(P,a,b,r0,r1):
 v=b-a;t=np.clip((P-a)@v/(v@v),0,1);return np.linalg.norm(P-(a+t[:,None]*v),axis=1)-(r0+(r1-r0)*t)
def softmin(a,b,k):
 h=np.maximum(k-np.abs(a-b),0)/k;return np.minimum(a,b)-h*h*k*.25

def build(args):
 out=ROOT/'assets/fps/ak/hands_v4';out.mkdir(parents=True,exist_ok=True)
 source=ROOT/'assets/fps/ak/hands_v3/arms_ads.gltf';src=json.loads(source.read_text(encoding="utf-8"));R=Rig(args.dump);S=R.sample('rest');SG=m34(S['skeleton_global']);G=[SG@g for g in R.fk(R.local(S))];AD=R.sample('ads');AG=[m34(AD['skeleton_global'])@g for g in R.fk(R.local(AD))]
 joint_names=[src['nodes'][n]['name'] for n in src['skins'][0]['joints']];J={n:i for i,n in enumerate(joint_names)}
 def pos(n):return G[R.idx[n]][:3,3]
 def make_hand(side):
  w=pos('wrist.'+side);mcp=np.array([pos(f'finger{f}-1.{side}') for f in range(2,6)]);ac=norm(mcp[0]-mcp[-1]);fw=norm(mcp.mean(0)-w);fw=norm(fw-ac*(fw@ac));no=norm(np.cross(ac,fw));axes=np.stack([ac,fw,no],axis=1);fa=norm(w-pos('lowerarm01.'+side))
  # Identify palm side in the current calibrated hold. Only used for material masks, not geometry.
  posed=AG[R.idx['wrist.'+side]][:3,:3]@G[R.idx['wrist.'+side]][:3,:3].T@no
  if posed@np.array([1 if side=='L' else -1,0,0])<0:no=-no;axes[:,2]=no
  parts=[];palm_c=w+fw*.052
  parts.append(('palm',lambda P:ellipsoid(P,palm_c,axes,[.037,.063,.0140])))
  # Thenar pad is local to the thumb root, not a whole-palm thumb weight.
  thumb0=pos('finger1-1.'+side);thenar=(w+thumb0)*.5+fw*.004
  parts.append(('thenar',lambda P:ellipsoid(P,thenar,axes,[.020,.029,.0160])))
  neck_c=w-fa*.018
  nu=norm(ac-fa*(fa@ac));nn=norm(np.cross(nu,fa));neck_axes=np.stack([nu,fa,nn],axis=1)
  parts.append(('neck',lambda P:ellipsoid(P,neck_c,neck_axes,[.0290,.045,.0270])))
  for k,m in enumerate(mcp):
   a=w+fw*.035+ac*(((m-w)@ac)*.45);b=w*.06+m*.94
   parts.append((f'web{k}',lambda P,a=a,b=b:capsule(P,a,b,.015,.010)))
  chains={};ends=[w-fa*.058]
  for f in range(1,6):
   pp=[pos(f'finger{f}-{k}.{side}') for k in (1,2,3)]
   tiplen=[0,.019,.0175,.019,.018,.0145][f];tip=pp[-1]+norm(G[R.idx[f'finger{f}-3.{side}']][:3,1])*tiplen;pp.append(tip);chains[f]=pp;ends+=pp
   radii=[.0100,.0092,.0080,.0072] if f==1 else ([.0090,.0080,.0071,.0064] if f<5 else [.0078,.0067,.0059,.0053])
   for k in range(3):
    a,b=pp[k],pp[k+1];r0,r1=radii[k],radii[k+1]
    parts.append((f'f{f}s{k}',lambda P,a=a,b=b,r0=r0,r1=r1:capsule(P,a,b,r0,r1)))
  local=np.array([(p-w)@axes for p in ends]);lo=local.min(0)-.055;hi=local.max(0)+.055;step=.00165
  grid=[np.arange(lo[k],hi[k]+step,step) for k in range(3)];q=np.stack(np.meshgrid(*grid,indexing='ij'),axis=-1);P=q.reshape(-1,3)@axes.T+w
  field=None
  for label,fn in parts:
   d=fn(P);field=d if field is None else softmin(field,d,.0026 if label.startswith('f') else .005)
  vv,ff,_,_=marching_cubes(field.reshape(q.shape[:3]),0,spacing=(step,step,step),gradient_direction='ascent');V=(vv+lo)@axes.T+w
  mesh=trimesh.Trimesh(V,ff,process=True);mesh.fix_normals();mesh=mesh.simplify_quadric_decimation(face_count=args.hand_faces,aggression=4);mesh.fix_normals();V=np.asarray(mesh.vertices);F=np.asarray(mesh.faces);N=np.array(mesh.vertex_normals)
  # Fresh weights from rest-volume affinities; pose-space proximity never changes binding.
  # Each phalanx contributes only its own chain, with smooth local junction blending.
  distances=np.stack([fn(V) for _,fn in parts],axis=1)
  affinity=np.exp(-(distances-distances.min(1,keepdims=True))/.0025);affinity/=affinity.sum(1,keepdims=True)
  weights=np.zeros((len(V),len(J)))
  along=(V-w)@fw;ds=np.linalg.norm(V[:,None,:]-mcp[None,:,:],axis=2);nearest=ds.argmin(1);blend=np.clip((along-.025)/.075,0,.45)
  palmW=np.zeros_like(weights);palmW[:,J['wrist.'+side]]=1-blend
  for k in range(4):palmW[nearest==k,J[f'metacarpal{k+1}.{side}']]=blend[nearest==k]
  for pi,(label,_) in enumerate(parts):
   component=np.zeros_like(weights)
   if label.startswith('f'):
    f=int(label[1]);k=int(label[3]);a,b=chains[f][k:k+2];seg=b-a;t=np.clip((V-a)@seg/(seg@seg),0,1);own=J[f'finger{f}-{k+1}.{side}'];component[:,own]=1
    if k==0:
     prev=J['wrist.'+side] if f==1 else J[f'metacarpal{f-1}.{side}'];mix=np.clip((.15-t)/.3,0,.5);component[:,own]-=mix;component[:,prev]+=mix
   elif label=='neck':
    t=np.clip(((V-w)@fa+.040)/.035,0,1);t=t*t*(3-2*t);component[:,J['wrist.'+side]]=t;component[:,J['lowerarm02.'+side]]=1-t
   else:component=palmW.copy()
   weights+=affinity[:,pi,None]*component
  ids=np.argsort(-weights,axis=1)[:,:4];ww=np.take_along_axis(weights,ids,axis=1);ww/=ww.sum(1,keepdims=True)
  loc=(V-w)@axes;uv=loc[:,:2]*35
  dorsal=np.clip((-N@no-.1)/.5,0,1);knuckle=np.zeros(len(V))
  for f,pp in chains.items():
   knuckle=np.maximum(knuckle,np.exp(-np.sum((V-(pp[0]*.75+pp[1]*.25))**2,axis=1)/(.010**2))*dorsal)
  C=np.stack([dorsal,knuckle,np.zeros(len(V)),np.ones(len(V))],axis=1)
  report={'side':side,'vertices':len(V),'triangles':len(F),'watertight':bool(mesh.is_watertight),'components':len(mesh.split(only_watertight=False)),'euler_number':int(mesh.euler_number),'source':'new analytic palm/thenar/wrist volumes + 15 tapered phalanges, smooth union, new topology and fresh weights','frame':{'wrist':w.tolist(),'across':ac.tolist(),'forward':fw.tolist(),'palm_normal':no.tolist()}}
  return [V,N,uv,ids,ww,C,F],report
 def make_sleeve(side):
  names=[f'{n}.{side}' for n in ['upperarm01','upperarm02','lowerarm01','lowerarm02','wrist']];points=np.array([pos(n) for n in names]);lens=np.linalg.norm(np.diff(points,axis=0),axis=1);cum=np.r_[0,np.cumsum(lens)];length=cum[-1];n=60;seg=24;ss=np.linspace(0,length-.010,n);V=[];UV=[];W=[];C=[];F=[];radials=[]
  wrist=points[-1];fa=norm(wrist-points[-2]);base=norm(np.cross(fa,[0,1,0]));base=norm(base-fa*(base@fa));prev=base
  for ri,s in enumerate(ss):
   k=min(int(np.searchsorted(cum,s,side='right')-1),len(lens)-1);t=(s-cum[k])/lens[k];center=points[k]*(1-t)+points[k+1]*t;axis=norm(points[k+1]-points[k]);u=norm(prev-axis*(prev@axis));v=norm(np.cross(axis,u));prev=u;dist=length-s
   rad=np.interp(s/length,[0,.26,.58,.82,1],[.054,.051,.043,.034,.029])
   rad+=.0020*np.exp(-((dist-.075)/.035)**2)
   weights=np.zeros(len(J));weights[J[names[k]]]=1
   if t>.78:weights[J[names[k]]]=1-(t-.78)/.22*.5;weights[J[names[k+1]]]=(t-.78)/.22*.5
   if t<.22 and k>0:weights[J[names[k-1]]]=(.22-t)/.22*.5;weights[J[names[k]]]-=(.22-t)/.22*.5
   # Last 55mm follows the forearm rigid frame; glove gauntlet blends underneath.
   wristmix=np.clip((.095-dist)/.040,0,1);weights*=1-wristmix;weights[J['lowerarm02.'+side]]+=wristmix
   for j in range(seg):
    th=2*np.pi*j/seg;fold=(.0012+.0016*np.exp(-((dist-.12)/.075)**2))*(.60*np.sin(s*113+2*th+.7*np.sin(3*th))+.30*np.sin(s*191-3*th));fold*=np.clip((dist-.020)/.035,0,1)
    seam=.0006*np.exp(-(np.sin(th-.6)/.07)**2);r=rad+fold+seam;V.append(center+r*(u*np.cos(th)+v*np.sin(th)*.92));UV.append([j/seg,s]);W.append(weights.copy());C.append([float(dist<.027),.5+.5*fold/.004,0,1])
   radials.append((center,u,v,rad,weights))
  # Real folded annular hem: turn inward and back under the sleeve, not a jagged single edge.
  center,u,v,rad,weights=radials[-1]
  for offset,rr in [(0,.0275),(-.0015,.026),(-.006,.026)]:
   for j in range(seg):
    th=2*np.pi*j/seg;V.append(center+fa*offset+rr*(u*np.cos(th)+v*np.sin(th)*.92));UV.append([j/seg,length-.010+offset]);W.append(weights.copy());C.append([1,.3,0,1])
  rings=n+3
  for i in range(rings-1):
   for j in range(seg):
    a=i*seg+j;b=i*seg+(j+1)%seg;c=(i+1)*seg+j;d=(i+1)*seg+(j+1)%seg;F.extend([[a,b,c],[b,d,c]])
  # Shoulder root (2026-11-04 fix): the old flat fan cap at s=0 assumed "shoulder cap
  # is outside the FPS camera". The elbow-pole unification falsified that: in hip
  # pose the cap faces the camera at the frame's bottom edge (AR/CS01 views) as a
  # bare cross-section disc. Root-fix in geometry: extend the loft ~0.11m proximally
  # past points[0] along the reversed first segment, taper, and close with a shallow
  # dome (deltoid-like), all weighted like ring 0 (upperarm01) so the seam can never
  # open. Back hem remains intentionally open into gauntlet.
  center0,u0,v0,rad0,w0=radials[0];back=norm(points[0]-points[1])
  stations=[(.022,1.0),(.045,.985),(.068,.945),(.086,.855),(.096,.66),(.103,.42),(.107,.17)]
  ext_base=len(V);prev_ring=list(range(seg))
  for d,rs in stations:
   ring=[]
   for j in range(seg):
    th=2*np.pi*j/seg;dist=length+d;fold=(.0012+.0016*np.exp(-((dist-.12)/.075)**2))*(.60*np.sin(-d*113+2*th+.7*np.sin(3*th))+.30*np.sin(-d*191-3*th));fold*=np.clip((dist-.020)/.035,0,1)
    seam=.0006*np.exp(-(np.sin(th-.6)/.07)**2);r=rad0*rs+fold+seam;V.append(center0+back*d+r*(u0*np.cos(th)+v0*np.sin(th)*.92));UV.append([j/seg,-d]);W.append(w0.copy());C.append([0,.5+.5*fold/.004,0,1]);ring.append(len(V)-1)
   for j in range(seg):
    a=ring[j];b=ring[(j+1)%seg];c=prev_ring[j];e=prev_ring[(j+1)%seg];F.extend([[a,b,c],[b,e,c]])
   prev_ring=ring
  V.append(center0+back*.1085);UV.append([.5,-.1085]);W.append(w0.copy());C.append([0,.5,0,1]);idx=len(V)-1
  for j in range(seg):F.append([idx,prev_ring[(j+1)%seg],prev_ring[j]])
  mesh=trimesh.Trimesh(V,F,process=False);mesh.fix_normals();weights=np.array(W);ids=np.argsort(-weights,axis=1)[:,:4];ww=np.take_along_axis(weights,ids,axis=1);ww/=ww.sum(1,keepdims=True)
  return [np.array(V),np.array(mesh.vertex_normals),np.array(UV)*np.array([1,35]),ids,ww,np.array(C),np.array(mesh.faces)],{'side':side,'vertices':len(V),'triangles':len(F),'cuff':'3-ring inward/back folded annulus; last55mm forearm-owned; glove gauntlet blends forearm to wrist underneath','hem_boundary_edges':seg}
 def join(parts):
  result=[np.concatenate([p[k] for p in parts]) for k in range(6)];offset=0;faces=[]
  for p in parts:faces.append(p[6]+offset);offset+=len(p[0])
  return result+[np.concatenate(faces)]
 hands=[];sleeves=[];reports={'gloves':[],'sleeves':[]}
 for side in ['L','R']:
  m,r=make_hand(side);hands.append(m);reports['gloves'].append(r);m,r=make_sleeve(side);sleeves.append(m);reports['sleeves'].append(r)
 # Compact glTF: copy rig/animation accessors byte-for-byte, drop ALL old mesh buffers/materials.
 doc={k:copy.deepcopy(src[k]) for k in ['asset','scene','scenes','nodes','skins','animations']};doc['asset']['generator']='CQB FPS v4 parametric remodel; original FPS rig retained';doc['accessors']=[];doc['bufferViews']=[];blob=bytearray();oldblob=base64.b64decode(src['buffers'][0]['uri'].split(',')[1]);mapping={}
 def accessor(array,component,typ,normalized=False):
  nonlocal blob
  dtype={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[component];a=np.asarray(array,dtype=dtype);raw=a.tobytes();blob+=b'\0'*((-len(blob))%4);view=len(doc['bufferViews']);doc['bufferViews'].append({'buffer':0,'byteOffset':len(blob),'byteLength':len(raw)});blob+=raw
  ac={'bufferView':view,'componentType':component,'count':len(a),'type':typ}
  if typ=='VEC3' and component==5126:ac.update(min=a.min(0).astype(float).tolist(),max=a.max(0).astype(float).tolist())
  if normalized:ac['normalized']=True
  doc['accessors'].append(ac);return len(doc['accessors'])-1
 def retain(i):
  if i in mapping:return mapping[i]
  a=copy.deepcopy(src['accessors'][i]);v=src['bufferViews'][a['bufferView']];dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']];item={5126:4,5123:2,5125:4,5121:1}[a['componentType']];start=v.get('byteOffset',0)+a.get('byteOffset',0);raw=oldblob[start:start+a['count']*dims*item];blob.extend(b'\0'*((-len(blob))%4));bv=len(doc['bufferViews']);doc['bufferViews'].append({'buffer':0,'byteOffset':len(blob),'byteLength':len(raw)});blob.extend(raw);a['bufferView']=bv;a.pop('byteOffset',None);doc['accessors'].append(a);mapping[i]=len(doc['accessors'])-1;return mapping[i]
 for skin in doc['skins']:skin['inverseBindMatrices']=retain(skin['inverseBindMatrices'])
 for anim in doc['animations']:
  for sam in anim['samplers']:sam['input']=retain(sam['input']);sam['output']=retain(sam['output'])
 doc['materials']=[{'name':'FPS4_Glove','doubleSided':False,'pbrMetallicRoughness':{'baseColorFactor':[.14,.15,.145,1],'metallicFactor':0,'roughnessFactor':.68}},{'name':'FPS4_Clothing','doubleSided':False,'pbrMetallicRoughness':{'baseColorFactor':[.26,.31,.27,1],'metallicFactor':0,'roughnessFactor':.85}}];doc['meshes']=[]
 for mi,m in enumerate([join(hands),join(sleeves)]):
  V,N,UV,IDS,WW,C,F=m;attrs={'POSITION':accessor(V,5126,'VEC3'),'NORMAL':accessor(N,5126,'VEC3'),'TEXCOORD_0':accessor(UV,5126,'VEC2'),'JOINTS_0':accessor(IDS,5123,'VEC4'),'WEIGHTS_0':accessor(WW,5126,'VEC4'),'COLOR_0':accessor(np.clip(C*255,0,255),5121,'VEC4',True)};ix=accessor(F.flatten(),5123,'SCALAR');doc['meshes'].append({'name':['FPS4_Rebuilt_Gloves','FPS4_Rebuilt_Clothing'][mi],'primitives':[{'attributes':attrs,'indices':ix,'material':mi}]})
 doc['buffers']=[{'byteLength':len(blob),'uri':'data:application/octet-stream;base64,'+base64.b64encode(blob).decode()}];dest=out/'arms_ads.gltf';dest.write_text(json.dumps(doc,separators=(',',':')))
 reports.update({'input_rig_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'output_sha256':hashlib.sha256(dest.read_bytes()).hexdigest(),'gltf_bytes':dest.stat().st_size,'voxel_spacing_m':.00165,'hand_target_faces_each':args.hand_faces,'third_person_modified':False,'preserved':'all original skeleton nodes, inverse binds and animation accessor bytes; original mesh vertices/indices/weights are NOT reused','status':'geometry draft; actual engine visual, self-intersection, prop contact and cuff movement audits required'})
 (out/'build_manifest.json').write_text(json.dumps(reports,indent=2))
 # Small, mipmapped original procedural textile/leather tiles. Store PNG as text for MCP commits.
 rng=np.random.default_rng(20261021);n=128;y,x=np.mgrid[:n,:n];textures={}
 for kind in ['fabric','leather']:
  noise=gaussian_filter(rng.random((n,n)),.65,mode='wrap');broad=gaussian_filter(rng.random((n,n)),7,mode='wrap');broad=(broad-broad.mean())/(broad.std()+1e-9)
  if kind=='fabric':h=.35*np.sin(x*2*np.pi/8)*np.sin(y*2*np.pi/8)+.16*np.sin((x+y)*2*np.pi/16)+.15*noise;rough=.84+.07*noise
  else:h=.65*noise+.07*broad;rough=.54+.22*noise
  dy,dx=np.gradient(h);strength=.55 if kind=='fabric' else .38;normal=np.stack([-dx*strength,-dy*strength,np.ones((n,n))],axis=2);normal/=np.linalg.norm(normal,axis=2,keepdims=True);normal=(normal*.5+.5)*255
  detail=np.stack([np.clip(.50+(noise-.5)*.7+broad*.018,0,1),rough,np.clip(h,0,1),np.ones((n,n))],axis=2)*255
  for label,pix in [('normal',normal),('detail',detail)]:
   stream=io.BytesIO();Image.fromarray(np.uint8(pix)).save(stream,format='PNG');textures[kind+'_'+label]=base64.b64encode(stream.getvalue()).decode()
 (out/'material_tiles.json').write_text(json.dumps({'format':'cqb-original-procedural-pbr-tiles-v1','seed':20261021,'tile_resolution':n,'textures_png_base64':textures},separators=(',',':')))
 print(json.dumps({k:reports[k] for k in ['gltf_bytes','gloves','sleeves']},indent=1))
if __name__=='__main__':
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--dump',required=True);p.add_argument('--hand-faces',type=int,default=4000);build(p.parse_args())
