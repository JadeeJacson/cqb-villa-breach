extends 'res://scripts/characters/ragdoll/death_showcase.gd'
## Same standing pose and frontal ray, stage23 versus stage24, three matched seeds.
var release_seed:=100
func reset_suite(_value:int)->void:
 busy=true
 if is_instance_valid(registry):registry.clear_all()
 if is_instance_valid(fixtures):fixtures.queue_free();await get_tree().process_frame
 rows.clear();clock=0;ticks=0;ray_hits=0;mode=2
 stats={'max_active':0,'deaths':0,'hit_reactions':0,'record_errors':0,'playback_errors':0}
 fixtures=Node3D.new();add_child(fixtures);registry=Registry.new();fixtures.add_child(registry)
 box(Vector3(0,-.15,0),Vector3(22,.3,18),Color(.31,.35,.41))
 await spawn(Vector3(1.15,.015,0),Vector3.ZERO,.8,'baseline')
 await spawn(Vector3(-1.15,.015,0),Vector3.ZERO,.8,'seeded release')
 rows[0]['variation']=true;rows[0]['seed']=release_seed;rows[1]['seed']=release_seed
 rows[0].rag.release_strength=1.4;rows[1].rag.release_strength=1.4
 rows[0].rag.direction_strength=1.0;rows[0].rag.staged_support_enabled=false
 rows[1].rag.direction_strength=2.8;rows[1].rag.staged_support_enabled=true
 camera.position=Vector3(0,2.5,-5.4);camera.look_at(Vector3(0,.68,0))
 busy=false;update_label()
func update_label()->void:
 if not is_instance_valid(label):return
 label.text='STANDING DEATH | SAME POSE / SAME FRONT HIT\nLEFT: stage23       RIGHT: stronger / staged release | seed %d\nAsymmetric knees / relaxing waist | horizontal bias only\nReal physics / weapon drop / final-position blood'%release_seed
func capture_run()->void:
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out)
 var index:=0;var result:=[]
 for value in [100,101,102]:
  if value!=100:release_seed=value;await reset_suite(2)
  for frame in 360:
   await get_tree().physics_frame
   for row in rows:
    if is_instance_valid(row.tail) and row.tail.pool_created:row.tail._process(1.0/60.0)
   if frame%6==0:
    RenderingServer.force_draw(false)
    get_viewport().get_texture().get_image().save_png(out+'/frame-%04d.png'%index);index+=1
  var states:=[]
  for row in rows:states.append({'state':row.rag.state,'reason':row.rag.stop_reason,'choice':row.rag.release_choice,'pool':row.tail.pool_created})
  result.append({'seed':value,'ray_hits':ray_hits,'states':states})
 var file:=FileAccess.open(out+'/result.json',FileAccess.WRITE);file.store_string(JSON.stringify(result,'  '));file.close()
 print('RELEASE_SHOWCASE_RESULT ',JSON.stringify(result));get_tree().quit()
func _unhandled_key_input(event:InputEvent)->void:
 if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_R:
  release_seed+=1;reset_suite(2)
