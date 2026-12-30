"""Two fixed studio cameras on an intact officially assembled Villa sofa."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector
args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("blender -b --python render_sofa_cushions.py -- sofa.glb output-directory")
source,out=map(lambda p:Path(p).resolve(),args);out.mkdir(exist_ok=True,parents=True)
for name,eye,at,scale,dimensions in [("sofa",(2.2,5.4,2.2),(0,0,.52),3.95,(740,370)),("cushion",(-1.82,1.84,1.10),(-1.09,-.045,.735),.69,(540,445))]:
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(source))
    sc=bpy.context.scene
    if len([o for o in sc.objects if o.type=="MESH"])!=6:raise ValueError("actual six-batch sofa required")
    sc.render.engine="CYCLES";sc.cycles.device="CPU";sc.cycles.samples=88;sc.cycles.seed=155;sc.cycles.use_denoising=False
    sc.render.threads_mode="FIXED";sc.render.threads=4;sc.render.resolution_x,sc.render.resolution_y=dimensions;sc.render.resolution_percentage=100
    world=bpy.data.worlds.new("Quiet interior studio");world.use_nodes=True;bg=world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value=(.38,.40,.39,1);bg.inputs["Strength"].default_value=.35;sc.world=world
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.001))
    mat=bpy.data.materials.new("Floor");mat.diffuse_color=(.15,.17,.16,1);bpy.context.object.data.materials.append(mat)
    target=Vector(at)
    def aim(o):o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Fixed camera",bpy.data.cameras.new("Review lens"));sc.collection.objects.link(cam);sc.camera=cam
    cam.location=eye;cam.data.type="ORTHO";cam.data.ortho_scale=scale;aim(cam)
    for ident,pos,energy,diam in [("Soft side",(-2.8,1.7,2.8),390,1.65),("Room fill",(2.5,2.1,1.7),115,2.4),("Window",(.5,-2.3,3.2),340,2)]:
        data=bpy.data.lights.new(ident,"AREA");data.energy=energy;data.shape="DISK";data.size=diam
        ob=bpy.data.objects.new(ident,data);sc.collection.objects.link(ob);ob.location=pos;aim(ob)
    sc.render.image_settings.file_format="JPEG";sc.render.image_settings.quality=95;sc.render.filepath=str(out/(name+".jpg"))
    bpy.ops.render.render(write_still=True)
