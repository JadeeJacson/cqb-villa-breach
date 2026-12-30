extends 'res://scripts/characters/ragdoll/death_showcase.gd'
## Complete close-up settle and eight-death TTL/ownership demonstration.
var demo_mode:=1
var timeline:Array=[]
func reset_suite(value:int)->void:
 busy=true;demo_mode=clampi(value,1,2)
 if is_instance_valid(registry):registry.clear_all()
 if is_instance_valid(fixtures):fixtures.queue_free();await get_tree().process_frame
 rows.clear();clock=0;ticks=0;ray_hits=0;mode=2
 stats={'max_active':0,'deaths':0,'hit_reactions':0,'record_errors':0,'playback_errors':0}
 fixtures=Node3D.new();add_child(fixtures);registry=Registry.new();fixtures.add_child(registry)
 registry.configure_policy(8,9.0 if demo_mode==2 else 120.0,6,12)
 box(Vector3(0,-.15,0),Vector3(22,.3,18),Color(.31,.35,.41))
 if demo_mode==1:
  await spawn(Vector3(1.15,.015,0),Vector3.ZERO,.8,'settle damping OFF')
  await spawn(Vector3(-1.15,.015,0),Vector3.ZERO,.8,'settle damping ON')
  rows[0].tail.settle_damping_enabled=false
  rows[0]['seed']=502;rows[1]['seed']=502
  camera.position=Vector3(0,2.5,-5.4);camera.look_at(Vector3(0,.68,0))
 else:
  for i in 8:
   await spawn(Vector3((i%4-1.5)*2.25,.015,(i/4)*2.6),Vector3.ZERO,1.0+i*.1,'unit '+str(i+1))
   rows[i]['seed']=500+i
  camera.position=Vector3(7,5.4,-10);camera.look_at(Vector3(0,.5,1))
 busy=false;update_label()
func update_label()->void:
 if not is_instance_valid(label) or not is_instance_valid(registry):return
 var state:Dictionary=registry.snapshot()
 if demo_mode==1:
  label.text='SETTLE / LIFECYCLE | STAGE26 | WIP\nLEFT: settle damping OFF     RIGHT: ON\nSame seed / support-aware settle / no pose correction\n'
  if rows.size()==2:label.text+=rows[0].rag.state+' / '+rows[1].rag.state
 else:
  label.text='SETTLE / LIFECYCLE | STAGE26 | WIP\nEight deaths > grounded hold > complete TTL cleanup\nScene-owned gun / corpse / blood | demo TTL 9s\nDeaths %d | active %d | corpses %d | guns %d | pools %d'%[stats.deaths,state.active,state.corpses,state.weapons,state.pools]
func run_segment(value:int,frames:int,out:String='',start_frame:int=0)->Dictionary:
 await reset_suite(value)
 var max_active:=0;var peak_guns:=0;var peak_pools:=0;var early_frozen:=false;var at_6:={};var records:Array=[]
 for frame in frames:
  await get_tree().physics_frame
  var current:Dictionary=registry.snapshot();max_active=maxi(max_active,current.active);peak_guns=maxi(peak_guns,current.weapons);peak_pools=maxi(peak_pools,current.pools)
  for row in rows:
   if is_instance_valid(row.rag) and row.rag.state=='frozen' and row.rag.elapsed<1.2:early_frozen=true
   if is_instance_valid(row.tail) and row.tail.pool_created and _capture:row.tail._process(1.0/60.0)
  if frame==360:at_6=current.duplicate()
  if frame%60==0:records.append({'second':frame/60.0,'registry':current})
  if not out.is_empty() and frame%6==0:
   RenderingServer.force_draw(false);get_viewport().get_texture().get_image().save_png(out+'/frame-%04d.png'%(start_frame+frame/6))
 var states:Array=[]
 for row in rows:
  if is_instance_valid(row.rag):states.append({'state':row.rag.state,'reason':row.rag.stop_reason,'elapsed':row.rag.elapsed,'pool':row.tail.pool_created})
 return {'segment':value,'deaths':stats.deaths,'max_active':max_active,'peak_guns':peak_guns,'peak_pools':peak_pools,'early_frozen':early_frozen,'at6':at_6,'final':registry.snapshot(),'remaining_controllers':get_tree().get_nodes_in_group('isolated_v2_death_self_collision').size(),'states':states,'timeline':records}
func capture_run()->void:
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out)
 var result:Array=[];result.append(await run_segment(1,420,out));result.append(await run_segment(2,780,out,70))
 var f:=FileAccess.open(out+'/result.json',FileAccess.WRITE);f.store_string(JSON.stringify(result,'  '));f.close();print('LIFECYCLE_RESULT ',JSON.stringify(result));get_tree().quit()
func _unhandled_key_input(event:InputEvent)->void:
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_R:reset_suite(demo_mode)
  elif event.keycode in [KEY_1,KEY_2]:reset_suite(event.keycode-KEY_0)
