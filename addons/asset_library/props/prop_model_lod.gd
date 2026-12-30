class_name PropModelLOD
extends RefCounted
## Material reuse is allowlisted by exact decoded pixels, matching shader parameters
## (float32 export roundoff normalized), and checked file hashes. Unknown/custom chains
## retain their original materials. Imported geometry is shared, not duplicated per prop.
const _REUSE:JSON = preload("../catalog/lod_material_reuse.json")
static var _validated:Dictionary = {}
static func only_mesh(node:Node,found:Array):
 if node is MeshInstance3D:found.append(node)
 for child in node.get_children():only_mesh(child,found)
static func share_material(source:Node3D,target:Node3D,base:String,path:String):
 var approved:Dictionary=_REUSE.data.get(base,{})
 if approved.is_empty() or not approved.get("levels",{}).has(path):return
 var key=base+"|"+path
 if not _validated.has(key):
  _validated[key]=FileAccess.get_sha256(base)==approved.sha256 and FileAccess.get_sha256(path)==approved.levels[path]
 if not _validated[key]:return # stale allowlist must never change a newly authored material
 var a:Array=[];var b:Array=[];only_mesh(source,a);only_mesh(target,b)
 if a.size()!=1 or b.size()!=1:return
 if a[0].mesh.get_surface_count()!=1 or b[0].mesh.get_surface_count()!=1:return
 if a[0].material_override!=null or b[0].material_override!=null:return
 var mat=a[0].mesh.surface_get_material(0)
 if mat is StandardMaterial3D:
  b[0].mesh.surface_set_material(0,mat)
  target.set_meta(&"shared_lod_material",true)
## Explicit baked LODs: GPU visibility ranges, no per-prop process or collision change.
static func set_range(node:Node,begin:float,end:float):
 if node is GeometryInstance3D:
  node.visibility_range_begin=begin
  node.visibility_range_end=end
  node.visibility_range_begin_margin=0.0
  node.visibility_range_end_margin=0.0
  node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
 for child in node.get_children():set_range(child,begin,end)
static func wrap(source:Node3D,spec:Dictionary)->Node3D:
 var levels:Array=spec.get("lods",[])
 if levels.is_empty():return source
 # Fail safely: an incomplete chain retains LOD0 at all distances, not a hole.
 var resources=[]
 for entry in levels:
  var path=String(entry.model)
  if not ResourceLoader.exists(path) or not load(path) is PackedScene:
   push_warning("Incomplete explicit LOD chain: "+path);return source
  resources.append(load(path))
 var holder=Node3D.new();source.name="LOD0";holder.add_child(source)
 set_range(source,0.0,float(levels[0].distance))
 for i in levels.size():
  var model=resources[i].instantiate() as Node3D
  share_material(source,model,String(spec.get("model","")),String(levels[i].model))
  model.name="LOD"+str(i+1);holder.add_child(model)
  set_range(model,float(levels[i].distance),float(levels[i+1].distance) if i+1<levels.size() else 0.0)
 holder.set_meta(&"explicit_lod_chain",levels.size()+1)
 return holder
