"""Original decorative architectural finish specimens. No collision, placement or gameplay code."""
import argparse
import hashlib
import json
import sys
from pathlib import Path
import bpy
from mathutils import Vector

EXPECTED={
"plaster_albedo.webp":"1c7e32d74e1fdde06de278d4b8107d17111ebd6dfd13876ddc4578d9f1151db5",
"plaster_normal.webp":"128518d34356467d4c6c788551f7a9da51962e817a8ce33b1c4049839dbe3361",
"plaster_orm.webp":"ef8d29ed736cb29a5db57e91e92a93cc5ce4922ca0a703ac83b6e9d6b39a3600",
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

def build(specimen,quality):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    segments=3 if quality=="high" else 1
    plaster=pbr("CC0 Plaster001 matte finish","plaster",.45)
    wood=pbr("CC0 Wood062 vertical veneer","wood",.5)
    steel=pbr("CC0 Metal010 brushed reveal","steel",.35)
    stone=pbr("CC0 Tiles078 ceramic facing","tile",.35)
    recess=plain("Warm charcoal joint",(.034,.031,.026),.83)
    diffuser=plain("Frosted neutral decorative insert",(.71,.72,.69),.64)
    groups={}
    def add(group,name,pos,size,radius,mat,grain=False,period=1.0):
        groups.setdefault(group,[]).append(box(name,pos,size,radius,segments,mat,grain,period))
    if specimen=="column":
        # Nonstructural decorative surface specimen; all sides are finished.
        add("Joint core","Recessed joint backing",(0,0,1.20),(.59,.59,2.36),.008,recess)
        add("Ceramic","Ceramic lower plinth",(0,0,.118),(.664,.664,.236),.012,stone,False,.82)
        add("Metal","Lower reveal collar",(0,0,.247),(.641,.641,.022),.003,steel,False,.7)
        add("Ceramic","Ceramic top cap",(0,0,2.377),(.645,.645,.046),.008,stone,False,.82)
        add("Metal","Upper reveal collar",(0,0,2.341),(.632,.632,.014),.0025,steel,False,.7)
        # Four panel faces: wood strips terminate into a ceramic plinth.
        for side in (-1,1):
            for axis in (0,1):
                def loc(cross,out,z):
                    return ((cross,side*out,z) if axis==1 else (side*out,cross,z))
                def dim(w,depth,height):
                    return ((w,depth,height) if axis==1 else (depth,w,height))
                add("Plaster",f"Face {axis} {side}",loc(0,.299,1.294),dim(.345,.030,2.067),.004,plaster,False,.70)
                for offset in (-.244,.244):
                    add("Veneer",f"Edge veneer {axis} {side} {offset}",loc(offset,.302,1.294),dim(.134,.035,2.067),.006,wood,True,.90)
                for offset in (-.178,.178):
                    add("Metal",f"Thin inset seam {axis} {side} {offset}",loc(offset,.320,1.294),dim(.007,.010,2.067),.0015,steel,False,.70)
    elif specimen=="ceiling":
        # Self-contained decorative ceiling finish sample, underside faces down.
        add("Joint core","Backer",(0,0,.075),(1.8,1.2,.09),.012,recess)
        for x in (-.895,.895):
            add("Metal","Perimeter side", (x,0,.016),(.026,1.2,.052),.004,steel,False,.8)
        for y in (-.585,.585):
            add("Metal","Perimeter end",(0,y,.016),(1.764,.026,.052),.004,steel,False,.8)
        # Interrupted reveals around six flush panels. No illumination emitted.
        for x in (-.59,0,.59):
            for y in (-.29,.29):
                if x==0 and y<0:
                    add("Diffuser","Frosted insert",(x,y,-.009),(.562,.548,.032),.012,diffuser)
                    # A thin flush border, not an exposed hanging bar.
                    for dx in (-.277,.277):
                        add("Metal","Inset vertical frame",(x+dx,y,-.029),(.014,.562,.009),.0016,steel,False,.7)
                    for dy in (-.277,.277):
                        add("Metal","Inset horizontal frame",(x,y+dy,-.029),(.544,.014,.009),.0016,steel,False,.7)
                elif x==.59:
                    add("Veneer","Veneer accent cassette",(x,y,-.009),(.562,.548,.036),.006,wood,False,.80)
                else:
                    add("Plaster","Plaster cassette",(x,y,-.009),(.562,.548,.036),.005,plaster,False,.65)
    else:raise ValueError(specimen)
    models=[group_objects(name,objects) for name,objects in groups.items()]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in models:ob.select_set(True)
    bpy.context.view_layer.objects.active=models[0]
    outfile=args.output/f"{specimen}-{quality}.glb"
    if outfile.exists():raise FileExistsError(outfile)
    bpy.ops.export_scene.gltf(filepath=str(outfile.resolve()),export_format="GLB",use_selection=True,export_animations=False,export_tangents=True,export_image_format="AUTO")
    pts=[];triangles=0
    for ob in models:
        ob.data.calc_loop_triangles();triangles+=len(ob.data.loop_triangles)
        pts.extend(ob.matrix_world@v.co for v in ob.data.vertices)
    return {"specimen":specimen,"quality":quality,"sha256":hashlib.sha256(outfile.read_bytes()).hexdigest(),"bytes":outfile.stat().st_size,"triangles":triangles,"material_meshes":len(models),"bounds_metres":[[min(v[i] for v in pts) for i in range(3)],[max(v[i] for v in pts) for i in range(3)]]}
results=[build(specimen,mode) for specimen in ("column","ceiling") for mode in ("high","low")]
(args.output/"finishes-report.json").write_text(json.dumps({"scope":"Independent decorative material specimens; no collision, lighting or gameplay","source_textures":EXPECTED,"results":results},indent=2)+"\n")
print(json.dumps(results,indent=2))
