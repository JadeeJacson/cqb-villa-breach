"""Native before/after art comparison of the actual broadleaf plant."""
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
    assert len([o for o in s.objects if o.type=="MESH"])==29
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=48;s.cycles.use_denoising=False;s.cycles.seed=7201
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=500;s.render.resolution_y=645;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Greenhouse review");s.world.use_nodes=True
    bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.25,.24,.22,1);bg.inputs["Strength"].default_value=.59
    bpy.ops.mesh.primitive_plane_add(size=12,location=(0,0,-.00035))
    mat=bpy.data.materials.new("Muted floor");mat.diffuse_color=(.2,.19,.18,1)
    bpy.context.object.data.materials.append(mat)
    target=Vector((0,0,.55))
    for n,p,size,energy in [
        ("Window",(-.65,-1.0,1.7),.9,180),
        ("Fill",(.85,-.3,.9),.6,58),
        ("Rim",(.25,.82,1.55),.7,100),
    ]:
        l=bpy.data.lights.new(n,"AREA");l.energy=energy;l.size=size
        o=bpy.data.objects.new(n,l);s.collection.objects.link(o);o.location=p
        o.rotation_euler=(target-o.location).to_track_quat("-Z","Y").to_euler()
    cam=bpy.data.objects.new("Plant lens",bpy.data.cameras.new("Lens"))
    s.collection.objects.link(cam);s.camera=cam;cam.data.type="ORTHO"
    s.render.image_settings.file_format="PNG"
    for view,eye,at,width in [
        ("full",(.54,-2.0,.85),(0,0,.52),1.25),
        ("upper",(.32,-1.73,.75),(0,0,.76),.56),
    ]:
        cam.location=eye;cam.rotation_euler=(Vector(at)-cam.location).to_track_quat("-Z","Y").to_euler()
        cam.data.ortho_scale=width
        s.render.filepath=str(out/(name+"-"+view+".png"));bpy.ops.render.render(write_still=True)
