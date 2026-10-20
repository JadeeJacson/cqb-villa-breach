extends Node3D
## Standalone integration harness, NOT production Enemy/locomotion replacement.
const Character=preload('res://scripts/characters/v2/character_v2.gd')
const Rag=preload('res://scripts/characters/ragdoll/character_ragdoll.gd')
const Tail=preload('res://scripts/characters/ragdoll/death_aftermath.gd')
const Presenter=preload('res://scripts/characters/ragdoll/death_presenter.gd')
const Registry=preload('res://scripts/characters/ragdoll/death_registry.gd')
const Zones=preload('res://scripts/characters/ragdoll/bone_hit_zones.gd')
const Reaction=preload('res://scripts/characters/ragdoll/supported_hit_reaction.gd')
const Motion=preload('res://scripts/characters/ragdoll/death_motion.gd')
const Track=preload('res://scripts/characters/ragdoll/death_pose_track.gd')
const Puppet=preload('res://scripts/characters/ragdoll/death_pose_puppet.gd')
var fixtures:Node3D
var registry:Node
var rows:Array[Dictionary]=[]
var camera:Camera3D
var label:Label
var mode:=1
var clock:=0.0
var ticks:=0
var busy:=false
var ray_hits:=0
var track=Track.new()
var puppet:Node3D
var playback_time:=0.0
var playback_reverse:=false
var auto_demo:=true
var _capture:=false
var stats:= {'max_active':0,'deaths':0,'hit_reactions':0,'record_errors':0,'playback_errors':0}
func _ready()->void:
 _capture=not OS.get_environment('RAGDOLL_CAPTURE_DIR').is_empty()
 var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.075,.095,.13);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.72,.8,1);e.ambient_light_energy=.65;env.environment=e;add_child(env)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-55,-25,0);sun.light_energy=1.6;sun.shadow_enabled=true;add_child(sun)
 camera=Camera3D.new();camera.fov=46;add_child(camera)
 var canvas:=CanvasLayer.new();add_child(canvas);label=Label.new();label.position=Vector2(22,16);label.add_theme_font_size_override('font_size',19);canvas.add_child(label)
 var requested:=int(OS.get_environment('RAGDOLL_SHOWCASE'))
 await reset_suite(requested if requested in [1,2,3,4] else 1)
 if _capture:await capture_run()
func box(at:Vector3,size:Vector3,color:Color)->void:
 var body:=StaticBody3D.new();fixtures.add_child(body);body.position=at
 var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size;collision.shape=shape;body.add_child(collision)
 var mesh:=MeshInstance3D.new();var cube:=BoxMesh.new();cube.size=size;mesh.mesh=cube;var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.roughness=.9;mesh.material_override=mat;body.add_child(mesh)
func reset_suite(value:int)->void:
 busy=true
 if is_instance_valid(registry):registry.clear_all()
 if is_instance_valid(fixtures):fixtures.queue_free();await get_tree().process_frame
 rows.clear();track.clear();puppet=null;clock=0;ticks=0;ray_hits=0;mode=value
 stats={'max_active':0,'deaths':0,'hit_reactions':0,'record_errors':0,'playback_errors':0}
 fixtures=Node3D.new();fixtures.name='IsolatedDeathWorld';add_child(fixtures)
 registry=Registry.new();fixtures.add_child(registry)
 box(Vector3(0,-.15,0),Vector3(22,.3,18),Color(.31,.35,.41))
 if mode==1:
  box(Vector3(-2.6,1,.6),Vector3(2.0,2,.2),Color(.23,.30,.39))
  # Seven actual collision treads, plus top landing. No navigation / villa changes.
  for step in 7:box(Vector3(2.4,.085*(step+1),-.32*float(6-step)),Vector3(2.4,.17*(step+1),.32),Color(.43+.02*step,.47+.02*step,.53+.02*step))
  box(Vector3(2.4,.595,.9),Vector3(2.4,1.19,1.48),Color(.50,.54,.60))
  # Furniture edge in the centre lane.
  box(Vector3(.4,.36,.72),Vector3(1.15,.72,.48),Color(.27,.22,.19))
  await spawn(Vector3(-2.6,.015,.15),Vector3.ZERO,.8,'wall / chest')
  await spawn(Vector3(0,.015,-.7),Vector3(0,0,.6),1.5,'furniture / side')
  await spawn(Vector3(2.4,1.205,.06),Vector3(0,0,-1),2.2,'stairs / rear')
  camera.position=Vector3(7,5.4,-9.5);camera.look_at(Vector3(.1,.65,-.4))
 elif mode==2:
  for i in 8:await spawn(Vector3((i%4-1.5)*2.25,.015,(i/4)*2.8),Vector3.ZERO,1.0+i*.12,'unit '+str(i+1))
  camera.position=Vector3(8,7,-12);camera.look_at(Vector3(0,.45,1.0))
 elif mode==3:
  await spawn(Vector3(-1.8,.015,0),Vector3(-.8,0,0),.8,'recorded source')
  var copy=Character.new();fixtures.add_child(copy);await get_tree().process_frame
  puppet=Puppet.new();fixtures.add_child(puppet);var failure:String=puppet.configure(copy)
  if not failure.is_empty():push_error('SHOWCASE_PUPPET '+failure)
  copy.visible=false
  camera.position=Vector3(5.5,4,-7);camera.look_at(Vector3(0,.7,0))
 else:
  await spawn(Vector3(0,.015,0),Vector3.ZERO,3.2,'local reaction then lethal')
  camera.position=Vector3(2.5,2.0,-3.4);camera.look_at(Vector3(0,1,0))
 busy=false;update_label()
func spawn(at:Vector3,velocity:Vector3,death_time:float,title:String)->void:
 var actor=Character.new();fixtures.add_child(actor);actor.position=at
 await get_tree().process_frame
 actor.animation_player.pause();actor.animation_player.seek(.13,true)
 var rag=Rag.new();actor.add_child(rag);var failure:String=rag.configure(actor.skeleton,actor.animation_player)
 if not failure.is_empty():push_error('SHOWCASE_RIG '+failure);return
 var tail=Tail.new();fixtures.add_child(tail);tail.bind(rag)
 if _capture:tail.set_process(false)
 var presenter=Presenter.new();actor.add_child(presenter);failure=presenter.set_up(rag,actor,fixtures,registry.budget,tail)
 if not failure.is_empty():push_error('SHOWCASE_PRESENTER '+failure)
 var zones=Zones.new();actor.add_child(zones);failure=zones.configure(rag);zones.set_active(true)
 if not failure.is_empty():push_error('SHOWCASE_ZONES '+failure)
 var reaction=Reaction.new();actor.skeleton.add_child(reaction);reaction.configure(rag)
 # This laboratory writes AnimationPlayer manually. Your locomotion stack remains external.
 rows.append({'actor':actor,'rag':rag,'tail':tail,'presenter':presenter,'zones':zones,'reaction':reaction,'velocity':velocity,'death_time':death_time,'title':title,'previous':Motion.capture(actor.skeleton,rag.bodies),'motion':{},'record_start':-1.0})
func shoot(index:int,lethal:bool=true)->bool:
 if busy or index<0 or index>=rows.size():return false
 var row:Dictionary=rows[index]
 if not is_instance_valid(row.actor) or row.rag.state!='animated':return false
 row.zones.sync_pose()
 # Real short world-space weapon ray; world geometry can occlude it. No synthetic damage hit.
 var target:Vector3=row.zones.zones.chest.global_position
 var direction:Vector3=row.get('hit_direction',Vector3.BACK if not (mode==1 and index==2) else Vector3.FORWARD)
 var query:=PhysicsRayQueryParameters3D.create(target-direction*1.3,target+direction*.25,1|32);query.collide_with_areas=true
 var hit:Dictionary=get_world_3d().direct_space_state.intersect_ray(query)
 if hit.is_empty() or not hit.collider is Area3D:return false
 var info:Dictionary=row.zones.describe_hit(hit.collider)
 if info.is_empty():return false
 ray_hits+=1
 if not lethal:
  var part:String=info.ragdoll_part
  if part not in ['head','chest','upperarm_L','upperarm_R','forearm_L','forearm_R']:part='chest'
  if row.reaction.hit(part,direction,4.0)=='':stats.hit_reactions+=1
  return true
 var context:Dictionary=Presenter.make_context(row.velocity,info.is_head,info.ragdoll_part,{'position':hit.position,'direction':direction},2.4)
 context['bone_motion']=row.motion;context['seed']=row.get('seed',20261020+index);context['variation']=row.get('variation',true)
 row.zones.set_active(false)
 var failure:String=row.presenter.present(context)
 if not failure.is_empty():row.zones.set_active(true);push_error('SHOWCASE_HIT '+failure);return false
 row.reaction.stop()
 registry.adopt(row.actor,row.presenter,row.tail);row.record_start=clock;stats.deaths+=1;return true
func _physics_process(dt:float)->void:
 if busy:return
 clock+=dt;ticks+=1
 for i in rows.size():
  var row:Dictionary=rows[i]
  if not is_instance_valid(row.actor):continue
  if row.rag.state=='animated':
   row.actor.position+=row.velocity*dt;row.actor.animation_player.advance(dt)
   var now:=Motion.capture(row.actor.skeleton,row.rag.bodies)
   row.motion=Motion.derive(row.previous,now,dt,row.velocity,row.rag.bodies);row.previous=now
   row.zones.sync_pose()
   if auto_demo and clock>=row.death_time:shoot(i)
   elif auto_demo and mode==4 and ticks in [32,68,106]:shoot(i,false)
  elif mode==3 and ticks%2==0:
   var sample:Dictionary=Track.capture(row.rag,row.actor,row.presenter.dropped_weapon,row.tail)
   if track.append(clock-row.record_start,sample)!='':stats.record_errors+=1
 stats.max_active=maxi(stats.max_active,registry.budget.active_count())
 if mode==3 and is_instance_valid(puppet) and not track.frames.is_empty():
  # First follow latest, then deliberately rewind and play again. Same recorded states, no physics.
  var duration:float=track.frames[-1].time
  if clock<5.5:playback_time=duration
  elif clock<8.0:playback_time=maxf(0,duration-(clock-5.5)*2.0)
  else:playback_time=minf(duration,(clock-8.0)*1.2)
  puppet.visual.visible=true
  if puppet.apply(track.sample(playback_time),Vector3(4.5,0,0))!='':stats.playback_errors+=1
 update_label()
func update_label()->void:
 if not is_instance_valid(label):return
 var names:=['','ENVIRONMENT: wall / furniture / stairs','MULTI: 6 active target | 12 hard burst cap','STATE REPLAY: left visual-only | right live','HIT REACTION: supported upper body > lethal']
 label.text='V2 DEATH SYSTEM | INTEGRATION LAB
1 Environment  2 Multi  3 Replay  4 Reaction   R Restart
'+names[mode]+'
Deaths %d / %d | active %d | ray hits %d'%[stats.deaths,rows.size(),registry.budget.active_count(),ray_hits]
 if mode==3:label.text+='
Replay %.2fs | rewind after 5.5s | no re-simulation'%playback_time
 else:label.text+='
Real physics > drop > pose hold > final-position blood'
func _unhandled_key_input(event:InputEvent)->void:
 if busy or not event is InputEventKey or not event.pressed or event.echo:return
 if event.keycode in [KEY_1,KEY_2,KEY_3,KEY_4]:reset_suite(event.keycode-KEY_0)
 elif event.keycode==KEY_R:reset_suite(mode)
 elif event.keycode==KEY_SPACE:
  for i in rows.size():
   if shoot(i):break
func capture_run()->void:
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out)
 var length:=780 if mode==3 else 600
 for frame in length+1:
  await get_tree().physics_frame
  for row in rows:
   if is_instance_valid(row.tail) and row.tail.pool_created:row.tail._process(1.0/60.0)
  if frame%4==0:
   RenderingServer.force_draw(false)
   var error:=get_viewport().get_texture().get_image().save_png(out+'/frame-%04d.png'%frame)
   if error!=OK:push_error('SHOWCASE_SAVE '+str(error))
 var result:Dictionary=stats.duplicate();result['mode']=mode;result['ray_hits']=ray_hits;result['registry']=registry.snapshot();result['engine']=Engine.get_version_info().string
 result['states']=[]
 for row in rows:result.states.append({'title':row.title,'state':row.rag.state,'reason':row.rag.stop_reason,'pool':row.tail.pool_created})
 var file:=FileAccess.open(out+'/result.json',FileAccess.WRITE);file.store_string(JSON.stringify(result,'  '));file.close();print('SHOWCASE_RESULT ',JSON.stringify(result));get_tree().quit()
