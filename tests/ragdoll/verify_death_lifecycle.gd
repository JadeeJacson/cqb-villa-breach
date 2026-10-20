extends SceneTree
const Lab=preload('res://scripts/characters/ragdoll/death_lifecycle_showcase.gd')
const Registry=preload('res://scripts/characters/ragdoll/death_registry.gd')
const Tail=preload('res://scripts/characters/ragdoll/death_aftermath.gd')
const Gun=preload('res://scripts/characters/ragdoll/death_weapon.gd')
const Contacts=preload('res://scripts/characters/ragdoll/death_contacts.gd')
const Character=preload('res://scripts/characters/v2/character_v2.gd')
const Rag=preload('res://scripts/characters/ragdoll/character_ragdoll.gd')
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var registry=Registry.new();root.add_child(registry);registry.set_physics_process(false)
 check(registry.configure_policy(8,9,6,12)=='','valid policy')
 for values in [[0,9.0,6,12],[8,NAN,6,12],[8,0.0,6,12],[8,9.0,0,12],[8,9.0,8,6]]:
  check(registry.configure_policy(values[0],values[1],values[2],values[3])=='invalid_policy','reject invalid policy')
  check(registry.max_corpses==8 and registry.lifetime_seconds==9 and registry.budget.limit==6 and registry.budget.hard_limit==12,'invalid policy is atomic')
 registry.free()
 var tail=Tail.new();root.add_child(tail)
 for args in [[[Vector3.ZERO],2.0,NAN,true],[[Vector3(NAN,0,0)],2.0,.1,true],[[Vector3.ZERO],2.0,-.1,true],[[Vector3.ZERO],2.0,.1,false],[[],2.0,.1,true]]:
  check(not tail.observe_quiet(args[0],args[1],args[2],args[3]) and not tail.ready_to_settle,'invalid/unsupported pose cannot settle')
 check(not tail.create_pool(Vector3(NAN,0,0)),'no nonfinite pool')
 tail.free()
 var owned=Gun.new();root.add_child(owned);owned.set_physics_process(false);owned.set_registry_owned(true);owned._physics_process(21)
 await process_frame;check(is_instance_valid(owned),'registry gun survives standalone timer');owned.free()
 var solo=Gun.new();root.add_child(solo);solo.set_physics_process(false);solo._physics_process(21)
 await process_frame;check(not is_instance_valid(solo),'legacy standalone gun TTL retained')
 var world:=Node3D.new();root.add_child(world)
 var actor=Character.new();actor.position.y=200;world.add_child(actor);await process_frame
 actor.animation_player.pause()
 var rag=Rag.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','airborne rig')
 var shape:CollisionShape3D=rag.bodies.pelvis.get_child(0);var original=shape.shape
 check(Contacts.extent_points(rag.bodies.pelvis).size()==12,'capsule extent samples')
 shape.shape=BoxShape3D.new();check(Contacts.extent_points(rag.bodies.pelvis).size()==8,'box extent samples');shape.shape=original
 var air_tail=Tail.new();world.add_child(air_tail);air_tail.bind(rag)
 check(rag.support_aware_timeout,'presented death opts into support-aware timeout')
 check(rag.begin_death(Vector3.ZERO,'chest',Vector3.ZERO,actor.global_position)=='','start airborne death')
 for i in 255:await physics_frame
 check(rag.state=='simulating' and not air_tail.pool_created,'unsupported corpse not held at old four-second timeout')
 for i in 125:await physics_frame
 check(rag.state=='frozen' and rag.stop_reason=='timeout_forced' and rag.elapsed>=6,'six-second fallback labelled forced')
 check(not air_tail.pool_created,'airborne hard fallback does not fabricate ground blood')
 world.free();await process_frame
 var lab=Lab.new();root.add_child(lab)
 for i in 10:await process_frame
 var results:Array=[]
 for value in [1,2]:
  var result:Dictionary=await lab.run_segment(value,420 if value==1 else 780);results.append(result)
  check(result.deaths==(2 if value==1 else 8),'all actual ray deaths '+str(value))
  check(not result.early_frozen,'no upright immediate budget freeze '+str(value))
  check(result.max_active<=12,'hard active ceiling '+str(value))
  if value==1:
   for state in result.states:check(state.state=='frozen' and state.pool,'complete close-up settle and blood')
  else:
   check(result.max_active>6,'burst may exceed soft target without upright freezing')
   check(result.at6.corpses==8 and result.at6.weapons==8 and result.at6.pools==8,'all eight complete kits persist through settle')
   check(result.final.corpses==0 and result.final.weapons==0 and result.final.pools==0 and result.final.active==0,'TTL retires complete kits')
   check(result.remaining_controllers==0,'no orphan controller group')
 print('LIFECYCLE_METRICS ',JSON.stringify(results))
 lab.free();await process_frame
 print('DEATH_LIFECYCLE ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
