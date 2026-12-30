extends Node3D
const Character=preload("res://scripts/characters/v2/character_v2.gd")
const Ragdoll=preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",label)
func _ready():call_deferred("run")
func spawn(at:Vector3)->Array:
 var actor=Character.new();actor.position=at;add_child(actor);await get_tree().process_frame
 actor.animation_player.pause();actor.animation_player.seek(.37,true);actor.skeleton.force_update_all_bone_transforms()
 var rag=Ragdoll.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=="","configure")
 return [actor,rag]
func run():
 var first:=await spawn(Vector3(0,10,0));var second:=await spawn(Vector3(3,10,0))
 var a=first[1];var b=second[1]
 var allowed:=0
 for part in a.bodies:
  var body:PhysicalBone3D=a.bodies[part]
  check(body.collision_layer==0 and not body.is_simulating_physics(),"inactive layer0 "+part)
  for other_part in a.bodies:
   if part==other_part:continue
   var other:PhysicalBone3D=a.bodies[other_part]
   var excepted:=body.get_collision_exceptions().has(other)
   var should_collide:=Ragdoll.self_collision_pair(part,other_part)
   check(excepted!=should_collide,"pair policy "+part+"/"+other_part)
   if should_collide:allowed+=1
  for foreign:PhysicalBone3D in b.bodies.values():
   check(body.get_collision_exceptions().has(foreign) and foreign.get_collision_exceptions().has(body),"different corpse excluded")
 check(allowed==50,"exactly16 arm/torso plus9 opposite-leg unordered pairs")
 for explicit in [["forearm_L","chest"],["hand_R","abdomen"],["upperarm_L","pelvis"]]:check(Ragdoll.arm_torso_pair(explicit[0],explicit[1]),"explicit allowed")
 for explicit in [["upperarm_L","chest"],["upperarm_L","forearm_L"],["chest","abdomen"],["thigh_L","pelvis"]]:check(not Ragdoll.arm_torso_pair(explicit[0],explicit[1]),"adjacent excluded")
 for l in ["thigh_L","shin_L","foot_L"]:
  for r in ["thigh_R","shin_R","foot_R"]:check(Ragdoll.leg_pair(l,r) and Ragdoll.leg_pair(r,l),"opposite-leg symmetric "+l+"/"+r)
 for explicit in [["thigh_L","shin_L"],["shin_R","foot_R"],["thigh_L","pelvis"],["thigh_R","abdomen"],["foot_L","chest"]]:check(not Ragdoll.leg_pair(explicit[0],explicit[1]),"leg adjacent/unrelated excluded")
 check(a.begin_death(Vector3.ZERO,"chest",Vector3.ZERO,Vector3.ZERO)=="","activate")
 for body:PhysicalBone3D in a.bodies.values():
  check(body.collision_layer==Ragdoll.ARM_SELF_LAYER and body.collision_mask==(5|Ragdoll.ARM_SELF_LAYER),"active private layer")
  check((body.collision_layer & (1|2|4|8|16))==0,"no world/player/npc/door/evidence pollution")
 a.freeze("manual")
 for body:PhysicalBone3D in a.bodies.values():check(body.collision_layer==0 and body.collision_mask==0,"frozen layer0")
 first[0].free();second[0].free()
 print("ARM_FILTERS_DONE checks=",checks," failures=",failures)
 get_tree().quit(1 if failures else 0)
