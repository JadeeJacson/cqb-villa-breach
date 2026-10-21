extends Node
## Scene-owned complete death resources; no singleton, actor factory or animation dependency.
const Budget=preload("res://scripts/characters/ragdoll/graceful_ragdoll_budget.gd")
signal retired(id:int,reason:String)
var budget=Budget.new()
var max_corpses:=12
var lifetime_seconds:=120.0
var entries:Array[Dictionary]=[]
var _next_id:=1
func configure_policy(corpse_limit:int,lifetime:float,active_target:int=6,burst_limit:int=12)->String:
 if corpse_limit<1 or not is_finite(lifetime) or lifetime<=0 or active_target<1 or burst_limit<active_target:return 'invalid_policy'
 max_corpses=corpse_limit;lifetime_seconds=lifetime;budget.limit=active_target;budget.hard_limit=burst_limit
 return ''

func adopt(visual:Node3D,presenter:Node,tail:Node3D)->int:
 if not is_instance_valid(visual) or not is_instance_valid(presenter) or not is_instance_valid(tail):return -1
 if not presenter.get('started') or presenter.get('actor')!=visual or presenter.get('aftermath')!=tail:return -1
 if max_corpses<1 or not is_finite(lifetime_seconds) or lifetime_seconds<=0:return -1
 for entry in entries:
  if entry.actor.get_ref()==visual:return int(entry.id)
 var id:=_next_id;_next_id+=1
 var gun=presenter.get('dropped_weapon')
 if is_instance_valid(gun) and gun.has_method('set_registry_owned'):gun.set_registry_owned(true)
 entries.append({'id':id,'age':0.0,'actor':weakref(visual),'rag':weakref(presenter.rag),'tail':weakref(tail),'gun':weakref(gun) if is_instance_valid(gun) else null})
 while entries.size()>max_corpses:_retire_at(0,'capacity')
 return id
func tick(dt:float)->void:
 if not is_finite(dt) or dt<=0:return
 budget.reconcile()
 for i in range(entries.size()-1,-1,-1):
  var entry:Dictionary=entries[i]
  if not is_instance_valid(entry.actor.get_ref()):_retire_at(i,'owner_freed');continue
  entry.age+=dt
  if entry.age>=lifetime_seconds:_retire_at(i,'expired')
func _physics_process(dt:float)->void:tick(dt)
func retire(id:int,reason:String='explicit')->bool:
 for i in entries.size():
  if entries[i].id==id:_retire_at(i,reason);return true
 return false
func _retire_at(index:int,reason:String)->void:
 var entry:Dictionary=entries.pop_at(index)
 var rag=entry.rag.get_ref()
 if is_instance_valid(rag) and rag.is_inside_tree() and is_instance_valid(rag.skeleton) and rag.skeleton.is_inside_tree() and rag.state=='simulating':rag.freeze('cleanup_forced')
 for key in ['gun','tail','actor']:
  var ref=entry[key]
  var node=ref.get_ref() if ref!=null else null
  if is_instance_valid(node) and not node.is_queued_for_deletion():node.queue_free()
 retired.emit(entry.id,reason)
func clear_all()->void:
 while not entries.is_empty():_retire_at(entries.size()-1,'reset')
func snapshot()->Dictionary:
 var weapons:=0;var pools:=0
 for entry in entries:
  if entry.gun!=null and is_instance_valid(entry.gun.get_ref()):weapons+=1
  var tail=entry.tail.get_ref()
  if is_instance_valid(tail) and tail.get('pool_created'):pools+=1
 return {'version':1,'weapons':weapons,'pools':pools,'corpses':entries.size(),'active':budget.active_count(),'active_target':budget.limit,'active_hard_limit':budget.hard_limit,'corpse_limit':max_corpses}
func _exit_tree()->void:clear_all()
