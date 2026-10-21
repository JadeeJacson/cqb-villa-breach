extends SceneTree
const Tuning=preload('res://scripts/characters/ragdoll/death_tuning.gd')
const Impact=preload('res://scripts/characters/ragdoll/death_impact.gd')
const Release=preload('res://scripts/characters/ragdoll/death_release.gd')
const Lab=preload('res://scripts/characters/ragdoll/death_tuning_showcase.gd')
var checks:=0
var failures:=0
func check(ok:bool,title:String):
 checks+=1
 if not ok:failures+=1;print('FAIL ',title)
func _initialize():call_deferred('run')
func run():
 var tune=Tuning.preset('current');var original:Dictionary=tune.values.duplicate(true)
 for key in Tuning.Ranges:
  for bad in [NAN,INF,'2',Tuning.Ranges[key][0]-1,Tuning.Ranges[key][1]+1]:
   var data:Dictionary=original.duplicate(true);data[key]=bad
   check(tune.configure(data)!='' and tune.values==original,'atomic invalid '+key)
 for data in [{'feedback':1},{'settle_damping':'true'},{'unknown':2},{'active_target':8,'burst_limit':7},{'corpse_limit':1.5}]:check(tune.configure(data)!='' and tune.values==original,'atomic policy rejection')
 check(tune.save_json('user://death-tuning-test.json')=='','save')
 tune.configure({'gun_scale':3});check(tune.load_json('user://death-tuning-test.json')=='' and tune.values==original,'json roundtrip')
 check(Tuning.preset('bad')==null,'unknown preset')
 var lab=Lab.new();root.add_child(lab)
 for i in 8:await process_frame
 for i in 3:
  await lab.reset_suite(i)
  var row:Dictionary=lab.rows[0];var options:Dictionary=lab.tuning.effect('gun')
  var a:=Impact.plan(row.rag,'head',Vector3.BACK*2.4,Impact.center(row.rag,'head'),options,100)
  var b:=Impact.plan(row.rag,'head',Vector3.BACK*2.4,Impact.center(row.rag,'head'),options,100)
  check(a==b,'fixed seed response '+str(i))
  check(options.response_scale==float(i+1),'three selectable strengths')
  check(is_equal_approx(lab.controls.gun_scale.value,float(i+1)),'UI tracks selected preset')
  check(row.rag.release_strength==1.4 and row.tail.settle_damping_enabled,'policy applied')
 var before:Dictionary=lab.tuning.values.duplicate(true);lab.tuning.values.gun_scale=NAN
 check(not lab.shoot(0) and lab.rows[0].rag.state=='animated','corrupt public Resource rejected before death')
 lab.tuning.configure(before)
 check(Release.plan(100,Vector3.ZERO,Vector3.ZERO)==Release.plan(100,Vector3.ZERO,Vector3.ZERO),'seeded joint release')
 lab.free();await process_frame;DirAccess.remove_absolute(ProjectSettings.globalize_path('user://death-tuning-test.json'))
 print('DEATH_TUNING ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
