extends "res://scripts/characters/ragdoll/ragdoll_motion_lab.gd"
func capture_suite()->void:
 var out:=OS.get_environment("RAGDOLL_CAPTURE_DIR")
 DirAccess.make_dir_recursive_absolute(out)
 var index:=int(OS.get_environment("RAGDOLL_GIF_SAMPLE"))
 await reset_sample(index)
 var worst_arm:=0.0
 var worst_info:={}
 for frame in 333:
  await get_tree().physics_frame
  if OS.get_environment("RAGDOLL_CAPTURE_ARM_WORST")=="1" and rag.state=="simulating":
   var info:=_arm_proxy_depth()
   if float(info.depth)>worst_arm:
    worst_arm=info.depth;worst_info=info.duplicate();worst_info["capture_frame"]=frame;worst_info["time"]=rag.elapsed
    RenderingServer.force_draw(false)
    get_viewport().get_texture().get_image().save_png(out+"/diagnostic-arm-worst-%04d.png"%frame)
  if frame%4==0:
   RenderingServer.force_draw(false)
   var image:=get_viewport().get_texture().get_image()
   var result:=image.save_png(out+"/frame-%04d.png"%frame)
   if result!=OK:push_error("MOTION_GIF_SAVE "+str(result))
   print("MOTION_GIF_FRAME ",frame," state=",rag.state," reason=",rag.stop_reason," time=",rag.elapsed)
 if not worst_info.is_empty():
  var file:=FileAccess.open(out+"/arm-worst.json",FileAccess.WRITE)
  file.store_string(JSON.stringify(worst_info,"  "));file.close()
  print("ARM_RENDER_WORST ",JSON.stringify(worst_info))
 print("MOTION_GIF_DONE sample=",index)
 get_tree().quit()

func _arm_proxy_depth()->Dictionary:
 var result:={"depth":0.0,"pair":""}
 for arm in ["forearm_L","forearm_R","hand_L","hand_R"]:
  for torso in ["pelvis","abdomen","chest"]:
   var a:CollisionShape3D=rag.bodies[arm].get_child(0)
   var b:CollisionShape3D=rag.bodies[torso].get_child(0)
   var sa:CapsuleShape3D=a.shape;var sb:CapsuleShape3D=b.shape
   var ha:=maxf(0,sa.height*.5-sa.radius);var hb:=maxf(0,sb.height*.5-sb.radius)
   var points:=Geometry3D.get_closest_points_between_segments(a.global_position-a.global_basis.y*ha,a.global_position+a.global_basis.y*ha,b.global_position-b.global_basis.y*hb,b.global_position+b.global_basis.y*hb)
   var depth:=maxf(0,sa.radius+sb.radius-points[0].distance_to(points[1]))
   if depth>float(result.depth):result={"depth":depth,"pair":arm+"/"+torso}
 return result
