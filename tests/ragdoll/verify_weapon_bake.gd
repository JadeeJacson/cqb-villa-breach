extends Node3D
const Character=preload("res://scripts/characters/v2/character_v2.gd")
const Drop=preload("res://scripts/characters/ragdoll/death_weapon.gd")
func _ready():call_deferred("run")
func run():
 var failures:=0
 for clip in ["ready_idle","crouch_ready","walk_ready"]:
  var actor=Character.new();actor.initial_clip=clip;add_child(actor)
  for f in 3:await get_tree().process_frame
  actor.animation_player.pause();actor.animation_player.seek(.37,true);actor.skeleton.force_update_all_bone_transforms()
  RenderingServer.force_draw(false)
  await get_tree().process_frame
  var source:MeshInstance3D=actor.weapon_meshes[0]
  var reference:=source.bake_mesh_from_current_skeleton_pose()
  if reference==null:failures+=1;actor.free();continue
  var dropped=Drop.release(actor,self,Vector3.ZERO,42)
  if dropped==null:failures+=1;actor.free();continue
  var max_error:=0.0
  for surface in reference.get_surface_count():
   var a:PackedVector3Array=reference.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
   var b:PackedVector3Array=dropped.get_child(0).mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
   if a.size()!=b.size():failures+=1;continue
   for i in a.size():max_error=maxf(max_error,(source.global_transform*a[i]).distance_to(dropped.global_transform*b[i]))
  print("GPU_CPU_WEAPON ",clip," max_world_error_m=",max_error)
  if max_error>.002:failures+=1
  actor.free();dropped.free()
 print("WEAPON_BAKE_DONE samples=3 failures=",failures)
 get_tree().quit(1 if failures else 0)
