extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",label)
func _initialize():call_deferred("run")
func run():
 var path:="res://scripts/characters/ragdoll/joint_damping.gd"
 if not FileAccess.file_exists(path):check(false,"joint damper capability missing");finish();return
 var damper=load(path)
 var rng:=RandomNumberGenerator.new();rng.seed=20261019
 for i in 100:
  var omega:=Vector3(rng.randf_range(-20,20),rng.randf_range(-20,20),rng.randf_range(-20,20))
  var a:=Basis.from_euler(Vector3(rng.randf(),rng.randf(),rng.randf()))
  var b:=Basis.from_euler(Vector3(rng.randf(),rng.randf(),rng.randf()))
  var ia:=a*Basis.from_scale(Vector3(2,10,25))*a.transposed()
  var ib:=b*Basis.from_scale(Vector3(4,12,40))*b.transposed()
  for dt in [.008333333,.016666667,.033333333]:
   var j:Vector3=damper.impulse(omega,ia,ib,4.0,dt)
   var delta_energy:=j.dot(omega)+.5*j.dot(ia*j+ib*j)
   check(j.is_finite() and delta_energy<=.00001,"never inject energy "+str(i))
   check(j.dot(omega)<=0.0,"opposes relative motion "+str(i))
 check(damper.impulse(Vector3.ZERO,Basis.IDENTITY,Basis.IDENTITY,4.0,.016)==Vector3.ZERO,"no motion no torque")
 check(damper.impulse(Vector3.ONE,Basis.IDENTITY,Basis.IDENTITY,0.0,.016)==Vector3.ZERO,"disabled no torque")
 check(damper.impulse(Vector3.ONE,Basis.IDENTITY,Basis.IDENTITY,-1.0,.016)==Vector3.ZERO,"negative rejected")
 check(damper.impulse(Vector3(INF,0,0),Basis.IDENTITY,Basis.IDENTITY,1.0,.016)==Vector3.ZERO,"nonfinite rejected")
 var world:=Node3D.new();root.add_child(world)
 var pair:=[]
 for i in 2:
  var body:=RigidBody3D.new()
  body.mass=2.0 if i==0 else 5.0
  body.gravity_scale=0.0
  body.angular_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
  body.angular_damp=0.0
  body.collision_layer=0;body.collision_mask=0
  body.position=Vector3(i*3,4,0)
  body.rotation=Vector3(.3*i,.4,.2)
  var collider:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(.3,.4,.6);collider.shape=box;body.add_child(collider)
  world.add_child(body);pair.append(body)
 for i in 3:await physics_frame
 pair[0].angular_velocity=Vector3(4,2,-1)
 pair[1].angular_velocity=Vector3(-.3,.5,2)
 var a:=PhysicsServer3D.body_get_direct_state(pair[0].get_rid())
 var b:=PhysicsServer3D.body_get_direct_state(pair[1].get_rid())
 var ia:=a.inverse_inertia_tensor.inverse();var ib:=b.inverse_inertia_tensor.inverse()
 var momentum_before:=ia*a.angular_velocity+ib*b.angular_velocity
 var energy_before:=.5*(a.angular_velocity.dot(ia*a.angular_velocity)+b.angular_velocity.dot(ib*b.angular_velocity))
 damper.apply_pair(pair[0],pair[1],3.0,1.0/60.0)
 var momentum_after:=ia*a.angular_velocity+ib*b.angular_velocity
 var energy_after:=.5*(a.angular_velocity.dot(ia*a.angular_velocity)+b.angular_velocity.dot(ib*b.angular_velocity))
 print("REAL_DAMPER momentum_error=",momentum_after.distance_to(momentum_before)," energy_before=",energy_before," energy_after=",energy_after)
 check(momentum_after.distance_to(momentum_before)<.0001,"real pair conserves angular momentum")
 check(energy_after<energy_before,"real pair dissipates energy")
 check(pair[0].linear_velocity.is_zero_approx() and pair[1].linear_velocity.is_zero_approx(),"no fake translational push")
 world.free()
 finish()
func finish():
 print("JOINT_DAMPING_DONE checks=",checks," failures=",failures);quit(1 if failures else 0)
