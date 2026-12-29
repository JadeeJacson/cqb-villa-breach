"""Independent lower-detail mouth mesh candidate; original GLB never modified."""
import bpy,sys,hashlib
from argparse import ArgumentParser
from pathlib import Path
p=ArgumentParser()
p.add_argument("--source",type=Path,required=True)
p.add_argument("--output",type=Path,required=True)
p.add_argument("--teeth-ratio",type=float,default=.25)
p.add_argument("--tongue-ratio",type=float,default=.5)
args=p.parse_args(sys.argv[sys.argv.index("--")+1:])
if hashlib.sha256(args.source.read_bytes()).hexdigest()!="cd43caec6c0d201631105e533b0972a1e3c8cd5338ffa8735d93fa76961918f0":
    raise ValueError("Only exact D3a conservative asset accepted")
if args.output.exists():raise SystemExit("Output exists; not overwriting")
if not all(0<r<1 for r in (args.teeth_ratio,args.tongue_ratio)):raise ValueError("Ratio outside range")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(args.source))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
rig.animation_data_clear()
rig.data.pose_position="REST"
for kind,ratio in [("teeth_base",args.teeth_ratio),("tongue01",args.tongue_ratio)]:
    obj=next(o for o in bpy.context.scene.objects if o.type=="MESH" and kind in o.name)
    if obj.vertex_groups.get("head") is None:raise ValueError("Missing original rigid head group")
    for vertex in obj.data.vertices:
        meaningful=[(obj.vertex_groups[g.group].name,g.weight) for g in vertex.groups if g.weight>1e-6]
        if len(meaningful)!=1 or meaningful[0][0]!="head" or abs(meaningful[0][1]-1)>1e-5:
            raise ValueError("Source mouth mesh is not rigid-head-weighted")
    obj.data.calc_loop_triangles();before=len(obj.data.loop_triangles)
    for modifier in list(obj.modifiers):
        if modifier.type!="ARMATURE":raise ValueError("Unexpected modifier")
        obj.modifiers.remove(modifier)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True);bpy.context.view_layer.objects.active=obj
    mod=obj.modifiers.new("Independent oral LOD","DECIMATE")
    mod.decimate_type="COLLAPSE";mod.ratio=ratio;mod.use_collapse_triangulate=True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    # Preserve exact rigid attachment, no approximate weight transfer.
    obj.vertex_groups.clear()
    vg=obj.vertex_groups.new(name="head")
    vg.add(list(range(len(obj.data.vertices))),1.0,"REPLACE")
    mod=obj.modifiers.new("Original armature","ARMATURE");mod.object=rig
    obj.data.calc_loop_triangles()
    print("LOD",kind,before,len(obj.data.loop_triangles),len(obj.data.vertices))
for obj in bpy.context.scene.objects:
    obj.select_set(obj.type in {"ARMATURE","MESH"} and (obj==rig or obj.parent==rig))
bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.gltf(filepath=str(args.output),export_format="GLB",use_selection=True,export_animations=False)
print("LOD geometry export complete",args.output)
