"""Render a fixed three-quarter review of the two genuine exported, skinned head poses."""
import sys
from pathlib import Path
import bpy
from mathutils import Vector
args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2:raise SystemExit("render_portrait_nod.py -- NATIVE_GLB_DIR OUTPUT_DIR")
src,out=(Path(a).resolve() for a in args);out.mkdir(parents=True,exist_ok=True)
def box_middle(points):
    return Vector([(min(p[k] for p in points)+max(p[k] for p in points))/2 for k in range(3)])
def samples(label):
    result=[]
    for o in bpy.context.scene.objects:
        if o.type!="MESH":continue
        indices=set()
        for poly in o.data.polygons:
            if o.data.materials[poly.material_index].name==label:indices.update(poly.vertices)
        result.extend(o.matrix_world@o.data.vertices[i].co for i in indices)
    if len(result)<20:raise ValueError("expected original eye surfaces: "+label)
    return result
for frame in ("neutral","low"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(frame+"-figure.glb")))
    s=bpy.context.scene
    if frame=="neutral":
        pivot=box_middle(samples("Eye_Sclera"))
        front=(box_middle(samples("Eye_Pupil"))-pivot).normalized()
        up=Vector((0,0,1))
        right=front.cross(up).normalized()
        aim=pivot-up*.012-front*.035
        # Derive frontal direction once from the input's centered pupils.
        # Do not let the camera follow either expression.
        position=aim+front*.50+right*.60+up*.016
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.seed=5032;s.cycles.samples=52;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=460;s.render.resolution_y=460;s.render.resolution_percentage=100
    s.world=bpy.data.worlds.new("Portrait softbox studio");s.world.use_nodes=True
    bg=s.world.node_tree.nodes["Background"];bg.inputs["Color"].default_value=(.30,.34,.38,1);bg.inputs["Strength"].default_value=.4
    cam=bpy.data.objects.new("Fixed three-quarter portrait",bpy.data.cameras.new("Lens"));s.collection.objects.link(cam);s.camera=cam
    cam.location=position;cam.rotation_euler=(aim-cam.location).to_track_quat("-Z","Y").to_euler();cam.data.type="ORTHO";cam.data.ortho_scale=.43;cam.data.clip_start=.01
    for label,off,size,energy in [("Key",front*.39+right*.26+up*.28,.22,8),("Fill",front*.24-right*.30+up*.08,.29,2),("Rim",-front*.23-right*.24+up*.26,.23,4)]:
        l=bpy.data.lights.new(label,"AREA");l.energy=energy;l.size=size
        ob=bpy.data.objects.new(label,l);s.collection.objects.link(ob);ob.location=pivot+off;ob.rotation_euler=(pivot-ob.location).to_track_quat("-Z","Y").to_euler()
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=94;s.render.filepath=str(out/(frame+".jpg"));bpy.ops.render.render(write_still=True)
