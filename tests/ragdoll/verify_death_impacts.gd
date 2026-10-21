extends SceneTree
const Character=preload('res://scripts/characters/v2/character_v2.gd')
const Rag=preload('res://scripts/characters/ragdoll/character_ragdoll.gd')
const Impact=preload('res://scripts/characters/ragdoll/death_impact.gd')
const Lab=preload('res://scripts/characters/ragdoll/death_impact_showcase.gd')
var checks:=0
var failures:=0
func check(ok:bool,title:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',title)
func _initialize():call_deferred('run')
func run():
 var actor=Character.new();root.add_child(actor);await process_frame;actor.animation_player.pause();actor.animation_player.seek(.05,true)
 var rag=Rag.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','rig')
 var shot:=Vector3.BACK*2.4
 for part in ['pelvis','abdomen','chest','thigh_L','thigh_R','upperarm_L','foot_R']:
  var hit:=Impact.center(rag,part)+Vector3(.01,.02,-.03)
  var plan:=Impact.plan(rag,part,shot,hit,{'kind':'gun','response_scale':1.0,'head_multiplier':12,'shin_multiplier':12},100)
  check(plan.error=='' and plan.impulse==shot and plan.position==hit,'stable untouched '+part)
  check(plan.additional_impacts.is_empty() and plan.direction_bias,'legacy release untouched '+part)
 for part in ['shin_L','shin_R']:
  for mult in [0,1,3,5,12]:
   var plan:=Impact.plan(rag,part,shot,Impact.center(rag,part),{'kind':'gun','response_scale':1.0,'shin_multiplier':mult},100)
   check(plan.error=='' and plan.additional_impacts.is_empty(),'one target only '+part+str(mult))
   check(plan.impulse.cross(shot).length()<.00001 and plan.impulse.dot(shot)>=0,'shin exactly follows bullet line')
   check(plan.audit.local_delta_speed<=7.0001,'shin safety bound')
   check(is_equal_approx(plan.impulse.length(),minf(2.4*mult,21)),'adjustable multiplier')
 var styles:={}
 for seed_value in range(100,115):
  var plan:=Impact.plan(rag,'head',shot,Impact.center(rag,'head'),{'kind':'gun','response_scale':1.0},seed_value)
  var again:=Impact.plan(rag,'head',shot,Impact.center(rag,'head'),{'kind':'gun','response_scale':1.0},seed_value)
  check(plan==again,'deterministic head response '+str(seed_value))
  check(plan.impulse.dot(shot)>0 and plan.audit.local_delta_speed<=6.0001,'head retains rearward line and cap')
  styles[plan.audit.style]=true
 check(styles.size()==3,'back / left / right seeded head styles')
 for entry in [{'kind':'banana'},{'kind':'gun','response_scale':1.0,'shin_multiplier':-1},{'kind':'gun','response_scale':1.0,'head_multiplier':NAN},{'kind':'gun','response_scale':1.0,'head_multiplier':'5'},{'kind':'blast','origin':Vector3(INF,0,0)},{'kind':'blast','origin':Vector3.ZERO,'radius':0},{'kind':'blast','origin':Vector3.ZERO,'multiplier':8},{'kind':'blast','origin':Vector3.ZERO,'occlusion':3}]:
  check(not Impact.plan(rag,'chest',shot,Impact.center(rag,'chest'),entry,101).error.is_empty(),'invalid settings rejected')
 # Exact vector doubling, including lateral head bias; stable regions remain unchanged.
 for part in ['shin_L','shin_R','head','chest','thigh_L']:
  for seed_value in [100,101,102]:
   var hit:=Impact.center(rag,part)
   var old:=Impact.plan(rag,part,shot,hit,{'kind':'gun','response_scale':1.0},seed_value)
   var twice:=Impact.plan(rag,part,shot,hit,{'kind':'gun'},seed_value)
   var stable:bool=part in ['chest','thigh_L']
   check(twice.impulse.is_equal_approx(old.impulse*(1.0 if stable else 2.0)),'exact gun vector x2, stable stays x1 '+part)
   check(twice.position==old.position and twice.additional_impacts.is_empty(),'same hit placement and one target '+part)
 for distance in [1.2,3.0,5.2]:
  var origin:Vector3=actor.position+Vector3(0,.11,-distance)
  var old:=Impact.plan(rag,'chest',Vector3.ZERO,Vector3.ZERO,{'kind':'blast','origin':origin,'multiplier':1.0,'occlusion':false},101)
  var twice:=Impact.plan(rag,'chest',Vector3.ZERO,Vector3.ZERO,{'kind':'blast','origin':origin,'occlusion':false},101)
  check(is_equal_approx(twice.audit.requested_total,old.audit.requested_total*2),'exact blast total x2')
  for i in old.additional_impacts.size():check(twice.additional_impacts[i].impulse.is_equal_approx(old.additional_impacts[i].impulse*2),'each blast body vector x2')
 check(Impact.plan(rag,'head',shot,Vector3.ZERO,{'kind':'gun','response_scale':NAN},100).error=='invalid_response_scale','bad scale atomic rejection')
 var totals:Array=[]
 for distance in [1.2,3.0,5.2]:
  var plan:=Impact.plan(rag,'chest',Vector3.ZERO,Impact.center(rag,'chest'),{'kind':'blast','origin':actor.position+Vector3(0,.11,-distance),'occlusion':false},101)
  check(plan.error=='' and plan.additional_impacts.size()==16 and plan.suppress_release,'all16 body blast impulses')
  var net:=Vector3.ZERO;var sum:=0.0
  for entry in plan.additional_impacts:
   net+=entry.impulse;sum+=entry.impulse.length()
   check(entry.impulse.is_finite() and entry.impulse.y>=0 and is_equal_approx(entry.impulse.length()/rag.bodies[entry.part].mass,plan.audit.requested_total/80.0),'mass weighted finite blast '+entry.part)
  check(net.is_equal_approx(plan.audit.net_impulse) and is_equal_approx(sum,plan.audit.requested_total),'blast budget not multiplied by16')
  totals.append(sum)
 check(totals[0]>totals[1] and totals[1]>totals[2] and totals[2]>0,'strict range falloff')
 for distance in [6.0,7.0]:check(Impact.plan(rag,'chest',Vector3.ZERO,Vector3.ZERO,{'kind':'blast','origin':Vector3(0,0,-distance)},101).error=='outside_blast_radius','outside range')
 for entries in [[{'part':'missing','impulse':Vector3.ZERO,'position':Vector3.ZERO}],[{'part':'head','impulse':Vector3(INF,0,0),'position':Vector3.ZERO}],[{'part':'head','impulse':Vector3.ZERO,'position':Vector3(NAN,0,0)}]]:
  check(not rag.begin_death(Vector3.ZERO,'chest',Vector3.ZERO,Vector3.ZERO,{},null,{'additional_impacts':entries}).is_empty(),'bad transaction rejected')
  check(rag.state=='animated' and actor.animation_player.active,'failure did not disable animation')
 # Actual solid wall blocks all blast rays; no synthetic visibility flags.
 var wall:=StaticBody3D.new();root.add_child(wall);wall.position=Vector3(0,1,-1)
 var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(6,4,.2);collision.shape=shape;wall.add_child(collision)
 for i in 3:await physics_frame
 check(Impact.plan(rag,'chest',Vector3.ZERO,Vector3.ZERO,{'kind':'blast','origin':Vector3(0,.1,-2)},101).error=='blast_fully_occluded','actual world wall occlusion')
 wall.free();actor.free();await process_frame
 var lab=Lab.new();root.add_child(lab)
 for i in 8:await process_frame
 lab.group='blast';var blast:Dictionary=await lab.run_impact(0)
 check(blast.deaths==3 and blast.ray_hits==0,'three range deaths / not fake gun rays')
 for row in blast.rows:check(row.state=='frozen' and row.pool,'blast settles with blood '+row.title);check(row.peak_body_speed<30,'blast bounded visual speed')
 print('BLAST_METRICS ',JSON.stringify(blast))
 lab.group='gun'
 for page in 3:
  var result:Dictionary=await lab.run_impact(page)
  check(result.deaths==3 and result.ray_hits==3,'three exact real bullet rays page'+str(page))
  for row in result.rows:check(row.state=='frozen' and row.pool,'gun complete '+row.title);check(row.peak_body_speed<30,'gun bounded visual speed')
  print('GUN_METRICS ',JSON.stringify(result))
 lab.free();await process_frame
 print('DEATH_IMPACTS ',checks,' checks / ',failures,' failures');quit(0 if failures==0 else 1)
