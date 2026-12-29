"""Fixed-camera actual GLB surface review; generic cloth, unchanged source pose."""
import argparse,hashlib,json,math,sys
from pathlib import Path
import bpy
from mathutils import Vector,Matrix
p=argparse.ArgumentParser(description=__doc__)
p.add_argument("--source",type=Path,required=True);p.add_argument("--variants",type=Path,required=True);p.add_argument("--out",type=Path,required=True);p.add_argument("--samples",type=int,default=48);p.add_argument("--profiles",nargs="+",choices=["original","plain","welt","panel","projected","projected-soft","projected-shell"],default=["original","plain","welt","panel"])
a=p.parse_args(sys.argv[sys.argv.index("--")+1:]);a.out.mkdir(parents=True,exist_ok=True)
manifest=json.loads((a.variants/"manifest.json").read_text())
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def aim(o,target):o.rotation_euler=(Vector(target)-o.location).to_track_quat("-Z","Y").to_euler()
def light(pos,target,power,col,size):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=power;o.data.color=col;o.data.shape="DISK";o.data.size=size;aim(o,target)
for variant in a.profiles:
    file=f"hands-cloth-{variant}.glb"
    src=a.source if variant=="original" else a.variants/file
    expected=manifest["hands-cloth-plain.glb"]["source_sha256"] if variant=="original" else manifest[file]["output_sha256"]
    assert digest(src)==expected
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(src))
    scene=bpy.context.scene;rig=next(o for o in scene.objects if o.type=="ARMATURE")
    actions={t.name:t.strips[0].action for t in rig.animation_data.nla_tracks}
    for t in rig.animation_data.nla_tracks:t.mute=True
    rig.animation_data.action=None
    for bone in rig.pose.bones:bone.matrix_basis=Matrix.Identity(4)
    action=actions["OpenHandsLift"];rig.animation_data.action=action
    scene.frame_set(int(action.frame_range[0]+24))
    for obj in scene.objects:
        if obj.type=="MESH" and obj.parent!=rig:obj.hide_render=True
    target=(0,-.42,1.2)
    light((1.2,-2.1,2.0),target,150,(1,.92,.84),1.2)
    light((-1.7,-1.0,1.6),target,90,(.76,.85,1),1.4)
    light((0,.8,1.8),target,60,(.7,.85,1),.65)
    bpy.ops.object.camera_add(location=(0,-.04,1.63));camera=bpy.context.object;camera.data.type="PERSP";camera.data.angle=math.radians(76);aim(camera,(0,-.45,1.19))
    scene.camera=camera;scene.world=bpy.data.worlds.new("Photo studio");scene.world.color=(.15,.18,.21)
    scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=a.samples;scene.cycles.use_denoising=False;scene.cycles.seed=41
    scene.render.resolution_percentage=100;scene.render.image_settings.file_format="PNG"
    for view in ("wide","close"):
        if view=="close":
            camera.location=(.08,-.06,1.58)
            camera.data.angle=math.radians(31)
            aim(camera,(.163,-.46,1.34))
        scene.render.resolution_x=960 if view=="wide" else 720;scene.render.resolution_y=540 if view=="wide" else 720
        scene.render.filepath=str(a.out/f"{variant}-{view}.png");bpy.ops.render.render(write_still=True)
        print("ACTUAL_HAND_SURFACE",variant,view,digest(Path(scene.render.filepath)),flush=True)
