"""Original decorative retail-counter art. No collision, placement or gameplay code."""
import argparse
import hashlib
import json
import sys
from pathlib import Path
import bpy
from mathutils import Vector

EXPECTED={
"wood_albedo.webp":"12c0ebe52273c318e304973f1c1db62275e6b894e290563867eaf62e4286e765",
"wood_normal.webp":"86bd29d5e696c06eaa45dbe25a79b2cb1d64f045af2390416438b33f89b7531b",
"wood_orm.webp":"7baf2c6dbc6188e7e4be7dce55208e6d209d902954ffd51d4b9ba2dbe20ad0cf",
"steel_albedo.webp":"f97baeea89dbdef204fa37e4f6869be159d5c61950011b414e67f071116a69db",
"steel_normal.webp":"f7595201bcee1d337004d0b0c9a36f23c1d66673652dfe46d8094aa98f92649b",
"steel_orm.webp":"4055184a8e937f78563eb5221de37eb1731f301cb003bdebe4e311594c75045d",
"tile_albedo.webp":"987910fbfa61222e5635f3465033e140334f97ebd94eb2a63d39bf8920378909",
"tile_normal.webp":"cfd597bde8c99a9a858d257a134230675c91e65b5c236d879c336ad8a33b3b05",
"tile_orm.webp":"70406bda3ad4d6e7125432cb71ec2e933645b1fc087ed54c3876d79679ca2a75",
}
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--textures",type=Path,required=True)
parser.add_argument("--output",type=Path,required=True)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
for name,sha in EXPECTED.items():
 if hashlib.sha256((args.textures/name).read_bytes()).hexdigest()!=sha:raise ValueError("Unexpected source material: "+name)
args.output.mkdir(parents=True,exist_ok=True)

def pbr(name,texture_kind,normal_strength):
    material=bpy.data.materials.new(name);material.use_nodes=True
    tree=material.node_tree;nodes=tree.nodes;links=tree.links;bsdf=nodes.get("Principled BSDF")
    def image(channel,linear=False):
        texture=nodes.new("ShaderNodeTexImage")
        texture.image=bpy.data.images.load(str((args.textures/f"{texture_kind}_{channel}.webp").resolve()),check_existing=True)
        if linear:texture.image.colorspace_settings.name="Non-Color"
        texture.label=channel
        return texture
    albedo=image("albedo");normal=image("normal",True);orm=image("orm",True)
    links.new(albedo.outputs["Color"],bsdf.inputs["Base Color"])
    separate=nodes.new("ShaderNodeSeparateColor");separate.mode="RGB"
    links.new(orm.outputs["Color"],separate.inputs["Color"])
    links.new(separate.outputs["Green"],bsdf.inputs["Roughness"])
    links.new(separate.outputs["Blue"],bsdf.inputs["Metallic"])
    normal_map=nodes.new("ShaderNodeNormalMap");normal_map.inputs["Strength"].default_value=normal_strength
    links.new(normal.outputs["Color"],normal_map.inputs["Color"]);links.new(normal_map.outputs["Normal"],bsdf.inputs["Normal"])
    return material
def plain(name,color,roughness,metal=0):
    mat=bpy.data.materials.new(name);mat.use_nodes=True
    bsdf=mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value=(*color,1)
    bsdf.inputs["Roughness"].default_value=roughness
    bsdf.inputs["Metallic"].default_value=metal
    return mat

def box(name,location,size,bevel,segments,material,woodgrain=False,period=1.0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=location)
    ob=bpy.context.object;ob.name=name
    ob.scale=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    bevel_modifier=ob.modifiers.new("Rounded manufactured edges","BEVEL")
    bevel_modifier.width=bevel;bevel_modifier.segments=segments;bevel_modifier.limit_method="ANGLE"
    bpy.ops.object.modifier_apply(modifier=bevel_modifier.name)
    mesh=ob.data
    uv=mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        face.use_smooth=True
        axis=max(range(3),key=lambda a:abs(face.normal[a]))
        for li in face.loop_indices:
            v=ob.matrix_world@mesh.vertices[mesh.loops[li].vertex_index].co
            if axis==0:
                u,w=(v.z,v.y) if woodgrain else (v.y,v.z)
            elif axis==1:
                u,w=(v.z,v.x) if woodgrain else (v.x,v.z)
            else:
                u,w=v.x,v.y
            uv.data[li].uv=(u/period,w/period)
    weighted=ob.modifiers.new("Weighted face normals","WEIGHTED_NORMAL")
    weighted.keep_sharp=True
    bpy.ops.object.modifier_apply(modifier=weighted.name)
    mesh.materials.append(material)
    return ob

def group_objects(name,objects):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:ob.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    bpy.ops.object.join()
    joined=bpy.context.object;joined.name=name
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return joined

def build(quality):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    high=quality=="high"
    segments=3 if high else 1
    wood=pbr("CC0 Wood062 vertical veneer","wood",.6)
    stone=pbr("CC0 Tiles078 stone slab","tile",.35)
    steel=pbr("CC0 Metal010 brushed trim","steel",.4)
    matte=plain("Recessed matte base",(.036,.045,.050),.8)
    groups={"Wood veneer":[],"Stone shelf":[],"Brushed metal":[],"Matte recess":[]}
    def add(group,name,pos,size,radius,mat,grain=False,period=1.0):
        groups[group].append(box(name,pos,size,radius,segments,mat,grain,period))
    add("Wood veneer","Main wood carcass",(0,0,.51),(1.72,.60,.72),.014,wood,True,.9)
    add("Matte recess","Recessed plinth",(0,0,.085),(1.56,.47,.15),.012,matte)
    add("Brushed metal","Shadow-line brushed kick",(0,-.25,.145),(1.64,.024,.032),.004,steel,False,.75)
    # Actual manufactured front slats: same outer silhouette and count at both LODs.
    for i in range(19):
        x=(i-9)*.087
        add("Wood veneer",f"Vertical fascia {i+1:02}",(x,-.316,.525),(.077,.036,.65),.006,wood,True,.9)
    add("Wood veneer","Left end cap",(-.87,0,.51),(.052,.64,.72),.008,wood,True,.9)
    add("Wood veneer","Right end cap",(.87,0,.51),(.052,.64,.72),.008,wood,True,.9)
    add("Matte recess","Recessed rear panel",(0,.303,.47),(1.50,.018,.57),.003,matte)
    add("Brushed metal","Rear horizontal reveal",(0,.318,.64),(1.50,.016,.016),.003,steel,False,.75)
    add("Stone shelf","Beveled stone countertop",(0,0,.92),(1.88,.72,.064),.013,stone,False,1.0)
    add("Brushed metal","Thin countertop underside",(0,0,.882),(1.80,.65,.014),.004,steel,False,.75)
    models=[group_objects(name,objects) for name,objects in groups.items()]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in models:ob.select_set(True)
    bpy.context.view_layer.objects.active=models[0]
    outfile=args.output/f"retail-counter-{quality}.glb"
    if outfile.exists():raise FileExistsError(outfile)
    bpy.ops.export_scene.gltf(filepath=str(outfile.resolve()),export_format="GLB",use_selection=True,export_animations=False,export_tangents=True,export_image_format="AUTO")
    vertices=0; triangles=0; pts=[]
    for ob in models:
        ob.data.calc_loop_triangles()
        triangles+=len(ob.data.loop_triangles);vertices+=len(ob.data.vertices)
        pts.extend(ob.matrix_world@v.co for v in ob.data.vertices)
    lower=[min(v[i] for v in pts) for i in range(3)];upper=[max(v[i] for v in pts) for i in range(3)]
    return {"quality":quality,"sha256":hashlib.sha256(outfile.read_bytes()).hexdigest(),"bytes":outfile.stat().st_size,"blender_vertices":vertices,"triangles":triangles,"material_meshes":len(models),"bounds_metres":[lower,upper],"vertical_slats":19}
results={mode:build(mode) for mode in ("high","low")}
(args.output/"counter-report.json").write_text(json.dumps({"scope":"Original independent decorative art prop, no collision or gameplay","source_textures":EXPECTED,"results":results},indent=2)+"\n")
print(json.dumps(results,indent=2))
