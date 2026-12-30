"""Original non-functional decorative art piece; run with Blender in background."""
import bpy
import json
import math
from pathlib import Path
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[2]
OUTPUT=ROOT/"artifacts/character_cosmetic_prop_lab"
if OUTPUT.exists():
    raise SystemExit("Output already exists; move it aside before regenerating.")
OUTPUT.mkdir(parents=True)
(OUTPUT/".gdignore").touch()

def material(name,color,metallic,roughness):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=(*color,1)
    p.inputs["Metallic"].default_value=metallic
    p.inputs["Roughness"].default_value=roughness
    return m

def build(detail):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ceramic=material("Midnight enamel",(.025,.06,.082),.32,.29)
    metal=material("Satin titanium",(.34,.41,.46),.88,.27)
    ridge=material("Warm alloy inlay",(.58,.30,.09),.8,.31)
    soft=material("Graphite ceramic",(.045,.055,.065),.08,.61)
    teal=material("Sea glass inlay",(.025,.33,.32),.35,.24)
    pieces=[]
    def bevel_box(name,loc,size,radius,mat):
        bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
        obj=bpy.context.object;obj.name=name;obj.dimensions=size
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        mod=obj.modifiers.new("Rounded silhouette","BEVEL");mod.width=radius;mod.segments=detail
        mod.limit_method="ANGLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        for p in obj.data.polygons:p.use_smooth=True
        mod=obj.modifiers.new("Weighted shading","WEIGHTED_NORMAL");mod.keep_sharp=True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.data.materials.append(mat);pieces.append(obj)
        return obj
    # A symmetrical, deliberately non-functional enamel sculpture.
    bevel_box("Central enamel body",(0,0,0),(.54,.30,.20),.065,ceramic)
    bevel_box("Front relief", (0,-.152,0),(.42,.035,.142),.025,metal)
    bevel_box("Rear relief", (0,.152,0),(.42,.035,.142),.025,metal)
    for side in [-1,1]:
        bevel_box("Ceramic end", (side*.224,0,0),(.14,.31,.21),.046,soft)
        bevel_box("Inlay band", (side*.17,0,0),(.034,.317,.217),.012,ridge)
        for y in [-.178,.178]:
            bevel_box("Jewel inlay",(side*.063,y,0),(.092,.018,.088),.016,teal)
    bevel_box("Central emblem", (0,-.184,0),(.028,.015,.116),.008,ridge)
    bevel_box("Rear emblem",(0,.184,0),(.028,.015,.116),.008,ridge)
    for o in pieces:o.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0]
    bpy.ops.object.join()
    obj=bpy.context.object;obj.name="Original enamel sculpture"
    obj.data.calc_loop_triangles()
    count=len(obj.data.loop_triangles)
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT/("high.glb" if detail>1 else "low.glb")),export_format="GLB",use_selection=True)
    return count,obj

high,_=build(4)
low,_=build(1)
(OUTPUT/"manifest.json").write_text(json.dumps({"high_triangles":high,"low_triangles":low,"original":True,"materials":5},indent=2)+"\n")
print("COSMETIC_PROP_MESH",high,low)
# render the actual exported high mesh, not a second mock-up
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(OUTPUT/"high.glb"))
floor=material("Studio slate",(.06,.09,.12),.1,.72)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.11));bpy.context.object.data.materials.append(floor)
def light(pos,power,col,size):
    bpy.ops.object.light_add(type="AREA",location=pos);o=bpy.context.object
    o.data.energy=power;o.data.color=col;o.data.shape="DISK";o.data.size=size
    o.rotation_euler=(-o.location).to_track_quat("-Z","Y").to_euler()
light((.1,-1.1,1.2),100,(1,.86,.7),1.1)
light((-1,.3,.8),50,(.7,.85,1),.9)
light((.8,.7,.65),70,(.65,.86,1),.5)
bpy.ops.object.camera_add(location=(.85,-1.3,.85))
cam=bpy.context.object;cam.rotation_euler=(-cam.location).to_track_quat("-Z","Y").to_euler()
cam.data.type="ORTHO";cam.data.ortho_scale=.95
scene=bpy.context.scene;scene.camera=cam;scene.world=bpy.data.worlds.new("Studio");scene.world.color=(.08,.1,.14)
scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.use_denoising=False
scene.render.resolution_x=700;scene.render.resolution_y=480;scene.render.resolution_percentage=100
scene.render.filepath=str(OUTPUT/"preview.png");bpy.ops.render.render(write_still=True)
