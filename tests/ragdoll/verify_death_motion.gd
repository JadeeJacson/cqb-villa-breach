extends SceneTree
const Motion=preload("res://scripts/characters/ragdoll/death_motion.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",label)
func _initialize():
 var bodies:={"a":PhysicalBone3D.new(),"b":PhysicalBone3D.new()}
 bodies.a.mass=20;bodies.b.mass=60
 var dt:=1.0/60.0
 for yaw in [0.0,.7,PI]:
  var rotation:=Basis(Vector3.UP,yaw)
  var before:={"a":Transform3D(rotation,rotation*Vector3(-.4,1,0)),"b":Transform3D(rotation,rotation*Vector3(.4,1,0))}
  var after:=before.duplicate()
  after.a=Transform3D(Basis(Quaternion(rotation*Vector3.RIGHT,.08))*rotation,before.a.origin+rotation*Vector3(.01,.02,0))
  after.b.origin+=rotation*Vector3(-.005,-.01,0)
  for local in [Vector3(0,0,1.5),Vector3(-1.8,0,0),Vector3(1.8,0,0),Vector3.ZERO]:
   var velocity:Vector3=rotation*local
   var result:=Motion.derive(before,after,dt,velocity,bodies)
   check(result.size()==2,"full map")
   check((result.a.linear*20.0+result.b.linear*60.0).distance_to(velocity*80.0)<.001,"mass-centered momentum")
   check(result.a.angular.distance_to(rotation*Vector3(4.8,0,0))<.001,"world spin/yaw covariance")
   check(result.a.linear.distance_to(result.b.linear)>.1,"retain articulation not uniform velocity")
 check(Motion.derive({}, {},dt,Vector3.ZERO,bodies).is_empty(),"missing frames")
 check(Motion.derive({}, {},0,Vector3.ZERO,bodies).is_empty(),"invalid timestep")
 var before:={"a":Transform3D.IDENTITY,"b":Transform3D.IDENTITY}
 var after:=before.duplicate();after.a.origin=Vector3(20,0,0)
 check(Motion.derive(before,after,dt,Vector3.ZERO,bodies).is_empty(),"reject teleport")
 for body in bodies.values():body.free()
 print("DEATH_MOTION_DONE checks=",checks," failures=",failures)
 quit(1 if failures else 0)
