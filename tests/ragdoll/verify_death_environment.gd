extends SceneTree
const Lab=preload('res://scripts/characters/ragdoll/death_environment_showcase.gd')
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var lab=Lab.new();root.add_child(lab)
 for i in 6:await process_frame
 var results:=[]
 for value in 7:
  var result:Dictionary=await lab.run_case(value);results.append(result)
  check(result.ray_hits==1 and result.deaths==1,'actual world ray / one-shot death '+str(value))
  check(result.state=='frozen' and result.pool,'final corpse and grounded blood '+str(value))
  check(result.max_speed<15 and is_finite(result.max_speed),'no explosive velocity '+str(value))
  check(result.final_proxy.get('leg',1)<.02,'final leg proxy depth <2cm '+str(value))
  check(result.final_proxy.get('arm',1)<.02,'final arm proxy depth <2cm '+str(value))
  check(result.peak_arm<.05,'transient arm proxy depth <5cm '+str(value))
  check(result.peak_leg<.03,'transient leg proxy depth <3cm '+str(value))
  if value>0:check(result.release_empty,'motion dominates standing release '+str(value))
 print('ENVIRONMENT_METRICS ',JSON.stringify(results))
 lab.free();await process_frame
 print('DEATH_ENVIRONMENT ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
