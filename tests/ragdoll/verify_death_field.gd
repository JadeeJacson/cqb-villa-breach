extends SceneTree
const Lab=preload('res://scripts/characters/ragdoll/death_field_showcase.gd')
var checks:=0
var failures:=0
func check(value:bool,title:String):
 checks+=1
 if not value:failures+=1;print('FAIL ',title)
func _initialize():call_deferred('run')
func run():
 var lab=Lab.new();root.add_child(lab)
 for i in 8:await process_frame
 for group in ['gun','blast']:
  lab.group=group
  for page in 3:
   var result:Dictionary=await lab.run_field(page)
   print('FIELD_CASE ',JSON.stringify(result));check(result.deaths==2,'two deaths '+group+str(page))
   check(result.ray_hits==(2 if group=='gun' else 0),'actual ray count '+group+str(page))
   for row in result.rows:
    check(row.error=='','valid effect '+row.name)
    check(row.state=='frozen' and row.pool,'full supported finish '+row.name)
    check(row.peak_speed<35,'no unbounded body speed '+row.name)
    check(row.sampled_arm_world_depth<.075,'sampled transient arm/world under7.5cm '+row.name)
 lab.free();await process_frame
 print('DEATH_FIELD ',checks,' checks / ',failures,' failures');quit(0 if failures==0 else 1)
