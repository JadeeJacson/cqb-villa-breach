# Render studio previews of scar_l.blend (does not modify the saved file).
import bpy, math, os
from mathutils import Vector

OUT = os.path.expanduser("~/workspace/cqb-scar-l/renders")
os.makedirs(OUT, exist_ok=True)

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 32
scene.cycles.device = 'CPU'
scene.render.resolution_x = 1100
scene.render.resolution_y = 640
scene.render.film_transparent = False
scene.view_settings.view_transform = 'Filmic'
scene.view_settings.look = 'Medium Contrast'

# world
world = bpy.data.worlds.new("Studio")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.12, 0.12, 0.13, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.35

# ground
bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, -0.36))
g = bpy.context.object
g.name = "StudioGround"
m = bpy.data.materials.new("GroundMat")
m.use_nodes = True
m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.16, 0.16, 0.17, 1)
m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
g.data.materials.append(m)

def light(name, loc, energy, size=2.0):
    ld = bpy.data.lights.new(name, 'AREA')
    ld.energy = energy
    ld.shape = 'DISK'
    ld.size = size
    lo = bpy.data.objects.new(name, ld)
    scene.collection.objects.link(lo)
    lo.location = loc
    d = Vector((0, 0, -0.03)) - Vector(loc)
    lo.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    return lo

light("Key", (1.2, 0.7, 1.1), 140, 2.5)
light("Fill", (-1.3, -0.4, 0.5), 55, 2.0)
light("Rim", (-0.4, -1.2, 0.9), 95, 1.5)

TARGET = Vector((0, 0.0, -0.03))

def shot(name, loc, ortho=None, lens=50):
    cd = bpy.data.cameras.new(name)
    cam = bpy.data.objects.new(name, cd)
    scene.collection.objects.link(cam)
    cam.location = loc
    d = TARGET - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    if ortho:
        cd.type = 'ORTHO'
        cd.ortho_scale = ortho
    else:
        cd.lens = lens
    scene.camera = cam
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("rendered", name)

shot("side_right", (1.45, 0.0, 0.02), ortho=1.08)
shot("persp_front", (0.78, 0.92, 0.42), lens=42)
shot("persp_rear_left", (-0.82, -0.90, 0.40), lens=42)
print("DONE")
