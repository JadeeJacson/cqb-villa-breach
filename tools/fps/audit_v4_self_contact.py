#!/usr/bin/env python3
"""Actual skinned-triangle thumb self-intersection screen, NOT prop clearance.
Reports thumb vs other digits and non-adjacent palm, excluding shared topology.
Open/near-coplanar grazing contacts are not an exhaustive anatomical/collision proof.
Usage: audit_v4_self_contact.py DUMP OUT_JSON [LABELS,...]
"""
import json,pathlib,sys,numpy as np

def segment_hit(p,q,T,eps=1e-9):
 a,b,c=T.T.T;d=q-p;e1=b-a;e2=c-a;h=np.cross(d,e2);det=e1@h
 if abs(det)<eps:return False
 inv=1/det;s=p-a;u=inv*(s@h)
 if u<=eps or u>=1-eps:return False
 z=np.cross(s,e1);v=inv*(d@z)
 if v<=eps or u+v>=1-eps:return False
 t=inv*(e2@z)
 return eps<t<1-eps

def triangles_cross(A,B):
 return any(segment_hit(A[k],A[(k+1)%3],B) or segment_hit(B[k],B[(k+1)%3],A) for k in range(3))

def crossing_pairs(P,F,left,right):
 T=P[F];lo=T.min(1);hi=T.max(1);pairs=[]
 for i in left:
  cand=right[np.all(hi[right]>=lo[i]-1e-8,1)&np.all(lo[right]<=hi[i]+1e-8,1)]
  for j in cand:
   if np.intersect1d(F[i],F[j]).size:continue
   if triangles_cross(T[i],T[j]):pairs.append((int(i),int(j)))
 return pairs

def main():
 d=pathlib.Path(sys.argv[1]);H=json.loads((d/'header.json').read_text(encoding="utf-8"));dom=np.array(H['meshes']['FPS_Gloves']['dominant']);F=np.fromfile(d/'rig-FPS_Gloves-indices.i32',np.int32).reshape(-1,3);want=sys.argv[3].split(',') if len(sys.argv)>3 else [s['label'] for s in H['samples'] if s['label']!='rest'];report={'scope':__doc__.split('Usage:')[0].strip(),'samples':[]}
 for s in H['samples']:
  if s['label'] not in want:continue
  P=np.fromfile(d/f"{s['label']}-FPS_Gloves.f32",np.float32).reshape(-1,3).astype(float);entry={'label':s['label'],'sides':{}}
  for side in ['L','R']:
   thumb=np.isin(dom,[f'finger1-{k}.{side}' for k in (1,2,3)]);other=np.isin(dom,[f'finger{f}-{k}.{side}' for f in range(2,6) for k in (1,2,3)]);palm=np.isin(dom,[f'wrist.{side}']+[f'metacarpal{k}.{side}' for k in range(1,5)]);tf=np.where(thumb[F].sum(1)>=2)[0];of=np.where(other[F].sum(1)>=2)[0];pf=np.where(palm[F].sum(1)>=2)[0]
   a=crossing_pairs(P,F,tf,of);b=crossing_pairs(P,F,tf,pf);entry['sides'][side]={'thumb_vs_other_digits_crossings':len(a),'thumb_vs_nonadjacent_palm_crossings':len(b),'pairs_first20':{'digits':a[:20],'palm':b[:20]},'passed':not a and not b}
  report['samples'].append(entry)
 report['passed']=bool(report['samples']) and all(x['passed'] for s in report['samples'] for x in s['sides'].values());pathlib.Path(sys.argv[2]).write_text(json.dumps(report,indent=2));print(json.dumps({'passed':report['passed'],'samples':[{'label':s['label'],'counts':{k:[v['thumb_vs_other_digits_crossings'],v['thumb_vs_nonadjacent_palm_crossings']] for k,v in s['sides'].items()}} for s in report['samples']]}))
if __name__=='__main__':main()
