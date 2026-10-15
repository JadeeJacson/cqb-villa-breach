"""Reopen the saved source in a new Blender process and move real skinned data."""
import bpy, hashlib, json, pathlib
from mathutils import Matrix, Vector

ROOT=pathlib.Path(__file__).resolve().parents[1]
source=ROOT/'source/buddy_v2.authoring.generated.blend'
bpy.ops.wm.open_mainfile(filepath=str(source))
arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
if arm.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
checks=[]
def check(label,result,measurement=None):
    checks.append({'label':label,'passed':bool(result),'measurement':measurement})
def update():
    arm.update_tag();bpy.context.view_layer.update()
def points(obj,ids):
    evaluated=obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh=evaluated.to_mesh()
    result=[obj.matrix_world@mesh.vertices[i].co for i in ids]
    evaluated.to_mesh_clear()
    return result
check('IK remains enabled after reopening',arm.get('Limb_IK')==1.0)
check('four actual native IK constraints survive saving',
      sum(c.type=='IK' for b in arm.pose.bones for c in b.constraints)==4)
for side in ['L','R']:
    for limb,mesh_name,bone_name in [('hand','Articulated_Gloves','wrist.'+side),
                                    ('foot','Equipment_BoneBound','foot.'+side)]:
        obj=bpy.data.objects[mesh_name]
        # Imported palms distribute weights across metacarpals/fingers; a
        # wrist-only >95% mask incorrectly selects zero vertices. Select the
        # actual complete child hierarchy, without relaxing the 95% gate.
        subtree={b.name for b in arm.data.bones
                 if b.name==bone_name or any(p.name==bone_name for p in b.parent_recursive)}
        groups={g.index for g in obj.vertex_groups if g.name in subtree}
        ids=[v.index for v in obj.data.vertices
             if sum(g.weight for g in v.groups if g.group in groups)>.95]
        label=limb+'.'+side
        check(label+' has real weighted mesh samples',len(ids)>5,len(ids))
        if len(ids)<=5:continue
        before=points(obj,ids)
        ctrl=arm.pose.bones['CTRL_'+limb+'_ik.'+side];saved=ctrl.matrix.copy()
        shift=Vector((.014,-.012,.016))
        ctrl.matrix=Matrix.Translation(shift)@saved;update()
        error=(arm.pose.bones[bone_name].head-ctrl.head).length
        check(label+' saved driver moves deforming endpoint',error<.001,error)
        after=points(obj,ids);expected=arm.matrix_world.to_3x3()@shift
        errors=[(b-a-expected).length for a,b in zip(before,after)]
        check(label+' actual skinned surface follows moved target',max(errors)<.003,max(errors))
        ctrl.matrix=saved;update()
report={'checks':len(checks),'failures':sum(not c['passed'] for c in checks),
        'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'results':checks}
(ROOT/'diagnostics/authoring_roundtrip_report.json').write_text(json.dumps(report,indent=2)+'\n')
for c in checks:
    if not c['passed']:print('AUTHORING_ROUNDTRIP_FAIL',json.dumps(c))
print('AUTHORING_ROUNDTRIP_DONE checks=%d failures=%d'%(report['checks'],report['failures']),flush=True)
if report['failures']:raise RuntimeError('Saved authoring source did not pass skinned-surface roundtrip')
