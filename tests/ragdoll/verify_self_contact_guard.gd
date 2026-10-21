extends SceneTree
const Guard=preload('res://scripts/characters/ragdoll/self_contact_guard.gd')
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:
 for inverse in [.01,.1,1.0,10.0]:
  for speed in [-20.0,-3.0,-.1,0.0,.1,4.0]:
   for n in [Vector3.RIGHT,Vector3.UP,Vector3(1,2,3).normalized()]:
    var velocity:Vector3=n*speed+Vector3(0,0,.001)
    var j:Vector3=Guard.impulse(n,velocity,inverse)
    check(j.is_finite() and j.length()<=Guard.MAX_IMPULSE+.00001,'bounded contact impulse')
    check(j.dot(velocity)+.5*inverse*j.length_squared()<=.00001,'guard dissipates rather than injects energy')
    if speed>=0.0:check(j.is_zero_approx(),'no repulsion for separating pair')
 for invalid in [0.0,-1.0,NAN,INF]:check(Guard.impulse(Vector3.RIGHT,Vector3.LEFT,invalid)==Vector3.ZERO,'bad inertia rejected')
 check(Guard.impulse(Vector3.INF,Vector3.ZERO,1)==Vector3.ZERO,'nonfinite normal rejected')
 print('SELF_CONTACT_GUARD ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
