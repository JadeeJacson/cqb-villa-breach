extends 'res://scripts/characters/ragdoll/death_showcase.gd'
## Full isolated environment / inherited-motion regression gallery.
const Contacts=preload('res://scripts/characters/ragdoll/death_contacts.gd')
var case_index:=0
var gallery_result:Array=[]
func cases()->Array:
 return [
  {'name':'Wall / stationary front hit','at':Vector3(0,.015,.15),'velocity':Vector3.ZERO,'yaw':0.0,'hit':Vector3.BACK},
  {'name':'Furniture edge / moving front hit','at':Vector3(0,.015,-.30),'velocity':Vector3(0,0,.6),'yaw':0.0,'hit':Vector3.BACK},
  {'name':'Stairs / facing descent / rear hit','at':Vector3(0,1.205,.025),'velocity':Vector3.FORWARD,'yaw':0.0,'hit':Vector3.FORWARD},
  {'name':'Stairs / back to descent / front hit','at':Vector3(0,1.205,.025),'velocity':Vector3.FORWARD,'yaw':PI,'hit':Vector3.FORWARD},
  {'name':'Backpedal / front hit','at':Vector3(0,.015,0),'velocity':Vector3(0,0,1.4),'yaw':0.0,'hit':Vector3.BACK},
  {'name':'Strafe left / front hit','at':Vector3(0,.015,0),'velocity':Vector3(-1.8,0,0),'yaw':0.0,'hit':Vector3.BACK},
  {'name':'Strafe right / front hit','at':Vector3(0,.015,0),'velocity':Vector3(1.8,0,0),'yaw':0.0,'hit':Vector3.BACK}]
func reset_suite(value:int)->void:
 busy=true;case_index=clampi(value,0,6)
 if is_instance_valid(registry):registry.clear_all()
 if is_instance_valid(fixtures):fixtures.queue_free();await get_tree().process_frame
 rows.clear();clock=0;ticks=0;ray_hits=0;mode=2
 stats={'max_active':0,'deaths':0,'hit_reactions':0,'record_errors':0,'playback_errors':0}
 fixtures=Node3D.new();add_child(fixtures);registry=Registry.new();fixtures.add_child(registry)
 box(Vector3(0,-.15,0),Vector3(22,.3,18),Color(.31,.35,.41))
 if case_index==0:box(Vector3(0,1,.60),Vector3(2.5,2,.2),Color(.23,.30,.39))
 elif case_index==1:box(Vector3(0,.36,.72),Vector3(1.15,.72,.48),Color(.27,.22,.19))
 elif case_index in [2,3]:
  for step in 7:box(Vector3(0,.085*(step+1),-.32*float(6-step)),Vector3(2.8,.17*(step+1),.32),Color(.43+.02*step,.47+.02*step,.53+.02*step))
  box(Vector3(0,.595,.9),Vector3(2.8,1.19,1.48),Color(.50,.54,.60))
 var c:Dictionary=cases()[case_index]
 await spawn(c.at-c.velocity*.8,c.velocity,.8,c.name)
 var row:Dictionary=rows[0];row.actor.rotation.y=c.yaw
 row.actor.play_study_clip('ready_idle' if c.velocity.is_zero_approx() else 'walk_ready',.05)
 row.actor.animation_player.pause();row.actor.animation_player.seek(.05,true)
 row.actor.skeleton.force_update_all_bone_transforms();row.previous=Motion.capture(row.actor.skeleton,row.rag.bodies)
 row['hit_direction']=c.hit;row['seed']=4300+case_index
 camera.position=Vector3(4.6,3.8,-6) if case_index in [2,3] else Vector3(3.5,2.6,-4.7)
 camera.look_at(Vector3(0,1.4,-.55) if case_index in [2,3] else Vector3(0,.65,0))
 busy=false;update_label()
func update_label()->void:
 if not is_instance_valid(label):return
 label.text='ENVIRONMENT / INERTIA | STAGE25 | WIP\n'+str(cases()[case_index].name)+'\nFull move > hit > fall > drop > settle > blood\n'
 if not rows.is_empty():label.text+=rows[0].rag.state+' | '+rows[0].rag.stop_reason
func run_case(value:int,capture_dir:String='',start_frame:int=0)->Dictionary:
 await reset_suite(value)
 var peak_arm:=0.0;var peak_leg:=0.0;var end:={};var max_speed:=0.0
 for frame in 360:
  await get_tree().physics_frame
  var row:Dictionary=rows[0]
  if row.rag.state=='simulating':
   end=Contacts.measure(row.rag);peak_arm=maxf(peak_arm,end.arm);peak_leg=maxf(peak_leg,end.leg)
   for body:PhysicalBone3D in row.rag.bodies.values():max_speed=maxf(max_speed,body.linear_velocity.length())
  if is_instance_valid(row.tail) and row.tail.pool_created and _capture:row.tail._process(1.0/60.0)
  if not capture_dir.is_empty() and frame%6==0:
   RenderingServer.force_draw(false);get_viewport().get_texture().get_image().save_png(capture_dir+'/frame-%04d.png'%(start_frame+frame/6))
 var row:Dictionary=rows[0]
 return {'case':value,'name':cases()[value].name,'ray_hits':ray_hits,'deaths':stats.deaths,'state':row.rag.state,'reason':row.rag.stop_reason,'pool':row.tail.pool_created,'peak_arm':peak_arm,'peak_leg':peak_leg,'final_proxy':end,'max_speed':max_speed,'release_empty':row.rag.release_choice.is_empty()}
func capture_run()->void:
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out)
 var group:=OS.get_environment('RAGDOLL_GALLERY_GROUP');var indices:Array=[4,5,6] if group=='motion' else [0,1,2,3]
 var index:=0;gallery_result=[]
 for value in indices:
  gallery_result.append(await run_case(value,out,index));index+=60
 var f:=FileAccess.open(out+'/result.json',FileAccess.WRITE);f.store_string(JSON.stringify(gallery_result,'  '));f.close()
 print('ENVIRONMENT_RESULT ',JSON.stringify(gallery_result));get_tree().quit()
func _unhandled_key_input(event:InputEvent)->void:
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_R:reset_suite(case_index)
  elif event.keycode==KEY_BRACKETRIGHT:reset_suite((case_index+1)%7)
  elif event.keycode==KEY_BRACKETLEFT:reset_suite((case_index+6)%7)
