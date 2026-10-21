extends 'res://scripts/characters/ragdoll/death_showcase.gd'
## Complete event-path stress. No fake ray-count; hit geometry is covered by field suite.
const Impact=preload('res://scripts/characters/ragdoll/death_impact.gd')
const Feedback=preload('res://scripts/characters/ragdoll/death_feedback.gd')
var page:=0
var results:Array=[]
var reasons:Dictionary={}
var duplicates_ok:=0
var cap_peak:=0
var errors:Array=[]
func reset_suite(value:int)->void:
 busy=true;page=clampi(value,0,2);mode=2;auto_demo=true
 if is_instance_valid(registry):registry.clear_all()
 if is_instance_valid(fixtures):fixtures.queue_free();await get_tree().process_frame
 rows.clear();clock=0;ticks=0;ray_hits=0;reasons.clear();errors.clear();duplicates_ok=0;cap_peak=0
 stats={'max_active':0,'deaths':0,'hit_reactions':0,'record_errors':0,'playback_errors':0}
 fixtures=Node3D.new();add_child(fixtures);registry=Registry.new();fixtures.add_child(registry)
 registry.configure_policy(12 if page==2 else 24,9.0,6,12)
 box(Vector3(0,-.15,1),Vector3(32,.3,28),Color(.36,.42,.53))
 var count:int=[8,16,24][page]
 for i in count:
  await spawn(Vector3((i%6-2.5)*2.2,.015,(i/6)*2.5),Vector3.ZERO,.8+i*.10 if page==0 else .8,'unit '+str(i+1))
  var row:Dictionary=rows[-1];row['seed']=1000+i
  row.rag.frozen.connect(func(reason:String):reasons[reason]=int(reasons.get(reason,0))+1)
 camera.position=Vector3(9,10,-15);camera.look_at(Vector3(0,.4,2));label.add_theme_font_size_override('font_size',17)
 busy=false;update_label()
func shoot(index:int,lethal:bool=true)->bool:
 if busy:return false
 var row:Dictionary=rows[index]
 if not is_instance_valid(row.actor) or row.rag.state!='animated':return false
 var part:String='head' if index%3==0 else 'shin_L' if index%3==1 else 'chest'
 var context:=Presenter.make_context(Vector3.ZERO,part=='head',part,{'position':Impact.center(row.rag,part),'direction':Vector3.BACK},2.4)
 context['seed']=row.seed;context['bone_motion']=row.motion
 context['death_effect']={'kind':'blast','origin':row.actor.global_position+Vector3(0,.12,-1.2)} if index%3==2 else {'kind':'gun'}
 var error:String=row.presenter.present(context)
 if error!='':errors.append(error);return false
 row.zones.set_active(false);row.reaction.stop()
 var gun=row.presenter.dropped_weapon;var id:int=registry.adopt(row.actor,row.presenter,row.tail)
 var duplicate:String=row.presenter.present(context)
 if duplicate=='already_presented' and row.presenter.dropped_weapon==gun and registry.adopt(row.actor,row.presenter,row.tail)==id:duplicates_ok+=1
 else:errors.append('duplicate_not_idempotent')
 var feedback:=Feedback.new();row.tail.add_child(feedback);feedback.rag=row.rag;feedback.weapon=gun
 if index%3==2:feedback.blast(context.death_effect.origin)
 cap_peak=maxi(cap_peak,registry.entries.size());stats.deaths+=1;return true
func update_label()->void:
 if not is_instance_valid(label) or not is_instance_valid(registry):return
 var snapshot:Dictionary=registry.snapshot()
 label.text='STRESS / LIFECYCLE | STAGE34 | '+['8 staggered','16 same-tick / hard12','24 same-tick / corpse12'][page]+'\nDeaths %d | active %d (soft6 / hard12) | kits %d'%[stats.deaths,snapshot.active,snapshot.corpses]+'\nDuplicate checks %d | corpse / gun / blood TTL9s | complete cleanup'%duplicates_ok
func run_stress(value:int,out:String='',first:int=0)->Dictionary:
 await reset_suite(value)
 var physics_ms:Array=[];var frame_ms:Array=[];var max_nodes:=0;var previous:=Time.get_ticks_usec();var memory_before:=Performance.get_monitor(Performance.MEMORY_STATIC)
 var mid:Dictionary={};var velocities_finite:=true
 for frame in 720:
  await get_tree().physics_frame
  var now:=Time.get_ticks_usec();frame_ms.append((now-previous)/1000.0);previous=now
  physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0);max_nodes=maxi(max_nodes,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
  for row in rows:
   if not is_instance_valid(row.actor):continue
   if row.rag.state=='simulating':
    for body:PhysicalBone3D in row.rag.bodies.values():velocities_finite=velocities_finite and body.global_transform.is_finite() and body.linear_velocity.is_finite() and body.linear_velocity.length()<35
   if _capture and row.tail.pool_created:row.tail._process(1.0/60)
  if frame==420:mid=registry.snapshot()
  if not out.is_empty() and frame%6==0:RenderingServer.force_draw(false);get_viewport().get_texture().get_image().save_png(out+'/frame-%04d.png'%(first+frame/6))
 var orphan_feedback:=0;var live_owned:=0
 for row in rows:
  for key in ['actor','tail']:
   if is_instance_valid(row[key]):live_owned+=1
 physics_ms.sort();frame_ms.sort()
 return {'page':page,'requested':[8,16,24][page],'deaths':stats.deaths,'max_active':stats.max_active,'max_kits':cap_peak,'duplicates_ok':duplicates_ok,'finite_bounded':velocities_finite,'errors':errors.duplicate(),'reasons':reasons.duplicate(),'mid':mid,'final':registry.snapshot(),'live_owned_nodes':live_owned,'physics_ms_p50':physics_ms[360],'physics_ms_p95':physics_ms[684],'physics_ms_max':physics_ms[-1],'wall_interval_ms_p95':frame_ms[684],'max_nodes':max_nodes,'nodes_after':Performance.get_monitor(Performance.OBJECT_NODE_COUNT),'memory_before':memory_before,'memory_after':Performance.get_monitor(Performance.MEMORY_STATIC),'measurement':'Engine monitor under isolated sandbox; wall interval includes scheduling/capture, NOT target-GPU certification'}
func capture_run()->void:
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out);results=[]
 for value in 3:results.append(await run_stress(value,out,value*120))
 var f:=FileAccess.open(out+'/result.json',FileAccess.WRITE);f.store_string(JSON.stringify(results,'  '));print('STRESS_RESULT ',JSON.stringify(results));get_tree().quit()
func _unhandled_key_input(event:InputEvent)->void:
 if event is InputEventKey and event.pressed and not event.echo and not busy:
  if event.keycode==KEY_R:reset_suite(page)
  elif event.keycode==KEY_BRACKETRIGHT:reset_suite((page+1)%3)
