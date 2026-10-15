"""Aim-only geometry gate. Evaluated surfaces, not bone proximity.
Numbers do not grant visual, transition, gameplay or hardware acceptance.
"""
import argparse, bpy, hashlib, json, math, pathlib, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT=pathlib.Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--source',type=pathlib.Path,default=ROOT/'source/buddy_v2.generated.blend');p.add_argument('--report',type=pathlib.Path,required=True);p.add_argument('--legacy-baseline',action='store_true');args=p.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
bpy.ops.wm.open_mainfile(filepath=str(args.source))
a=next(o for o in bpy.data.objects if o.type=='ARMATURE');rifle=bpy.data.objects['TrainingRifle'];shirt=bpy.data.objects['Combat_Shirt'];gear=bpy.data.objects['Equipment_BoneBound']
if 'optic_axis_bind' not in rifle and not args.legacy_baseline:raise RuntimeError('Missing optic bind axis')
pupil_group=gear.vertex_groups['eye.R'].index
pupil_ids=sorted({i for f in gear.data.polygons if gear.data.materials[f.material_index].name=='Eye_Pupil' for i in f.vertices if any(g.group==pupil_group and g.weight>.95 for g in gear.data.vertices[i].groups)})
if len(pupil_ids)<20:raise RuntimeError('Missing evaluated right-pupil surface samples')
a.animation_data.action=bpy.data.actions['aim_idle'];bpy.context.scene.frame_set(1);bpy.context.view_layer.update()
rest_wrist=a.pose.bones['wrist.R'].matrix.copy()
tag=rifle.data.attributes['qa_part']
pad_ids=sorted({i for f in rifle.data.polygons if tag.data[f.index].value==2 for i in f.vertices})
optic_ids=sorted({i for f in rifle.data.polygons if tag.data[f.index].value==3 for i in f.vertices})
if not optic_ids:
 if not args.legacy_baseline:raise RuntimeError('Missing explicit optic housing geometry tag')
 e=rifle.evaluated_get(bpy.context.evaluated_depsgraph_get());m=e.to_mesh()
 optic_ids=[v.index for v in m.vertices if -.17<v.co.x<-.12 and -.424<v.co.y<-.375 and 1.590<v.co.z<1.650];e.to_mesh_clear()
if len(pad_ids)<20 or len(optic_ids)<20:raise RuntimeError('Insufficient actual pad/optic surface coverage')
records=[];first,last=a.animation_data.action.frame_range
for k in range(round((last-first)*2)+1):
 frame=first+k*.5;bpy.context.scene.frame_set(math.floor(frame),subframe=frame%1);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get()
 re=rifle.evaluated_get(dg);rm=re.to_mesh();rv=[v.co.copy() for v in rm.vertices]
 se=shirt.evaluated_get(dg);sm=se.to_mesh();sv=[v.co.copy() for v in sm.vertices]
 # Anatomical right shoulder patch, excluding the carried forearm / distant torso.
 shoulder=a.pose.bones['clavicle.R'].tail
 faces=[tuple(f.vertices) for f in sm.polygons if (f.center-shoulder).length<.16 and f.center.x<-.065 and f.center.z>shoulder.z-.075 and f.normal.y<-.15]
 if not faces:raise RuntimeError('No front-facing anatomical shoulder surface')
 surface=BVHTree.FromPolygons(sv,faces)
 # Actual rear pad face. World normals follow the right-hand-driven weapon frame.
 axis=(a.pose.bones['wrist.R'].matrix@a.data.bones['wrist.R'].matrix_local.inverted()).to_3x3()@Vector(rifle['optic_axis_bind']) if 'optic_axis_bind' in rifle else (a.pose.bones['wrist.R'].matrix@rest_wrist.inverted()).to_3x3()@Vector((0,1,0));axis.normalize()
 # Uniform barycentric sampling of actual rear-face triangles; sparse bevel
 # corner vertices cannot measure the middle of a flat pad's contact patch.
 rm.calc_loop_triangles();pad_samples=[]
 for tri in rm.loop_triangles:
  if tag.data[tri.polygon_index].value!=2 or tri.normal.dot(axis)<.95:continue
  v0,v1,v2=[rv[i] for i in tri.vertices]
  divisions=max(1,math.ceil(max((v1-v0).length,(v2-v0).length,(v2-v1).length)/.004))
  for i in range(divisions+1):
   for j in range(divisions+1-i):pad_samples.append(v0+(v1-v0)*(i/divisions)+(v2-v0)*(j/divisions))
 if len(pad_samples)<20:raise RuntimeError('Missing actual rear pad face sampling')
 distances=[surface.find_nearest(v)[3] for v in pad_samples]
 contacts=[v for v,d in zip(pad_samples,distances) if d<=.006]
 span=max(((v-w).length for v in contacts for w in contacts),default=0)
 contact_fraction=len(contacts)/len(pad_samples)
 optic=sum((rv[i] for i in optic_ids),Vector())/len(optic_ids)
 ge=gear.evaluated_get(dg);gm=ge.to_mesh()
 eye=sum((gm.vertices[i].co for i in pupil_ids),Vector())/len(pupil_ids)
 # A solid optic block or occluded opening must not pass a centerline-only gate.
 rifle_surface=BVHTree.FromPolygons(rv,[tuple(f.vertices) for f in rm.polygons])
 aperture_hit=rifle_surface.ray_cast(optic+axis*.04,-axis,.08)[0]
 ray=(eye-optic);behind=ray.dot(axis);transverse=(ray-axis*behind).length
 # Pupil normal transformed from authored -Y; independent of ocular bone tail.
 gaze=(a.pose.bones['eye.R'].matrix@a.data.bones['eye.R'].matrix_local.inverted()).to_3x3()@Vector((0,-1,0))
 angle=math.degrees(gaze.angle(-axis))
 reasons=[]
 if min(distances)>.006 or len(contacts)<4 or span<.025 or contact_fraction<.10:reasons.append('insufficient actual shoulder pad contact')
 if transverse>.003:reasons.append('pupil outside optic centerline by >3mm')
 if behind<.05:reasons.append('pupil is not behind optic')
 if angle>2:reasons.append('pupil gaze differs from optic axis by >2deg')
 if aperture_hit is not None:reasons.append('actual optic opening is obstructed')
 records.append({'frame':frame,'shoulder_surface_faces':len(faces),'pad_rear_surface_samples':len(pad_samples),'contact_surface_samples':len(contacts),'contact_fraction':contact_fraction,'contact_span_m':span,'minimum_pad_shoulder_gap_m':min(distances),'pupil_axis_error_m':transverse,'pupil_behind_optic_m':behind,'gaze_axis_error_deg':angle,'pupil_surface_vertices':len(pupil_ids),'optic_opening_clear':aperture_hit is None,'passed':not reasons,'reasons':reasons})
 re.to_mesh_clear();se.to_mesh_clear();ge.to_mesh_clear()
summary={'source_sha256':hashlib.sha256(args.source.read_bytes()).hexdigest(),'samples':len(records),'failures':sum(not r['passed'] for r in records),'legacy_baseline':args.legacy_baseline,'maximum_pupil_axis_error_m':max(r['pupil_axis_error_m'] for r in records),'minimum_contact_span_m':min(r['contact_span_m'] for r in records),'visual_acceptance':False}
args.report.parent.mkdir(parents=True,exist_ok=True);args.report.write_text(json.dumps({'summary':summary,'records':records},indent=2)+'\n');print('AIM_CONTACT_DONE',json.dumps(summary));sys.exit(1 if summary['failures'] else 0)
