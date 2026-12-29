"""Original independent upholstered seating specimen. No collision, placement or gameplay code."""
import argparse
import hashlib
import json
import sys
from pathlib import Path
import bpy
from mathutils import Vector

EXPECTED={
"fabric_albedo.webp":"fe3ee2fbf3814f252b236ba07cee0ceee6b1b4816c7357015acf8a33928aebcd",
"fabric_normal.webp":"17b4a0e7b25d2d84c8f4f961e8b18955e0e74dfe0c9579b9b37e05ad17ce3d61",
"fabric_orm.webp":"56f6816630323233120e90af4534656038f9dc702904d3024a5352ef9f5ba526",
"wood_albedo.webp":"12c0ebe52273c318e304973f1c1db62275e6b894e290563867eaf62e4286e765",
"wood_normal.webp":"86bd29d5e696c06eaa45dbe25a79b2cb1d64f045af2390416438b33f89b7531b",
"wood_orm.webp":"7baf2c6dbc6188e7e4be7dce55208e6d209d902954ffd51d4b9ba2dbe20ad0cf",
"steel_albedo.webp":"f97baeea89dbdef204fa37e4f6869be159d5c61950011b414e67f071116a69db",
"steel_normal.webp":"f7595201bcee1d337004d0b0c9a36f23c1d66673652dfe46d8094aa98f92649b",
"steel_orm.webp":"4055184a8e937f78563eb5221de37eb1731f301cb003bdebe4e311594c75045d",
}
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("--textures",type=Path,required=True)
parser.add_argument("--output",type=Path,required=True)
parser.add_argument("--palette",choices=("neutral","sage"),default="sage")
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

import math
import struct

def rounded_outline(hx,hy,r,samples):
    points=[]
    for corner,(cx,cy) in enumerate(((hx-r,hy-r),(-hx+r,hy-r),(-hx+r,-hy+r),(hx-r,-hy+r))):
        for i in range(samples+1):
            theta=(corner+i/samples)*math.pi/2
            points.append((cx+r*math.cos(theta),cy+r*math.sin(theta),math.cos(theta),math.sin(theta)))
    return points

def make_mesh(name,vertices,faces,material,uv_function):
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(vertices,[],faces);mesh.update()
    ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
    mesh.materials.append(material)
    uv=mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        face.use_smooth=True
        for li in face.loop_indices:
            vi=mesh.loops[li].vertex_index
            uv.data[li].uv=uv_function(face,vi)
    return ob

def cushion(name,x,high,material):
    # Fixed cross-section: soft crown rolls into the seam, then into the underside.
    profiles=[(.257,.265,.055,.374),(.279,.287,.067,.391),(.287,.295,.071,.421),
              (.287,.295,.071,.448),(.280,.288,.068,.474),(.264,.272,.058,.491),
              (.238,.246,.048,.499)]
    selected=profiles if high else [profiles[i] for i in (0,2,3,5,6)]
    samples=10 if high else 3
    verts=[]
    for hx,hy,r,z in selected:
        verts.extend((x+px,py,z) for px,py,_,_ in rounded_outline(hx,hy,r,samples))
    n=4*(samples+1);faces=[]
    for ring in range(len(selected)-1):
        for i in range(n):
            j=(i+1)%n
            faces.append((ring*n+i,ring*n+j,(ring+1)*n+j,(ring+1)*n+i))
    # The actual upper crown and underside stay closed, with a slightly raised centre.
    bottom=len(verts);verts.append((x,0,.373))
    top=len(verts);verts.append((x,0,.505))
    for i in range(n):
        j=(i+1)%n;faces.append((bottom,j,i));faces.append((top,(len(selected)-1)*n+i,(len(selected)-1)*n+j))
    def uv(face,vi):
        px,py,pz=verts[vi]
        if face.normal.z>.35 or face.normal.z<-.35:return ((px-x)/.30,py/.30)
        # side panels share a consistent longitudinal fabric scale; projection switches at corners.
        if abs(face.normal.x)>abs(face.normal.y):return (py/.30,pz/.30)
        return ((px-x)/.30,pz/.30)
    return make_mesh(name,verts,faces,material,uv)

def piping(name,x,high,material):
    # Continuous narrow welt seam; no decorative floating bars or text.
    outline=rounded_outline(.287,.295,.071,10 if high else 3)
    n=len(outline);radial=10 if high else 4;radius=.003
    verts=[]
    for px,py,nx,ny in outline:
        for k in range(radial):
            theta=2*math.pi*k/radial
            verts.append((x+px+radius*math.cos(theta)*nx,py+radius*math.cos(theta)*ny,.448+radius*math.sin(theta)))
    faces=[]
    for i in range(n):
        for k in range(radial):
            j=(i+1)%n;l=(k+1)%radial
            faces.append((i*radial+k,j*radial+k,j*radial+l,i*radial+l))
    return make_mesh(name,verts,faces,material,lambda f,v:(v//radial/n,v%radial/radial))

def apply_palette(outfile):
    if args.palette=="neutral":
        return
    original=outfile.read_bytes()
    magic,version,total,json_size,json_type=struct.unpack_from("<4sIIII",original)
    if magic!=b"glTF" or version!=2 or total!=len(original):
        raise ValueError("Unexpected GLB container")
    model=json.loads(original[20:20+json_size]); remainder=original[20+json_size:]
    materials=[m for m in model["materials"] if m["name"]=="CC0 Fabric082A woven upholstery"]
    if len(materials)!=1:
        raise ValueError("Expected exactly one fabric material")
    material=materials[0]["pbrMetallicRoughness"]
    if "baseColorTexture" not in material or material.get("baseColorFactor",[1,1,1,1])!=[1,1,1,1]:
        raise ValueError("Expected original fabric map with no existing color multiplier")
    # Deliberate textile colorway; source image, normal and ORM bytes are not edited.
    material["baseColorFactor"]=[0.42,0.55,0.48,1.0]
    payload=json.dumps(model,ensure_ascii=True,separators=(",",":")).encode("utf-8")
    payload+=b" "*((-len(payload))%4)
    outfile.write_bytes(struct.pack("<4sIII",magic,version,20+len(payload)+len(remainder),len(payload))+struct.pack("<I",json_type)+payload+remainder)

def build(quality):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    high=quality=="high";segments=3 if high else 1
    fabric=pbr("CC0 Fabric082A woven upholstery","fabric",.7)
    wood=pbr("CC0 Wood062 warm veneer","wood",.5)
    steel=pbr("CC0 Metal010 feet and end details","steel",.35)
    seam=plain("Graphite woven welt",(.135,.140,.145),.86)
    powder=plain("Powder-coated neutral frame",(.045,.052,.058),.7,.15)
    groups={"Fabric cushions":[],"Wood veneered rail":[],"Metal details":[],"Welt seams":[],"Powder-coated frame":[]}
    def add(group,name,pos,size,radius,mat,period=1):
        groups[group].append(box(name,pos,size,radius,segments,mat,False,period))
    # Low clean platform, slightly recessed under the three separate upholstery pads.
    add("Wood veneered rail","Long warm veneer wrap",(0,0,.343),(1.80,.594,.076),.014,wood,.95)
    add("Powder-coated frame","Recessed lower support",(0,0,.294),(1.63,.48,.038),.008,powder)
    # Four understated legs, with discrete steel collars and end feet.
    for x in (-.69,.69):
        for y in (-.212,.212):
            add("Powder-coated frame","Slim matte leg",(x,y,.145),(.061,.061,.275),.010,powder)
            add("Metal details","Brushed steel floor-end ferrule",(x,y,.018),(.067,.067,.036),.005,steel,.6)
    for i,x in enumerate((-.598,0,.598)):
        groups["Fabric cushions"].append(cushion(f"Upholstered pad {i+1}",x,high,fabric))
        groups["Welt seams"].append(piping(f"Continuous welt {i+1}",x,high,seam))
    models=[group_objects(name,objects) for name,objects in groups.items()]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in models:ob.select_set(True)
    bpy.context.view_layer.objects.active=models[0]
    outfile=args.output/f"upholstered-bench-{quality}.glb"
    if outfile.exists():raise FileExistsError(outfile)
    bpy.ops.export_scene.gltf(filepath=str(outfile.resolve()),export_format="GLB",use_selection=True,export_animations=False,export_tangents=True,export_image_format="AUTO")
    apply_palette(outfile)
    pts=[];triangles=0
    for ob in models:
        ob.data.calc_loop_triangles();triangles+=len(ob.data.loop_triangles)
        pts.extend(ob.matrix_world@v.co for v in ob.data.vertices)
    return {"quality":quality,"sha256":hashlib.sha256(outfile.read_bytes()).hexdigest(),"bytes":outfile.stat().st_size,"triangles":triangles,"material_meshes":len(models),"bounds_metres":[[min(v[i] for v in pts) for i in range(3)],[max(v[i] for v in pts) for i in range(3)]],"cushions":3,"continuous_welts":3}
results=[build(mode) for mode in ("high","low")]
(args.output/"bench-report.json").write_text(json.dumps({"scope":"Independent decorative upholstered seating; no collision, placement, or gameplay","palette":args.palette,"source_textures":EXPECTED,"results":results},indent=2)+"\n")
print(json.dumps(results,indent=2))
