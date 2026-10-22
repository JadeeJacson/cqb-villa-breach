extends 'res://scripts/characters/ragdoll/death_showcase.gd'
## Stage31 real hit/explosion matrix. No production movement controller is used.
const Impact=preload('res://scripts/characters/ragdoll/death_impact.gd')
const Feedback=preload('res://scripts/characters/ragdoll/death_feedback.gd')
const Diagnostics=preload('res://scripts/characters/ragdoll/equipment_arm_diagnostics.gd')
var group:='gun'
var page:=0
var results:Array=[]
var tuning:Resource
func specs()->Array:
 if group=='gun':return [
  {'name':'Wall / front head','fixture':'wall','part':'head','dir':Vector3.BACK},
  {'name':'Furniture / rear head','fixture':'furniture','part':'head','dir':Vector3.FORWARD},
  {'name':'Stairs / left shin','fixture':'stairs','part':'shin_L','dir':Vector3.BACK},
  {'name':'Stairs / side head','fixture':'stairs','part':'head','dir':Vector3.RIGHT,'yaw':PI},
  {'name':'Strafe / right shin','fixture':'flat','part':'shin_R','dir':Vector3.BACK,'velocity':Vector3(-1.8,0,0)},
  {'name':'Backpedal / side head','fixture':'flat','part':'head','dir':Vector3.RIGHT,'velocity':Vector3(0,0,1.4)}]
 return [
  {'name':'Blast into wall','fixture':'wall','origin':Vector3(0,.12,-1.2)},
  {'name':'Furniture / partial cover','fixture':'cover','origin':Vector3(0,.12,-2)},
  {'name':'Stairs / blast below','fixture':'stairs','origin':Vector3(0,.55,-2.8)},
  {'name':'Stairs / blast behind','fixture':'stairs','origin':Vector3(0,1.4,2),'yaw':PI},
  {'name':'Foot-side blast','fixture':'flat','origin':Vector3(-.65,.12,0)},
  {'name':'Moving / blast rear','fixture':'flat','origin':Vector3(0,.12,1.4),'velocity':Vector3(-1.8,0,0)}]
func reset_suite(value:int)->void:
 busy=true;page=clampi(value,0,2);mode=2;auto_demo=true
 if is_instance_valid(registry):registry.clear_all()
 if is_instance_valid(fixtures):fixtures.queue_free();await get_tree().process_frame
 rows.clear();clock=0;ticks=0;ray_hits=0
 stats={'max_active':0,'deaths':0,'hit_reactions':0,'record_errors':0,'playback_errors':0}
 fixtures=Node3D.new();add_child(fixtures);registry=Registry.new();fixtures.add_child(registry)
 var env_group:=OS.get_environment('RAGDOLL_FIELD_GROUP')
 if env_group in ['gun','blast']:group=env_group
 box(Vector3(0,-.15,0),Vector3(30,.3,24),Color(.36,.42,.53))
 for i in 2:
  var spec:Dictionary=specs()[page*2+i];var offset:=Vector3((i*2-1)*2.25,0,0)
  if spec.fixture=='wall':box(offset+Vector3(0,1,.65),Vector3(2.4,2,.2),Color(.21,.28,.37))
  elif spec.fixture in ['furniture','cover']:
   box(offset+Vector3(0,.34,.65 if spec.fixture=='furniture' else -.65),Vector3(1.1,.68,.48),Color(.29,.23,.20))
  elif spec.fixture=='stairs':
   for step in 7:box(offset+Vector3(0,.085*(step+1),-.32*float(6-step)),Vector3(2.8,.17*(step+1),.32),Color(.43+.02*step,.47+.02*step,.53+.02*step))
   box(offset+Vector3(0,.595,.9),Vector3(2.8,1.19,1.48),Color(.50,.54,.60))
  var velocity:Vector3=spec.get('velocity',Vector3.ZERO)
  var at:Vector3=offset+Vector3(0,1.205 if spec.fixture=='stairs' else .015,.025 if spec.fixture=='stairs' else 0)
  await spawn(at-velocity*.8,velocity,.8,spec.name)
  var row:Dictionary=rows[-1];row['spec']=spec;row['offset']=offset;row['seed']=700+page*2+i
  row.actor.rotation.y=spec.get('yaw',0.0)
  row.actor.play_study_clip('ready_idle' if velocity.is_zero_approx() else 'walk_ready',.05)
  row.actor.animation_player.pause();row.actor.animation_player.seek(.05,true);row.actor.skeleton.force_update_all_bone_transforms()
  row.previous=Motion.capture(row.actor.skeleton,row.rag.bodies)
  if tuning!=null:
   var policy_error:String=tuning.apply(row.rag,row.tail,registry)
   if policy_error!='':row['error']=policy_error
  row['arm_samples']=Diagnostics.collect(row.actor);row['max_arm_world']=0.0;row['peak_speed']=0.0;row['max_core_depth']=0.0;row['attempts']=0
  var tag:=Label3D.new();tag.text=spec.name;tag.font_size=36;tag.pixel_size=.003;tag.position=at+Vector3(0,2.1,0);tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED;fixtures.add_child(tag)
  if group=='blast':
   var mesh:=MeshInstance3D.new();var sphere:=SphereMesh.new();sphere.radius=.09;sphere.height=.18;mesh.mesh=sphere;mesh.position=offset+spec.origin
   var mat:=StandardMaterial3D.new();mat.albedo_color=Color(.9,.4,.06);mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mesh.material_override=mat;fixtures.add_child(mesh)
 camera.position=Vector3(6.8,5.0,-9.4) if page==1 else Vector3(1.2,3.1,-9.8)
 camera.look_at(Vector3(0,1.5,-.35) if page==1 else Vector3(0,.85,0));label.add_theme_font_size_override('font_size',17)
 busy=false;update_label()
func shoot(index:int,lethal:bool=true)->bool:
 if busy:return false
 var row:Dictionary=rows[index]
 if row.rag.state!='animated' or row.attempts>0:return false
 row.attempts+=1
 var context:Dictionary
 if group=='gun':
  row.zones.sync_pose();var part:String=row.spec.part;var at:Vector3=Impact.center(row.rag,part);var dir:Vector3=row.spec.dir
  var query:=PhysicsRayQueryParameters3D.create(at-dir*1.2,at+dir*.15,1|32);query.collide_with_areas=true
  var hit:Dictionary=get_world_3d().direct_space_state.intersect_ray(query)
  if hit.is_empty() or not hit.collider is Area3D:row['error']='ray_occluded';return false
  var info:Dictionary=row.zones.describe_hit(hit.collider)
  if info.get('ragdoll_part','')!=part:row['error']='wrong_part_'+str(info);return false
  ray_hits+=1;context=Presenter.make_context(row.velocity,part=='head',part,{'position':hit.position,'direction':dir},2.4)
  context['death_effect']={'kind':'gun'}
 else:
  context=Presenter.make_context(row.velocity,false,'chest',{},0)
  context['death_effect']={'kind':'blast','origin':row.offset+row.spec.origin}
 if tuning!=null:
  context['death_effect']=tuning.effect(group,row.offset+row.spec.get('origin',Vector3.ZERO))
  if context.death_effect.has('error'):row['error']=context.death_effect.error;return false
 context['seed']=row.seed;context['bone_motion']=row.motion
 var error:String=row.presenter.present(context)
 if not error.is_empty():row['error']=error;return false
 row.zones.set_active(false);row.reaction.stop();registry.adopt(row.actor,row.presenter,row.tail);stats.deaths+=1
 row['audit']=row.presenter._context.get('impact_audit',{});row['weapon_audit']=row.presenter._context.get('weapon_blast_audit',{})
 if tuning==null or tuning.values.feedback:
  var feedback:=Feedback.new();row.tail.add_child(feedback);feedback.rag=row.rag;feedback.weapon=row.presenter.dropped_weapon;row['feedback']=feedback
  if group=='blast':feedback.blast(row.offset+row.spec.origin)
 return true
func update_label()->void:
 if not is_instance_valid(label):return
 label.text='FEEDBACK / FIELD | STAGE32 | '+group.to_upper()+' / DOUBLE\n'+('Wall / furniture' if page==0 else 'Stairs / both directions' if page==1 else 'Inherited motion / foot-side')+'\nBlast weapon impulse / contact dust / support-clipped blood'
func run_field(value:int,out:String='',first:int=0)->Dictionary:
 await reset_suite(value)
 var times:Array=[]
 for frame in 480:
  var start:=Time.get_ticks_usec();await get_tree().physics_frame;times.append(Time.get_ticks_usec()-start)
  for row in rows:
   if row.rag.state=='simulating':
    for body:PhysicalBone3D in row.rag.bodies.values():row.peak_speed=maxf(row.peak_speed,body.linear_velocity.length())
    if frame%12==0:
     var m:Dictionary=Diagnostics.measure(row.actor,row.rag,row.arm_samples,fixtures);row.max_arm_world=maxf(row.max_arm_world,m.world_depth)
   if _capture and row.tail.pool_created:row.tail._process(1.0/60.0)
  if not out.is_empty() and frame%6==0:RenderingServer.force_draw(false);get_viewport().get_texture().get_image().save_png(out+'/frame-%04d.png'%(first+frame/6))
 var result:={'group':group,'page':page,'deaths':stats.deaths,'ray_hits':ray_hits,'rows':[]}
 for row in rows:result.rows.append({'name':row.title,'state':row.rag.state,'reason':row.rag.stop_reason,'pool':row.tail.pool_created,'error':row.get('error',''),'peak_speed':row.peak_speed,'sampled_arm_world_depth':row.max_arm_world,'audit':row.get('audit',{}),'weapon_audit':row.get('weapon_audit',{}),'contacts':row.feedback.events.size() if row.has('feedback') else 0})
 return result
func capture_run()->void:
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out);results=[]
 for value in 3:results.append(await run_field(value,out,value*80))
 var f:=FileAccess.open(out+'/result.json',FileAccess.WRITE);f.store_string(JSON.stringify(results,'  '));print('FIELD_RESULT ',JSON.stringify(results));get_tree().quit()
func _unhandled_key_input(event:InputEvent)->void:
 if event is InputEventKey and event.pressed and not event.echo and not busy:
  if event.keycode==KEY_R:reset_suite(page)
  elif event.keycode==KEY_BRACKETRIGHT:reset_suite((page+1)%3)
