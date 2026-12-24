"""Compare the real native stack exports under identical CPU studio lights."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

src, out = (Path(x).resolve() for x in sys.argv[sys.argv.index("--") + 1:])
out.mkdir(parents=True, exist_ok=True)
for name in ("parent","current"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(name+".glb")))
    s=bpy.context.scene
    assert len([o for o in s.objects if o.type=="MESH"])==4
    s.render.engine="CYCLES"
    s.cycles.device="CPU"
    s.cycles.samples=40;s.cycles.use_denoising=False;s.cycles.seed=6901
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=420;s.render.resolution_y=395;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Ceramic studio")
    s.world.use_nodes=True
    bg=s.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value=(.22,.24,.23,1)
    bg.inputs["Strength"].default_value=.48
    bpy.ops.mesh.primitive_plane_add(size=12,location=(0,0,-.00035))
    mat=bpy.data.materials.new("Taupe comparison table")
    mat.diffuse_color=(.16,.145,.125,1)
    bpy.context.object.data.materials.append(mat)
    target=Vector((0,0,.031))
    for n,pt,size,energy in [("Broad key",(-.34,-.46,.48),.5,17),("Fill",(.35,-.12,.38),.35,7),("Rim",(.1,.37,.52),.39,13)]:
        l=bpy.data.lights.new(n,"AREA");l.energy=energy;l.size=size
        o=bpy.data.objects.new(n,l);s.collection.objects.link(o);o.location=pt
        o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Comparison lens",bpy.data.cameras.new("Lens"))
    s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
    cam.data.ortho_scale=.315
    s.render.image_settings.file_format="PNG"
    for view,eye in [("side",(.22,-.56,.17)),("high",(.16,-.31,.69))]:
        cam.location=eye;cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
        s.render.filepath=str(out/(name+"-"+view+".png"));bpy.ops.render.render(write_still=True)
