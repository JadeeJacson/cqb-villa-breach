extends 'res://scripts/characters/ragdoll/death_environment_showcase.gd'
## Close-up full stair chain; debug overlay identifies occluded arms, not a visual fix.
const Equipment=preload('res://scripts/characters/ragdoll/equipment_collision.gd')
const Diagnostics=preload('res://scripts/characters/ragdoll/equipment_arm_diagnostics.gd')
var gear_enabled:=true
var diagnostic_overlay:=false
var arm_samples:Array=[]
var overlays:Array=[]
func reset_suite(value:int)->void:
 await super.reset_suite(value)
 Equipment.set_enabled(rows[0].rag.bodies.chest,gear_enabled)
 Equipment.set_sleeve_enabled(rows[0].rag,gear_enabled)
 arm_samples=Diagnostics.collect(rows[0].actor)
 camera.position=Vector3(3.6,3.45,-4.8);camera.look_at(Vector3(0,1.45,-.65))
 label.add_theme_font_size_override('font_size',16)
 overlays=[]
 if diagnostic_overlay:
  for part in ['upperarm_L','forearm_L','hand_L','upperarm_R','forearm_R','hand_R']:
   var body:PhysicalBone3D=rows[0].rag.bodies[part];var c:CollisionShape3D=body.get_child(0);var shape:CapsuleShape3D=c.shape
   var mesh:=MeshInstance3D.new();var cap:=CapsuleMesh.new();cap.radius=shape.radius*.85;cap.height=shape.height;mesh.mesh=cap
   var mat:=StandardMaterial3D.new();mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.no_depth_test=true;mat.albedo_color=Color(1,.34,.06) if part.ends_with('_L') else Color(.03,.85,1);mesh.material_override=mat;fixtures.add_child(mesh);overlays.append([mesh,body,c])
 update_label()
func update_overlay()->void:
 var active:bool=rows[0].rag.state in ['simulating','frozen']
 for entry in overlays:entry[0].visible=active
 if not active:return
 var world:=Diagnostics.bone_world(rows[0].rag)
 for entry in overlays:
  var body:PhysicalBone3D=entry[1];var rag=rows[0].rag
  entry[0].global_transform=world[body.get_bone_id()]*body.body_offset*entry[2].transform
func update_label()->void:
 if not is_instance_valid(label):return
 label.text='STAIR ARMS / EQUIPMENT | STAGE27 | WIP\n'+str(cases()[case_index].name)+'\nFront carrier/pouch collision '+('ON' if gear_enabled else 'OFF')
 if diagnostic_overlay:label.text=label.text.get_slice('\n',0)+'\n'+str(cases()[case_index].name)+'\nX-RAY DIAGNOSTIC: orange LEFT / cyan RIGHT'
func run_stair(value:int,out:String='',start_frame:int=0)->Dictionary:
 await reset_suite(value)
 var peak_gear:=0;var peak_world:=0;var total_gear:=0;var sample_frames:=0;var total_world:=0;var max_gear_depth:=0.0;var max_world_depth:=0.0;var final:={};var worst_world:={}
 for frame in 420:
  await get_tree().physics_frame
  if frame%6==0:
   var row:Dictionary=rows[0]
   if row.rag.state=='simulating':
    final=Diagnostics.measure(row.actor,row.rag,arm_samples,fixtures);peak_gear=maxi(peak_gear,final.gear_gt1cm);peak_world=maxi(peak_world,final.world_gt1cm);total_gear+=final.gear_gt1cm;total_world+=final.world_gt1cm;sample_frames+=1;max_gear_depth=maxf(max_gear_depth,final.gear_depth)
    if final.world_depth>max_world_depth:max_world_depth=final.world_depth;worst_world={'bone':final.worst_world_bone,'frame':frame,'depth':final.world_depth}
   if row.tail.pool_created and _capture:row.tail._process(.1)
   if diagnostic_overlay:update_overlay()
   if not out.is_empty():RenderingServer.force_draw(false);get_viewport().get_texture().get_image().save_png(out+'/frame-%04d.png'%(start_frame+frame/6))
 var row:Dictionary=rows[0]
 return {'case':value,'gear_enabled':gear_enabled,'sampled_vertices':arm_samples.size(),'sampled_frames':sample_frames,'sum_gear_gt1cm':total_gear,'sum_world_gt1cm':total_world,'peak_gear_gt1cm':peak_gear,'peak_world_gt1cm':peak_world,'max_gear_depth':max_gear_depth,'max_world_depth':max_world_depth,'last_sample':final,'worst_world':worst_world,'state':row.rag.state,'reason':row.rag.stop_reason,'pool':row.tail.pool_created,'deaths':stats.deaths,'ray_hits':ray_hits}
func capture_run()->void:
 diagnostic_overlay=OS.get_environment('RAGDOLL_ARM_DIAGNOSTIC')=='1';gear_enabled=OS.get_environment('RAGDOLL_GEAR_BASELINE')!='1'
 var out:=OS.get_environment('RAGDOLL_CAPTURE_DIR');DirAccess.make_dir_recursive_absolute(out);var results:Array=[]
 results.append(await run_stair(2,out,0));results.append(await run_stair(3,out,70))
 var f:=FileAccess.open(out+'/result.json',FileAccess.WRITE);f.store_string(JSON.stringify(results,'  '));f.close();print('STAIR_ARMS_RESULT ',JSON.stringify(results));get_tree().quit()
