"""Blender 4.5.3: derive sleeve/glove rig and bake scripted contact key poses.
Run: blender -b --factory-startup --python tools/fps/build_fps_ak_stage1.py -- PROJECT POSES_JSON BLEND_OUT
Not hand-polished/mocap. Source character/AK untouched; native .blend is reproducible.
"""
import bpy,bmesh,json,sys,math,base64,hashlib
from pathlib import Path
from mathutils import Matrix,Vector
args=sys.argv[sys.argv.index('--')+1:];root=Path(args[0]).resolve();poses=json.loads(Path(args[1]).read_text(encoding="utf-8"));out=root/'assets/fps/ak';out.mkdir(parents=True,exist_ok=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
for n in ['02_Combat_Shirt','01_Articulated_Gloves']:
 bpy.ops.import_scene.gltf(filepath=str(root/'assets/characters/v2/parts'/f'{n}.gltf'))
arms=sorted([o for o in bpy.context.scene.objects if o.type=='ARMATURE'],key=lambda o:o.name);rig=arms[0];rig.name='FPS_AK_ArmsRig'
meshes=[o for o in bpy.context.scene.objects if o.type=='MESH' and o.parent in arms];source_counts={}
for mesh in meshes:
 source_counts[mesh.name]={'before_vertices':len(mesh.data.vertices)}
 if mesh.name.startswith('Combat_Shirt'):
  allowed={g.index for g in mesh.vertex_groups if any(g.name.startswith(x) for x in ['upperarm','lowerarm','wrist','finger'])}
  keep={v.index for v in mesh.data.vertices if sum(g.weight for g in v.groups if g.group in allowed)>=.80}
  bm=bmesh.new();bm.from_mesh(mesh.data);bm.verts.ensure_lookup_table();bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.index not in keep],context='VERTS');bm.to_mesh(mesh.data);bm.free();mesh.data.update();mesh.name='FPS_Sleeves'
  # Derived sleeve finish; source uniform materials are not overwritten on disk.
  mat=mesh.data.materials[0].copy();mat.name='FPS_Uniform_Slate';mat.diffuse_color=(.075,.14,.17,1);mat.use_nodes=True
  bsdf=mat.node_tree.nodes.get('Principled BSDF');bsdf.inputs['Roughness'].default_value=.88
  mesh.data.materials[0]=mat
 else:mesh.name='FPS_Gloves'
 world=mesh.matrix_world.copy();mesh.parent=rig;mesh.matrix_world=world
 for modifier in mesh.modifiers:
  if modifier.type=='ARMATURE':modifier.object=rig
 source_counts[mesh.name]={'after_vertices':len(mesh.data.vertices)}
for other in arms[1:]:bpy.data.objects.remove(other,do_unlink=True)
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
# Additional reflex optic: real open-bore tube, lens added at runtime at the same aperture.
# Godot metres -> Blender: x,-z,y. Source AK is not imported or changed.
metal=bpy.data.materials.new('RDS_HardAnodized');metal.diffuse_color=(.035,.045,.052,1);metal.use_nodes=True
p=metal.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(.035,.045,.052,1);p.inputs['Metallic'].default_value=.75;p.inputs['Roughness'].default_value=.36
edge=bpy.data.materials.new('RDS_Mount');edge.diffuse_color=(.08,.09,.1,1);edge.metallic=.6;edge.roughness=.4;edge.use_nodes=True;edge.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.08,.09,.1,1);edge.node_tree.nodes['Principled BSDF'].inputs['Metallic'].default_value=.6;edge.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.4
optic=[]
def coords(p):return Vector((p[0],-p[2],p[1]))
def box(name,center,size,material=metal):
 bpy.ops.mesh.primitive_cube_add(size=1,location=coords(center));o=bpy.context.object;o.name=name;o.dimensions=(size[0],size[2],size[1]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(material);bevel=o.modifiers.new('Machined edge','BEVEL');bevel.width=.001;bevel.segments=2;optic.append(o);return o
box('RDS_SideRail_Clamp',(-.035,.092,-.065),(.012,.025,.10),edge)
box('RDS_SideMount_Riser',(-.035,.126,-.065),(.010,.047,.08),edge)
box('RDS_Cantilever_Bridge',(-.015,.147,-.065),(.049,.009,.08),edge)
box('RDS_Foot',(0,.151,-.065),(.038,.010,.073))
# Tube axis is Godot -Z, aperture radius .022m, outside radius .027m.
verts=[];faces=[];N=64;cy=.180;back=-.025;front=-.105
for z,radius in [(back,.027),(front,.027),(back,.022),(front,.022)]:
 for i in range(N):
  a=2*math.pi*i/N;verts.append(coords((radius*math.cos(a),cy+radius*math.sin(a),z)))
for i in range(N):
 j=(i+1)%N
 faces.extend([(i,j,N+j,N+i),(2*N+i,3*N+i,3*N+j,2*N+j),(i,2*N+i,2*N+j,j),(N+i,N+j,3*N+j,3*N+i)])
mesh=bpy.data.meshes.new('RDS_OpenBoreMesh');mesh.from_pydata(verts,[],[tuple(reversed(f)) for f in faces]);mesh.update();tube=bpy.data.objects.new('RDS_OpenBore',mesh);scene.collection.objects.link(tube);tube.data.materials.append(metal);optic.append(tube)
box('RDS_Brightness_Control',(.032,.181,-.056),(.014,.020,.026))
box('RDS_Top_Adjustment',(0,.211,-.067),(.018,.008,.018))
optic_export=export_embedded('reddot_body',optic,False)
Path(args[2]).parent.mkdir(parents=True,exist_ok=True);bpy.ops.wm.save_as_mainfile(filepath=args[2])
report={'blender':bpy.app.version_string,'max_bake_joint_error_m':bake_error,'scope':'scripted contact poses baked into editable Blender keyframes; not manually polished or production accepted','arm_export':arm_export,'optic_export':optic_export,'mesh_counts':source_counts,'lens_godot':{'center':[0,.180,-.024],'radius':.0215,'forward':[0,0,-1]},'source_pose_sha256':hashlib.sha256(Path(args[1]).read_bytes()).hexdigest()}
(out/'authoring-report.json').write_text(json.dumps(report,indent=2));print('FPS_BLENDER_EXPORT_DONE',json.dumps(report))
