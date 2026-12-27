import bpy,math,sys
from argparse import ArgumentParser
from mathutils import Vector
from pathlib import Path
parser=ArgumentParser();parser.add_argument('--asset-dir',type=Path,required=True);args=parser.parse_args(sys.argv[sys.argv.index('--')+1:]);root=args.asset_dir
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(root/'human-opaque.glb'))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
print("RIG",rig.name,rig.matrix_world)
for name in ("upperarm_l","upperarm_r"):
    bone=rig.pose.bones[name]
    b=bone.bone
    direction=(b.tail_local-b.head_local).normalized()
    # A relaxed ordinary presentation pose, no props, no actions.
    axis=Vector((.32 if direction.x>0 else -.32, -.06, -.945)).normalized()
    delta=direction.rotation_difference(axis)
    q=b.matrix_local.to_quaternion()
    bone.rotation_mode='QUATERNION'
    bone.rotation_quaternion=q.inverted() @ delta @ q
    print(name,direction,axis)
bpy.context.view_layer.update()
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH" and o.parent==rig]
deps=bpy.context.evaluated_depsgraph_get()
coords=[]
for o in meshes:
    ev=o.evaluated_get(deps);m=ev.to_mesh()
    coords.extend(ev.matrix_world@v.co for v in m.vertices)
    ev.to_mesh_clear()
print("BOUNDS",tuple(min(v[i] for v in coords) for i in range(3)),tuple(max(v[i] for v in coords) for i in range(3)))
def material(name,c,rough):
    m=bpy.data.materials.new(name);m.use_nodes=True;p=m.node_tree.nodes.get("Principled BSDF");p.inputs["Base Color"].default_value=(*c,1);p.inputs["Roughness"].default_value=rough;return m
floor=material("studio floor",(.095,.115,.14),.83)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.01));bpy.context.object.data.materials.append(floor)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,3,0),rotation=(math.pi/2,0,0));bpy.context.object.data.materials.append(floor)
def light(pos,power,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=color;o.data.shape="DISK";o.data.size=size;o.rotation_euler=(Vector((0,0,1.05))-o.location).to_track_quat("-Z","Y").to_euler()
light((3.0,-4.5,5.1),410,(1,.9,.8),4)
light((-2.3,-2.1,2.7),180,(.72,.82,1),3)
light((1.3,2.1,3.8),260,(.72,.9,1),2)
bpy.ops.object.camera_add(location=(1.5,-5,1.55));cam=bpy.context.object;cam.rotation_euler=(Vector((0,0,.92))-cam.location).to_track_quat("-Z","Y").to_euler();cam.data.type="ORTHO";cam.data.ortho_scale=2.15
s=bpy.context.scene;s.camera=cam;s.world=bpy.data.worlds.new("Studio World");s.world.color=(.1,.12,.14)
s.render.engine="CYCLES";s.cycles.samples=40;s.cycles.use_denoising=False
s.render.resolution_x=640;s.render.resolution_y=800;s.render.resolution_percentage=100
s.render.filepath=str(root/"full-preview.png");bpy.ops.render.render(write_still=True)
cam.location=(.8,-2.5,1.61);cam.rotation_euler=(Vector((0,0,1.57))-cam.location).to_track_quat("-Z","Y").to_euler();cam.data.ortho_scale=.62
s.render.resolution_x=640;s.render.resolution_y=640;s.render.filepath=str(root/"detail-preview.png");bpy.ops.render.render(write_still=True)
