extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",label)
func _initialize():call_deferred("run")
func run():
 var path:="res://tests/ragdoll/experiments/contact_resistance.gd"
 if not FileAccess.file_exists(path):check(false,"contact resistance capability missing");finish();return
 var helper=load(path);var rng:=RandomNumberGenerator.new();rng.seed=20261020
 for i in 100:
  var omega:=Vector3(rng.randf_range(-15,15),rng.randf_range(-15,15),rng.randf_range(-15,15))
  var rotate:=Basis.from_euler(Vector3(rng.randf(),rng.randf(),rng.randf()))
  var inv:=rotate*Basis.from_scale(Vector3(2,15,100))*rotate.transposed()
  var normal_impulse:=rng.randf_range(0,30);var length:=.005
  var j:Vector3=helper.impulse(omega,inv,normal_impulse,length)
  check(j.is_finite() and j.dot(omega)+.5*j.dot(inv*j)<=.00001,"dissipates energy "+str(i))
  check(j.length()<=normal_impulse*length+.000001,"bounded by normal load "+str(i))
 check(helper.impulse(Vector3.ONE,Basis.IDENTITY,0,.005)==Vector3.ZERO,"airborne no torque")
 check(helper.impulse(Vector3.ONE,Basis.IDENTITY,1,0)==Vector3.ZERO,"disabled no torque")
 check(helper.impulse(Vector3.ZERO,Basis.IDENTITY,1,.005)==Vector3.ZERO,"stationary no torque")
 check(helper.impulse(Vector3(INF,0,0),Basis.IDENTITY,1,.005)==Vector3.ZERO,"nonfinite rejected")
 await real_contacts(helper)
 finish()
func real_contacts(helper):
 var world:=Node3D.new();root.add_child(world)
 var floorbody:=StaticBody3D.new();var fc:=CollisionShape3D.new();var fs:=BoxShape3D.new();fs.size=Vector3(10,.3,10);fc.shape=fs;floorbody.add_child(fc);floorbody.position.y=-.15;world.add_child(floorbody)
 var bodies:=[]
 for i in 3:
  var body:=RigidBody3D.new();body.mass=1.0;body.angular_damp_mode=RigidBody3D.DAMP_MODE_REPLACE;body.angular_damp=0.0;body.position=Vector3(i*2,.101 if i<2 else 3,0);body.gravity_scale=1.0 if i<2 else 0.0;body.collision_layer=0;body.collision_mask=1;body.max_contacts_reported=8
  var c:=CollisionShape3D.new();var sphere:=SphereShape3D.new();sphere.radius=.1;c.shape=sphere;body.add_child(c);world.add_child(body);bodies.append(body)
 for f in 4:await physics_frame
 for b in bodies:b.angular_velocity=Vector3(0,3,0)
 var applied:=0.0;var airborne:=0.0
 for f in 30:
  await physics_frame
  applied+=helper.apply(bodies[0],.005);airborne+=helper.apply(bodies[2],.005)
 print("REAL_CONTACT resistance_spin=",bodies[0].angular_velocity.length()," control_spin=",bodies[1].angular_velocity.length()," airborne_spin=",bodies[2].angular_velocity.length()," applied=",applied," airborne_torque=",airborne)
 check(applied>0,"actual grounded body receives resisting torque")
 check(bodies[0].angular_velocity.length()<.5,"real grounded spin decreases")
 check(bodies[1].angular_velocity.length()>2.5,"control sphere retains point-contact spin")
 check(airborne==0.0 and absf(bodies[2].angular_velocity.length()-3)<.001,"airborne body unchanged")
 check(Vector2(bodies[0].position.x,bodies[0].position.z).length()<.001,"no planar COM push")
 world.free()
func finish():print("CONTACT_RESISTANCE_DONE checks=",checks," failures=",failures);quit(1 if failures else 0)
