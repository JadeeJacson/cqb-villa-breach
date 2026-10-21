extends SceneTree
const Release=preload('res://scripts/characters/ragdoll/death_release.gd')
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:
 for value in 128:
  var old:Dictionary=Release.plan(value,Vector3.ZERO,Vector3.BACK*2.4,1.4,true,1.0,false)
  var now:Dictionary=Release.plan(value,Vector3.ZERO,Vector3.BACK*2.4)
  check(old.lean==now.lean and old.knee==now.knee and old.support_left==now.support_left,'retain joint draw sequence')
  check(now.push_local.is_equal_approx(old.push_local*2.8),'amplitude independently stronger, same direction')
  check(now.second_delay-now.delay>=.05499 and now.second_delay-now.delay<=.14001,'bounded stagger')
  check(now.staged_support and not old.staged_support,'timing rollback explicit')
  check(is_equal_approx(now.linear_energy_cap,.56),'current central positive-energy cap')
  check(Release.waist_damping(old,0.0)==1.0 and Release.waist_damping(old,2.0)==1.0,'rollback damping unchanged')
  check(Release.waist_damping(now,.0)>1 and Release.waist_damping(now,.8)==.5,'brief resistance then release')
 for amount in [0.0,1.0,2.8,4.0]:
  var choice:Dictionary=Release.plan(100,Vector3.ZERO,Vector3.ZERO,1.4,true,amount)
  for mass_inverse in [.01,.1,1.0,5.0]:
   for velocity in [Vector3.ZERO,Vector3(10,-2,-4),Vector3(-10,3,5)]:
    var request:Vector3=choice.push_local
    var bounded:Vector3=Release.bounded_push(request,velocity,mass_inverse,choice.linear_energy_cap)
    check(bounded.length()<=request.length()+.0001 and bounded.y==0,'bounded horizontal impulse')
    check(velocity.dot(bounded)+.5*mass_inverse*bounded.length_squared()<=choice.linear_energy_cap+.00001,'variable energy cap honored')
 for invalid in [-1.0,4.01,NAN,INF]:check(Release.plan(100,Vector3.ZERO,Vector3.ZERO,1.4,true,invalid).is_empty(),'invalid direction strength rejected')
 for invalid in [-1.0,0.0,NAN,INF]:check(Release.bounded_push(Vector3.RIGHT,Vector3.ZERO,.1,invalid)==Vector3.ZERO,'invalid cap rejected')
 check(Release.waist_damping({},.4)==1.0,'unseeded / moving damping unchanged')
 print('RELEASE_STAGING ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
