extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
class StubRag extends Node:
 var state:='simulating'
 var elapsed:=0.0
 var reason:=''
 func freeze(value:String)->bool:
  state='frozen';reason=value;return true
func _initialize()->void:call_deferred('run')
func run()->void:
 var path:='res://scripts/characters/ragdoll/death_registry.gd'
 check(FileAccess.file_exists(path),'scene resource registry exists')
 if not FileAccess.file_exists(path):finish();return
 var Registry=load(path)
 var Burst=load('res://scripts/characters/ragdoll/graceful_ragdoll_budget.gd')
 var burst=Burst.new();var stubs:Array=[]
 for i in 13:
  var stub=StubRag.new();root.add_child(stub);stubs.append(stub)
  check(burst.admit(stub),'burst admission '+str(i))
  check(burst.active_count()<=12,'hard burst cap '+str(i))
 check(stubs[0].reason=='budget_forced' and burst.active_count()==12,'extreme overload explicit hard fallback')
 for stub in stubs:stub.free()
 check(burst.active_count()==0,'weak refs purge freed actors')
 var Character=load('res://scripts/characters/v2/character_v2.gd')
 var Rag=load('res://scripts/characters/ragdoll/character_ragdoll.gd')
 var Tail=load('res://scripts/characters/ragdoll/death_aftermath.gd')
 var Presenter=load('res://scripts/characters/ragdoll/death_presenter.gd')
 var world:=Node3D.new();root.add_child(world)
 var registry=Registry.new();world.add_child(registry);registry.set_physics_process(false)
 registry.max_corpses=7
 var actors:Array=[];var tails:Array=[];var guns:Array=[];var ids:Array=[]
 for i in 8:
  var actor=Character.new();actor.position=Vector3(i*2,2,0);world.add_child(actor)
  await process_frame
  actor.animation_player.pause()
  var rag=Rag.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','rig '+str(i))
  var tail=Tail.new();world.add_child(tail);tail.bind(rag)
  var presenter=Presenter.new();actor.add_child(presenter)
  check(presenter.set_up(rag,actor,world,registry.budget,tail)=='','presenter '+str(i))
  check(registry.adopt(actor,presenter,tail)==-1,'cannot own live actor '+str(i))
  check(presenter.present({'velocity':Vector3.ZERO})=='','start '+str(i))
  var id:int=registry.adopt(actor,presenter,tail)
  check(id>0 and registry.adopt(actor,presenter,tail)==id,'idempotent adoption '+str(i))
  actors.append(actor);tails.append(tail);guns.append(presenter.dropped_weapon);ids.append(id)
  check(registry.budget.active_count()<=12,'hard active ceiling '+str(i))
  if i==6:
   check(actors[0].get_child(1).state=='simulating','seventh death does not freeze early corpse upright')
   check(not tails[0].pool_created,'no premature pool during burst')
 check(registry.entries.size()==7,'corpse capacity enforced')
 await process_frame
 check(not is_instance_valid(actors[0]) and not is_instance_valid(tails[0]) and not is_instance_valid(guns[0]),'oldest actor gun tail freed together')
 var count:int=registry.entries.size();registry.tick(-1);registry.tick(NAN)
 check(registry.entries.size()==count,'invalid time ignored')
 # Actor freed elsewhere: manager clears remaining world-owned gun and tail.
 actors[1].queue_free();await process_frame;registry.tick(.01);await process_frame
 check(not is_instance_valid(tails[1]) and not is_instance_valid(guns[1]),'orphan resources removed')
 registry.lifetime_seconds=.1;registry.tick(.2);await process_frame
 check(registry.entries.is_empty() and registry.budget.active_count()==0,'TTL removes all resources')
 for i in range(2,8):check(not is_instance_valid(actors[i]) and not is_instance_valid(tails[i]) and not is_instance_valid(guns[i]),'no leaked entry '+str(i))
 registry.clear_all();check(not registry.retire(ids[0]),'repeat cleanup safe')
 world.free();finish()
func finish()->void:
 print('DEATH_REGISTRY ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
