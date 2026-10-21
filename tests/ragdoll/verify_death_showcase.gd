extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var Lab=load('res://scripts/characters/ragdoll/death_showcase.gd')
 var lab=Lab.new();root.add_child(lab)
 for i in 12:await process_frame
 for mode in [1,2,3,4]:
  await lab.reset_suite(mode)
  for frame in (820 if mode==3 else 480):await physics_frame
  check(lab.stats.deaths==lab.rows.size(),'all actual ray deaths '+str(mode))
  check(lab.stats.max_active<=12,'hard activity ceiling '+str(mode))
  for row in lab.rows:
   check(row.rag.state=='frozen','final pose '+row.title)
   check(not row.zones.active,'no live hit zones '+row.title)
   check(not row.reaction.active,'no live modifier '+row.title)
   check(is_instance_valid(row.presenter.dropped_weapon),'one surviving gun '+row.title)
  if mode==2:
   check(lab.stats.max_active>6,'bounded burst actually exercised')
   check(lab.rows[0].rag.stop_reason!='budget_forced' and lab.rows[1].rag.stop_reason!='budget_forced','no early upright hard freeze')
  if mode==3:
   check(lab.stats.record_errors==0 and lab.stats.playback_errors==0,'valid actual recording and scrubbing')
   check(lab.track.frames.size()<=360,'track bounded under long scene')
   check(not lab.puppet._has_simulation(lab.puppet),'ghost contains no physics')
  if mode==4:check(lab.stats.hit_reactions==3,'nonlethal real ray reactions before death')
  print('SHOWCASE_MODE ',mode,' stats=',lab.stats,' snapshot=',lab.registry.snapshot())
 # Exit during active simulation: sibling actors may exit before the registry.
 await lab.reset_suite(2)
 for frame in 105:await physics_frame
 check(lab.registry.budget.active_count()>0,'exercise exit during active deaths')
 lab.free();await process_frame
 check(get_nodes_in_group('isolated_v2_death_self_collision').is_empty(),'all controllers removed on scene exit')
 print('DEATH_SHOWCASE ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
