extends "res://scripts/characters/ragdoll/ragdoll_motion_lab.gd"
var checks:=0
var failures:=0
var initial_depth:=0.0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",label)
func _ready():
 await super._ready()
 call_deferred("run")
func capsule(body:PhysicalBone3D)->Array:
 var c:CollisionShape3D=body.get_child(0)
 var s:CapsuleShape3D=c.shape
 var half:=maxf(0,s.height*.5-s.radius)
 return [c.global_position-c.global_basis.y*half,c.global_position+c.global_basis.y*half,s.radius]
func arm_depth()->Array:
 var depth:=0.0;var label:=""
 for arm in ["forearm_L","forearm_R","hand_L","hand_R"]:
  var a:=capsule(rag.bodies[arm])
  for torso in ["pelvis","abdomen","chest"]:
   var b:=capsule(rag.bodies[torso])
   var points:=Geometry3D.get_closest_points_between_segments(a[0],a[1],b[0],b[1])
   var overlap:float=maxf(0,a[2]+b[2]-points[0].distance_to(points[1]))
   if overlap>depth:depth=overlap;label=arm+"/"+torso
 return [depth,label]
func hit():
 if sample_id<5 or inherited_motion.is_empty():return
 super.hit()
 if rag.state=="simulating":initial_depth=float(arm_depth()[0])
func run():
 for index in range(5,samples.size()):
  await reset_sample(index)
  initial_depth=0
  var row:Dictionary=samples[index]
  var worst:=0.0;var worst_pair:="";var integral:=0.0;var arm_world:=0.0;var finite:=true;var worst_frame:=-1;var deep_frames:=0
  for frame in 300:
   await get_tree().physics_frame
   if rag.state=="animated":continue
   if rag.state=="frozen":break
   var info:=arm_depth()
   if info[0]>worst:worst=info[0];worst_pair=info[1];worst_frame=frame
   integral+=float(info[0])/60.0
   if info[0]>.025:deep_frames+=1
   for part in ["upperarm_L","upperarm_R","forearm_L","forearm_R","hand_L","hand_R"]:
    var b:PhysicalBone3D=rag.bodies[part]
    finite=finite and b.global_transform.is_finite() and b.linear_velocity.length()<15.0
    var c:CollisionShape3D=b.get_child(0)
    var q:=PhysicsShapeQueryParameters3D.new();q.shape=c.shape;q.transform=c.global_transform;q.collision_mask=5
    var points:=get_world_3d().direct_space_state.collide_shape(q,32)
    for i in range(0,points.size(),2):arm_world=maxf(arm_world,points[i].distance_to(points[i+1]))
  print("ARM_CLEARANCE ",row.id," initial=",initial_depth," max_self=",worst," pair=",worst_pair," worst_frame=",worst_frame," deep_frames=",deep_frames," overlap_time_integral=",integral," max_world=",arm_world," final_self=",arm_depth()[0]," stop=",rag.stop_reason)
  check(initial_depth<.002,row.id+" initial arms clear")
  check(worst<.025,row.id+" arm torso proxy overlap <2.5cm")
  check(float(arm_depth()[0])<.01,row.id+" final arm torso proxy overlap <1cm")
  check(finite,row.id+" no exploding arm")
 print("ARM_CLEARANCE_DONE checks=",checks," failures=",failures)
 get_tree().quit(1 if failures else 0)
