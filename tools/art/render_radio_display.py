"""CPU comparison of the native decorative radio exports, not a game screenshot."""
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
    assert len([o for o in s.objects if o.type=="MESH"])>=12
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=48;s.cycles.use_denoising=False;s.cycles.seed=7001
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=540;s.render.resolution_y=510;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Radio studio");s.world.use_nodes=True
    bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.23,.24,.25,1);bg.inputs["Strength"].default_value=.56
    bpy.ops.mesh.primitive_plane_add(size=12,location=(0,0,-.00025))
    mat=bpy.data.materials.new("Muted studio table");mat.diffuse_color=(.18,.16,.14,1)
    bpy.context.object.data.materials.append(mat)
    target=Vector((.015,0,.11))
    for n,p,size,energy in [("Window",(-.32,-.48,.55),.43,18),("Fill",(.4,-.17,.3),.35,8),("Rim",(.13,.32,.47),.4,13)]:
        light=bpy.data.lights.new(n,"AREA");light.energy=energy;light.size=size
        obj=bpy.data.objects.new(n,light);s.collection.objects.link(obj);obj.location=p
        obj.rotation_euler=(target-obj.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Radio lens",bpy.data.cameras.new("Lens"))
    s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
    s.render.image_settings.file_format="PNG"
    for view,eye,at,width in [
        ("body",(.24,-.66,.24),(.0,0,.122),.34),
        ("screen",(.045,-.4,.062),(.045,-.0635,.062),.114),
    ]:
        cam.location=eye;cam.rotation_euler=(Vector(at)-cam.location).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale=width
        s.render.filepath=str(out/(name+"-"+view+".png"))
        bpy.ops.render.render(write_still=True)
