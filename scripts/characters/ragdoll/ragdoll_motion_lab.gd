extends "res://scripts/characters/ragdoll/ragdoll_lab.gd"
## Dedicated motion suite; original 1-5 lab and historical capture remain unchanged.
const Cases=preload("res://scripts/characters/ragdoll/motion_cases.gd")
const Motion=preload("res://scripts/characters/ragdoll/death_motion.gd")
const PRE_ROLL_FRAMES:=30
var motion_ticks:=0
var previous_motion:Dictionary={}
var inherited_motion:Dictionary={}
var motion_error:=""
func _ready()->void:
 samples.append_array(Cases.samples())
 await super._ready()
 if OS.get_environment("RAGDOLL_CAPTURE_DIR").is_empty():await reset_sample(5)
func reset_sample(index:int)->void:
 await super.reset_sample(index)
 motion_ticks=0;inherited_motion={};previous_motion={};motion_error=""
 if index<5:return
 var row:Dictionary=samples[index]
 # Super builds floor and the actual V2 posed actor; motion fixture stays local.
 if row.stairs:
  for step in 7:
   make_box(Vector3(0,.085*(step+1),-.32*float(6-step)),Vector3(2.8,.17*(step+1),.32),Color(.42+.02*step,.46+.02*step,.52+.02*step))
  make_box(Vector3(0,.595,1),Vector3(2.8,1.19,1.68),Color(.48,.52,.58))
 actor.rotation.y=row.yaw
 actor.position=Vector3(0,row.height,.025 if row.stairs else 0)-Cases.world_velocity(row)*.5
 actor.animation_player.seek(.05,true)
 actor.skeleton.force_update_all_bone_transforms()
 previous_motion=Motion.capture(actor.skeleton,rag.bodies)
 camera.position=Vector3(4.6,3.8,-6.0) if row.stairs else Vector3(3.4,2.7,-4.2)
 camera.look_at(Vector3(0,1.65,-.65) if row.stairs else Vector3(0,.75,0))
func _physics_process(dt:float)->void:
 if sample_id<5 or _busy or not is_instance_valid(rag) or rag.state!="animated" or previous_motion.is_empty():return
 var row:Dictionary=samples[sample_id]
 actor.position+=Cases.world_velocity(row)*dt
 actor.animation_player.advance(dt)
 var current:=Motion.capture(actor.skeleton,rag.bodies)
 inherited_motion=Motion.derive(previous_motion,current,dt,Cases.world_velocity(row),rag.bodies)
 previous_motion=current
 motion_ticks+=1
 if inherited_motion.is_empty():motion_error="invalid pose velocity";return
 if motion_ticks>=PRE_ROLL_FRAMES:hit()
func hit()->void:
 if sample_id<5:super.hit();return
 if _busy or rag.state!="animated" or inherited_motion.is_empty():return
 var row:Dictionary=samples[sample_id]
 var hit_frame:Transform3D=previous_motion[row.part]
 var failure:String=rag.begin_death(Cases.world_velocity(row),row.part,Cases.world_impulse(row),hit_frame.origin+actor.global_basis*Vector3(.03,.02,0),inherited_motion)
 if not failure.is_empty():motion_error=failure;push_error(failure);return
 budget.admit(rag)
 if DeathWeapon.release(actor,fixtures,Cases.world_velocity(row),20261019+sample_id)==null:push_error("motion weapon release failed")
 print("MOTION_LAB_HIT ",row.id," world_velocity=",Cases.world_velocity(row)," world_impulse=",Cases.world_impulse(row)," inherited=",inherited_motion.size())
func _process(dt:float)->void:
 super._process(dt)
 if sample_id>=5 and is_instance_valid(rag):
  var row:Dictionary=samples[sample_id]
  label.text="V2 MOTION / INERTIA LAB | WIP\n[ / ] case   R: reset   Space: hit   D: damping\n%s\nv=%s m/s  J=%s N.s\n%s | stop=%s | %.2fs | %s" % [row.id,str(Cases.world_velocity(row)),str(Cases.world_impulse(row)),rag.state,rag.stop_reason,rag.elapsed,motion_error]
func _unhandled_key_input(event:InputEvent)->void:
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_BRACKETLEFT:reset_sample((sample_id-1+samples.size())%samples.size());return
  if event.keycode==KEY_BRACKETRIGHT:reset_sample((sample_id+1)%samples.size());return
 super._unhandled_key_input(event)
