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
 var actor=Character.new();add_child(actor);await get_tree().process_frame
 actor.animation_player.pause();actor.animation_player.seek(.37,true);actor.skeleton.force_update_all_bone_transforms()
 var rag=Ragdoll.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=="","configure")
 for entry:Dictionary in rag.profile.segments:
  if entry.joint!="hinge":continue
  var body:PhysicalBone3D=rag.bodies[String(entry.part)]
  var rig:Skeleton3D=actor.skeleton
  var id:=body.get_bone_id();var parent_id:=rig.get_bone_parent(id)
  while parent_id>=0 and not rag._is_physical_bone(rig.get_bone_name(parent_id)):parent_id=rig.get_bone_parent(parent_id)
  var origin:=rig.get_bone_global_pose(id).origin
  var upper:Vector3=(origin-rig.get_bone_global_pose(parent_id).origin).normalized()
  var lower:Vector3=(rig.get_bone_global_pose(rig.find_bone(entry.end_bone)).origin-origin).normalized()
  var bend:=rad_to_deg(acos(clampf(upper.dot(lower),-1,1)))
  var axis:Vector3=(rig.global_basis*upper.cross(lower)).normalized()
  var joint_basis:Basis=(body.global_transform*body.joint_offset).basis
  var prefix:="joint_constraints/" if body.joint_type==PhysicalBone3D.JOINT_TYPE_HINGE else "joint_constraints/z/"
  var lo:=float(body.get(prefix+"angular_limit_lower"));var hi:=float(body.get(prefix+"angular_limit_upper"))
  for target in [minf(130.0,bend+10.0),150.0,-10.0]:
   var child_candidate:=Basis(axis,deg_to_rad(target-bend))*joint_basis
   # GodotPhysics3D calculateAngleInfo uses B^-1*A (official source), not A^-1*B.
   var measured:=rad_to_deg((child_candidate.inverse()*joint_basis).get_euler(EULER_ORDER_XYZ).z)
   var accepted:=measured>=lo-.001 and measured<=hi+.001
   check(accepted==(target>=0 and target<=140),String(entry.part)+" anatomical target="+str(target)+" engine_angle="+str(measured)+" limits="+str(Vector2(lo,hi)))
 actor.free();print("JOINT_ANATOMY_DONE checks=",checks," failures=",failures);get_tree().quit(1 if failures else 0)
