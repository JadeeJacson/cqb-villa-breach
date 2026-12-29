import bpy,sys
from mathutils import Vector
from pathlib import Path
src=Path(sys.argv[sys.argv.index("--")+1]); dst=Path(sys.argv[-2]); close=sys.argv[-1]=="close"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src.resolve()))
scene=bpy.context.scene
sleeve=next(o for o in scene.objects if o.type=="MESH" and o.name.startswith("Combat_Shirt_Left"))
for obj in scene.objects:
 if obj.type=="MESH" and obj!=sleeve: obj.hide_render=True
center=Vector((-.30,.062,1.26)) if not close else Vector((-.25,.015,1.30))
def aim(obj,p):obj.rotation_euler=(Vector(p)-obj.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add(location=(-1.2,-1.65,1.64))
cam=bpy.context.object;aim(cam,center);cam.data.type="ORTHO";cam.data.ortho_scale=.77 if not close else .28;scene.camera=cam
def area(location,energy,size,color):
 bpy.ops.object.light_add(type="AREA",location=location);o=bpy.context.object;o.data.energy=energy;o.data.shape="DISK";o.data.size=size;o.data.color=color;aim(o,center)
area((-1.0,-1.1,2.1),180,.7,(1,.93,.82))
area((.5,-.8,1.3),60,.8,(.76,.86,1))
area((-.4,.5,1.9),95,.5,(1,1,1))
scene.world=bpy.data.worlds.new("Studio");scene.world.use_nodes=True;scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.17,.17,.17,1);scene.world.node_tree.nodes["Background"].inputs[1].default_value=.45
scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=48;scene.cycles.use_denoising=False
scene.render.resolution_x=700;scene.render.resolution_y=700;scene.render.resolution_percentage=100
scene.view_settings.view_transform="AgX";scene.render.image_settings.file_format="PNG";scene.render.filepath=str(dst.resolve())
bpy.ops.render.render(write_still=True)
