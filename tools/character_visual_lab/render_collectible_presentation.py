"""Independent art-only cinematic item rotation with actual ordinary hand model.
The collectible stays supported on the pedestal. Hands frame but do not hold it.
"""
import argparse,hashlib,json,math,sys
from pathlib import Path
import bpy
from mathutils import Matrix,Vector
from mathutils.bvhtree import BVHTree

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("--asset",type=Path,required=True);p.add_argument("--asset-sha",required=True)
p.add_argument("--hands",type=Path,required=True)
p.add_argument("--out",type=Path,required=True);p.add_argument("--samples",type=int,default=24)
p.add_argument("--start",type=int,default=0);p.add_argument("--end",type=int,default=72)
p.add_argument("--preview",action="store_true")
p.add_argument("--geometry-check",action="store_true",help="Sample actual art mesh intersections instead of rendering")
a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
def digest(f):return hashlib.sha256(f.read_bytes()).hexdigest()
assert digest(a.asset)==a.asset_sha
assert digest(a.hands)=="c92454c53086a6c95a6e9968a0f78303c5ae17451ca09e976d31779aa7729868"
assert 0<=a.start<a.end<=72
a.out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(a.hands))
scene=bpy.context.scene;rig=next(o for o in scene.objects if o.type=="ARMATURE")
actions={t.name:t.strips[0].action for t in rig.animation_data.nla_tracks}
assert set(actions)=={"OpenHandsIdle","OpenHandsLift"}
for t in rig.animation_data.nla_tracks:t.mute=True
for obj in scene.objects:
    if obj.type=="MESH" and obj.parent!=rig:obj.hide_render=True
cloth=next(m for m in bpy.data.materials if m.name=="Human.male_casualsuit01")
nodes=cloth.node_tree.nodes;links=cloth.node_tree.links
shader=next(n for n in nodes if n.type=="BSDF_PRINCIPLED")
base=shader.inputs["Base Color"];assert base.is_linked
previous=base.links[0].from_socket
mix=nodes.new("ShaderNodeMixRGB");mix.blend_type="MULTIPLY";mix.inputs[0].default_value=1;mix.inputs[2].default_value=(.78,.65,.49,1)
links.new(previous,mix.inputs[1]);links.new(mix.outputs[0],base)
hand_meshes=[o for o in scene.objects if o.type=="MESH" and o.parent==rig]
before=set(scene.objects);bpy.ops.import_scene.gltf(filepath=str(a.asset))
new=[o for o in scene.objects if o not in before]
roots=[o for o in new if o.parent not in new]
pivot=bpy.data.objects.new("Art item preview pivot",None);bpy.context.collection.objects.link(pivot)
for obj in roots:
    transform=obj.matrix_world.copy();obj.parent=pivot;obj.matrix_world=transform
pivot.location=(0,-.56,1.10)
# Support slab beneath the actual model's local bottom (z=0).
bpy.ops.mesh.primitive_cube_add(size=1,location=(0,-.56,1.085));slab=bpy.context.object;slab.dimensions=(.25,.20,.03)
bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
bevel=slab.modifiers.new("Display edge","BEVEL");bevel.width=.004;bevel.segments=3
stone=bpy.data.materials.new("Presentation stone");stone.use_nodes=True
b=stone.node_tree.nodes.get("Principled BSDF");b.inputs["Base Color"].default_value=(.018,.025,.034,1);b.inputs["Roughness"].default_value=.7
slab.data.materials.append(stone)
bpy.ops.mesh.primitive_cube_add(size=1,location=(0,-.56,.535));column=bpy.context.object;column.dimensions=(.14,.14,1.07)
bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);column.data.materials.append(stone)
bpy.ops.mesh.primitive_plane_add(size=10,location=(0,0,-.001));bpy.context.object.data.materials.append(stone)

def aim(obj,target):obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
def light(pos,t,p,c,s):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=p;o.data.color=c;o.data.shape="DISK";o.data.size=s;aim(o,t)
target=(0,-.42,1.24)
light((1.2,-2.0,2.0),target,100,(1,.92,.84),1.2)
light((-1.4,-.8,1.7),target,65,(.73,.84,1),1.2)
light((0,.55,1.7),target,36,(1,.88,.72),.48)
bpy.ops.object.camera_add(location=(0,-.04,1.63));camera=bpy.context.object;camera.data.type="PERSP";camera.data.angle=math.radians(76);aim(camera,(0,-.45,1.19))
scene.camera=camera;scene.world=bpy.data.worlds.new("Photo studio");scene.world.color=(.065,.085,.11)
scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=a.samples;scene.cycles.use_denoising=False;scene.cycles.seed=61
scene.cycles.max_bounces=4;scene.cycles.diffuse_bounces=2;scene.cycles.glossy_bounces=2;scene.cycles.transmission_bounces=2;scene.cycles.transparent_max_bounces=4
scene.render.resolution_x=960 if a.preview else 768;scene.render.resolution_y=540 if a.preview else 432;scene.render.resolution_percentage=100;scene.render.image_settings.file_format="PNG";scene.render.fps=18
# Deliberately new art-only rotation, anchored in place; pause/ease at key poses.
keys=[(0,-28),(.9,-28),(2.0,22),(3.1,22),(4.0,0)]
def rotation(time):
    for (t0,v0),(t1,v1) in zip(keys,keys[1:]):
        if time<=t1:
            u=min(1,max(0,(time-t0)/(t1-t0)));u=u*u*(3-2*u)
            return v0+(v1-v0)*u
    return keys[-1][1]
def pose(index):
    time=index/18
    action=actions["OpenHandsIdle" if time<2 else "OpenHandsLift"]
    phase=time if time<2 else time-2
    rig.animation_data.action=None
    for bone in rig.pose.bones:bone.matrix_basis=Matrix.Identity(4)
    rig.animation_data.action=action
    frame=action.frame_range[0]+phase*24
    scene.frame_set(math.floor(frame),subframe=frame-math.floor(frame))
    pivot.rotation_euler.z=math.radians(rotation(time))
    bpy.context.view_layer.update()
report={"prop_sha256":a.asset_sha,"hands_sha256":digest(a.hands),"fps":18,"duration_seconds":4,"frame_count":72,"original_hand_clips":["OpenHandsIdle","OpenHandsLift"],"prop_rotation_keys_deg":keys,"support_top_z":1.10,"prop_root_location_blender_m":[0,-.56,1.10],"scope":"New art-only supported collectible rotation with original ordinary hand pose; no holding or interaction"}
(a.out/"presentation-info.json").write_text(json.dumps(report,indent=2)+"\n")
if a.geometry_check:
    # Exact evaluated surface triangle checks at the saved art samples; this
    # is not gameplay collision/physics and makes no statement about subframes.
    def surface(obj):
        evaluated=obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        mesh=evaluated.to_mesh();mesh.calc_loop_triangles()
        vertices=[evaluated.matrix_world@v.co for v in mesh.vertices]
        triangles=[tuple(t.vertices) for t in mesh.loop_triangles]
        tree=BVHTree.FromPolygons(vertices,triangles,all_triangles=True)
        evaluated.to_mesh_clear()
        return tree,vertices
    props=[obj for obj in new if obj.type=="MESH"]
    result=[]
    for index in range(a.start,a.end):
        pose(index)
        supported=[surface(obj) for obj in props]
        supports=[surface(obj) for obj in (slab,column)]
        actor=[surface(obj) for obj in hand_meshes]
        overlap=sum(len(h[0].overlap(m[0])) for h in actor for m in supported+supports)
        vertices=[v for _,points in supported for v in points]
        z_min=min(v.z for v in vertices)
        footprint_max_x=max(abs(v.x) for v in vertices)
        footprint_max_y=max(abs(v.y+.56) for v in vertices)
        result.append({"frame":index,"hand_to_display_intersecting_triangle_pairs":overlap,"art_bottom_z":z_min,"footprint_half_x":footprint_max_x,"footprint_half_y":footprint_max_y})
    audit={"scope":"Actual evaluated art mesh surface overlap at 18Hz samples only; no collision physics, no hand-held claim","frames":result,"max_intersecting_pairs":max(x["hand_to_display_intersecting_triangle_pairs"] for x in result),"max_support_z_error_m":max(abs(x["art_bottom_z"]-1.1) for x in result),"max_footprint_half_x_m":max(x["footprint_half_x"] for x in result),"max_footprint_half_y_m":max(x["footprint_half_y"] for x in result)}
    (a.out/"geometry-audit.json").write_text(json.dumps(audit,indent=2)+"\n")
    print("COLLECTIBLE_PRESENTATION_GEOMETRY",json.dumps({k:v for k,v in audit.items() if k!="frames"}))
    sys.exit(0)
for index in ([18,54] if a.preview else range(a.start,a.end)):
    pose(index)
    dst=a.out/f"frame-{index:04d}.png"
    if dst.exists():raise FileExistsError(dst)
    scene.render.filepath=str(dst);bpy.ops.render.render(write_still=True)
