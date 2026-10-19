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
 for clip in ["crouch_ready","walk_ready","aim_idle"]:
  var actor=Character.new();add_child(actor);await get_tree().process_frame
  actor.animation_player.pause();actor.animation_player.seek(.1,true);actor.skeleton.force_update_all_bone_transforms()
  var rag=Ragdoll.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=="","configure")
  actor.play_study_clip(clip,0.0)
  actor.animation_player.advance(.83)
  actor.animation_player.pause()
  actor.position=Vector3(2,4,3);actor.rotation.y=.7
  actor.skeleton.force_update_all_bone_transforms()
  for b:PhysicalBone3D in rag.bodies.values():b.gravity_scale=0.0
  var before:=[]
  for i in actor.skeleton.get_bone_count():before.append(actor.skeleton.get_bone_global_pose(i))
  check(rag.begin_death(Vector3.ZERO,"chest",Vector3.ZERO,actor.global_position)=="","begin after animation/root change")
  var start:=[]
  for b:PhysicalBone3D in rag.bodies.values():start.append(b.global_transform)
  var max_motion:=0.0;var max_speed:=0.0;var max_spin:=0.0
  for frame in 12:
   await get_tree().physics_frame
   for i in rag.bodies.size():
    var b:PhysicalBone3D=rag.bodies.values()[i]
    max_motion=maxf(max_motion,b.global_position.distance_to(start[i].origin))
    max_speed=maxf(max_speed,b.linear_velocity.length())
    max_spin=maxf(max_spin,b.angular_velocity.length())
  print("LIVE_HANDOFF ",clip," motion=",max_motion," speed=",max_speed," spin=",max_spin)
  check(max_motion<.002,clip+" no ghost impulse position")
  check(max_speed<.01,clip+" no ghost linear speed")
  check(max_spin<.02,clip+" no ghost spin")
  actor.free();await get_tree().process_frame
 print("LIVE_HANDOFF_DONE checks=",checks," failures=",failures)
 get_tree().quit(1 if failures else 0)
