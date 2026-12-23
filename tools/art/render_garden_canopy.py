"""Photograph actual native garden tree and two sampled wind poses (Blender CPU)."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector
args = sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("blender -b --python render_garden_canopy.py -- glb-dir jpg-dir")
src, dst = [Path(p).resolve() for p in args];dst.mkdir(exist_ok=True,parents=True)
# Blender axes (x,-native z,native y); detail is on the near/outside branch.
views=[("tree","rest",(3.1,-5.2,3.2),(0,0,1.72),3.93),
       *[(k,k,(-.95,-2.5,3.54),(-.397,-.678,1.815),.54) for k in ("rest","gust-a","gust-b")]]
for name,pose,eye,target,size in views:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(pose+".glb")))
    meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    if len(meshes)!=5:raise ValueError("expected a complete real five-batch garden tree")
    scene=bpy.context.scene;scene.render.engine="CYCLES";scene.cycles.device="CPU"
    scene.cycles.samples=128;scene.cycles.seed=108;scene.cycles.use_denoising=False
    scene.render.threads_mode="FIXED";scene.render.threads=4
    scene.render.resolution_x=500 if name=="tree" else 620
    scene.render.resolution_y=620 if name=="tree" else 420
    scene.render.resolution_percentage=100
    world=bpy.data.worlds.new("Studio");world.use_nodes=True
    bg=world.node_tree.nodes.get("Background");bg.inputs["Color"].default_value=(.38,.45,.44,1)
    bg.inputs["Strength"].default_value=.40;scene.world=world
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.001))
    floor=bpy.data.materials.new("Soft sage backdrop");floor.diffuse_color=(.18,.22,.20,1)
    bpy.context.object.data.materials.append(floor)
    centre=Vector(target)
    def aim(o):o.rotation_euler=(centre-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Fixed sample lens",bpy.data.cameras.new("Orthographic"))
    scene.collection.objects.link(cam);scene.camera=cam;cam.location=eye;cam.data.type="ORTHO";cam.data.ortho_scale=size;aim(cam)
    for n,position,energy,diam in [("High window",(-2.5,-3.0,5.0),750,2.6),
                                  ("Soft fill",(2,-3,2.4),280,2.0),("Edge",(.6,2.6,4.7),620,2.2)]:
        light=bpy.data.lights.new(n,"AREA");light.energy=energy;light.shape="DISK";light.size=diam
        ob=bpy.data.objects.new(n,light);scene.collection.objects.link(ob);ob.location=position;aim(ob)
    scene.render.image_settings.file_format="JPEG";scene.render.image_settings.quality=96
    scene.render.filepath=str(dst/(name+".jpg"));bpy.ops.render.render(write_still=True)
