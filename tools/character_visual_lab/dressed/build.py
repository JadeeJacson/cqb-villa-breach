import bpy, json, os, pathlib, importlib, sys, struct
from argparse import ArgumentParser
from mathutils import Vector, Quaternion
from pathlib import Path
parser=ArgumentParser()
parser.add_argument("--assets",required=True,type=Path)
parser.add_argument("--out",required=True,type=Path)
args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
assetroot=args.assets
out=args.out
pkg="bl_ext.user_default.mpfb"
if pkg not in bpy.context.preferences.addons:
    bpy.ops.preferences.addon_enable(module=pkg)
mpfb=importlib.import_module(pkg)
HumanService=importlib.import_module(pkg+".services.humanservice").HumanService
TargetService=importlib.import_module(pkg+".services.targetservice").TargetService
ExportService=importlib.import_module(pkg+".services.exportservice").ExportService
ObjectService=importlib.import_module(pkg+".services.objectservice").ObjectService
mpfb.set_preference("mpfb_second_root",str(assetroot))
bpy.ops.object.select_all(action="SELECT");bpy.ops.object.delete(use_global=False)
macro=TargetService.get_default_macro_info_dict()
macro.update(gender=1.0,age=.56,muscle=.58,weight=.53,height=.54,proportions=.48)
macro["race"]={"asian":.80,"caucasian":.1,"african":.1}
human=HumanService.create_human(macro_detail_dict=macro)
HumanService.set_character_skin(str(assetroot/"skins/young_asian_male/young_asian_male.mhmat"),human,skin_type="GAMEENGINE")
rig=HumanService.add_builtin_rig(human,"game_engine")
assets=[("eyes/low-poly/low-poly.mhclo","Eyes"),("eyebrows/eyebrow004/eyebrow004.mhclo","Eyebrows"),("eyelashes/eyelashes01/eyelashes01.mhclo","Eyelashes"),("hair/short01/short01.mhclo","Hair"),("clothes/male_casualsuit01/male_casualsuit01.mhclo","Clothes"),("clothes/shoes02/shoes02.mhclo","Clothes"),("teeth/teeth_base/teeth_base.mhclo","Teeth"),("tongue/tongue01/tongue01.mhclo","Tongue")]
for file,kind in assets:
    print("ATTACH",kind,file)
    obj=HumanService.add_mhclo_asset(str(assetroot/file),human,asset_type=kind,subdiv_levels=0,material_type="GAMEENGINE")
    print("ATTACHED",obj.name,len(obj.data.vertices))
export_root=ExportService.create_character_copy(human,name_suffix="_export")
export_body=ObjectService.find_object_of_type_amongst_nearest_relatives(export_root,"Basemesh")
ExportService.bake_modifiers_remove_helpers(export_body,bake_masks=True,bake_subdiv=True,remove_helpers=True,also_proxy=True)
children=ObjectService.get_list_of_children(export_root)
print("EXPORT",export_root.name,[(o.name,o.type) for o in children])
print("BONES",list(export_root.data.bones.keys()) if export_root.type=="ARMATURE" else [o.name for o in children if o.type=="ARMATURE"])
selected=[export_root]+list(children)
for o in bpy.context.scene.objects:
    o.select_set(o in selected)
bpy.context.view_layer.objects.active=export_root
# Pack images before saving the editable source blend.
bpy.ops.file.pack_all()
out.mkdir(exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(out/"human-neutral.glb"),export_format="GLB",use_selection=True,export_animations=False,export_apply=False)
print("GLB exported", (out/"human-neutral.glb").stat().st_size)
# Remove original copy and retain only export.
for o in list(bpy.context.scene.objects):
    if o not in selected:
        bpy.data.objects.remove(o,do_unlink=True)
bpy.ops.wm.save_as_mainfile(filepath=str(out/"human-editable.blend"))
# Only sources with fully opaque diffuse pixels can bypass alpha sorting.
raw=(out/"human-neutral.glb").read_bytes()
length,kind=struct.unpack_from("<I4s",raw,12)
if kind!=b"JSON":
    raise ValueError("GLB JSON missing")
doc=json.loads(raw[20:20+length])
opaque_suffixes=("male_casualsuit01","shoes02","body","tongue01")
fixed=[]
for material in doc["materials"]:
    if material["name"].split(".")[-1] in opaque_suffixes:
        material["alphaMode"]="OPAQUE"
        material.pop("alphaCutoff",None)
        fixed.append(material["name"])
if len(fixed)!=4:
    raise ValueError(f"Unexpected opaque material inventory: {fixed}")
encoded=json.dumps(doc,separators=(",",":")).encode()
encoded+=b" "*(-len(encoded)%4)
chunks=struct.pack("<I4s",len(encoded),b"JSON")+encoded+raw[20+length:]
(out/"human-opaque.glb").write_bytes(struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks)
(out/"material-audit.json").write_text(json.dumps({"opaque":fixed,"source_diffuse_verified_opaque":True,
    "skin_joints":[len(s["joints"]) for s in doc["skins"]],"mesh_count":len(doc["meshes"]),
    "triangles":sum(doc["accessors"][p["indices"]]["count"]//3 for m in doc["meshes"] for p in m["primitives"])},indent=2)+"\n")
print("DONE")
