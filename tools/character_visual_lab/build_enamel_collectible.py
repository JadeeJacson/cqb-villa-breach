"""Original decorative enamel seagull collectible and supporting pedestal.
Independent fictional gallery art. No functional equipment or game components.
"""
import argparse, hashlib, json, math, sys
from pathlib import Path
import bpy
from mathutils import Vector

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("--out",type=Path,required=True)
p.add_argument("--textures",type=Path,help="verified derived 512px material textures")
a=p.parse_args(sys.argv[sys.argv.index("--")+1:]);a.out.mkdir(parents=True,exist_ok=True)

def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def mat(name,color,metal,rough,texture_key=None):
    m=bpy.data.materials.new(name);m.use_nodes=True
    shader=m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value=(*color,1)
    shader.inputs["Metallic"].default_value=metal
    shader.inputs["Roughness"].default_value=rough
    if a.textures and texture_key:
        manifest=json.loads((a.textures/"texture-manifest.json").read_text())[texture_key]
        nodes=m.node_tree.nodes;links=m.node_tree.links
        for kind in ("albedo","normal"):
            path=a.textures/f"{texture_key}-{kind}.png"
            assert digest(path)==manifest[kind]["sha256"]
            image=bpy.data.images.load(str(path),check_existing=True)
            image.colorspace_settings.name="sRGB" if kind=="albedo" else "Non-Color"
            image.pack()
            tex=nodes.new("ShaderNodeTexImage");tex.image=image
            if kind=="albedo":links.new(tex.outputs["Color"],shader.inputs["Base Color"])
            else:
                normal=nodes.new("ShaderNodeNormalMap")
                normal.inputs["Strength"].default_value={"bronze":.30,"stone":.40,"felt":.50}[texture_key]
                links.new(tex.outputs["Color"],normal.inputs["Color"]);links.new(normal.outputs["Normal"],shader.inputs["Normal"])
    return m

def mesh(name,verts,faces,material):
    data=bpy.data.meshes.new(name);data.from_pydata(verts,[],faces);data.update()
    obj=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(obj);obj.data.materials.append(material)
    bpy.context.view_layer.objects.active=obj;obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT");bpy.ops.mesh.select_all(action="SELECT");bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode="OBJECT");obj.select_set(False)
    return obj

def bevel(obj,width,segments):
    if width<=0:return
    bpy.context.view_layer.objects.active=obj;obj.select_set(True)
    mod=obj.modifiers.new("Soft manufactured edges","BEVEL");mod.width=width;mod.segments=segments
    mod.limit_method="ANGLE";mod.angle_limit=.15;mod.affect="EDGES"
    bpy.ops.object.modifier_apply(modifier=mod.name);obj.select_set(False)

def plate(name,outline,front,depth,zcenter,material,width,segments):
    # outline defined in X/Z; positive Y is decorative face.
    n=len(outline)
    verts=[(x,y,z+zcenter) for y in (front-depth,front) for x,z in outline]
    faces=[tuple(reversed(range(n))),tuple(range(n,n*2))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    obj=mesh(name,verts,faces,material);bevel(obj,width,segments)
    return obj

def ring(name,outer,inner,front,depth,zcenter,material,width,segments):
    n=len(outer);assert len(inner)==n
    verts=[(x,y,z+zcenter) for y in (front-depth,front) for poly in (outer,inner) for x,z in poly]
    faces=[]
    for i in range(n):
        j=(i+1)%n
        faces.extend([(i,j,2*n+j,2*n+i),(i+n,3*n+i,3*n+j,j+n),(i+n,j+n,j,i),(2*n+i,2*n+j,3*n+j,3*n+i)])
    obj=mesh(name,verts,faces,material);bevel(obj,width,segments);return obj

def rounded_octagon(w,h,c):
    return [(-w/2+c,-h/2),(w/2-c,-h/2),(w/2,-h/2+c),(w/2,h/2-c),(w/2-c,h/2),(-w/2+c,h/2),(-w/2,h/2-c),(-w/2,-h/2+c)]
def box(name,center,size,material,width,segments):
    bpy.ops.mesh.primitive_cube_add(size=1,location=center);obj=bpy.context.object;obj.name=name
    obj.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    obj.data.materials.append(material);obj.select_set(False);bevel(obj,width,segments);return obj

def build(profile):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    segments=4 if profile=="high" else 1
    metal=mat("Satin bronze",(.52,.265,.075),.85,.30,"bronze")
    midnight=mat("Midnight ceramic",(.022,.045,.063),.05,.29)
    enamel=mat("Deep petrol enamel",(.025,.185,.195),.10,.24)
    ivory=mat("Ivory enamel",(.74,.76,.64),.08,.31)
    stone=mat("Graphite stone",(.055,.065,.079),.08,.75,"stone")
    felt=mat("Warm charcoal felt",(.035,.032,.026),0,.92,"felt")
    objs=[]
    # The medal's bottom overlaps the low support slot. Both are display sculpture,
    # no functional hook/actuator or interactive mechanics.
    center=.115
    objs.append(box("Display base",(0,0,.009),(.162,.095,.018),stone,.004,segments))
    objs.append(box("Felt display top",(0,0,.019),(.136,.075,.004),felt,.001,segments))
    objs.append(box("Lower support",(0,0,.035),(.084,.035,.032),stone,.003,segments))
    objs.append(plate("Ceramic medal body",rounded_octagon(.162,.162,.024),.010,.020,center,midnight,.0025,segments))
    objs.append(ring("Front bronze surround",rounded_octagon(.157,.157,.024),rounded_octagon(.140,.140,.020),.014,.006,center,metal,.0012,segments))
    objs.append(plate("Enamel field",rounded_octagon(.138,.138,.020),.013,.006,center,enamel,.0012,segments))
    # Original abstract seagull: two asymmetrical sweeping wings inlaid in ivory,
    # plus a deliberately spare bronze wave, not a scope/crosshair.
    wing=[(-.052,.019),(-.034,.030),(-.016,.025),(.003,.013),(.021,.023),(.051,.032),(.036,.016),(.018,.006),(.001,-.003),(-.020,.010),(-.037,.015)]
    objs.append(plate("Ivory seagull inlay",wing,.0151,.003,center,ivory,.00065,segments))
    wave=[(-.047,-.025),(-.027,-.031),(-.008,-.030),(.012,-.022),(.031,-.020),(.047,-.026),(.032,-.031),(.012,-.030),(-.008,-.037),(-.029,-.037)]
    objs.append(plate("Bronze wave inlay",wave,.015,.0025,center,metal,.0005,segments))
    # Back remains finished, with a raised inset and decorative three bars.
    objs.append(plate("Back inset",rounded_octagon(.137,.137,.021),-.009,.003,center,stone,.0008,segments))
    objs.append(ring("Back accent",rounded_octagon(.150,.150,.023),rounded_octagon(.142,.142,.021),-.009,.004,center,metal,.0008,segments))
    for i,w in enumerate((.072,.055,.034)):
        objs.append(box(f"Back ornamental stripe {i}",(.0,-.013,.138-i*.014),(w,.0018,.0038),enamel,.00055,segments))
    # Merge by material to bound draw batches without altering any coordinates.
    groups={}
    for obj in objs:groups.setdefault(obj.data.materials[0].name,[]).append(obj)
    result=[]
    for name,items in sorted(groups.items()):
        bpy.ops.object.select_all(action="DESELECT")
        for obj in items:obj.select_set(True)
        bpy.context.view_layer.objects.active=items[0]
        if len(items)>1:bpy.ops.object.join()
        obj=bpy.context.object;obj.name=name;result.append(obj)
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        obj.select_set(False)
        if a.textures:
            # Fixed world projection after merging by material, independent of
            # bevel quality. Local metre-to-tile mapping, no UV stretching
            # across the curved rim's different major faces.
            uv=obj.data.uv_layers.new(name="UVMap")
            repeat_m={"Satin bronze":.12,"Graphite stone":.08,"Warm charcoal felt":.075}.get(name,.12)
            for poly in obj.data.polygons:
                direction=poly.normal
                axis=max(range(3),key=lambda i:abs(direction[i]))
                axes=[i for i in range(3) if i!=axis]
                for loop_index in poly.loop_indices:
                    position=obj.data.vertices[obj.data.loops[loop_index].vertex_index].co
                    u=position[axes[0]]/repeat_m
                    v=position[axes[1]]/repeat_m
                    if direction[axis]<0:u=-u
                    uv.data[loop_index].uv=(u,v)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in result:obj.select_set(True)
    dest=a.out/f"enamel-seagull-{profile}.glb"
    bpy.ops.export_scene.gltf(filepath=str(dest),export_format="GLB",use_selection=True,export_yup=True,export_animations=False,export_cameras=False,export_lights=False,export_image_format="AUTO")
    tris=0;vertices=0;bounds=[]
    for obj in result:
        obj.data.calc_loop_triangles();tris+=len(obj.data.loop_triangles);vertices+=len(obj.data.vertices)
        bounds.extend([obj.matrix_world@v.co for v in obj.data.vertices])
    return {"sha256":digest(dest),"bytes":dest.stat().st_size,"triangles_blender":tris,"vertices_blender":vertices,"material_groups":len(result),"bounds_blender_m":[[float(min(v[i] for v in bounds)) for i in range(3)],[float(max(v[i] for v in bounds)) for i in range(3)]],"bevel_segments":segments}

report={profile:build(profile) for profile in ("high","low")}
(a.out/"manifest.json").write_text(json.dumps(report,indent=2)+"\n")
print("COLLECTIBLE_ART_BUILT",json.dumps(report))
