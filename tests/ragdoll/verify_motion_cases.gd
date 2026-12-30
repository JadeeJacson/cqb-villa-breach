extends "res://scripts/characters/ragdoll/ragdoll_motion_lab.gd"
var checks:=0
var failures:=0
var start_center:=Vector3.ZERO
var expected_momentum:=Vector3.ZERO
var hit_checked:=false
func check(ok:bool,text:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",text)
func _ready():
 await super._ready()
 call_deferred("run")
func center()->Vector3:
 var result:=Vector3.ZERO
 for b:PhysicalBone3D in rag.bodies.values():result+=b.global_position*b.mass
 return result/80.0
func penetration()->float:
 var worst:=0.0
 for b:PhysicalBone3D in rag.bodies.values():
  var c:CollisionShape3D=b.get_child(0)
  var q:=PhysicsShapeQueryParameters3D.new();q.shape=c.shape;q.transform=c.global_transform;q.collision_mask=5
  var points:=get_world_3d().direct_space_state.collide_shape(q,32)
  for i in range(0,points.size(),2):worst=maxf(worst,points[i].distance_to(points[i+1]))
 return worst
func hit():
 if sample_id<5 or inherited_motion.is_empty():return
 var was:String=rag.state
 super.hit()
 if was!="animated" or rag.state!="simulating":return
 hit_checked=true
 var row:Dictionary=samples[sample_id]
 var momentum:=Vector3.ZERO
 var angular_sum:=0.0
 for b:PhysicalBone3D in rag.bodies.values():
  momentum+=b.mass*Vector3(PhysicsServer3D.body_get_state(b.get_rid(),PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY))
  angular_sum+=b.angular_velocity.length()
  PhysicsServer3D.body_set_max_contacts_reported(b.get_rid(),8)
 expected_momentum=Cases.world_velocity(row)*80.0+Cases.world_impulse(row)
 check(momentum.distance_to(expected_momentum)<.002,row.id+" authoritative momentum plus bullet")
 check(angular_sum<.001 if row.clip=="ready_idle" else angular_sum>.01,row.id+" actual posed spin retained (zero for static ready)")
 check(penetration()<.002,row.id+" impact fixture initially clear")
 start_center=center()
 print("MOTION_START ",row.id," P=",momentum," angular_sum=",angular_sum," penetration=",penetration())
func run():
 for index in range(5,samples.size()):
  await reset_sample(index)
  hit_checked=false
  var row:Dictionary=samples[index]
  var finite:=true;var max_depth:=0.0;var max_speed:=0.0;var stair_contact:=false
  var upper:=false;var lower:=false
  var delta_center:=Vector3.ZERO
  for frame in 300:
   await get_tree().physics_frame
   if rag.state=="animated":continue
   if rag.state=="frozen":break
   delta_center=center()-start_center
   max_depth=maxf(max_depth,penetration())
   for b:PhysicalBone3D in rag.bodies.values():
    finite=finite and b.global_transform.is_finite() and b.linear_velocity.is_finite() and b.angular_velocity.is_finite()
    max_speed=maxf(max_speed,b.linear_velocity.length())
    var direct:=PhysicsServer3D.body_get_direct_state(b.get_rid())
    for k in direct.get_contact_count():
     var hit_obj=instance_from_id(direct.get_contact_collider_id(k))
     if hit_obj is StaticBody3D and hit_obj.position.y>0.0:
      stair_contact=true
      if hit_obj.position.z>-.5:upper=true
      if hit_obj.position.z<-.5:lower=true
  check(hit_checked,row.id+" actual death handoff")
  check(finite,row.id+" finite physics")
  check(max_speed<15.0,row.id+" no explosive launch")
  check(rag.state=="frozen",row.id+" bounded simulation")
  if row.local_velocity.x<-.1 and not row.stairs:check(delta_center.x<-.15,row.id+" continues left")
  if row.local_velocity.x>.1 and not row.stairs:check(delta_center.x>.15,row.id+" continues right")
  if row.id=="backpedal_front_hit":check(delta_center.z>.15,row.id+" continues backward")
  if row.stairs:
   check(stair_contact,row.id+" actual stair contact")
   check(upper and lower,row.id+" progresses to lower treads")
  print("MOTION_CASE ",row.id," delta_com=",delta_center," penetration=",max_depth," max_speed=",max_speed," upper=",upper," lower=",lower," stop=",rag.stop_reason)
 print("MOTION_CASES_DONE checks=",checks," failures=",failures)
 get_tree().quit(1 if failures else 0)
