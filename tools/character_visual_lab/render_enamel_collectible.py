"""Actual exported decorative GLB in a fixed photographic studio."""
import argparse,hashlib,json,math,sys
from pathlib import Path
import bpy
from mathutils import Vector
p=argparse.ArgumentParser(description=__doc__);p.add_argument("--assets",type=Path,required=True);p.add_argument("--out",type=Path,required=True);p.add_argument("--samples",type=int,default=64);a=p.parse_args(sys.argv[sys.argv.index("--")+1:]);a.out.mkdir(parents=True,exist_ok=True)
manifest=json.loads((a.assets/"manifest.json").read_text())
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def aim(o,t):o.rotation_euler=(Vector(t)-o.location).to_track_quat("-Z","Y").to_euler()
def light(pos,target,energy,color,size):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object;o.data.energy=energy;o.data.color=color;o.data.shape="DISK";o.data.size=size;aim(o,target)
for profile in ("high","low"):
    asset=a.assets/f"enamel-seagull-{profile}.glb";assert digest(asset)==manifest[profile]["sha256"]
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(asset))
    scene=bpy.context.scene
    floor=bpy.data.materials.new("Photo backdrop");floor.use_nodes=True
    shader=floor.node_tree.nodes.get("Principled BSDF");shader.inputs["Base Color"].default_value=(.055,.075,.090,1);shader.inputs["Roughness"].default_value=.70
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.001));bpy.context.object.data.materials.append(floor)
    target=(0,0,.103)
    light((-.22,.27,.38),target,10,(1,.89,.74),.24)
    light((.30,.15,.24),target,5,(.72,.86,1),.20)
    light((-.15,-.25,.36),target,11,(.76,.89,1),.19)
    bpy.ops.object.camera_add(location=(.21,.54,.29));cam=bpy.context.object;cam.data.type="ORTHO";cam.data.ortho_scale=.26;aim(cam,target);scene.camera=cam
    scene.world=bpy.data.worlds.new("Product art studio");scene.world.color=(.10,.13,.16)
    scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=a.samples;scene.cycles.use_denoising=False;scene.cycles.seed=97
    scene.render.resolution_x=1000;scene.render.resolution_y=1000;scene.render.resolution_percentage=100;scene.render.image_settings.file_format="PNG"
    for view in ("front","back"):
        if view=="back":
            cam.location=(-.21,-.54,.29);aim(cam,target)
        scene.render.filepath=str(a.out/f"{profile}-{view}.png");bpy.ops.render.render(write_still=True)
        print("COLLECTIBLE_ART_RENDER",profile,view,digest(Path(scene.render.filepath)),flush=True)
