extends 'res://scripts/characters/ragdoll/ragdoll_aftermath_lab.gd'
func capture_suite()->void:
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out)
 var index:=int(OS.get_environment('RAGDOLL_GIF_SAMPLE'))
 await reset_sample(index)
 for frame in 513:
  await get_tree().physics_frame
  # Fixed simulation dt, even when offscreen rendering is slower than real time.
  if is_instance_valid(aftermath) and aftermath.pool_created:aftermath._process(1.0/60.0)
  if frame%4==0:
   RenderingServer.force_draw(false)
   var result:=get_viewport().get_texture().get_image().save_png(out+'/frame-%04d.png'%frame)
   if result!=OK:push_error('AFTERMATH_SAVE '+str(result))
   print('AFTERMATH_FRAME ',frame,' state=',rag.state,' stop=',rag.stop_reason,' pool=',aftermath.pool_created)
 var f:=FileAccess.open(out+'/result.json',FileAccess.WRITE)
 var report:Dictionary=aftermath.snapshot();report['case']=samples[index].id;report['stop_time']=rag.elapsed;report['engine']=Engine.get_version_info().string
 f.store_string(JSON.stringify(report,'  '));f.close();get_tree().quit()
