"""Blender4.5.3: re-author the isolated FPS arm clip for square-reflex close ADS.
Args PROJECT POSES_JSON BLEND_OUT. Reuses original FPS geometry/materials/fingers.
Scripted 60Hz contact keyframes, not hand-polished/mocap. No source asset overwrite.
"""
import bpy,json,sys,math,base64,hashlib
from pathlib import Path
from mathutils import Matrix,Vector
args=sys.argv[sys.argv.index('--')+1:];root=Path(args[0]).resolve();poses=json.loads(Path(args[1]).read_text(encoding="utf-8"));out=root/'assets/fps/ak/square_ads';out.mkdir(parents=True,exist_ok=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.gltf(filepath=str(root/'assets/fps/ak/arms_ads.gltf'))
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
rig.name='FPS_AK_ArmsRig'
meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
for o in bpy.data.objects:
 if o.animation_data:o.animation_data_clear()
for a in list(bpy.data.actions):bpy.data.actions.remove(a)
rig.rotation_mode='QUATERNION'
C=Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)));Ci=C.inverted();Rinv=rig.matrix_world.inverted()
rest_blender={b.name:rig.matrix_world@b.matrix_local for b in rig.data.bones}
rest_godot={n:Matrix(m) for n,m in poses['rest'].items()}
rig.animation_data_create();action=bpy.data.actions.new('fps_ads');rig.animation_data.action=action
scene=bpy.context.scene;scene.render.fps=60;scene.frame_start=0;scene.frame_end=24
bake_error=0.0
for sample in poses['frames']:
 scene.frame_set(sample['frame'])
 desired={}
 for b in rig.pose.bones:
  delta=C@Matrix(sample['bones'][b.name])@rest_godot[b.name].inverted()@Ci
  desired[b.name]=Rinv@delta@rest_blender[b.name]
 for b in rig.pose.bones:
  b.rotation_mode='QUATERNION'
  # Solve all local bases from desired parent matrices, not stale evaluated parents.
  b.matrix_basis=b.bone.matrix_local.inverted()@b.parent.bone.matrix_local@desired[b.parent.name].inverted()@desired[b.name] if b.parent else b.bone.matrix_local.inverted()@desired[b.name]
  b.keyframe_insert(data_path='location',frame=sample['frame'],group=b.name)
  b.keyframe_insert(data_path='rotation_quaternion',frame=sample['frame'],group=b.name)
  b.keyframe_insert(data_path='scale',frame=sample['frame'],group=b.name)
 bpy.context.view_layer.update()
 for b in rig.pose.bones:
  bake_error=max(bake_error,(b.matrix.translation-desired[b.name].translation).length)
 assert bake_error<0.0001, f'Blender pose matrix reconstruction drift {bake_error}'
# Linear densely baked keys; source easing is in the actual generated weapon poses.
for fc in action.fcurves:
 for k in fc.keyframe_points:k.interpolation='LINEAR'
scene.frame_set(0)

def export_embedded(name,objects,animate):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.select_set(True)
 bpy.context.view_layer.objects.active=objects[0]
 path=out/(name+'.gltf')
 options=dict(filepath=str(path),export_format='GLTF_SEPARATE',use_selection=True,export_animations=animate,export_frame_range=True,export_force_sampling=True,export_anim_slide_to_zero=True,export_animation_mode='ACTIONS',export_skins=True,export_yup=True)
 valid=bpy.ops.export_scene.gltf.get_rna_type().properties.keys();options={k:v for k,v in options.items() if k in valid}
 bpy.ops.export_scene.gltf(**options)
 doc=json.loads(path.read_text(encoding="utf-8"))
 for collection in ['buffers','images']:
  for item in doc.get(collection,[]):
   uri=item.get('uri','')
   if uri and not uri.startswith('data:'):
    p=out/uri;mime='application/octet-stream' if collection=='buffers' else 'image/png';item['uri']='data:'+mime+';base64,'+base64.b64encode(p.read_bytes()).decode();p.unlink()
 path.write_text(json.dumps(doc,separators=(',',':')))
 return {'path':path.relative_to(root).as_posix(),'bytes':path.stat().st_size,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'animations':[(x.get('name'),len(x.get('channels',[]))) for x in doc.get('animations',[])]}
arm_export=export_embedded('arms_ads',[rig]+meshes,True)
Path(args[2]).parent.mkdir(parents=True,exist_ok=True);bpy.ops.wm.save_as_mainfile(filepath=args[2],compress=True)
report={'blender':bpy.app.version_string,'max_bake_joint_error_m':bake_error,'scope':'scripted 0.4s/60Hz close-ADS poses on original 164-bone FPS geometry; not hand polished','arm_export':arm_export,'source_pose_sha256':hashlib.sha256(Path(args[1]).read_bytes()).hexdigest(),'source_arms_sha256':hashlib.sha256((root/'assets/fps/ak/arms_ads.gltf').read_bytes()).hexdigest(),'target_eye_distance_m':poses['target_eye_distance_m']}
(out/'authoring-report.json').write_text(json.dumps(report,indent=2));print('SQUARE_ADS_BAKE_DONE',json.dumps(report))
