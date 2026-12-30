"""Reproduce front/rear camera views using the real exported studio and actor.

The native GLB does not encode Godot's cast-shadow setting; orbit.json records
that setting. Preserve the real three-lamp rig and actual camera, not a mock-up.
"""
import json
import math
from pathlib import Path
import struct
import sys
import bpy

src,out=map(lambda x:Path(x).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
ledger=json.loads((src/"orbit.json").read_text())
linear=lambda c:c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4
for name in ("front","rear"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/"figure.glb"))
    bpy.ops.import_scene.gltf(filepath=str(src/(name+".glb")),export_import_convert_lighting_mode="COMPAT")
    s=bpy.context.scene
    cam=s.objects["PortraitLens"];s.camera=cam
    lights=[o for o in s.objects if o.type=="LIGHT"]
    if sorted(o.name for o in lights)!=["PortraitFill","PortraitKey","PortraitRim"]:
        raise ValueError("exact real three-lamp setup required")
    deck=s.objects["PortraitBackdrop"]
    deck.visible_shadow=ledger["sweep_casts"]
    raw=(src/(name+".glb")).read_bytes();doc=json.loads(raw[20:20+struct.unpack_from("<I",raw,12)[0]])
    yfov=doc["cameras"][0]["perspective"]["yfov"]
    cam.data.sensor_fit="VERTICAL";cam.data.lens=cam.data.sensor_height/(2*math.tan(yfov/2))
    s.render.engine="CYCLES";s.cycles.device="CPU";s.cycles.samples=48;s.cycles.seed=902;s.cycles.use_denoising=False
    s.render.threads_mode="FIXED";s.render.threads=4
    s.render.resolution_x=800;s.render.resolution_y=450;s.render.resolution_percentage=100
    world=bpy.data.worlds.new("Native ambient");world.use_nodes=True;s.world=world
    nodes=world.node_tree.nodes;links=world.node_tree.links
    bg=nodes["Background"];bg.inputs["Color"].default_value=(*[linear(x) for x in ledger["ambient"]],1);bg.inputs["Strength"].default_value=ledger["ambient_energy"]
    camera=nodes.new("ShaderNodeBackground");camera.inputs["Color"].default_value=(*[linear(x) for x in ledger["background"]],1)
    lp=nodes.new("ShaderNodeLightPath");mix=nodes.new("ShaderNodeMixShader")
    links.new(lp.outputs["Is Camera Ray"],mix.inputs[0]);links.new(bg.outputs[0],mix.inputs[1]);links.new(camera.outputs[0],mix.inputs[2]);links.new(mix.outputs[0],nodes.get("World Output").inputs["Surface"])
    # Shared review exposure makes the neutral silhouette legible in print.
    # This is a CPU comparison, not a claim about the game framebuffer.
    s.view_settings.exposure=1.5
    s.render.image_settings.file_format="JPEG";s.render.image_settings.quality=95
    s.render.filepath=str(out/(name+".jpg"));bpy.ops.render.render(write_still=True)
