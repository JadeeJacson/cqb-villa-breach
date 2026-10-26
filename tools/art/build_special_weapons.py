"""Rebuild the original M490 and IR-40 exterior art candidates with Blender 5.2.2.

Run from the repository root:
  F:/Dev/Projects/game-lab/blender/portable-5.2.2/blender.exe -b --python tools/art/build_special_weapons.py

Source convention is metres, +X right, +Y forward, +Z up. glTF export converts to
Godot +X right, +Y up, -Z forward. Every mesh is original procedural exterior
geometry, not a fabrication model. Materials are packed PBR constants; the
text glTF has an embedded binary buffer and no image/texture dependencies.
*.generated.blend files are rebuildable derived sources, never hand-authored
masters. interface.json is the authoritative local anchor/parent contract.
"""
from __future__ import annotations

import bpy
import bmesh
import json
import math
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/weapons/special_v1"
SRC = ROOT / "art_sources/weapons/special_v1"
assert bpy.app.version[:3] == (5, 2, 2), bpy.app.version_string
MATS = {}
OBJECTS = []
BODY = None
ACTIVE = None


def material(name, color, metallic, roughness):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = roughness
    MATS[name] = m


def empty(name, parent=None, pos=(0, 0, 0)):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    o.location = pos
    o.empty_display_type = 'PLAIN_AXES'
    o.empty_display_size = .018
    return o


def raw(name, vertices, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def parent_offset(parent):
    result = Vector((0, 0, 0))
    while parent is not None:
        result += parent.location
        parent = parent.parent
    return result


def attach(obj, parent=None):
    parent = ACTIVE if parent is None else parent
    offset = parent_offset(parent)
    for v in obj.data.vertices:
        v.co -= offset
    obj.parent = parent
    return obj


def finish(obj, mat="GunSteel", bevel=.0007, parent=None):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for v in obj.data.vertices:
        v.co += obj.location
    obj.location = (0, 0, 0)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-7)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    obj.data.materials.append(MATS[mat])
    if bevel:
        mod = obj.modifiers.new("Authored edge radii", 'BEVEL')
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in obj.data.polygons:
        p.use_smooth = True
    mod = obj.modifiers.new("Weighted normals", 'WEIGHTED_NORMAL')
    mod.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    uv = obj.data.uv_layers.new(name="SurfaceUV") if not obj.data.uv_layers else obj.data.uv_layers[0]
    for p in obj.data.polygons:
        axis = max(range(3), key=lambda j: abs(p.normal[j]))
        for li in p.loop_indices:
            v = obj.data.vertices[obj.data.loops[li].vertex_index].co
            uv.data[li].uv = (v.y * 4, (v.z if axis == 0 else v.x) * 4)
    attach(obj, parent)
    OBJECTS.append(obj)
    return obj


def box(name, p, size, mat="GunSteel", bevel=.0007, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=p)
    o = bpy.context.object
    o.name = name
    o.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(o, mat, bevel, parent)


def profile(name, yz, width, mat="GunSteel", bevel=.0007, parent=None):
    n = len(yz)
    verts = [(x, y, z) for x in (-width / 2, width / 2) for y, z in yz]
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    return finish(raw(name, verts, faces), mat, bevel, parent)


def loft(name, sections, mat="Walnut", n=20, shape=3, parent=None):
    # Each section: longitudinal Y, half width, Z centre, half height.
    verts = []
    for y, width, z, height in sections:
        for i in range(n):
            a = math.tau * i / n
            c, s = math.cos(a), math.sin(a)
            verts.append((width * math.copysign(abs(c) ** (2 / shape), c), y,
                          z + height * math.copysign(abs(s) ** (2 / shape), s)))
    faces = [tuple(range(n - 1, -1, -1)), tuple(range((len(sections)-1)*n, len(sections)*n))]
    for j in range(len(sections)-1):
        for i in range(n):
            faces.append((j*n+i, j*n+(i+1)%n, (j+1)*n+(i+1)%n, (j+1)*n+i))
    return finish(raw(name, verts, faces), mat, .0005, parent)


def cylinder(name, p, radius, length, mat="GunSteel", axis='Y', n=32, bevel=.0004, parent=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=n, radius=radius, depth=length, location=p)
    o = bpy.context.object
    o.name = name
    if axis == 'Y':
        o.rotation_euler[0] = math.pi / 2
    elif axis == 'X':
        o.rotation_euler[1] = math.pi / 2
    return finish(o, mat, bevel, parent)


def tube(name, y, length, outer, inner, z, x=0, mat="BarrelSteel", n=40, parent=None):
    verts = [(x+r*math.cos(math.tau*i/n), yy, z+r*math.sin(math.tau*i/n))
             for yy in (y-length/2, y+length/2) for r in (outer, inner) for i in range(n)]
    faces = []
    for i in range(n):
        j = (i+1) % n
        faces.extend([(i, j, 2*n+j, 2*n+i), (n+j, n+i, 3*n+i, 3*n+j),
                      (i, n+i, n+j, j), (2*n+j, 3*n+j, 3*n+i, 2*n+i)])
    return finish(raw(name, verts, faces), mat, .00015, parent)


def line(name, points, radius=.0015, mat="GunSteel", n=10, parent=None):
    verts = []
    for j, point in enumerate(points):
        p = Vector(point)
        d = Vector(points[min(j+1, len(points)-1)]) - Vector(points[max(0, j-1)])
        d.normalize()
        t = d.cross(Vector((0, 0, 1)) if abs(d.x) > .9 else Vector((1, 0, 0)))
        t.normalize()
        s = d.cross(t)
        for i in range(n):
            verts.append(tuple(p + radius * (math.cos(math.tau*i/n)*t + math.sin(math.tau*i/n)*s)))
    faces = [tuple(range(n-1, -1, -1)), tuple(range((len(points)-1)*n, len(points)*n))]
    for j in range(len(points)-1):
        for i in range(n):
            faces.append((j*n+i, j*n+(i+1)%n, (j+1)*n+(i+1)%n, (j+1)*n+i))
    return finish(raw(name, verts, faces), mat, 0, parent)


def cut(obj, p, size):
    bpy.ops.mesh.primitive_cube_add(size=1, location=p)
    cutter = bpy.context.object
    cutter.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("Exterior relief", 'BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.solver = 'EXACT'
    mod.object = cutter
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


def cut_cylinder(obj, p, radius, length):
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=radius, depth=length,
                                      location=p, rotation=(math.pi/2, 0, 0))
    cutter = bpy.context.object
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("Visible chamber bore", 'BOOLEAN')
    mod.operation = 'DIFFERENCE'
    mod.solver = 'EXACT'
    mod.object = cutter
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


def screw(name, x, y, z, parent=None):
    cylinder(name, (x, y, z), .0032, .002, "EdgeSteel", 'X', 16, .00025, parent)


def rail(prefix, y0, count, z, parent=None):
    box(prefix+"_Spine", (0, y0+(count-1)*.0055, z), (.030, count*.011+.008, .007), "GunSteel", .0005, parent)
    for i in range(count):
        box(prefix+f"_Lug_{i:02d}", (0, y0+i*.011, z+.006), (.040, .006, .005), "GunSteel", .00035, parent)


def cv(p):
    return [round(p[0], 7), round(p[2], 7), round(-p[1], 7)]


def initialize(family):
    global BODY, ACTIVE, OBJECTS
    OBJECTS = []
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    bpy.context.scene.unit_settings.system = 'METRIC'
    bpy.context.scene.unit_settings.scale_length = 1
    material("GunSteel", (.095, .105, .115), .78, .34)
    material("BarrelSteel", (.055, .065, .073), .86, .29)
    material("EdgeSteel", (.22, .24, .25), .82, .27)
    material("BlackPolymer", (.027, .032, .030), 0, .68)
    material("Rubber", (.012, .015, .016), 0, .88)
    material("Walnut", (.25, .075, .022), 0, .34)
    material("WoodGrain", (.085, .021, .008), 0, .48)
    material("BoreDark", (.004, .006, .007), .15, .76)
    material("Brass", (.38, .21, .055), .7, .32)
    root = empty("WPN_Special_" + family.upper())
    BODY = empty("WPN_Body", root)
    ACTIVE = empty("ART_Receiver", BODY)
    return root


def m490():
    global ACTIVE
    root = initialize("m490")
    hinge = empty("M490_HingePivot", BODY, (0, -.043, .044))
    barrels = empty("M490_BarrelAssembly", hinge)
    left = empty("M490_Barrel_L", barrels)
    right = empty("M490_Barrel_R", barrels)
    forend = empty("M490_Forend", barrels)
    extractor = empty("M490_Extractor", barrels, (0, .017, .075))
    # Two genuinely hollow side-by-side tubes, including thick visible muzzle crowns.
    for node, x, side in ((left, -.016, "L"), (right, .016, "R")):
        tube("M490_BAR_Tube_"+side, .153, .270, .0118, .0089, .078, x, parent=node)
        tube("M490_BAR_Chamber_"+side, .025, .050, .0132, .0090, .078, x, parent=node)
        tube("M490_BAR_MuzzleCrown_"+side, .288, .006, .0122, .0089, .078, x, "EdgeSteel", parent=node)
        cylinder("M490_BAR_BoreShadow_"+side, (x, .022, .078), .00875, .002, "BoreDark", parent=node)
    profile("M490_Receiver", [(-.126,.014),(-.126,.075),(-.103,.098),(-.030,.096),(.018,.079),(.018,.025),(-.045,.009)], .064, bevel=.002)
    box("M490_BreechFace", (0,.019,.060), (.059,.006,.070), "EdgeSteel", .001)
    cylinder("M490_HingeAxle", (0,-.043,.044), .010, .074, "EdgeSteel", 'X')
    for x in (-.033,.033):
        screw("M490_ReceiverPin", x,-.083,.050)
    box("M490_TopLatch", (0,-.082,.105), (.019,.047,.008), "GunSteel", .001)
    box("M490_LatchLever", (.016,-.084,.111), (.038,.012,.005), "EdgeSteel", .0007)
    # Extractor has its own semantic pivot and visible twin rims at the breech.
    for x in (-.016,.016):
        tube("M490_EX_ExtractorRim", .003, .006, .0142, .0092, .075, x, "EdgeSteel", parent=extractor)
    box("M490_EX_ExtractorBridge", (0,.003,.075), (.045,.006,.008), "EdgeSteel", .0005, extractor)
    loft("M490_ForendWood", [(.050,.025,.043,.020),(.066,.030,.043,.025),(.175,.030,.043,.025),(.195,.024,.043,.019)], parent=forend)
    for y in (.075,.091,.107,.123,.139,.155,.171):
        line("M490_ForendGripGroove", [(-.027,y,.034),(-.021,y,.024),(0,y,.019),(.021,y,.024),(.027,y,.034)], .0012, "WoodGrain", parent=forend)
    loft("M490_WalnutStock", [(-.435,.031,.030,.053),(-.420,.033,.032,.055),(-.330,.030,.044,.046),(-.225,.023,.056,.032),(-.150,.018,.060,.024),(-.116,.021,.056,.026)])
    loft("M490_WalnutGrip", [(-.178,.019,.037,.022),(-.153,.020,.022,.025),(-.128,.019,.005,.024),(-.105,.018,.014,.020)], n=18)
    loft("M490_ButtPad", [(-.443,.032,.030,.054),(-.433,.032,.030,.054)], "Rubber")
    for z in (-.006,.010,.026,.042,.058):
        box("M490_ButtTread", (0,-.445,z), (.052,.002,.0025), "Rubber", .0003)
    for side in (-1,1):
        line("M490_StockGrain", [(side*.029,-.399,.050),(side*.027,-.330,.064),(side*.020,-.235,.074),(side*.017,-.161,.076)], .0011, "WoodGrain")
    line("M490_TriggerGuard", [(0,-.103,.016),(0,-.100,-.018),(0,-.077,-.031),(0,-.040,-.030),(0,-.022,.011)], .0032)
    line("M490_Trigger", [(0,-.063,.012),(0,-.062,-.005),(0,-.070,-.015)], .0027, "EdgeSteel")
    rail("M490_Rail", -.092, 7, .105)
    box("M490_RearSightBase", (0,-.085,.119), (.026,.022,.008), "GunSteel", .0006)
    for x in (-.010,.010):
        box("M490_RearSightEar", (x,-.083,.133), (.004,.008,.022), "GunSteel", .0005)
    box("M490_FrontSightBase", (0,.251,.094), (.039,.024,.007), "GunSteel", .0005, barrels)
    cylinder("M490_FrontBead", (0,.255,.108), .0032, .007, "Brass", 'Z', 16, .0003, barrels)
    anchors = {
        "WPN_Grip_R": ((.020,-.127,-.035), BODY),
        "WPN_Support_L": ((-.026,.125,.015), BODY),
        "WPN_Muzzle": ((0,.292,.078), BODY),
        "WPN_EjectionPort": ((.034,.018,.061), BODY),
        "WPN_OpticSocket": ((0,-.050,.116), BODY),
        "WPN_StockContact": ((0,-.443,.030), BODY),
        "WPN_SightRear": ((0,-.083,.143), BODY),
        "WPN_SightFront": ((0,.255,.111), BODY),
    }
    moving = {"M490_HingePivot": ((0,-.043,.044), BODY),
              "M490_BarrelAssembly": ((0,0,0), hinge),
              "M490_Barrel_L": ((0,0,0), barrels), "M490_Barrel_R": ((0,0,0), barrels),
              "M490_Forend": ((0,0,0), barrels), "M490_Extractor": ((0,.017,.075), barrels)}
    return root, anchors, moving, "break_action_side_by_side"


def ir40():
    global ACTIVE
    root = initialize("ir40")
    drum = empty("IR40_Drum", BODY, (0,-.025,.092))
    chambers = []
    # Solid drum is actually bored through five times; separate tubes make each
    # chamber wall readable in both oblique views without boolean-only shading.
    cylinder("IR40_DrumBody", (0,-.025,.092), .073, .126, "GunSteel", n=64, bevel=0)
    body = bpy.data.objects["IR40_DrumBody"]
    for i in range(5):
        a = math.tau*i/5 + math.pi/2
        x, z = .043*math.cos(a), .092+.043*math.sin(a)
        cut_cylinder(body, (x,-.025,z), .0225, .150)
        chamber = empty(f"IR40_Chamber_{i+1:02d}", drum, (x,0,z-.092))
        chambers.append(chamber)
        tube(f"IR40_ChamberWall_{i+1:02d}", -.025, .121, .0222, .0200, z, x, "BarrelSteel", parent=chamber)
        tube(f"IR40_ChamberMouth_{i+1:02d}", .039, .006, .0230, .0200, z, x, "EdgeSteel", parent=chamber)
        cylinder(f"IR40_ChamberBack_{i+1:02d}", (x,-.084,z), .0198, .002, "BoreDark", parent=chamber)
    cylinder("IR40_DrumAxle", (0,-.025,.092), .010, .158, "EdgeSteel", parent=drum)
    cylinder("IR40_DrumRearCap", (0,-.091,.092), .057, .008, "GunSteel", n=48, parent=drum)
    cylinder("IR40_DrumRatchet", (0,-.097,.092), .034, .006, "EdgeSteel", n=30, parent=drum)
    for i in range(10):
        a = math.tau*i/10
        box("IR40_RatchetTooth", (.031*math.cos(a),-.101,.092+.031*math.sin(a)), (.008,.004,.008), "EdgeSteel", .0005, drum)
    # Open frame surrounds rather than hides the five-shot drum.
    for x in (-.077,.077):
        profile("IR40_FrameSide", [(-.116,.015),(-.116,.133),(-.074,.164),(.061,.153),(.092,.120),(.076,.025),(.035,.011)], .012, bevel=.002)
        o = bpy.data.objects.get("IR40_FrameSide")
        # Duplicate names receive Blender suffixes; position from authored centre.
    for o in list(OBJECTS):
        if o.name.startswith("IR40_FrameSide"):
            # Width was authored around x=0; move this mesh to its frame side.
            index = 0 if o.name == "IR40_FrameSide" else 1
            for v in o.data.vertices:
                v.co.x += (-.077 if index == 0 else .077)
    box("IR40_FrameTop", (0,-.022,.159), (.146,.170,.018), "GunSteel", .002)
    box("IR40_FrameBottom", (0,-.030,.012), (.145,.152,.018), "GunSteel", .002)
    box("IR40_BreechBridge", (0,-.116,.088), (.145,.018,.118), "GunSteel", .002)
    tube("IR40_BAR_40mmTube", .213, .338, .0245, .0202, .096, n=48)
    tube("IR40_BAR_MuzzleCrown", .385, .010, .0250, .0202, .096, mat="EdgeSteel", n=48)
    cylinder("IR40_BAR_BoreShadow", (0,.050,.096), .0200, .002, "BoreDark")
    tube("IR40_BAR_ReinforcingCollar", .079, .025, .0300, .0244, .096, n=48)
    loft("IR40_ForeGrip", [(.122,.026,.044,.020),(.138,.030,.039,.024),(.240,.028,.040,.024),(.257,.023,.047,.019)], "BlackPolymer")
    for y in (.150,.168,.186,.204,.222):
        line("IR40_ForeGripGroove", [(-.025,y,.029),(0,y,.020),(.025,y,.029)], .0014, "Rubber")
    # Skeletonized adjustable stock and shaped pistol grip.
    cylinder("IR40_StockTube", (0,-.206,.093), .016, .188, "GunSteel")
    profile("IR40_StockBody", [(-.425,.025),(-.425,.136),(-.389,.143),(-.276,.120),(-.245,.106),(-.281,.072),(-.365,.029)], .048, "BlackPolymer", .002)
    stock = bpy.data.objects["IR40_StockBody"]
    cut(stock, (0,-.347,.085), (.080,.112,.042))
    loft("IR40_CheekRest", [(-.403,.026,.139,.012),(-.365,.028,.145,.014),(-.282,.024,.126,.012)], "BlackPolymer")
    loft("IR40_ButtPad", [(-.437,.028,.082,.060),(-.424,.028,.082,.060)], "Rubber")
    for z in (.040,.060,.080,.100,.120):
        box("IR40_ButtTread", (0,-.439,z), (.047,.002,.003), "Rubber", .0003)
    profile("IR40_PistolGrip", [(-.154,.006),(-.095,.004),(-.108,-.073),(-.130,-.112),(-.171,-.102),(-.179,-.080),(-.156,-.025)], .043, "BlackPolymer", .003)
    for i in range(5):
        line("IR40_GripGroove", [(-.018,-.165+i*.003,-.045-i*.011),(0,-.166+i*.003,-.047-i*.011),(.018,-.165+i*.003,-.045-i*.011)], .0012, "Rubber")
    line("IR40_TriggerGuard", [(0,-.107,.005),(0,-.097,-.037),(0,-.065,-.052),(0,-.023,-.047),(0,.006,.008)], .0035)
    line("IR40_Trigger", [(0,-.052,.007),(0,-.053,-.015),(0,-.064,-.027)], .0030, "EdgeSteel")
    for x in (-.083,.083):
        for y,z in ((-.102,.042),(-.097,.128),(.062,.124),(.064,.035)):
            screw("IR40_FramePin",x,y,z)
    cylinder("IR40_DrumRelease", (.086,-.070,.145), .007, .012, "EdgeSteel", 'X')
    box("IR40_ReleaseLever", (.093,-.060,.143), (.008,.040,.010), "GunSteel", .001)
    rail("IR40_TopRail", -.100, 15, .177)
    box("IR40_RearSightBase", (0,-.085,.193), (.034,.025,.009), "GunSteel", .0006)
    for x in (-.013,.013):
        box("IR40_RearSightEar", (x,-.083,.211), (.005,.012,.027), "GunSteel", .0005)
    box("IR40_FrontSightBase", (0,.319,.128), (.035,.025,.009), "GunSteel", .0006)
    profile("IR40_FrontSightLeaf", [(.310,.132),(.312,.177),(.320,.187),(.328,.177),(.329,.132)], .026, "GunSteel", .0007)
    cylinder("IR40_FrontSightPost", (0,.320,.163), .002, .032, "EdgeSteel", 'Z', 12, .0002)
    anchors = {
        "WPN_Grip_R": ((.023,-.139,-.065), BODY),
        "WPN_Support_L": ((-.028,.190,.012), BODY),
        "WPN_Muzzle": ((0,.391,.096), BODY),
        "WPN_EjectionPort": ((.080,-.032,.092), BODY),
        "WPN_OpticSocket": ((0,-.030,.188), BODY),
        "WPN_StockContact": ((0,-.437,.082), BODY),
        "WPN_SightRear": ((0,-.083,.221), BODY),
        "WPN_SightFront": ((0,.320,.180), BODY),
    }
    moving = {"IR40_Drum": ((0,-.025,.092), BODY)}
    for i, chamber in enumerate(chambers):
        a = math.tau*i/5 + math.pi/2
        moving[chamber.name] = ((.043*math.cos(a),0,.043*math.sin(a)), drum)
    return root, anchors, moving, "five_shot_revolver_40mm"


def triangulate_and_validate():
    for obj in OBJECTS:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method='BEAUTY', ngon_method='EAR_CLIP')
        bmesh.ops.dissolve_degenerate(bm, dist=1e-8, edges=list(bm.edges))
        bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method='BEAUTY', ngon_method='EAR_CLIP')
        if any(f.calc_area() < 1e-13 for f in bm.faces):
            raise RuntimeError("Degenerate geometry: " + obj.name)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(obj.data)
        bm.free()


def export(family, root, anchors, moving, action):
    for name, (pos, parent) in anchors.items():
        empty(name, parent, pos)
    root["interface_version"] = "special-" + family + "-v1"
    root["scope"] = "isolated exterior art candidate; no gameplay wiring"
    triangulate_and_validate()
    bpy.context.view_layer.update()
    contract = {
        "interface_version": "special-" + family + "-v1",
        "unit": "metre",
        "axes": {"source": "+X right, +Y forward, +Z up", "runtime": "+X right, +Y up, -Z muzzle"},
        "root_transform": "identity / scale 1",
        "weapon_id": family,
        "source_scene": family + ".gltf",
        "anchors": {n:{"parent":p.name,"position":cv(v),"rotation_quaternion_xyzw":[0,0,0,1]} for n,(v,p) in anchors.items()},
        "moving_nodes": {n:{"parent":p.name,"position":cv(v),"rotation_quaternion_xyzw":[0,0,0,1]} for n,(v,p) in moving.items()},
        "capabilities": {
            "action": action, "casing_ejection": "manual_extraction_not_automatic",
            "optic_socket": True, "mechanical_sights": True,
            "detachable_magazine": "not_applicable", "stock_contact": True, "support_hand": True,
        },
        "attachment_slots": {"optic":{"anchor":"WPN_OpticSocket","default":"none","compatible":["none","sq01_frameless","sq02_thinframe"],"hide_mechanical_sights_when_optic_installed":True}},
        "effects": {"muzzle_anchor":"WPN_Muzzle","ejection_anchor":"WPN_EjectionPort","ejection_local_direction":[1,0,0]},
        "mesh_count": len(OBJECTS),
        "triangles": sum(len(o.data.polygons) for o in OBJECTS),
        "materials": sorted({o.data.materials[0].name for o in OBJECTS}),
        "first_person": {"status":"standalone_art_candidate_not_wired","fps_adaptation_required":True},
        "source_and_rights": {"generator":"tools/art/build_special_weapons.py","blender":"5.2.2","statement":"Original procedural exterior game art; no external textures, third-party meshes, trademarks or manufacturing internals."},
    }
    dest = OUT / family
    dest.mkdir(parents=True, exist_ok=True)
    (dest / "interface.json").write_text(json.dumps(contract, indent=2) + "\n", encoding="utf-8")
    bpy.ops.wm.save_as_mainfile(filepath=str(SRC / (family + ".generated.blend")))
    bpy.ops.object.select_all(action='SELECT')
    glb_path = dest / (family + ".glb")
    bpy.ops.export_scene.gltf(filepath=str(glb_path), export_format='GLB',
                            use_selection=True, export_yup=True, export_extras=True,
                            export_animations=False, export_image_format='AUTO')
    import sys
    sys.path.insert(0, str(ROOT / "tools/art"))
    from embed_gltf import write as embed_gltf
    embed_gltf(glb_path, dest / (family + ".gltf"))
    glb_path.unlink()
    print("SPECIAL_BUILD_DONE", family, contract["mesh_count"], contract["triangles"])


def main():
    SRC.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    export("m490", *m490())
    export("ir40", *ir40())


if __name__ == '__main__':
    main()
