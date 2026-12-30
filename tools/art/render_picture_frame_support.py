"""Native tabletop frame before/after CPU comparison under identical lighting."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

src,out=(Path(x).resolve() for x in sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
for name in ("parent","current"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(name+".glb")))
    s=bpy.context.scene
    assert len([o for o in s.objects if o.type=="MESH"])==(4 if name=="parent" else 5)
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=48;s.cycles.use_denoising=False;s.cycles.seed=7401
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=490;s.render.resolution_y=550;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Photo studio");s.world.use_nodes=True
    bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.24,.24,.23,1);bg.inputs["Strength"].default_value=.57
    bpy.ops.mesh.primitive_plane_add(size=12,location=(0,0,-.0001))
    mat=bpy.data.materials.new("Neutral tabletop");mat.diffuse_color=(.23,.20,.17,1)
    bpy.context.object.data.materials.append(mat)
    target=Vector((0,.03,.10))
    for n,p,size,energy in [
        ("Broad window",(-.4,-.48,.54),.55,22),
        ("Side fill",(.48,.1,.35),.40,12),
        ("Back light",(.03,.43,.45),.42,14),
    ]:
        l=bpy.data.lights.new(n,"AREA");l.energy=energy;l.size=size
        o=bpy.data.objects.new(n,l);s.collection.objects.link(o);o.location=p
        o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Frame lens",bpy.data.cameras.new("Lens"))
    s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
    s.render.image_settings.file_format="PNG"
    for view,eye,at,width in [
        ("front",(.18,-.72,.32),(0,.02,.105),.265),
        ("rear",(.39,.64,.18),(0,.027,.095),.25),
    ]:
        cam.location=eye;cam.rotation_euler=(Vector(at)-cam.location).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale=width
        s.render.filepath=str(out/(name+"-"+view+".png"));bpy.ops.render.render(write_still=True)
