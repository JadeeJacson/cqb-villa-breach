extends SceneTree
const Lab=preload('res://scripts/characters/ragdoll/death_stress_showcase.gd')
var checks:=0
var failures:=0
func check(ok:bool,title:String):
 checks+=1
 if not ok:failures+=1;print('FAIL ',title)
func _initialize():call_deferred('run')
func run():
 var lab=Lab.new();root.add_child(lab)
 for i in 40:await process_frame
 for page in 3:
  var result:Dictionary=await lab.run_stress(page)
  print('STRESS_CASE ',JSON.stringify(result))
  check(result.deaths==result.requested,'all events presented')
  check(result.duplicates_ok==result.requested and result.errors.is_empty(),'idempotent repeated death/adoption')
  check(result.max_active<=12,'hard active bound')
  check(result.max_kits<=(12 if page==2 else 24),'corpse cap')
  check(result.finite_bounded,'finite bounded bodies')
  check(result.mid.active==0,'all physics settled or explicitly frozen')
  check(result.final.active==0 and result.final.corpses==0 and result.final.weapons==0 and result.final.pools==0,'TTL full cleanup')
  check(result.live_owned_nodes==0,'owned actor/tail/feedback deleted')
  if page>0:check(result.reasons.get('budget_forced',0)>0,'hard burst explicit fallback')
 # Adversarial owner removal and repeated scene reset while active.
 await lab.reset_suite(0)
 lab.auto_demo=false
 check(lab.shoot(0),'start orphan test')
 var tail=lab.rows[0].tail;var gun=lab.rows[0].presenter.dropped_weapon
 lab.rows[0].actor.queue_free();await process_frame;lab.registry.tick(.1);await process_frame
 check(not is_instance_valid(tail) and not is_instance_valid(gun),'orphan full kit removed')
 for i in 3:
  await lab.reset_suite(0);lab.auto_demo=false;lab.shoot(0);lab.registry.clear_all();lab.registry.clear_all();await process_frame
  check(lab.registry.snapshot().corpses==0 and lab.registry.snapshot().active==0,'repeat reset '+str(i))
 lab.free();await process_frame;print('DEATH_STRESS ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
