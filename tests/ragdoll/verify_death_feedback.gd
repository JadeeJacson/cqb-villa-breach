extends SceneTree
const Feedback=preload('res://scripts/characters/ragdoll/death_feedback.gd')
const Impact=preload('res://scripts/characters/ragdoll/death_impact.gd')
var checks:=0
var failures:=0
func check(ok:bool,title:String):
 checks+=1
 if not ok:failures+=1;print('FAIL ',title)
func _initialize():call_deferred('run')
func run():
 var world:=Node3D.new();root.add_child(world);var f:=Feedback.new();world.add_child(f);f.set_physics_process(false)
 check(not f.observe('head',NAN,Vector3.ZERO),'finite guard')
 check(not f.observe('head',.79,Vector3.ZERO),'tiny contacts quiet')
 check(f.observe('head',2,Vector3.ZERO),'contact event')
 check(not f.observe('head',2,Vector3.ZERO),'cooldown')
 f.age=1;check(f.observe('head',2,Vector3.ZERO),'later contact')
 for i in 20:f.observe(str(i),2,Vector3.ZERO)
 check(f.events.size()==12 and f.effects.size()<=16,'hard feedback bound')
 for i in 90:f._physics_process(1.0/60)
 check(f.effects.is_empty(),'effect cleanup')
 var options:={'origin':Vector3(0,1,-1.2),'occlusion':false}
 var plan:=Impact.weapon_blast(world,Vector3(0,1,0),3.2,options,100)
 check(plan.error=='' and plan.impulse.z>0 and plan.impulse.y>0,'outward weapon')
 var half:=options.duplicate();half['multiplier']=1.0
 check(plan.impulse.is_equal_approx(Impact.weapon_blast(world,Vector3(0,1,0),3.2,half,100).impulse*2),'weapon doubles with body')
 check(Impact.weapon_blast(world,Vector3(0,1,0),6.4,options,100).impulse.is_equal_approx(plan.impulse*2),'mass scaled delta velocity')
 check(Impact.weapon_blast(world,Vector3(0,1,10),3.2,options,100).impulse==Vector3.ZERO,'outside radius')
 var wall:=StaticBody3D.new();var c:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(2,2,.2);c.shape=shape;wall.add_child(c);world.add_child(wall);wall.position=Vector3(0,1,-.6);await physics_frame;await physics_frame
 options.occlusion=true;check(Impact.weapon_blast(world,Vector3(0,1,0),3.2,options,100).blocked,'weapon cover independently tested')
 options.multiplier=NAN;check(Impact.weapon_blast(world,Vector3.ZERO,3.2,options,100).error!='','invalid weapon settings')
 world.queue_free();await process_frame;print('DEATH_FEEDBACK ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
