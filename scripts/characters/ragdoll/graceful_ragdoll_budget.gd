extends RefCounted
## Soft target with bounded burst capacity; avoid freezing a newly dying actor upright.
## Old strict ragdoll_budget.gd remains available; this scene policy is explicitly opt-in.
var limit:=6
var hard_limit:=12
var _entries:Array[WeakRef]=[]
func _prune()->Array:
 var live:Array=[];var refs:Array[WeakRef]=[]
 for ref in _entries:
  var rag=ref.get_ref()
  if is_instance_valid(rag) and rag.state=='simulating':live.append(rag);refs.append(ref)
 _entries=refs;return live
func admit(rag:Node)->bool:
 if not is_instance_valid(rag) or rag.state!='simulating' or limit<1 or hard_limit<limit:return false
 var live:=_prune()
 if rag in live:return false
 while live.size()>=hard_limit:
  live.pop_front().freeze('budget_forced')
 _entries.append(weakref(rag));reconcile();return true
func _grounded(rag:Node)->bool:
 if rag.elapsed<1.6 or not rag.is_inside_tree():return false
 var pelvis:PhysicalBone3D=rag.bodies.pelvis;var head:PhysicalBone3D=rag.bodies.head
 if absf(head.global_position.y-pelvis.global_position.y)>.38:return false
 var at:Vector3=pelvis.global_position
 var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.05,at-Vector3.UP*.48,1)
 return not rag.skeleton.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func reconcile()->void:
 var live:=_prune()
 if live.size()<=limit:return
 for rag in live.duplicate():
  if live.size()<=limit:break
  if _grounded(rag):
   rag.freeze('budget_grounded');live.erase(rag)
 _prune()
func active_count()->int:return _prune().size()
