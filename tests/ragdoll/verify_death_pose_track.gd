extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var Track=load('res://scripts/characters/ragdoll/death_pose_track.gd')
 var Puppet=load('res://scripts/characters/ragdoll/death_pose_puppet.gd')
 var Character=load('res://scripts/characters/v2/character_v2.gd')
 var Rag=load('res://scripts/characters/ragdoll/character_ragdoll.gd')
 var world:=Node3D.new();root.add_child(world)
 var actor=Character.new();actor.position.y=2;world.add_child(actor);await process_frame
 actor.animation_player.pause();actor.animation_player.seek(.37,true)
 var rag=Rag.new();actor.add_child(rag);check(rag.configure(actor.skeleton,actor.animation_player)=='','actual rig')
 check(rag.begin_death(Vector3(1,0,0),'chest',Vector3(0,0,2.4),Vector3(0,3,0))=='','actual death')
 var track=Track.new();track.capacity=4
 for i in 4:
  await physics_frame
  check(track.append(float(i),Track.capture(rag,actor,null,null))=='','capture '+str(i))
 var puppet=Puppet.new();world.add_child(puppet)
 check(puppet.configure(actor)=='not_visual_only','reject live actor before mutation')
 var copy=Character.new();world.add_child(copy);await process_frame
 check(puppet.configure(copy)=='','visual-only puppet')
 check(not copy.animation_player.active,'playback animation cannot autonomously advance')
 var original:Dictionary=rag.capture_pose()
 for i in 4:
  var state:Dictionary=track.sample(float(i));check(puppet.apply(state,Vector3(4,0,0))=='','sample pose '+str(i))
  for bone in copy.skeleton.get_bone_count():
   var row:Array=state.pose.poses[bone];var target:=Vector3(row[0],row[1],row[2])
   check(copy.skeleton.get_bone_pose_position(bone).distance_to(target)<.000001,'bone round trip')
 check(rag.capture_pose()==original and rag.state=='simulating','playback does not mutate source simulation')
 var mid:Dictionary=track.sample(1.5);check(Track.valid_frame(mid) and puppet.apply(mid)=='','interpolated pose valid')
 var malformed:Dictionary=mid.duplicate(true);malformed.pose.poses[3][0]=NAN
 var before:Transform3D=copy.global_transform
 check(track.append(4,malformed)=='invalid_frame' and puppet.apply(malformed)=='invalid_frame' and copy.global_transform==before,'malformed reject before root mutation')
 check(track.append(2,mid)=='invalid_time','out of order refused')
 var wrong:Dictionary=mid.duplicate(true);wrong.pose.rig_signature='wrong'
 check(track.append(4,wrong)=='rig_changed' and puppet.apply(wrong)=='snapshot_rest','different rig refused')
 check(track.append(4,track.frames[-1].state)=='','bounded append')
 check(track.frames.size()==4 and track.frames[0].time==1,'oldest pruned at bound')
 # Late persistent state must vanish when seeking backwards; no event replay required.
 var late:Dictionary=track.frames[-1].state.duplicate(true)
 late.pool_visible=true;late.pool_mesh=PlaneMesh.new();late.pool_transform=Transform3D.IDENTITY
 check(track.append(5,late)=='','late persistent visual recorded')
 check(puppet.apply(track.sample(5))=='' and puppet.pool.visible,'seek shows pool')
 check(puppet.apply(track.sample(2))=='' and not puppet.pool.visible,'backward seek removes pool')
 for i in 50:check(puppet.apply(track.sample(2+3*float(i%7)/6))=='','arbitrary scrub')
 check(not puppet._has_simulation(puppet),'no puppet physics areas or nav')
 track.clear();check(track.sample(0).is_empty(),'clear bounded track')
 rag.freeze('manual');world.free()
 print('DEATH_POSE_TRACK ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)
