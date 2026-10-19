extends "res://scripts/characters/ragdoll/ragdoll_motion_lab.gd"
func capture_suite()->void:
 var out:=OS.get_environment("RAGDOLL_CAPTURE_DIR")
 DirAccess.make_dir_recursive_absolute(out)
 var index:=int(OS.get_environment("RAGDOLL_GIF_SAMPLE"))
 await reset_sample(index)
 for frame in 333:
  await get_tree().physics_frame
  if frame%4==0:
   RenderingServer.force_draw(false)
   var image:=get_viewport().get_texture().get_image()
   var result:=image.save_png(out+"/frame-%04d.png"%frame)
   if result!=OK:push_error("MOTION_GIF_SAVE "+str(result))
   print("MOTION_GIF_FRAME ",frame," state=",rag.state," reason=",rag.stop_reason," time=",rag.elapsed)
 print("MOTION_GIF_DONE sample=",index)
 get_tree().quit()
