extends Node3D
const Character=preload("res://scripts/characters/v2/character_v2.gd")
const Drop=preload("res://scripts/characters/ragdoll/death_weapon.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;print("FAIL ",label)
func _ready():call_deferred("run")
func run():
 var floor_body:=StaticBody3D.new();var c:=CollisionShape3D.new();var b:=BoxShape3D.new();b.size=Vector3(100,.3,100);c.shape=b;floor_body.add_child(c);floor_body.position.y=-.15;add_child(floor_body)
 for clip in ["ready_idle","crouch_ready","walk_ready"]:
  var actor=Character.new();actor.initial_clip=clip;add_child(actor);await get_tree().process_frame
  actor.animation_player.pause();actor.animation_player.seek(.37,true);actor.skeleton.force_update_all_bone_transforms()
  var inherited:=Vector3(1.4,0,0)
  var before_children:=get_child_count()
  check(Drop.release(actor,self,Vector3(INF,0,0))==null,"invalid velocity rejected")
  check(get_child_count()==before_children and actor.weapon_meshes[0].visible,"invalid leaves source and scene")
  seed(12345)
  var expected_random:=randf()
  seed(12345)
  var dropped=Drop.release(actor,self,inherited,42)
  check(randf()==expected_random,"does not perturb global RNG")
  check(dropped!=null,"release "+clip)
  if dropped==null:actor.free();continue
  check(not actor.weapon_meshes[0].visible,"held gun hidden")
  check(dropped.get_child(0).skin==null,"dropped mesh unskinned")
  check(dropped.source_vertex_count>0,"real mesh vertices")
  check(dropped.linear_velocity.is_equal_approx(dropped.launch_velocity),"actual body inherits launch velocity")
  check(dropped.angular_velocity.is_equal_approx(dropped.launch_spin),"actual body receives spin")
  check(absf((dropped.launch_velocity-inherited).y-Drop.UP_SPEED)<.0001,"small upward delta")
  var horizontal:Vector3=dropped.launch_velocity-inherited;horizontal.y=0
  check(absf(horizontal.length()-Drop.OUTWARD_SPEED)<.0001,"bounded outward delta")
  check(dropped.launch_spin.length()<3.0,"bounded spin")
  var local_rng:=RandomNumberGenerator.new();local_rng.seed=42
  var expected_spin:=Vector3(local_rng.randf_range(-1.8,1.8),local_rng.randf_range(-1.2,1.2),local_rng.randf_range(-1.8,1.8))
  check(dropped.launch_spin.is_equal_approx(expected_spin),"seeded spin reproducible")
  check(Drop.release(actor,self,inherited,42)==null,"no duplicate release")
  var start:Vector3=dropped.global_position
  print("WEAPON_START ",clip," center=",start," size=",dropped.get_child(0).mesh.get_aabb().size," vertices=",dropped.source_vertex_count)
  check(start.distance_to(actor.global_position)<2.5,"bake near actor")
  var moved:=false;var finite:=true;var min_y:=100.0
  for i in 300:
   await get_tree().physics_frame
   moved=moved or dropped.global_position.distance_to(start)>.1
   finite=finite and dropped.global_transform.is_finite()
   min_y=minf(min_y,dropped.global_position.y)
  check(moved and finite,"actual independent physics "+clip)
  check(dropped.global_position.y>-.1,"not fallen through floor")
  print("WEAPON_END ",clip," at=",dropped.global_position," min_center_y=",min_y," sleeping=",dropped.sleeping)
  actor.free();check(is_instance_valid(dropped),"survives actor removal")
  dropped.free();await get_tree().process_frame
 print("WEAPON_DROP_DONE checks=",checks," failures=",failures)
 get_tree().quit(1 if failures else 0)
