extends Node3D
const Character=preload("res://scripts/characters/v2/character_v2.gd")
const Ragdoll=preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",label)
func _ready():call_deferred("run")
func run():
 var actor=Character.new();actor.position.y=10;add_child(actor);await get_tree().process_frame
 actor.animation_player.pause();actor.animation_player.seek(.37,true);actor.skeleton.force_update_all_bone_transforms()
 var rag=Ragdoll.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=="","configure")
 var supports:=false
 for method in rag.get_method_list():
  if method.name=="begin_death" and method.args.size()==5:supports=true
 check(supports,"per-bone velocity handoff API")
 if supports:
  var motion:={}
  var linear:=Vector3(-1.4,0,1.1)
  var spin:=Vector3(.2,.4,-.1)
  for part in rag.bodies:motion[part]={"linear":linear,"angular":spin}
  var bad:=motion.duplicate(true);bad.chest.angular=Vector3(INF,0,0)
  check(rag.call("begin_death",linear,"chest",Vector3.ZERO,Vector3.ZERO,bad)=="invalid_motion","reject nonfinite motion")
  check(rag.state=="animated" and actor.animation_player.active,"invalid motion transactional")
  bad=motion.duplicate(true);bad.erase(motion.keys()[0])
  check(rag.call("begin_death",linear,"chest",Vector3.ZERO,Vector3.ZERO,bad)=="invalid_motion","reject partial map")
  var target:PhysicalBone3D=rag.bodies.chest
  var impulse:=Vector3(0,0,2.4)
  check(rag.call("begin_death",linear,"chest",impulse,target.global_position,motion)=="","accept complete handoff")
  var momentum:=Vector3.ZERO
  for part in rag.bodies:
   var b:PhysicalBone3D=rag.bodies[part]
   var expected:Vector3=linear+(impulse/b.mass if part=="chest" else Vector3.ZERO)
   var actual:Vector3=PhysicsServer3D.body_get_state(b.get_rid(),PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
   check(actual.distance_to(expected)<.0001,"linear plus impulse "+part)
   check(b.angular_velocity.distance_to(spin)<.0001,"angular retained "+part)
   momentum+=b.mass*actual
  check(momentum.distance_to(linear*80.0+impulse)<.001,"momentum not doubled or overwritten")
  check(not actor.animation_player.active,"animation stops after handoff")
 actor.free()
 print("MOTION_HANDOFF_DONE checks=",checks," failures=",failures)
 get_tree().quit(1 if failures else 0)
