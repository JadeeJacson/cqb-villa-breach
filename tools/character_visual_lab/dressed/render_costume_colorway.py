"""Actual exported GLBs, fixed pose/camera/light art A/B; no gameplay or input."""
import argparse,hashlib,json,math,sys
from pathlib import Path
import bpy
from mathutils import Matrix,Vector

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--source",type=Path,required=True)
parser.add_argument("--variants",type=Path,required=True)
parser.add_argument("--out",type=Path,required=True)
parser.add_argument("--samples",type=int,default=32)
parser.add_argument("--kind",choices=["body","arms"],required=True)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
args.out.mkdir(parents=True,exist_ok=True)
manifest=json.loads((args.variants/"colorway-manifest.json").read_text())
sources={"body":"human-motion-near-art.glb","arms":"human-arms-skin-fine.glb"}
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def aim(obj,target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
def light(pos,target,energy,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos)
    o=bpy.context.object;o.data.energy=energy;o.data.color=color;o.data.shape="DISK";o.data.size=size;aim(o,target)

for profile in ("original","warm-slate","graphite"):
    name=f"{args.kind}-{profile}.glb"
    src=args.source/sources[args.kind] if profile=="original" else args.variants/name
    expected=manifest[f"{args.kind}-warm-slate.glb"]["source_sha256"] if profile=="original" else manifest[name]["output_sha256"]
    assert digest(src)==expected
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src))
    scene=bpy.context.scene
    rig=next(o for o in scene.objects if o.type=="ARMATURE")
    actions={track.name:track.strips[0].action for track in rig.animation_data.nla_tracks}
    for track in rig.animation_data.nla_tracks:track.mute=True
    for obj in scene.objects:
        if obj.type=="MESH" and obj.parent!=rig:obj.hide_render=True
    rig.animation_data.action=None
    for bone in rig.pose.bones:bone.matrix_basis=Matrix.Identity(4)
    if args.kind=="body":
        action=actions["Idle"];phase=.8
        rig.location.z=.0366
        target=(0,0,.96)
        light((1.8,-3.0,3.0),target,300,(1,.92,.82),2.3)
        light((-2.2,-1.5,2.0),target,130,(.75,.86,1),1.8)
        light((0,1.7,2.4),target,240,(.76,.89,1),1.1)
        bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,0))
        floor=bpy.data.materials.new("Neutral studio floor");floor.diffuse_color=(.10,.13,.16,1)
        bpy.context.object.data.materials.append(floor)
        bpy.ops.object.camera_add(location=(1.30,-5.2,1.34));camera=bpy.context.object
        camera.data.type="ORTHO";camera.data.ortho_scale=2.15;aim(camera,target)
        scene.render.resolution_x=720;scene.render.resolution_y=900
    else:
        action=actions["OpenHandsLift"];phase=1.0
        target=(0,-.42,1.2)
        light((1.2,-2.1,2.0),target,150,(1,.92,.84),1.2)
        light((-1.7,-1.0,1.6),target,90,(.76,.85,1),1.4)
        light((0,.8,1.8),target,60,(.7,.85,1),.65)
        bpy.ops.object.camera_add(location=(0,-.04,1.63));camera=bpy.context.object
        camera.data.type="PERSP";camera.data.angle=math.radians(76)
        aim(camera,(0,-.45,1.19));scene.render.resolution_x=900;scene.render.resolution_y=540
    rig.animation_data.action=action
    frame=action.frame_range[0]+phase*24
    scene.frame_set(math.floor(frame),subframe=frame-math.floor(frame))
    scene.camera=camera
    scene.world=bpy.data.worlds.new("Photo studio");scene.world.color=(.15,.18,.21)
    scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=args.samples
    scene.cycles.use_denoising=False;scene.cycles.seed=37
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.filepath=str(args.out/f"{args.kind}-{profile}.png")
    bpy.ops.render.render(write_still=True)
    print(f"COSTUME_ACTUAL_IMAGE {args.kind} {profile} {digest(Path(scene.render.filepath))}",flush=True)
