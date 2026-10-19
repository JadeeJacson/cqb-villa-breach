extends SceneTree
func _initialize():call_deferred("run")
func run():
 var world:=Node3D.new();root.add_child(world)
 var floorbody:=StaticBody3D.new();var c:=CollisionShape3D.new();var s:=BoxShape3D.new();s.size=Vector3(40,.3,40);c.shape=s;floorbody.add_child(c);floorbody.position.y=-.15;world.add_child(floorbody)
 var actor=load("res://scripts/characters/v2/character_v2.gd").new();actor.position.y=.015;world.add_child(actor);await process_frame
 actor.animation_player.pause();actor.animation_player.seek(.37,true);actor.skeleton.force_update_all_bone_transforms()
 var rag=load("res://tests/ragdoll/diagnostics/long_probe.gd").new();actor.add_child(rag);rag.configure(actor.skeleton,actor.animation_player)
 for f in 6:await physics_frame
 rag.begin_death(Vector3.ZERO,"chest",Vector3(0,0,-18),rag.bodies.chest.global_position+Vector3(.03,.02,0))
 for f in 730:
  await physics_frame
  if f%60==0:
   var linear:=0.0;var angular:=0.0;var name:=""
   for b:PhysicalBone3D in rag.bodies.values():
    linear=maxf(linear,b.linear_velocity.length())
    if b.angular_velocity.length()>angular:angular=b.angular_velocity.length();name=b.name
   print("LONG_REST step=",f," time=",rag.elapsed," max_lin=",linear," max_ang=",angular," body=",name," rest=",rag.rest_elapsed)
  if rag.state=="frozen":break
 print("LONG_REST_DONE free_angles=",OS.get_environment("DIAG_FREE_ANGLES")," reason=",rag.stop_reason," elapsed=",rag.elapsed)
 world.free();quit()
