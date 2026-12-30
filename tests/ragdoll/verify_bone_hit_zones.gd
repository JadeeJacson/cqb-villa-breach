extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var Zones=load('res://scripts/characters/ragdoll/bone_hit_zones.gd')
 var Character=load('res://scripts/characters/v2/character_v2.gd')
 var Rag=load('res://scripts/characters/ragdoll/character_ragdoll.gd')
 var world:=Node3D.new();root.add_child(world)
 var actor=Character.new();world.add_child(actor);await process_frame;actor.animation_player.pause();actor.animation_player.seek(.37,true)
 var rag=Rag.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','configure rig')
 var zones=Zones.new();world.add_child(zones)
 check(zones.configure(rag,0)=='invalid_layer' and zones.zones.is_empty(),'reject invalid setup transactionally')
 check(zones.configure(rag)=='','configure zones')
 check(zones.zones.size()==16,'one Area per physical segment')
 check(not zones.active,'explicit opt in only')
 check(zones.set_active(true),'enable living hits')
 for part:String in zones.zones:
  var area:Area3D=zones.zones[part];var body:PhysicalBone3D=rag.bodies[part]
  check(area.collision_layer==32 and area.collision_mask==0,'only existing hit layer '+part)
  check(area.get_child(0).shape!=body.get_child(0).shape,'shape isolated '+part)
  check(zones.describe_hit(area).ragdoll_part==part,'exact segment '+part)
  check(area.get_meta('part') in ['head','torso','limb_arm','limb_leg'],'legacy damage tags '+part)
 # Actual physics ray to head, then non-static pose update.
 for frame in 3:await physics_frame
 var head:Vector3=zones.zones.head.global_position
 var query:=PhysicsRayQueryParameters3D.create(head+Vector3(0,0,-.3),head+Vector3(0,0,.3),32);query.collide_with_areas=true;query.collide_with_bodies=false
 var hit:Dictionary=world.get_world_3d().direct_space_state.intersect_ray(query)
 check(not hit.is_empty() and zones.describe_hit(hit.collider).is_head,'real ray resolves head')
 actor.position+=Vector3(2,0,1);actor.animation_player.seek(.8,true);zones.sync_pose()
 check(zones.zones.head.global_position.distance_to(head)>1.5,'follow moved posed skeleton')
 var unknown:=Area3D.new();check(zones.describe_hit(unknown).is_empty(),'foreign collider rejected');unknown.free()
 check(rag.begin_death(Vector3.ZERO,'chest',Vector3.ZERO,head)=='','begin death')
 zones.sync_pose()
 check(not zones.active and not zones.set_active(true),'dead zones cannot reactivate')
 for area:Area3D in zones.zones.values():check(area.collision_layer==0,'dead area disabled')
 check(zones.describe_hit(zones.zones.head).is_empty(),'stale ray cannot damage corpse')
 rag.freeze('manual');world.free()
 print('BONE_HIT_ZONES ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
