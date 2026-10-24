"""Non-destructive, native Blender two-bone limb controls on the baked study.

The 164 deformation rest matrices and runtime GLB are immutable inputs here.
Mechanism bones carry calibrated rest offsets; no Python callback is needed
when the saved file is opened or a control is moved.
"""
import bpy, hashlib, json, math, pathlib
from mathutils import Matrix, Quaternion, Vector

ROOT=pathlib.Path(__file__).resolve().parents[1]
SOURCE=ROOT/'source/buddy_v2.generated.blend'
OUTPUT=ROOT/'source/buddy_v2.authoring.generated.blend'
bpy.ops.wm.open_mainfile(filepath=str(SOURCE))
arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
bpy.context.view_layer.objects.active=arm
bpy.ops.object.select_all(action='DESELECT');arm.select_set(True)
arm.animation_data.action=bpy.data.actions['ready_idle']
bpy.context.scene.frame_set(1);bpy.context.view_layer.update()
deform_names=[b.name for b in arm.data.bones if b.use_deform]
rest={n:arm.data.bones[n].matrix_local.copy() for n in deform_names}
reference={n:arm.pose.bones[n].matrix.copy() for n in deform_names}
lengths={n:arm.data.bones[n].length for n in deform_names}
arm.animation_data.action=None
arm['Limb_IK']=0.0
arm.id_properties_ui('Limb_IK').update(min=0,max=1,default=1,
    description='1 = editable limb targets; 0 = original FK/baked study clips. Controls start snapped to ready pose.')
arm['Rig_scope']='Four native two-bone IK chains and poles; FK finger bones. Not a full gameplay or facial rig.'

chains=[]
for side in ['L','R']:
    for kind,upper,lower,end in [('arm','upperarm','lowerarm','wrist'),('leg','upperleg','lowerleg','foot')]:
        un=upper+'01.'+side;ln=lower+'01.'+side;en=end+'.'+side
        elbow=reference[ln].translation;start=reference[un].translation;target=reference[en].translation
        axis=(target-start).normalized();projection=start+axis*(elbow-start).dot(axis)
        offset=elbow-projection
        if offset.length<.001:raise RuntimeError('No stable pole plane: '+un)
        chains.append({'side':side,'kind':kind,'upper':upper,'lower':lower,'end':en,
            'u':un,'l':ln,'mchu':'MCH_'+kind+'_upper.'+side,'mchl':'MCH_'+kind+'_lower.'+side,
            'ctrl':'CTRL_'+('hand' if kind=='arm' else 'foot')+'_ik.'+side,
            'pole':'CTRL_'+('elbow' if kind=='arm' else 'knee')+'_pole.'+side,
            'pole_position':elbow+offset.normalized()*.35,'elbow':elbow.copy()})
bpy.ops.object.mode_set(mode='EDIT')
for c in chains:
    eb=arm.data.edit_bones
    target=eb[c['ctrl']];target.matrix=reference[c['end']];target.length=.075
    target.parent=eb['root'];target.use_connect=False;target.use_deform=False
    pole=eb[c['pole']];pole.head=c['pole_position'];pole.tail=pole.head+Vector((0,0,.06))
    pole.parent=eb['root'];pole.use_connect=False;pole.use_deform=False
    upper=eb.new(c['mchu']);upper.head=eb[c['u']].head;upper.tail=eb[c['l']].head
    upper.align_roll(eb[c['u']].z_axis);upper.parent=eb[c['u']].parent;upper.use_deform=False
    lower=eb.new(c['mchl']);lower.head=eb[c['l']].head;lower.tail=eb[c['end']].head
    lower.align_roll(eb[c['l']].z_axis);lower.parent=upper;lower.use_connect=True;lower.use_deform=False
    for prefix,parent in [(c['upper'],upper),(c['lower'],lower)]:
        for segment in ['01','02']:
            original=prefix+segment+'.'+c['side'];copy=eb.new('MCH_copy_'+original)
            copy.matrix=rest[original];copy.length=lengths[original];copy.parent=parent
            copy.use_connect=False;copy.use_deform=False
bpy.ops.object.mode_set(mode='OBJECT')
for c in chains:
    ik=arm.pose.bones[c['mchl']].constraints.new('IK');ik.name='Native two-bone '+c['kind']+' IK'
    ik.target=arm;ik.subtarget=c['ctrl'];ik.pole_target=arm;ik.pole_subtarget=c['pole']
    ik.chain_count=2;ik.use_stretch=False;ik.iterations=128
    arm.pose.bones[c['mchu']].ik_stretch=0;arm.pose.bones[c['mchl']].ik_stretch=0
    # Blender's pole-angle convention depends on the anatomical rest roll.
    # Fit it against the known bend plane, not a left/right Euler guess.
    def error(angle):
        ik.pole_angle=angle;bpy.context.view_layer.update()
        return (arm.pose.bones[c['mchl']].head-c['elbow']).length
    angle=min([i*math.tau/72-math.pi for i in range(73)],key=error)
    for step in [math.radians(1),math.radians(.1),math.radians(.01)]:
        angle=min([angle+i*step for i in range(-6,7)],key=error)
    ik.pole_angle=angle;c['pole_angle']=angle
    bpy.context.view_layer.update()

# Calibrate non-deforming offset children to the exact existing ready pose.
# This does not edit any deforming rest bone or any skin inverse-bind matrix.
offsets={}
for c in chains:
    for prefix,parent in [(c['upper'],c['mchu']),(c['lower'],c['mchl'])]:
        for segment in ['01','02']:
            name=prefix+segment+'.'+c['side']
            offsets['MCH_copy_'+name]=(arm.data.bones[parent].matrix_local
                @arm.pose.bones[parent].matrix.inverted()@reference[name])
bpy.ops.object.mode_set(mode='EDIT')
for name,matrix in offsets.items():
    arm.data.edit_bones[name].matrix=matrix
    arm.data.edit_bones[name].length=lengths[name.replace('MCH_copy_','')]
bpy.ops.object.mode_set(mode='OBJECT')

def driven_copy(owner,target):
    constraint=arm.pose.bones[owner].constraints.new('COPY_TRANSFORMS')
    constraint.name='Authoring IK / toggle Limb_IK';constraint.target=arm;constraint.subtarget=target
    constraint.target_space='POSE';constraint.owner_space='POSE'
    driver=constraint.driver_add('influence').driver
    variable=driver.variables.new();variable.name='enabled';variable.type='SINGLE_PROP'
    variable.targets[0].id=arm;variable.targets[0].data_path='["Limb_IK"]'
    driver.expression='enabled'

for c in chains:
    for prefix in [c['upper'],c['lower']]:
        for segment in ['01','02']:
            name=prefix+segment+'.'+c['side'];driven_copy(name,'MCH_copy_'+name)
    driven_copy(c['end'],c['ctrl'])

def update():
    arm.update_tag();bpy.context.view_layer.update()
def enabled(value):
    arm['Limb_IK']=float(value);update()
def max_matrix_delta(a,b):
    return max(abs(a[i][j]-b[i][j]) for i in range(4) for j in range(4))

checks=[]
def check(label,passed,measurement=None):
    checks.append({'label':label,'passed':bool(passed),'measurement':measurement})
enabled(1)
check('164 original deforming bones',len([b for b in arm.data.bones if b.use_deform])==164)
check('all deformation rest matrices unchanged',
    max(max_matrix_delta(rest[n],arm.data.bones[n].matrix_local) for n in deform_names)<1e-6)
check('no Python callback dependency',not bpy.app.handlers.frame_change_post)
initial_error=max((arm.pose.bones[n].head-reference[n].translation).length for n in deform_names)
check('snapped controls preserve ready anatomy within 1mm',initial_error<.001,initial_error)
for c in chains:
    ctrl=arm.pose.bones[c['ctrl']];pole=arm.pose.bones[c['pole']]
    saved=ctrl.matrix.copy();saved_pole=pole.matrix.copy()
    target0=arm.pose.bones[c['end']].head.copy()
    joint0=arm.pose.bones[c['l']].head.copy()
    delta=Vector((.018 if c['side']=='L' else -.018,-.016,.014))
    ctrl.matrix=Matrix.Translation(delta)@saved;update()
    end=arm.pose.bones[c['end']].head.copy()
    native_end=arm.pose.bones[c['mchl']].tail.copy()
    target=ctrl.head.copy()
    check(c['ctrl']+' moves actual deformation endpoint',(end-target0).length>.02,(end-target0).length)
    check(c['ctrl']+' native solver reaches target',(native_end-target).length<.001,(native_end-target).length)
    check(c['ctrl']+' actual end follows target within 1mm',(end-target).length<.001,(end-target).length)
    check(c['ctrl']+' bends actual anatomical joint',
          (arm.pose.bones[c['l']].head-joint0).length>.003,(arm.pose.bones[c['l']].head-joint0).length)
    seams=[]
    for prefix in [c['upper'],c['lower']]:
        seams.append((arm.pose.bones[prefix+'01.'+c['side']].tail-
                      arm.pose.bones[prefix+'02.'+c['side']].head).length)
    seams.append((arm.pose.bones[c['upper']+'02.'+c['side']].tail-arm.pose.bones[c['l']].head).length)
    seams.append((arm.pose.bones[c['lower']+'02.'+c['side']].tail-arm.pose.bones[c['end']].head).length)
    check(c['ctrl']+' split limb remains continuous within 6mm',max(seams)<.006,max(seams))
    ctrl.matrix=saved;update()
    joint0=arm.pose.bones[c['l']].head.copy()
    pole.matrix=Matrix.Translation(Vector((.09,.07,.035)))@saved_pole;update()
    check(c['pole']+' controls bend plane',(arm.pose.bones[c['l']].head-joint0).length>.003,
          (arm.pose.bones[c['l']].head-joint0).length)
    pole.matrix=saved_pole;update()
    rotation=Quaternion((0,0,1),math.radians(15))
    ctrl.matrix=Matrix.Translation(saved.translation)@rotation.to_matrix().to_4x4()@saved.to_3x3().to_4x4();update()
    angle=arm.pose.bones[c['end']].matrix.to_quaternion().rotation_difference(ctrl.matrix.to_quaternion()).angle
    check(c['ctrl']+' drives actual hand/foot rotation',angle<.001,angle)
    ctrl.matrix=saved;update()
enabled(0)
fk_error=max(max_matrix_delta(reference[n],arm.pose.bones[n].matrix) for n in deform_names)
check('FK / baked mode restores original deformation matrices',fk_error<1e-5,fk_error)
enabled(1)

# Make only useful controls prominent. FK anatomy remains accessible via its
# own bone collection. Mechanism helpers never clutter the animator's view.
controls=arm.data.collections.new('01 · IK targets & poles')
anatomy=arm.data.collections.new('02 · Anatomical FK / fingers')
mechanisms=arm.data.collections.new('03 · Mechanisms (do not animate)')
for bone in arm.data.bones:
    for collection in list(bone.collections):collection.unassign(bone)
    if bone.name.startswith('CTRL_'):
        controls.assign(bone);bone.hide=False;bone.color.palette='THEME03'
    elif bone.name.startswith('MCH_'):
        mechanisms.assign(bone);bone.hide=False
    else:anatomy.assign(bone);bone.hide=False
anatomy.is_visible=False;mechanisms.is_visible=False
widget_collection=bpy.data.collections.new('WGT · rig shapes (not rendered)')
bpy.context.scene.collection.children.link(widget_collection)
widget_collection.hide_render=True
def widget(name,diamond=False):
    if diamond:
        verts=[(-1,0,0),(0,0,1),(1,0,0),(0,0,-1)]
    else:
        verts=[(math.cos(i*math.tau/32),0,math.sin(i*math.tau/32)) for i in range(32)]
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[(i,(i+1)%len(verts)) for i in range(len(verts))],[])
    obj=bpy.data.objects.new(name,mesh);widget_collection.objects.link(obj);obj.hide_render=True;obj.hide_set(True)
    return obj
circle=widget('WGT_target');diamond=widget('WGT_pole',True)
for c in chains:
    for name,is_pole in [(c['ctrl'],False),(c['pole'],True)]:
        pb=arm.pose.bones[name];pb.custom_shape=diamond if is_pole else circle
        pb.use_custom_shape_bone_size=False
        pb.custom_shape_scale_xyz=(.045,)*3 if is_pole else (.070,)*3
arm.show_in_front=True
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type!='VIEW_3D':continue
        space=area.spaces.active
        space.region_3d.view_location=Vector((0,0,.95))
        space.region_3d.view_distance=3.7
        space.region_3d.view_rotation=Vector((2.7,5,1.7)).to_track_quat('Z','Y')
        space.region_3d.view_perspective='PERSP'
        space.shading.type='SOLID';space.shading.color_type='MATERIAL'
        space.overlay.show_floor=False;space.overlay.show_axis_x=False;space.overlay.show_axis_y=False
        space.overlay.show_cursor=False;space.overlay.show_relationship_lines=False
arm['Rig_version']='limb-ik-v1'
bpy.data.texts.new('START_HERE — editable limb rig').write(
    'CQB character V2 — authoring limb rig v1\n\n'
    'Pose Mode: move CTRL_hand_ik.L/R or CTRL_foot_ik.L/R. Rotate targets to orient hands/feet.\n'
    'Move CTRL_elbow_pole or CTRL_knee_pole to control each bend plane.\n'
    'Armature custom property Limb_IK = 1: native controls. Limb_IK = 0: anatomical FK / baked clips.\n'
    'Targets are snapped to ready_idle frame 1. For a different clip, disable IK first and re-snap targets/poles.\n'
    'Show bone collection 02 for finger FK and body/root controls. Keep collection 03 hidden.\n'
    '164 deform rest matrices and skin weights are unchanged. Helpers are non-deforming and not runtime assets.\n'
    'This is a functional limb-authoring study, not a complete facial rig, full action library or gameplay adapter.\n'
    'Save hand edits under a NEW name without .generated; regeneration may replace this generated file.\n')

failures=[r for r in checks if not r['passed']]
report={'checks':len(checks),'failures':len(failures),'native_ik_chains':4,'target_and_pole_controls':8,
        'deformation_bones':164,'source_sha256':hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
        'runtime_glb_sha256':hashlib.sha256((ROOT/'runtime/buddy_v2.glb').read_bytes()).hexdigest(),
        'results':checks}
(ROOT/'diagnostics').mkdir(exist_ok=True)
(ROOT/'diagnostics/authoring_rig_report.json').write_text(json.dumps(report,indent=2)+'\n')
for failure in failures:print('AUTHORING_RIG_FAIL',json.dumps(failure),flush=True)
if failures:raise RuntimeError('Native authoring rig did not pass its mechanical tests')
arm.data.bones.active=arm.data.bones['CTRL_hand_ik.R']
for bone in arm.data.bones:bone.select=bone.name=='CTRL_hand_ik.R'
bpy.ops.object.mode_set(mode='POSE')
bpy.ops.wm.save_as_mainfile(filepath=str(OUTPUT),compress=True)
meta=json.loads((ROOT/'runtime/character_definition.json').read_text(encoding="utf-8"))
meta['authoring_rig']={'status':'functional_limb_ik_v1','source':OUTPUT.name,
    'native_two_bone_ik_chains':4,'target_and_pole_controls':8,'runtime_skeleton_unchanged':True,
    'limits':'Targets start at ready_idle frame 1; FK fingers/body; no facial or gameplay controller'}
(ROOT/'runtime/character_definition.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2)+'\n')
print('AUTHORING_RIG_DONE checks=%d failures=0 file=%s'%(len(checks),OUTPUT.name),flush=True)
