"""Blender reference for actual original arm fabric. Not the Godot shader/render itself."""
import bpy,sys,json,math
from mathutils import Vector
from pathlib import Path
args=sys.argv[sys.argv.index("--")+1:]
source=Path(args[0]).resolve();material_dir=Path(args[1]).resolve()
profile=args[2];target=Path(args[3]).resolve()
data=json.loads((material_dir/"palette.json").read_text())
def linear(x):return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
scene=bpy.context.scene
for o in scene.objects:
    if o.type=="ARMATURE":
        o.animation_data_clear()
        for bone in o.pose.bones:bone.matrix_basis.identity()
    if o.type=="MESH" and not o.data.materials:o.hide_render=True
bpy.context.view_layer.update()
sleeve=bpy.data.objects.get("FPS_Sleeves")
if sleeve:
    color=data["old_shader_default_srgb"] if profile=="original" else data["matched_input_srgb"]
    material=bpy.data.materials.new("reference_material");material.use_nodes=True
    nodes=material.node_tree.nodes;links=material.node_tree.links;nodes.clear()
    def connect(v,socket):
        if isinstance(v,(int,float,tuple)):socket.default_value=v
        else:links.new(v,socket)
    def op(mode,a,b=None):
        n=nodes.new("ShaderNodeMath");n.operation=mode;connect(a,n.inputs[0])
        if b is not None:connect(b,n.inputs[1])
        return n.outputs[0]
    def split(v):
        n=nodes.new("ShaderNodeSeparateColor");connect(v,n.inputs[0]);return n.outputs
    def combine(values):
        n=nodes.new("ShaderNodeCombineColor")
        for i,val in enumerate(values):connect(val,n.inputs[i])
        return n.outputs[0]
    uv=nodes.new("ShaderNodeTexCoord").outputs["UV"]
    uvscale=nodes.new("ShaderNodeVectorMath");uvscale.operation="MULTIPLY";connect(uv,uvscale.inputs[0]);uvscale.inputs[1].default_value=(10,2,1)
    detail=nodes.new("ShaderNodeTexImage");detail.image=bpy.data.images.load(str(material_dir/"fabric_detail.png"));detail.image.colorspace_settings.name="Non-Color";links.new(uvscale.outputs["Vector"],detail.inputs["Vector"])
    normal=nodes.new("ShaderNodeTexImage");normal.image=bpy.data.images.load(str(material_dir/"fabric_normal.png"));normal.image.colorspace_settings.name="Non-Color";links.new(uvscale.outputs["Vector"],normal.inputs["Vector"])
    f=split(detail.outputs["Color"])
    vc=nodes.new("ShaderNodeVertexColor");vc.layer_name="Color";cuff=split(vc.outputs["Color"])[0]
    factor=op("MULTIPLY",op("ADD",.8,op("MULTIPLY",.4,f[0])),op("ADD",.94,op("MULTIPLY",.12,f[2])))
    cuff_factor=op("SUBTRACT",1.0,op("MULTIPLY",.38,cuff))
    outcolor=combine([op("MULTIPLY",linear(c),op("MULTIPLY",factor,cuff_factor)) for c in color])
    rough=op("MINIMUM",.99,op("MAXIMUM",.85,f[1]))
    nmap=nodes.new("ShaderNodeNormalMap");nmap.inputs["Strength"].default_value=.55;links.new(normal.outputs["Color"],nmap.inputs["Color"])
    bsdf=nodes.new("ShaderNodeBsdfPrincipled");links.new(outcolor,bsdf.inputs["Base Color"]);links.new(rough,bsdf.inputs["Roughness"]);links.new(nmap.outputs["Normal"],bsdf.inputs["Normal"]);bsdf.inputs["Metallic"].default_value=0;bsdf.inputs["Specular IOR Level"].default_value=.25
    output=nodes.new("ShaderNodeOutputMaterial");links.new(bsdf.outputs["BSDF"],output.inputs["Surface"])
    sleeve.data.materials.clear();sleeve.data.materials.append(material)
    # Exclude gloves because the original asset uses a separate runtime glove shader.
    gloves=bpy.data.objects.get("FPS_Gloves")
    if gloves: gloves.hide_render=True
    center=Vector((-.30,.11,1.27));loc=(-1.2,-1.65,1.64);ortho=.76
else:
    # Individual original third-person shirt module, unchanged material.
    center=Vector((-.28,.07,1.25));loc=(-1.2,-1.65,1.64);ortho=.78
def aim(obj,p):obj.rotation_euler=(Vector(p)-obj.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add(location=loc);cam=bpy.context.object;aim(cam,center);cam.data.type="ORTHO";cam.data.ortho_scale=ortho;scene.camera=cam
def light(location,energy,size,color):
    bpy.ops.object.light_add(type="AREA",location=location);o=bpy.context.object;o.data.energy=energy;o.data.shape="DISK";o.data.size=size;o.data.color=color;aim(o,center)
light((-1.2,-1.5,2.3),250,1.1,(1,.93,.82));light((1.1,-1.0,1.75),90,.8,(.76,.86,1));light((0,.7,2.2),100,.7,(1,1,1))
scene.world=bpy.data.worlds.new("Studio");scene.world.use_nodes=True;scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.17,.17,.17,1);scene.world.node_tree.nodes["Background"].inputs[1].default_value=.45
scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=48;scene.cycles.use_denoising=False
scene.render.resolution_x=800;scene.render.resolution_y=700;scene.render.resolution_percentage=100;scene.view_settings.view_transform="AgX";scene.render.image_settings.file_format="PNG";scene.render.filepath=str(target)
bpy.ops.render.render(write_still=True)
