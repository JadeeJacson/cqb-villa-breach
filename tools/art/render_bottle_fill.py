"""Native glass-bottle export comparison under fixed CPU studio lighting."""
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
    assert len([o for o in s.objects if o.type=="MESH"])==(5 if name=="parent" else 4)
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=48;s.cycles.use_denoising=False;s.cycles.seed=7301
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=465;s.render.resolution_y=580;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Glass and paper studio");s.world.use_nodes=True
    bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.22,.25,.26,1);bg.inputs["Strength"].default_value=.66
    bpy.ops.mesh.primitive_plane_add(size=12,location=(0,0,-.0002))
    mat=bpy.data.materials.new("Quiet studio floor");mat.diffuse_color=(.18,.19,.20,1)
    bpy.context.object.data.materials.append(mat)
    target=Vector((0,0,.15))
    for n,p,size,energy in [
        ("Tall window",(-.45,-.64,.76),.6,36),
        ("Fill",(.42,-.11,.49),.45,13),
        ("Rim",(.12,.48,.69),.36,23),
    ]:
        l=bpy.data.lights.new(n,"AREA");l.energy=energy;l.size=size
        o=bpy.data.objects.new(n,l);s.collection.objects.link(o);o.location=p
        o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Bottle lens",bpy.data.cameras.new("Lens"))
    s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
    s.render.image_settings.file_format="PNG"
    for view,eye,at,width in [
        ("full",(.14,-.75,.30),(0,0,.11),.295),
        ("shoulder",(.07,-.46,.19),(0,0,.104),.120),
    ]:
        cam.location=eye;cam.rotation_euler=(Vector(at)-cam.location).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale=width
        s.render.filepath=str(out/(name+"-"+view+".png"));bpy.ops.render.render(write_still=True)
