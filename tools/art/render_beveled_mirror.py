"""Compare native decorative mirror meshes under two synthetic studio softboxes.
No game-scene capture or reflection system is used, enabled, or implied.
"""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

source, output = [Path(a).resolve() for a in sys.argv[sys.argv.index("--") + 1:]]
output.mkdir(parents=True, exist_ok=True)
for revision in ("parent", "current"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source / (revision + ".glb")))
    s = bpy.context.scene
    assert len([o for o in s.objects if o.type == "MESH"]) == (4 if revision == "parent" else 3)
    # GLB's +Z front imports as Blender -Y; retain actual nodes/materials.
    s.render.engine = "CYCLES"; s.cycles.device = "CPU"; s.cycles.samples = 48
    s.cycles.use_denoising = False; s.cycles.seed = 75
    s.render.threads_mode = "FIXED"; s.render.threads = 4
    s.render.resolution_x = 410; s.render.resolution_y = 510; s.render.resolution_percentage = 100
    s.world = bpy.data.worlds.new("Gray room tone"); s.world.use_nodes = True
    bg = s.world.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.20,.24,.27,1); bg.inputs[1].default_value = .55
    bpy.ops.mesh.primitive_plane_add(size=10, location=(0,.04,0), rotation=(1.5707963267949,0,0))
    wall = bpy.context.object; matte = bpy.data.materials.new("Warm wall"); matte.diffuse_color = (.27,.25,.21,1)
    wall.data.materials.append(matte)
    # A broad, dim studio fill; only the second softbox moves.
    def lamp(name, pt, target, size, energy):
        l = bpy.data.lights.new(name, "AREA"); l.energy = energy; l.size = size
        o = bpy.data.objects.new(name, l); s.collection.objects.link(o); o.location = pt
        o.rotation_euler = (Vector(target) - o.location).to_track_quat("-Z","Y").to_euler()
        return o
    lamp("Top fill", (.46,-.85,1.20), (0,0,0), .86, 22)
    soft = lamp("Rectangular studio softbox", (-.2,-1.25,.13), (0,0,0), .44, 20)
    soft.data.shape = "RECTANGLE"; soft.data.size = .34; soft.data.size_y = .74
    cam = bpy.data.objects.new("Fixed lens",bpy.data.cameras.new("Orthographic")); s.collection.objects.link(cam);s.camera=cam
    cam.location = (.35,-2.30,.2); cam.rotation_euler = (Vector((0,0,0))-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.type="ORTHO";cam.data.ortho_scale=1.09
    # Visible to glossy rays only: a rectangular fabric diffuser is real
    # geometry in this controlled offline studio, not embedded in the prop.
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0,-1.23,-.115), rotation=(1.5707963267949,0,0))
    card=bpy.context.object;card.name="Glossy-visible diffuser";card.scale=(.17,.65,1)
    card.visible_camera=False;card.visible_shadow=False
    emit=bpy.data.materials.new("Ivory diffuser");emit.use_nodes=True
    shader=emit.node_tree.nodes.new("ShaderNodeEmission")
    shader.inputs[0].default_value=(1,.91,.77,1);shader.inputs[1].default_value=3.4
    emit.node_tree.links.new(shader.outputs[0],emit.node_tree.nodes.get("Material Output").inputs["Surface"])
    card.data.materials.append(emit)
    for name, x in (("left", -.35), ("right", -.02)):
        card.location.x=x
        soft.location.x=x
        soft.rotation_euler=(Vector((0,0,0))-soft.location).to_track_quat("-Z","Y").to_euler()
        s.render.filepath=str(output/(revision+"-"+name+".png")); bpy.ops.render.render(write_still=True)
