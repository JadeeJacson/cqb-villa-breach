"""Offline deformation smoke test. NOT Godot clipping/pose acceptance."""
import bpy,json
import numpy as np
from pathlib import Path
import argparse
P=argparse.ArgumentParser();P.add_argument('--output',required=True);A=P.parse_args();R=Path(A.output).resolve();O=R/'output/pass2';Q=R/'qa/pass2'
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(O/'reference_operator_pass3_164_candidate.glb'))
rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');rig.data.pose_position='POSE';s=bpy.context.scene;meshes=[o for o in bpy.data.objects if o.type=='MESH'];actions=list(bpy.data.actions)
report={'environment':'Blender bpy 5.1.2, offline candidate GLB import','not_gameplay_acceptance':True,'bone_count':len(rig.data.bones),'actions':[],'missing_requested_clips':['lean','weapon_pickup'],'limits':['No weapon alignment or wall/floor penetration acceptance','Not a Godot run','Finite bounds do not certify garment self-intersection']}
for a in actions:
 rig.animation_data_create();rig.animation_data.action=a
 if len(a.slots):rig.animation_data.action_slot=a.slots[0]
 samples=[]
 for frame in np.linspace(a.frame_range[0],a.frame_range[1],3):
  s.frame_set(int(frame),subframe=float(frame)%1);dg=bpy.context.evaluated_depsgraph_get();lo=np.full(3,np.inf);hi=np.full(3,-np.inf);finite=True;verts=0
  for o in meshes:
   ev=o.evaluated_get(dg);me=ev.to_mesh();pos=np.empty(len(me.vertices)*3,dtype=np.float32);me.vertices.foreach_get('co',pos);pos=pos.reshape(-1,3);mw=np.array(ev.matrix_world);pos=pos@mw[:3,:3].T+mw[:3,3];finite=finite and bool(np.isfinite(pos).all());verts+=len(pos)
   if len(pos):lo=np.minimum(lo,pos.min(axis=0));hi=np.maximum(hi,pos.max(axis=0))
   ev.to_mesh_clear()
  samples.append({'frame':float(frame),'finite':finite,'vertices':verts,'world_min':lo.tolist(),'world_max':hi.tolist(),'max_extent_m':float((hi-lo).max())});assert finite and (hi-lo).max()<4
 report['actions'].append({'name':a.name,'samples':samples,'finite_bounds_smoke_passed':True});print('SAMPLED',a.name,flush=True)
report['sampled_action_count']=len(actions);report['finite_bounds_smoke_passed']=len(actions)==9
(Q/'pass3-offline-action-smoke.json').write_text(json.dumps(report,indent=2));print('OFFLINE_ACTION_SMOKE',len(actions))
