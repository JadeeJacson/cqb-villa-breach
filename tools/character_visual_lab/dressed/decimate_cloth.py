"""Trial far-detail ordinary clothed human mesh, no new game functionality."""
import bpy,sys,hashlib
from argparse import ArgumentParser
from pathlib import Path
p=ArgumentParser();p.add_argument("--source",type=Path,required=True);p.add_argument("--output",type=Path,required=True);p.add_argument("--ratio",type=float,default=.8)
a=p.parse_args(sys.argv[sys.argv.index("--")+1:])
if hashlib.sha256(a.source.read_bytes()).hexdigest()!="5c65e52f1bc17e4d9e2991331d26f049657d2810769dd5e504d2712616887fbc":raise ValueError("Only exact D3b art source accepted")
if not .5<=a.ratio<1:raise ValueError("Unexpected garment reduction ratio")
if a.output.exists():raise SystemExit("Output exists; not overwriting")
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(a.source))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
rig.animation_data_clear();rig.data.pose_position="REST"
obj=next(o for o in bpy.context.scene.objects if o.type=="MESH" and "casualsuit01" in o.name)
obj.data.calc_loop_triangles();before=len(obj.data.loop_triangles)
for mod in list(obj.modifiers):
 if mod.type!="ARMATURE":raise ValueError("Unexpected garment modifier")
 obj.modifiers.remove(mod)
bpy.ops.object.select_all(action="DESELECT");obj.select_set(True);bpy.context.view_layer.objects.active=obj
mod=obj.modifiers.new("Far detail garment candidate","DECIMATE");mod.decimate_type="COLLAPSE";mod.ratio=a.ratio;mod.use_collapse_triangulate=True
bpy.ops.object.modifier_apply(modifier=mod.name)
obj.data.calc_loop_triangles();print("GARMENT",before,len(obj.data.loop_triangles),len(obj.data.vertices))
# Validate that every generated vertex has valid deform groups; exporter normalizes
# up to four strongest influences. No new bones or rigid reassignment.
bones=set(rig.data.bones.keys())
count_over_four=0
max_dropped=0.0
for v in obj.data.vertices:
 weights=[g.weight for g in v.groups if obj.vertex_groups[g.group].name in bones and g.weight>1e-6]
 if not weights or sum(weights)<.95 or sum(weights)>1.05:raise ValueError("Invalid interpolated skin weights")
 if len(weights)>4:
  count_over_four+=1
  max_dropped=max(max_dropped,sum(sorted(weights,reverse=True)[4:]))
print("over four influences before export",count_over_four,"max dropped weight",max_dropped)
mod=obj.modifiers.new("Original armature","ARMATURE");mod.object=rig
for other in bpy.context.scene.objects:other.select_set(other==rig or (other.type=="MESH" and other.parent==rig))
bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.gltf(filepath=str(a.output),export_format="GLB",use_selection=True,export_animations=False,export_all_influences=False)
print("GARMENT exported",a.output)
