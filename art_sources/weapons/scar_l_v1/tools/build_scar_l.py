# SCAR-L (FN Mk 16 STD) — fully procedural, original parts, built from scratch.
# Blender 4.2, run: blender -b --factory-startup --python build_scar_l.py
# Conventions: meters. X = width (right +), Y = length (muzzle +Y), Z = up.
# Bore line at Z=0. Origin at receiver centre on the bore line.
# Real dims (STD): overall 889 mm stock extended, barrel 355 mm, 5.56 STANAG 30rd.
# Target: NPC/world model, <= 6000 triangles, separate moving parts as own objects.
import bpy, math, os
from mathutils import Vector

OUT = os.path.expanduser("~/workspace/cqb-scar-l")
os.makedirs(OUT, exist_ok=True)

# ---------- scene reset ----------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0

# ---------- materials ----------
def _lin(c):
    return ((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92

def mat(name, rgb_srgb, metallic=0.0, rough=0.7):
    rgb = tuple(_lin(c) for c in rgb_srgb)  # inputs are sRGB, stored linear
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    m.diffuse_color = (*rgb, 1.0)
    return m

FDE_METAL = mat("FDE_Anodized",  (0.545, 0.427, 0.243), metallic=0.35, rough=0.52)  # upper receiver
FDE_POLY  = mat("FDE_Polymer",   (0.596, 0.475, 0.290), metallic=0.0,  rough=0.78)  # lower, stock, grip
BLACK_MET = mat("BlackMetal",    (0.055, 0.055, 0.058), metallic=0.70, rough=0.46)  # barrel, gas block, muzzle
DARK_STEEL= mat("DarkSteel",     (0.145, 0.148, 0.155), metallic=0.55, rough=0.55)  # magazine, small steel
BLACK_POLY= mat("BlackPolymer",  (0.045, 0.045, 0.048), metallic=0.0,  rough=0.85)  # rail covers, sights
RUBBER    = mat("Rubber",        (0.030, 0.030, 0.030), metallic=0.0,  rough=0.95)  # buttpad
DARK_VOID = mat("DarkVoid",      (0.012, 0.012, 0.012), metallic=0.2,  rough=0.9)   # port interiors, grooves
BRASS     = mat("BoltSteel",     (0.420, 0.405, 0.370), metallic=0.85, rough=0.35)  # bolt face

# ---------- helpers ----------
def _finish(obj, material, bevel=0.0, bseg=1):
    if material:
        obj.data.materials.append(material)
    if bevel > 0:
        mod = obj.modifiers.new("soft_edges", 'BEVEL')
        mod.width = bevel
        mod.segments = bseg
        mod.limit_method = 'ANGLE'
    bpy.context.view_layer.objects.active = obj
    return obj

def box(name, dims, loc, material, rot=(0, 0, 0), bevel=0.0025, bseg=1):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = dims
    o.rotation_euler = [math.radians(a) for a in rot]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, bevel, bseg)

def cyl(name, radius, depth, loc, material, rot=(0, 0, 0), verts=16, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc)
    o = bpy.context.object
    o.name = name
    o.rotation_euler = [math.radians(a) for a in rot]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, bevel)

def torus(name, major, minor, loc, material, rot=(0, 0, 0), major_seg=20, minor_seg=8):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=major_seg, minor_segments=minor_seg, location=loc)
    o = bpy.context.object
    o.name = name
    o.rotation_euler = [math.radians(a) for a in rot]
    return _finish(o, material, 0.0)

def apply_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    for mod in list(obj.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except RuntimeError:
            pass
    obj.select_set(False)

def join_group(objects, new_name):
    """Apply bevels then join objects into one mesh named new_name."""
    objects = [o for o in objects if o is not None]
    if not objects:
        return None
    for o in objects:
        apply_modifiers(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    joined = bpy.context.object
    joined.name = new_name
    bpy.ops.object.select_all(action='DESELECT')
    return joined

D2R = math.radians

# =====================================================================
# UPPER RECEIVER — monolithic slab + full-length top rail + handguard
# Y: -0.200 .. +0.285
# =====================================================================
up = []
# main slab
up.append(box("upper_main", (0.062, 0.485, 0.072), (0, 0.0425, 0.006), FDE_METAL, bevel=0.004, bseg=2))
# slightly raised rear section (receiver over lower)
up.append(box("upper_rear", (0.064, 0.150, 0.082), (0, -0.125, 0.004), FDE_METAL, bevel=0.004, bseg=2))
# handguard underside taper block
up.append(box("hg_belly", (0.056, 0.210, 0.030), (0, 0.175, -0.038), FDE_METAL, bevel=0.004))
# top rail: base + cross bars (picatinny)
up.append(box("rail_base", (0.020, 0.490, 0.010), (0, 0.0425, 0.052), FDE_METAL, bevel=0.001))
for i in range(19):
    y = -0.185 + i * 0.0255
    up.append(box(f"rail_bar_{i}", (0.0215, 0.013, 0.009), (0, y, 0.0585), FDE_METAL, bevel=0.0))
# side rail covers (black polymer panels, front handguard)
for sx in (-1, 1):
    up.append(box("side_cover", (0.006, 0.185, 0.034), (sx * 0.0335, 0.175, 0.002), BLACK_POLY, bevel=0.002))
    # cover ribs
    for j in range(5):
        up.append(box("side_rib", (0.003, 0.020, 0.038), (sx * 0.0365, 0.105 + j * 0.036, 0.002), BLACK_POLY, bevel=0.0))
# bottom rail cover
up.append(box("bottom_cover", (0.034, 0.170, 0.006), (0, 0.175, -0.0555), BLACK_POLY, bevel=0.002))
# receiver screw heads (both sides)
for sx in (-1, 1):
    for (yy, zz) in ((-0.155, 0.02), (-0.055, 0.02), (0.075, 0.02), (0.235, 0.02)):
        up.append(cyl("screw", 0.0042, 0.003, (sx * 0.0322, yy, zz), DARK_STEEL, rot=(0, 90, 0), verts=8))
# takedown pins
for sx in (-1, 1):
    up.append(cyl("pin_f", 0.005, 0.004, (sx * 0.0325, 0.055, -0.028), DARK_STEEL, rot=(0, 90, 0), verts=8))
    up.append(cyl("pin_r", 0.005, 0.004, (sx * 0.0330, -0.165, -0.020), DARK_STEEL, rot=(0, 90, 0), verts=8))
# ejection port (right side): dark recess + visible bolt
up.append(box("port_void", (0.004, 0.085, 0.034), (0.0315, 0.045, 0.008), DARK_VOID, bevel=0.001))
# shell deflector bump (right, behind port)
up.append(box("deflector", (0.008, 0.022, 0.020), (0.033, -0.020, 0.010), FDE_METAL, bevel=0.002))
# left side: bolt-release paddle + mag release button shroud details are on lower; add rail number plate
up.append(box("plate_l", (0.002, 0.070, 0.016), (-0.0320, -0.070, 0.018), DARK_STEEL, bevel=0.0005))
# front sling loop under handguard front
up.append(torus("sling_front", 0.011, 0.0028, (0, 0.255, -0.062), DARK_STEEL, rot=(0, 0, 0), major_seg=14, minor_seg=6))
upper = join_group(up, "UpperReceiver")

# bolt (visible through port, separate so it can reciprocate)
bolt = join_group([
    box("bolt_face", (0.006, 0.055, 0.028), (0.0305, 0.045, 0.008), BRASS, bevel=0.001),
], "Bolt")

# charging handle (left side, reciprocating with bolt on a SCAR)
chg = []
chg.append(cyl("chg_shaft", 0.0045, 0.030, (-0.042, 0.140, 0.012), DARK_STEEL, rot=(0, 90, 0), verts=10))
chg.append(box("chg_knob", (0.020, 0.026, 0.016), (-0.058, 0.140, 0.012), BLACK_POLY, rot=(0, 0, 0), bevel=0.003))
charging = join_group(chg, "ChargingHandle")

# =====================================================================
# LOWER RECEIVER — Y: -0.185 .. +0.075, below bore line
# =====================================================================
lo = []
lo.append(box("lower_main", (0.055, 0.250, 0.062), (0, -0.052, -0.052), FDE_POLY, bevel=0.004, bseg=2))
# mag well (flared): two stacked boxes, slight forward rake
lo.append(box("magwell_top", (0.052, 0.075, 0.055), (0, 0.028, -0.075), FDE_POLY, rot=(4, 0, 0), bevel=0.003))
lo.append(box("magwell_lip", (0.058, 0.082, 0.018), (0, 0.034, -0.104), FDE_POLY, rot=(4, 0, 0), bevel=0.003))
# trigger guard (torus trick: top half hidden inside lower)
tg = torus("trig_guard", 0.027, 0.0038, (0, -0.012, -0.088), FDE_POLY, rot=(0, 90, 0), major_seg=18, minor_seg=6)
tg.scale = (1.0, 1.25, 1.0)
bpy.context.view_layer.objects.active = tg
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
lo.append(tg)
# mag release (right) + bolt release paddle (left)
lo.append(box("mag_release", (0.006, 0.018, 0.012), (0.0295, 0.058, -0.052), DARK_STEEL, bevel=0.001))
lo.append(box("bolt_release", (0.005, 0.016, 0.026), (-0.0290, 0.020, -0.048), DARK_STEEL, bevel=0.001))
lower = join_group(lo, "LowerReceiver")

# trigger (separate, pivots)
trigger = join_group([
    box("trigger_blade", (0.006, 0.010, 0.034), (0, -0.008, -0.082), DARK_STEEL, rot=(12, 0, 0), bevel=0.0015),
], "Trigger")

# selector (both-side lever, separate)
sel = []
sel.append(cyl("sel_axle", 0.005, 0.062, (0, -0.052, -0.038), DARK_STEEL, rot=(0, 90, 0), verts=10))
for sx in (-1, 1):
    sel.append(box("sel_lever", (0.005, 0.028, 0.009), (sx * 0.031, -0.064, -0.046), DARK_STEEL, rot=(0, 0, 0), bevel=0.0015))
selector = join_group(sel, "Selector")

# =====================================================================
# PISTOL GRIP — raked ~20 deg, under rear lower
# =====================================================================
grip = join_group([
    box("grip_main", (0.034, 0.052, 0.115), (0, -0.088, -0.128), FDE_POLY, rot=(-16, 0, 0), bevel=0.007, bseg=2),
    box("grip_cap", (0.036, 0.054, 0.010), (0, -0.1045, -0.182), BLACK_POLY, rot=(-16, 0, 0), bevel=0.003),
    box("grip_beavertail", (0.030, 0.035, 0.030), (0, -0.098, -0.072), FDE_POLY, rot=(-16, 0, 0), bevel=0.005),
], "PistolGrip")

# =====================================================================
# MAGAZINE — STANAG 30rd, curved from 5 arc segments
# =====================================================================
mag_parts = []
# feed tower (straight part inside well)
mag_parts.append(box("mag_tower", (0.034, 0.058, 0.045), (0, 0.036, -0.122), DARK_STEEL, rot=(4, 0, 0), bevel=0.002))
# arc segments: each steps down and rotates forward a bit more
seg_defs = [
    # (center_y, center_z, tilt_deg, height)
    (0.044, -0.163, 7,  0.052),
    (0.054, -0.205, 12, 0.052),
    (0.068, -0.244, 17, 0.052),
    (0.086, -0.279, 22, 0.050),
]
for i, (cy, cz, tilt, h) in enumerate(seg_defs):
    mag_parts.append(box(f"mag_seg_{i}", (0.0345, 0.056, h), (0, cy, cz), DARK_STEEL, rot=(tilt, 0, 0), bevel=0.0025))
    # horizontal rib on front face of each segment
    mag_parts.append(box(f"mag_rib_{i}", (0.036, 0.058, 0.006),
                         (0, cy + math.sin(D2R(tilt)) * 0.0, cz + h / 2 - 0.004), DARK_STEEL, rot=(tilt, 0, 0), bevel=0.0))
# baseplate
mag_parts.append(box("mag_base", (0.040, 0.066, 0.014), (0, 0.098, -0.308), BLACK_POLY, rot=(24, 0, 0), bevel=0.003))
magazine = join_group(mag_parts, "Magazine")

# =====================================================================
# BARREL GROUP — gas block at Y +0.29..0.325, exposed barrel, muzzle
# Barrel (355mm) runs inside receiver from Y -0.02; visible part > 0.285
# =====================================================================
ba = []
ba.append(cyl("barrel", 0.0105, 0.240, (0, 0.300, 0), BLACK_MET, rot=(90, 0, 0), verts=14))
ba.append(cyl("barrel_step", 0.0130, 0.030, (0, 0.200, 0), BLACK_MET, rot=(90, 0, 0), verts=14))
# gas piston tube above barrel (inside handguard mostly, cap visible)
ba.append(cyl("gas_tube", 0.0075, 0.240, (0, 0.190, 0.027), DARK_STEEL, rot=(90, 0, 0), verts=12))
# gas block
ba.append(box("gas_block", (0.034, 0.038, 0.052), (0, 0.306, 0.014), BLACK_MET, bevel=0.003))
ba.append(cyl("gas_regulator", 0.009, 0.016, (0, 0.330, 0.020), DARK_STEEL, rot=(90, 0, 0), verts=12))
# muzzle device: birdcage — body + tip ring + slots illusion via dark thin boxes
ba.append(cyl("muzzle_body", 0.0135, 0.034, (0, 0.427, 0), BLACK_MET, rot=(90, 0, 0), verts=14))
ba.append(cyl("muzzle_ring", 0.0145, 0.006, (0, 0.4415, 0), BLACK_MET, rot=(90, 0, 0), verts=14))
ba.append(box("muzzle_slot_t", (0.004, 0.020, 0.004), (0, 0.430, 0.0125), DARK_VOID, bevel=0.0))
ba.append(box("muzzle_slot_l", (0.004, 0.020, 0.004), (-0.0125, 0.430, 0.002), DARK_VOID, bevel=0.0))
ba.append(box("muzzle_slot_r", (0.004, 0.020, 0.004), (0.0125, 0.430, 0.002), DARK_VOID, bevel=0.0))
# bayonet lug / bottom nub under gas block
ba.append(box("lug", (0.010, 0.020, 0.012), (0, 0.306, -0.020), BLACK_MET, bevel=0.001))
barrel_grp = join_group(ba, "BarrelAssembly")

# =====================================================================
# FRONT SIGHT — flip-up on gas block, circular hood (separate node)
# =====================================================================
fs = []
fs.append(box("fs_base", (0.020, 0.030, 0.010), (0, 0.306, 0.045), BLACK_MET, bevel=0.0015))
fs.append(box("fs_post_housing", (0.008, 0.010, 0.026), (0, 0.306, 0.062), BLACK_MET, bevel=0.001))
fs.append(torus("fs_hood", 0.0165, 0.0035, (0, 0.306, 0.078), BLACK_MET, rot=(90, 0, 0), major_seg=16, minor_seg=5))
fs.append(cyl("fs_post", 0.0018, 0.020, (0, 0.306, 0.070), DARK_STEEL, verts=8))
front_sight = join_group(fs, "FrontSight")

# =====================================================================
# REAR SIGHT — flip-up aperture on rear rail (separate node)
# =====================================================================
rs = []
rs.append(box("rs_base", (0.022, 0.034, 0.010), (0, -0.168, 0.066), BLACK_MET, bevel=0.0015))
rs.append(box("rs_plate", (0.026, 0.006, 0.026), (0, -0.168, 0.082), BLACK_MET, bevel=0.001))
rs.append(torus("rs_aperture", 0.0075, 0.0028, (0, -0.168, 0.084), DARK_STEEL, rot=(90, 0, 0), major_seg=12, minor_seg=5))
rs.append(cyl("rs_knob", 0.006, 0.008, (0.016, -0.168, 0.070), DARK_STEEL, rot=(0, 90, 0), verts=10))
rear_sight = join_group(rs, "RearSight")

# =====================================================================
# STOCK — SCAR "boot": hinge + body + cheek riser + buttpad. Y -0.20..-0.445
# (separate node so it can fold in-engine)
# =====================================================================
st = []
st.append(box("stock_hinge", (0.058, 0.030, 0.070), (0, -0.205, 0.0), FDE_POLY, bevel=0.003))
st.append(cyl("stock_hinge_pin", 0.007, 0.064, (0, -0.198, 0.018), DARK_STEEL, rot=(0, 90, 0), verts=8))
# main body: upper beam + descending toe (the boot silhouette)
st.append(box("stock_beam", (0.050, 0.150, 0.052), (0, -0.285, 0.008), FDE_POLY, bevel=0.005))
st.append(box("stock_toe", (0.048, 0.105, 0.075), (0, -0.352, -0.028), FDE_POLY, rot=(10, 0, 0), bevel=0.005))
st.append(box("stock_butt", (0.052, 0.045, 0.150), (0, -0.412, -0.012), FDE_POLY, bevel=0.005, bseg=2))
# cheek riser on top
st.append(box("cheek_riser", (0.046, 0.130, 0.022), (0, -0.315, 0.043), FDE_POLY, bevel=0.005))
# length-adjustment rib under beam
st.append(box("stock_rib", (0.030, 0.120, 0.014), (0, -0.290, -0.024), FDE_POLY, bevel=0.002))
# rubber buttpad
st.append(box("buttpad", (0.054, 0.014, 0.156), (0, -0.441, -0.012), RUBBER, bevel=0.004))
# rear sling slot
st.append(box("stock_sling_slot", (0.056, 0.020, 0.008), (0, -0.395, -0.062), DARK_VOID, bevel=0.001))
stock = join_group(st, "Stock")

# ---------- parenting / origins ----------
# Keep world placement; set each assembly's origin to a sensible pivot:
pivots = {
    "Stock": (0, -0.198, 0.018),        # hinge axis -> can fold
    "Trigger": (0, -0.008, -0.066),     # trigger pin
    "Selector": (0, -0.052, -0.038),    # selector axle
    "FrontSight": (0, 0.306, 0.042),    # flip pivot
    "RearSight": (0, -0.168, 0.062),    # flip pivot
    "Magazine": (0, 0.034, -0.100),     # mag well mouth
    "ChargingHandle": (-0.030, 0.140, 0.012),
    "Bolt": (0, 0.045, 0.008),
}
for name, piv in pivots.items():
    o = bpy.data.objects.get(name)
    if o:
        bpy.context.scene.cursor.location = piv
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.origin_set(type='ORIGIN_CURSOR', center='MEDIAN')
        o.select_set(False)

# static groups: origin at world origin (receiver centre, bore line)
for name in ("UpperReceiver", "LowerReceiver", "BarrelAssembly", "PistolGrip"):
    o = bpy.data.objects.get(name)
    if o:
        bpy.context.scene.cursor.location = (0, 0, 0)
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.origin_set(type='ORIGIN_CURSOR', center='MEDIAN')
        o.select_set(False)

all_objs = [o for o in bpy.data.objects if o.type == 'MESH']

# ---------- report ----------
total_tris = 0
print("=== SCAR-L BUILD REPORT ===")
for o in all_objs:
    dg = bpy.context.evaluated_depsgraph_get()
    ev = o.evaluated_get(dg)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    tris = len(me.loop_triangles)
    total_tris += tris
    dims = o.dimensions
    print(f"{o.name:16s} tris={tris:5d}  size=({dims.x:.3f} x {dims.y:.3f} x {dims.z:.3f}) m")
    ev.to_mesh_clear()
print(f"TOTAL tris = {total_tris}  (NPC budget <= 6000)")

# overall bounds
import numpy as np
mins = np.min([Vector(o.bound_box[0]) for o in all_objs], axis=0)  # placeholder, real check in validator
# ---------- save + export ----------
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "scar_l.blend"))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "scar_l.glb"),
                          export_format='GLB', export_apply=True, export_yup=True)
print("Saved scar_l.blend and scar_l.glb to", OUT)
