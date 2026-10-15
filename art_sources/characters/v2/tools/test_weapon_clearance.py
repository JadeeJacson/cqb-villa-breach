"""Actual deformed-mesh hold checks, including between-key samples.

Only the disposable diagnostic shirt volume is capped. Exported cloth is
never changed. A nearest-normal sign on an open sleeve is NOT containment.
"""
import argparse, bpy, bmesh, hashlib, json, math, pathlib, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT=pathlib.Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--source',type=pathlib.Path,default=ROOT/'source/buddy_v2.generated.blend')
parser.add_argument('--report',type=pathlib.Path,required=True)
parser.add_argument('--sparse',action='store_true')
args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])

def inside(point,bvh):
    votes=0
    for direction in [Vector((1,.371,.219)),Vector((.173,1,.427)),Vector((.319,.157,1))]:
        direction.normalize();origin=point.copy();hits=0
        for iteration in range(100):
            position,normal,index,distance=bvh.ray_cast(origin,direction,10)
            if position is None:break
            hits+=1;origin=position+direction*.00001
        else:raise RuntimeError('Containment ray budget exceeded')
        votes+=hits%2
    return votes>=2

fixture_verts=[(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),
               (-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]
fixture_faces=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
fixture=BVHTree.FromPolygons(fixture_verts,fixture_faces)
assert inside(Vector((0,0,0)),fixture),'Contained positive was not detected'
assert not inside(Vector((2,0,0)),fixture),'Outside negative was misclassified'
assert not inside(Vector((0,0,1.1)),fixture),'Near-surface outside was misclassified'

bpy.ops.wm.open_mainfile(filepath=str(args.source))
arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
rifle=bpy.data.objects['TrainingRifle']
arm.animation_data.action=bpy.data.actions['aim_idle']
bpy.context.scene.frame_set(1);bpy.context.view_layer.update()
part=rifle.data.attributes.get('qa_part')
if part:
    stock_polys=[p.index for p in rifle.data.polygons if part.data[p.index].value in [1,2]]
else:
    transform=arm.pose.bones['wrist.R'].matrix@arm.data.bones['wrist.R'].matrix_local.inverted()
    reference=[transform@v.co for v in rifle.data.vertices]
    stock_polys=[p.index for p in rifle.data.polygons
                 if rifle.data.materials[p.material_index].name=='Matte_Polymer'
                 and all(reference[i].y>-.30 for i in p.vertices)]
stock_vertices=sorted({i for k in stock_polys for i in rifle.data.polygons[k].vertices})
if len(stock_vertices)<20:raise RuntimeError('Missing verified stock geometry')
hand_relative=arm.pose.bones['wrist.R'].matrix.inverted()@arm.pose.bones['wrist.L'].matrix

def world_mesh(obj,dg):
    evaluated=obj.evaluated_get(dg);mesh=evaluated.to_mesh()
    return evaluated,mesh,[obj.matrix_world@v.co for v in mesh.vertices]

samples=[]
if args.sparse:
    samples=[('ready_idle',1),('aim_idle',1),('walk_ready',7),('walk_ready',19),
             ('crouch_ready',1),('crouch_walk',8),('look_scan',13)]
else:
    for clip in ['ready_idle','aim_idle','walk_ready','crouch_ready','crouch_walk','look_scan']:
        action=bpy.data.actions[clip];first,last=action.frame_range
        samples.extend((clip,first+i*.5) for i in range(round((last-first)*2)+1))
records=[]
for clip,frame in samples:
    arm.animation_data.action=bpy.data.actions[clip]
    bpy.context.scene.frame_set(math.floor(frame),subframe=frame%1)
    bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get()
    re,rm,rv=world_mesh(rifle,dg)
    stock=BVHTree.FromPolygons(rv,[tuple(rm.polygons[i].vertices) for i in stock_polys])
    garment=bpy.data.objects['Combat_Shirt'];ge,gm,gv=world_mesh(garment,dg)
    surface=BVHTree.FromPolygons(gv,[tuple(p.vertices) for p in gm.polygons])
    bm=bmesh.new();bm.from_mesh(gm)
    boundary=sum(e.is_boundary for e in bm.edges)
    bmesh.ops.holes_fill(bm,edges=[e for e in bm.edges if e.is_boundary],sides=0)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.verts.ensure_lookup_table();bm.verts.index_update()
    if any(not e.is_manifold for e in bm.edges):
        raise RuntimeError('Diagnostic clothing volume is not closed/manifold')
    solid=BVHTree.FromPolygons([garment.matrix_world@v.co for v in bm.verts],
                              [tuple(v.index for v in f.verts) for f in bm.faces])
    contained=sum(inside(rv[i],solid) for i in stock_vertices)
    intersections=len(stock.overlap(surface))
    nearest=min(surface.find_nearest(rv[i])[3] for i in stock_vertices)
    equipment=bpy.data.objects['Equipment_BoneBound'];ee,em,ev=world_mesh(equipment,dg)
    gear=BVHTree.FromPolygons(ev,[tuple(p.vertices) for p in em.polygons])
    gear_pairs=stock.overlap(gear)
    gear_intersections=len(gear_pairs)
    gear_materials=sorted({equipment.data.materials[em.polygons[j].material_index].name for i,j in gear_pairs})
    current=arm.pose.bones['wrist.R'].matrix.inverted()@arm.pose.bones['wrist.L'].matrix
    grip_error=(current.translation-hand_relative.translation).length
    grip_angle=math.degrees(current.to_quaternion().rotation_difference(hand_relative.to_quaternion()).angle)
    turns={}
    for side in ['L','R']:
        wrist=arm.pose.bones['wrist.'+side].head
        forearm=wrist-arm.pose.bones['lowerarm01.'+side].head
        palm=arm.pose.bones['finger3-1.'+side].head-wrist
        turns[side]=math.degrees(forearm.angle(palm))
    reasons=[]
    if intersections:reasons.append('stock intersects shirt surface')
    if contained:reasons.append('stock is contained in clothing volume')
    if gear_intersections:reasons.append('stock intersects equipment')
    if grip_error>.003:reasons.append('support grip drift exceeds 3mm')
    if grip_angle>.5:reasons.append('support-hand rotation drift exceeds 0.5deg')
    if max(turns.values())>95:reasons.append('wrist turn exceeds 95deg study limit')
    record={'clip':clip,'frame':frame,'stock_cloth_intersections':intersections,
            'stock_equipment_intersections':gear_intersections,
            'intersecting_equipment_materials':gear_materials,
            'inside_clothing_volume_vertices':contained,'diagnostic_boundary_edges':boundary,
            'nearest_stock_cloth_m':nearest,'support_grip_error_m':grip_error,
            'support_hand_rotation_error_deg':grip_angle,'wrist_turn_deg':turns,
            'passed':not reasons,'reasons':reasons}
    records.append(record)
    bm.free();re.to_mesh_clear();ge.to_mesh_clear();ee.to_mesh_clear()
failures=[r for r in records if not r['passed']]
summary={'source':args.source.name,'source_sha256':hashlib.sha256(args.source.read_bytes()).hexdigest(),
         'samples':len(records),'failures':len(failures),'stock_vertices':len(stock_vertices),
         'instrument_tests':3,
         'maximum_support_grip_error_m':max(r['support_grip_error_m'] for r in records),
         'maximum_support_hand_rotation_error_deg':max(r['support_hand_rotation_error_deg'] for r in records),
         'maximum_wrist_turn_deg':{s:max(r['wrist_turn_deg'][s] for r in records) for s in ['L','R']},
         'minimum_stock_cloth_clearance_m':min(r['nearest_stock_cloth_m'] for r in records),
         'visual_acceptance':'Not assessed by this geometric test'}
args.report.parent.mkdir(parents=True,exist_ok=True)
args.report.write_text(json.dumps({'summary':summary,'records':records},indent=2)+'\n')
for record in failures[:8]:print('WEAPON_CLEARANCE_FAIL',json.dumps(record),flush=True)
print('WEAPON_CLEARANCE_DONE',json.dumps(summary),flush=True)
if failures:raise SystemExit(1)
