#!/usr/bin/env python3
"""Narrow-phase imported AK shell-vertex penetration audit. Not all-edge collision proof.
Requires numpy, trimesh, rtree. Read actual Godot-exported matrices; don't infer from AABBs.
"""
import json,sys,pathlib,numpy as np,trimesh,hashlib
root=pathlib.Path(sys.argv[1]);poses=json.load(open(sys.argv[2]))['magazine_transforms'];folder=root/'assets/models/weapons/realism_v1/ak'
def meshes(part):
 scene=trimesh.load(folder/(part+'.gltf'),force='scene',process=False,merge_primitives=True)
 out=[]
 for name in scene.graph.nodes_geometry:
  transform,key=scene.graph[name];m=scene.geometry[key].copy();m.apply_transform(transform);m.merge_vertices(merge_tex=True,merge_norm=True)
  out.append((name,m))
 return out
body=sum((meshes(x) for x in ['core','foreend','furniture','optic']),[])
mag=meshes('magazine');vertices=np.vstack([m.vertices for _,m in mag]);bad=[];tested=0;unclosed=[]
for name,m in body:
 if not m.is_watertight:unclosed.append(name)
for row in poses:
 # All rotation phase samples, 60Hz. Distant retained/spare meshes included.
 t=np.eye(4);t[:3,:3]=np.array(row['columns']).T;t[:3,3]=row['origin'];points=trimesh.transform_points(vertices,t)
 for name,m in body:
  lo,hi=m.bounds;mask=((points>lo+1e-8)&(points<hi-1e-8)).all(axis=1)
  if not mask.any():continue
  p=points[mask];inside=m.contains(p);tested+=len(p)
  if inside.any():
   _,depth,_=trimesh.proximity.closest_point_naive(m,p[inside]);maximum=float(depth.max())
   if maximum>0.001:bad.append({'time':row['time'],'magazine':row['which'],'body_mesh':name,'maximum_inside_depth_m':maximum,'inside_vertices':int(inside.sum())})
result={'scope':'actual transformed magazine vertices inside closed imported gun submeshes; not full edge-edge/skin contact proof','poses':len(poses),'broadphase_candidate_vertices_tested':tested,'nonclosed_body_submeshes':unclosed,'penetration_candidates':bad,'inputs':{x.name:hashlib.sha256(x.read_bytes()).hexdigest() for x in folder.glob('*.gltf')}}
json.dump(result,open(sys.argv[3],'w'),indent=2);print(json.dumps({'poses':len(poses),'unclosed':len(unclosed),'penetrating_samples':len(bad),'worst_m':max((x['maximum_inside_depth_m'] for x in bad),default=0)}));sys.exit(bool(bad or unclosed))
