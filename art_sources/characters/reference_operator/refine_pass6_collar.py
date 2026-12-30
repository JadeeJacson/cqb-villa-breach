"""Pass 6: replace distorted projected collar with a clean low open tactical collar."""
import bpy,ast,json,math,argparse
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
P=argparse.ArgumentParser();P.add_argument('--output',required=True);A=P.parse_args();R=Path(A.output).resolve();O=R/'output/pass2';Q=R/'qa/pass2'
bpy.ops.wm.open_mainfile(filepath=str(O/'reference_operator_pass5.blend'))
scene=bpy.context.scene;rig=next(o for o in bpy.data.objects if o.type=='ARMATURE');rig.data.pose_position='REST'
contract={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
ASSETS=[];groups={}
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category'):ASSETS.append(o);groups.setdefault(o['category'],[]).append(o)
mod=ast.parse(Path(__file__).with_name('build_reference_character.py').read_text(encoding="utf-8"))
for n in mod.body:
 if isinstance(n,ast.FunctionDef) and n.name in ['tag','apply','mesh','box','tube','weight_from']:
  exec(compile(ast.Module(body=[n],type_ignores=[]),'helpers','exec'))
mat=bpy.data.materials;cloth=mat['R26_OliveGrey_Ripstop'];reinforce=mat['R26_ReinforcedPanels'];metal=mat['R26_BlackenedMetal'];stitch=mat['R26_SeamThread']
def remove(o):
 if o in ASSETS:ASSETS.remove(o)
 for a in groups.values():
  if o in a:a.remove(o)
 bpy.data.objects.remove(o,do_unlink=True)
# Remove every previous collar and zipper object instead of trying to salvage the distorted shape.
removed=[]
for o in list(bpy.data.objects):
 if o.type=='MESH' and (o.name.startswith(('P3_Continuous_StandCollar','P3_Collar_TopSeam','P4_Collar_Zip','P4_Zip'))):removed.append(o.name);remove(o)
head=next(o for o in bpy.data.objects if o.get('category')=='head');shirt=bpy.data.objects['P2_Continuous_Combat_Shirt']
hw=[head.matrix_world@v.co for v in head.data.vertices];hb=BVHTree.FromPolygons(hw,[tuple(p.vertices) for p in head.data.polygons])
# Open collar path: omit the central front 44 degrees. Build the rest from measured neck radius + 7 mm.
N=160;gap=.385;angles=[math.pi/2+gap+(math.tau-2*gap)*i/(N-1) for i in range(N)]
levels=[1.532,1.562];radii=[]
for z in levels:
 row=[];origin=Vector((0,.025,z))
 for a in angles:
  d=Vector((math.cos(a),math.sin(a),0));hit=hb.ray_cast(origin,d,0.30)
  if hit[0]:r=(hit[0]-origin).length+.007
  else:r=.073+.008*abs(math.sin(a))
  row.append(r)
 # Smooth the measured contour while preserving the open endpoints.
 for _ in range(5):row=[row[0]]+[row[i]*.50+(row[i-1]+row[i+1])*.25 for i in range(1,N-1)]+[row[-1]]
 radii.append(row)
verts=[]
for li,z in enumerate(levels):
 for i,a in enumerate(angles):
  r=radii[li][i];verts.append((r*math.cos(a),.025+r*math.sin(a),z))
faces=[(i,i+1,N+i+1,N+i) for i in range(N-1)]
collar=mesh('P6_Low_Open_Tactical_Collar',verts,faces,cloth,'garment_detail');weight_from(collar,[shirt]);sol=collar.modifiers.new('LowCollar_Fabric_Thickness','SOLIDIFY');sol.thickness=.002;apply(collar,sol)
# Clean top seam and two front opening seams.
tube('P6_Collar_TopSeam',verts[N:2*N],.0006,reinforce,'garment_detail','neck01')
tube('P6_Collar_LeftOpening',[verts[0],verts[N]],.00065,reinforce,'garment_detail','neck01')
tube('P6_Collar_RightOpening',[verts[N-1],verts[2*N-1]],.00065,reinforce,'garment_detail','neck01')
# Short center zipper lies on the shirt below the open collar, not against the throat.
for x in [-.0045,.0045]:tube('P6_Collar_ZipTape_'+str(x),[(x,.123,1.476),(x,.120,1.522),(x,.118,1.543)],.0012,reinforce,'garment_detail','neck01')
for i,z in enumerate([1.486,1.493,1.500,1.507,1.514,1.521,1.528,1.535]):
 box('P6_ZipTooth_'+str(i),((-.0013 if i%2 else .0013),.123-i*.00055,z),(.0046,.0022,.0025),metal,'garment_detail','neck01',.00045)
box('P6_ZipSlider',(0,.121,1.526),(.010,.004,.011),metal,'garment_detail','neck01',.0013)
tube('P6_ZipPull',[(0,.123,1.524),(0,.126,1.514),(0,.126,1.507)],.0008,metal,'garment_detail','neck01')
# Preserve skin and armature contract.
unweighted=[]
for o in bpy.data.objects:
 if o.type!='MESH' or not o.get('category'):continue
 if o.vertex_groups and not any(m.type=='ARMATURE' for m in o.modifiers):m=o.modifiers.new('P6_Current164Skin','ARMATURE');m.object=rig
 for v in o.data.vertices:
  total=sum(g.weight for g in v.groups if o.vertex_groups[g.group].name in rig.data.bones)
  if total<1e-7:unweighted.append((o.name,v.index))
assert not unweighted,unweighted[:10]
assert contract=={b.name:(b.parent.name if b.parent else None,[list(r) for r in b.matrix_local]) for b in rig.data.bones}
scene['candidate_status']='P6 clean low open collar; prior distorted collar removed; gameplay acceptance pending'
bpy.ops.wm.save_as_mainfile(filepath=str(O/'reference_operator_pass6.blend'))
bpy.ops.object.select_all(action='DESELECT');rig.select_set(True)
for o in bpy.data.objects:
 if o.type=='MESH' and o.get('category') and not o.hide_render:o.hide_set(False);o.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(O/'reference_operator_pass6_preview.glb'),export_format='GLB',use_selection=True,export_animations=False,export_yup=True,export_skins=True,export_all_influences=True,export_apply=False,export_materials='EXPORT',export_extras=True)
report={'stage':'pass6 collar redesign','bones':len(rig.data.bones),'authoring_bone_matrices_unchanged':True,'unweighted_vertices':0,'previous_collar_objects_removed':removed,'collar_style':'low open-front tactical stand collar','front_gap_angle_degrees':2*gap*180/math.pi,'collar_height_m':levels[1]-levels[0],'measured_clearance_m':.007,'zipper_below_open_collar':True,'not_verified':['Godot ragdoll/gameplay clipping','final visual acceptance'],'visible_triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.data.objects if o.type=='MESH' and o.get('category') and not o.hide_render)}
(Q/'pass6-report.json').write_text(json.dumps(report,indent=2));print('PASS6_CREATED',json.dumps(report))
