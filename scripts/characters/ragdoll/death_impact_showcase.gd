extends 'res://scripts/characters/ragdoll/death_showcase.gd'
## Standalone real-physics blast/last-bullet gallery, not production damage integration.
const Impact=preload('res://scripts/characters/ragdoll/death_impact.gd')
@export_range(0,4,.1) var effect_gain:=1.0
@export_range(0,12,.1) var shin_multiplier:=5.0
@export_range(0,12,.1) var head_multiplier:=4.0
var flash:MeshInstance3D
var shock:MeshInstance3D
var smoke:MeshInstance3D
var blast_origin:=Vector3(0,.125,-2.0)
var group:='blast'
var page:=0
var entries:Array=[]
var markers:Array=[]
func reset_suite(value:int)->void:
 busy=true;page=value;auto_demo=true
 if is_instance_valid(registry):registry.clear_all()
 if is_instance_valid(fixtures):fixtures.queue_free();await get_tree().process_frame
 rows.clear();markers.clear();clock=0;ticks=0;ray_hits=0;mode=2
 stats={'max_active':0,'deaths':0,'hit_reactions':0,'record_errors':0,'playback_errors':0}
 fixtures=Node3D.new();add_child(fixtures);registry=Registry.new();fixtures.add_child(registry)
 box(Vector3(0,-.15,0),Vector3(30,.3,26),Color(.37,.43,.54))
 group=OS.get_environment('RAGDOLL_IMPACT_GROUP') if not OS.get_environment('RAGDOLL_IMPACT_GROUP').is_empty() else group
 if group=='blast':
  entries=[{'title':'NEAR 1.2m','part':'chest','at':Vector3(-.848528,.015,-1.151472),'distance':1.2},{'title':'MID 3.0m','part':'chest','at':Vector3(0,.015,1.0),'distance':3.0},{'title':'EDGE 5.2m','part':'chest','at':Vector3(3.676955,.015,1.676955),'distance':5.2}]
 else:
  if page==0:entries=[{'title':'LEFT SHIN x1','part':'shin_L','mult':1.0,'seed':100},{'title':'LEFT SHIN x5','part':'shin_L','mult':5.0,'seed':100},{'title':'RIGHT SHIN x5','part':'shin_R','mult':5.0,'seed':100}]
  elif page==1:entries=[{'title':'HEAD x4 / seed100','part':'head','mult':4.0,'seed':100},{'title':'HEAD x4 / seed101','part':'head','mult':4.0,'seed':101},{'title':'HEAD x4 / seed102','part':'head','mult':4.0,'seed':102}]
  else:entries=[{'title':'CHEST / unchanged','part':'chest','mult':5.0,'seed':101},{'title':'THIGH / unchanged','part':'thigh_L','mult':5.0,'seed':101},{'title':'HEAD x1 / baseline','part':'head','mult':1.0,'seed':101}]
 for i in entries.size():
  var spec:Dictionary=entries[i]
  if group=='gun' and spec.mult>1.0:
   spec.title=spec.title.replace('x5','x%.1f'%minf(12.0,shin_multiplier*effect_gain)).replace('x4','x%.1f'%minf(12.0,head_multiplier*effect_gain))
  var at:Vector3=spec.get('at',Vector3((i-1)*2.6,.015,0))
  await spawn(at,Vector3.ZERO,1.0,spec.title)
  var row:Dictionary=rows[-1];row['spec']=spec;row['seed']=spec.get('seed',101)
  row.actor.play_study_clip('ready_idle',.05);row.actor.animation_player.pause();row.actor.animation_player.seek(.05,true)
  row.actor.skeleton.force_update_all_bone_transforms()
  row.previous=Motion.capture(row.actor.skeleton,row.rag.bodies)
  var tag:=Label3D.new();tag.text=spec.title;tag.font_size=38;tag.pixel_size=.0030;tag.outline_size=6;tag.position=at+Vector3(0,2.15,0);fixtures.add_child(tag);tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
  if group=='blast':
   row['origin']=blast_origin
   var delta:Vector3=at-blast_origin;delta.y=0
   var line:=MeshInstance3D.new();var mesh:=CylinderMesh.new();mesh.top_radius=.012;mesh.bottom_radius=.012;mesh.height=delta.length();line.mesh=mesh;fixtures.add_child(line);line.position=(at+blast_origin)*.5;line.position.y=.022
   line.quaternion=Quaternion(Vector3.UP,delta.normalized())
   var mat:=StandardMaterial3D.new();mat.albedo_color=Color(.9,.5,.1);line.material_override=mat
 if group=='blast':
  marker(blast_origin,.09,Color(.20,.25,.10))
  flash=effect_sphere(blast_origin,Color(1,.5,.08));smoke=effect_sphere(blast_origin,Color(.25,.27,.3,.3))
  shock=MeshInstance3D.new();var torus:=TorusMesh.new();torus.inner_radius=.985;torus.outer_radius=1.0;shock.mesh=torus;fixtures.add_child(shock);shock.position=Vector3(blast_origin.x,.03,blast_origin.z)
  var mat:=StandardMaterial3D.new();mat.albedo_color=Color(1,.6,.15,.7);mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;shock.material_override=mat;shock.visible=false
 camera.position=Vector3(7.4,5.6,-10.0) if group=='blast' else Vector3(0,2.6,-7.3)
 camera.look_at(Vector3(.9,.7,-.1) if group=='blast' else Vector3(0,.85,0))
 label.add_theme_font_size_override('font_size',17)
 busy=false;update_label()
func marker(at:Vector3,radius:float,color:Color)->void:
 var visual:=MeshInstance3D.new();var mesh:=SphereMesh.new();mesh.radius=radius;mesh.height=radius*2;visual.mesh=mesh;visual.position=at;var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;visual.material_override=mat;fixtures.add_child(visual);markers.append(visual)
func shoot(index:int,lethal:bool=true)->bool:
 if busy:return false
 var row:Dictionary=rows[index]
 if row.rag.state!='animated':return false
 var spec:Dictionary=row.spec;var part:String=spec.part
 var position:Vector3=Impact.center(row.rag,part)
 var direction:=Vector3.BACK
 if group!='blast':
  row.zones.sync_pose()
  var query:=PhysicsRayQueryParameters3D.create(position-direction*1.1,position+direction*.12,1|32);query.collide_with_areas=true
  var hit:Dictionary=get_world_3d().direct_space_state.intersect_ray(query)
  if hit.is_empty() or not hit.collider is Area3D:push_error('IMPACT_RAY_MISSED '+part);return false
  var info:Dictionary=row.zones.describe_hit(hit.collider)
  if info.get('ragdoll_part','')!=part:push_error('IMPACT_RAY_WRONG_PART '+str(info));return false
  position=hit.position;ray_hits+=1
  marker(position,.055,Color(.98,.62,.12))
 var context:Dictionary=Presenter.make_context(Vector3.ZERO,part=='head',part,{'position':position,'direction':direction},2.4)
 context['seed']=row.seed;context['bone_motion']=row.motion
 context['death_effect']={'kind':'blast','origin':row.origin,'multiplier':effect_gain} if group=='blast' else {'kind':'gun','shin_multiplier':minf(12.0,(shin_multiplier if spec.mult>1 else 1.0)*(effect_gain if spec.mult>1 else 1.0)),'head_multiplier':minf(12.0,(head_multiplier if spec.mult>1 else 1.0)*(effect_gain if spec.mult>1 else 1.0))}
 var failure:String=row.presenter.present(context)
 if not failure.is_empty():push_error('IMPACT_PRESENT '+failure);return false
 row.zones.set_active(false);row.reaction.stop();registry.adopt(row.actor,row.presenter,row.tail);stats.deaths+=1
 row['audit']=row.presenter._context.get('impact_audit',{})
 return true
func effect_sphere(at:Vector3,color:Color)->MeshInstance3D:
 var mesh:=MeshInstance3D.new();var sphere:=SphereMesh.new();sphere.radius=1;sphere.height=2;mesh.mesh=sphere;mesh.position=at
 var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mesh.material_override=mat;fixtures.add_child(mesh);mesh.visible=false;return mesh
func _physics_process(dt:float)->void:
 super._physics_process(dt)
 if busy:return
 if group=='gun':
  for visual in markers:visual.visible=clock>=1.0 and clock<1.35
  return
 if not is_instance_valid(flash):return
 var age:=clock-1.0
 flash.visible=age>=0 and age<.18;shock.visible=age>=0 and age<.65;smoke.visible=age>=.08 and age<1.6
 if flash.visible:flash.scale=Vector3.ONE*maxf(.03,.7*(1.0-age/.18))
 if shock.visible:shock.scale=Vector3.ONE*maxf(.02,6.0*age/.65);shock.material_override.albedo_color.a=.6*(1.0-age/.65)
 if smoke.visible:smoke.scale=Vector3.ONE*(.25+age*.6);smoke.position=blast_origin+Vector3.UP*age*.45;smoke.material_override.albedo_color.a=.28*(1.0-age/1.6)
func update_label()->void:
 if not is_instance_valid(label):return
 label.text=('GRENADE RANGE | STAGE28 | WIP\nONE grenade / 1.2m near / 3.0m mid / 5.2m edge\nRange falloff / radial body impulses / world occlusion' if group=='blast' else 'LAST BULLET | STAGE29 | WIP\n'+['Shin: baseline x1 vs local x%.1f / both sides'%minf(12.0,shin_multiplier*effect_gain),'Head x%.1f: seeded back / side lean'%minf(12.0,head_multiplier*effect_gain),'Stable chest + thigh unchanged / head baseline'][clampi(page,0,2)])+'\nGain %.1f | +/- tune & restart | Real physics > drop > settle > blood'%effect_gain
func run_impact(value:int,out:String='',start_frame:int=0)->Dictionary:
 await reset_suite(value)
 var initial:Array=[];var max_shift:Array=[];var peak_speed:Array=[]
 for row in rows:initial.append(Impact.center(row.rag,'pelvis'));max_shift.append(0.0);peak_speed.append(0.0)
 for frame in 480:
  await get_tree().physics_frame
  for i in rows.size():
   var row:Dictionary=rows[i]
   if row.rag.state=='simulating':
    max_shift[i]=maxf(max_shift[i],Vector2(row.rag.bodies.pelvis.global_position.x-initial[i].x,row.rag.bodies.pelvis.global_position.z-initial[i].z).length())
    for body:PhysicalBone3D in row.rag.bodies.values():peak_speed[i]=maxf(peak_speed[i],body.linear_velocity.length())
   if row.tail.pool_created and _capture:row.tail._process(1.0/60.0)
  if not out.is_empty() and frame%6==0:RenderingServer.force_draw(false);get_viewport().get_texture().get_image().save_png(out+'/frame-%04d.png'%(start_frame+frame/6))
 var result:={'group':group,'page':value,'deaths':stats.deaths,'ray_hits':ray_hits,'rows':[]}
 for i in rows.size():
  var row:Dictionary=rows[i]
  result.rows.append({'title':row.spec.title,'audit':row.get('audit',{}),'max_pelvis_horizontal_displacement':max_shift[i],'peak_body_speed':peak_speed[i],'state':row.rag.state,'reason':row.rag.stop_reason,'pool':row.tail.pool_created})
 return result
func capture_run()->void:
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out);var results:Array=[]
 var pages:Array=[0] if group=='blast' else [0,1,2]
 for value in pages:results.append(await run_impact(value,out,value*80))
 var f:=FileAccess.open(out+'/result.json',FileAccess.WRITE);f.store_string(JSON.stringify(results,'  '));f.close();print('IMPACT_RESULT ',JSON.stringify(results));get_tree().quit()
func _unhandled_key_input(event:InputEvent)->void:
 if busy:return
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_R:reset_suite(page)
  elif event.keycode==KEY_BRACKETRIGHT:reset_suite((page+1)%3)
  elif event.keycode in [KEY_EQUAL,KEY_PLUS,KEY_MINUS]:
   effect_gain=clampf(effect_gain+(-.2 if event.keycode==KEY_MINUS else .2),0,4);reset_suite(page)
