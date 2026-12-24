extends SceneTree
## Test the actual alarm-radio decoration rather than a drawn UI mockup.
const C:=preload("res://scripts/props/prop_clutter.gd")
const G:=preload("res://scripts/props/props_geo.gd")
const Wall:=preload("res://scripts/props/prop_wall.gd")
const GLYPHS:=["1111110","0110000","1101101","1111001","0110011","1011011","1011111","1110000","1111111","1111011"]
const X:=[-.035,-.014,.014,.035]
const CENTERS:=[Vector2(0,.014),Vector2(.006,.007),Vector2(.006,-.007),Vector2(0,-.014),Vector2(-.006,-.007),Vector2(-.006,.007),Vector2.ZERO]
var checks:=0
var failed:=0
func _initialize()->void:
	_run.call_deferred()
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1;print("RADIO_DISPLAY_FAIL ",label)

func lit(mesh: Mesh, pt:Vector2, xform:=Transform3D.IDENTITY)->bool:
	if mesh==null:return false
	var ar:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if ids.is_empty():
		for i in v.size():ids.append(i)
	# Millimeter coordinates avoid the generic ray routine's tolerance on
	# narrow millimeter-scale bevels. A tiny interior offset avoids seams.
	var from:=Vector3(pt.x+.00011,pt.y+.00017,1)*1000.0
	for i in range(0,ids.size(),3):
		if Geometry3D.ray_intersects_triangle(from,Vector3.FORWARD,(xform*v[ids[i]])*1000.0,(xform*v[ids[i+1]])*1000.0,(xform*v[ids[i+2]])*1000.0)!=null:
			return true
	return false

func display_lit(node:Node3D, pt:Vector2)->bool:
	if node is MeshInstance3D:return lit(node.mesh,pt)
	for child:MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		if lit(child.mesh,pt,node.global_transform.affine_inverse()*child.global_transform):return true
	return false

func verify_glyphs(node:Node3D,text_:String)->bool:
	if node==null:return false
	var numbers:=text_.replace(":","")
	for d in 4:
		var expected:String=GLYPHS[int(numbers[d])]
		for s in 7:
			var world:Vector2=Vector2(X[d],0)+CENTERS[s]
			if display_lit(node,world)!=(expected[s]=="1"):return false
	return display_lit(node,Vector2(0,-.0045)) and display_lit(node,Vector2(0,.0045))

func _run()->void:
	var item:=C.radio_alarm({"seed":681})
	root.add_child(item)
	var digits:=item.get_node_or_null("Digits") as Node3D
	var face:=digits as MeshInstance3D
	var fx:=item.get_node_or_null("AlarmDisplay")
	ck(item.find_children("*","Light3D",true,false).is_empty(),"display does not illuminate the room with new lights")
	ck(face!=null and fx!=null,"real alarm has one native display and an animation controller, not random digit boxes")
	ck(G.tri_count(item)<=790,"original device triangle ceiling")
	var current_min:=posmod(609+floori(float(Time.get_ticks_msec())/60000.0),1440)
	var expected_start:="%02d:%02d"%[floori(float(current_min)/60.0),current_min%60]
	ck(verify_glyphs(digits,expected_start),"real radio initially presents four actual standard digits before the next frame")
	print("RADIO_DEVICE_TRIANGLES ",G.tri_count(item))
	var args:=OS.get_cmdline_user_args()
	if face!=null and fx!=null:
		fx.set_process(false)
		fx.sample_seconds(0)
		ck(fx.visible_text()=="10:09" and verify_glyphs(face,"10:09"),"four complete readable digits and colon at authored starting pose")
		var material:=face.material_override as StandardMaterial3D
		ck(material!=null and material.emission_enabled,"existing red display has its emissive material")
		ck(face.position.is_equal_approx(Vector3(.045,.062,.0635)),"screen remains on existing face")
		ck(face.mesh.get_aabb().position.x>-.0475 and face.mesh.get_aabb().end.x<.0475 and face.mesh.get_aabb().position.y>-.021 and face.mesh.get_aabb().end.y<.021,"all illuminated segments within original panel")
		var mm:Mesh=face.mesh
		fx.sample_seconds(59.999)
		ck(face.mesh==mm and fx.visible_text()=="10:09","no geometry rebuild for an unchanged minute")
		fx.sample_seconds(60.0)
		ck(face.mesh!=mm and fx.visible_text()=="10:10" and verify_glyphs(face,"10:10"),"exact monotonic minute boundary changes actual digits")
		fx.sample_seconds(86400.0)
		ck(fx.visible_text()=="10:09" and verify_glyphs(face,"10:09"),"full day cycles without drift")
		for minute:int in [0,61,122,183,244,305,366,427,488,549,719,1439,1440,-1]:
			var text_ := "%02d:%02d" % [posmod(minute,1440)/60,posmod(minute,60)]
			fx.apply_minute(minute)
			ck(fx.visible_text()==text_ and verify_glyphs(face,text_), "actual standard seven segment strokes " + text_)
			var b:=face.mesh.get_aabb()
			ck(b.position.x>-.0475 and b.end.x<.0475 and b.position.y>-.021 and b.end.y<.021 and G.tri_count(item)<=790,"all glyphs fit screen and budget " +text_)
			var ar:=face.mesh.surface_get_arrays(0);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
			var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			if ids.is_empty():
				for i in v.size():ids.append(i)
			var normals_ok:=true
			for i in range(0,ids.size(),3):
				var a:=ids[i];var b_:int=ids[i+1];var c:=ids[i+2];var cross:=(v[c]-v[a]).cross(v[b_]-v[a])
				normals_ok=normals_ok and cross.length_squared()>1e-14 and cross.normalized().dot(Vector3.BACK)>.99 and n[a].dot(Vector3.BACK)>.99
			ck(normals_ok,"front-facing nondegenerate segments " + text_)
		fx.apply_minute(1439)
		root.remove_child(item);root.add_child(item)
		var live_min:=posmod(609+floori(float(Time.get_ticks_msec())/60000.0),1440)
		var live_text:="%02d:%02d"%[floori(float(live_min)/60.0),live_min%60]
		ck(fx.visible_text()==live_text and verify_glyphs(face,live_text),"actual re-entry resamples the shared decorative time before any new process frame")
		ck(not fx.is_processing(),"re-entry preserves manual processing pause")
		var second:=C.radio_alarm({"seed":790})
		root.add_child(second)
		ck(verify_glyphs(second.get_node("Digits"),live_text),"another authored radio agrees regardless of decorative seed")
		second.free()
		var clock := Wall.clock_wall({})
		root.add_child(clock)
		var clock_fx := clock.get_node("ClockFx")
		clock_fx.set_process(false)
		for t:float in [0.0,60.0,6660.0,86400.0]:
			clock_fx._apply_time(t)
			fx.sample_seconds(t)
			var minute := posmod(609+floori(t/60),1440)
			var expected := "%02d:%02d"%[floori(float(minute)/60.0),minute%60]
			var angle := -rad_to_deg(clock_fx.minute.rotation.z)
			ck(fx.visible_text()==expected and verify_glyphs(face,expected) and
				absf(wrapf(angle-(minute%60)*6,-180,180))<.002,"shared real decorative wall clock minute " + expected)
		clock.free()
		fx.sample_seconds(0)
		print("RADIO_DISPLAY_SOURCE text=",fx.visible_text()," triangles=",G.tri_count(item)," display_triangles=",G.tri_count(face))
	if args.size()==1:
		var doc:=GLTFDocument.new();var st:=GLTFState.new()
		var err:=doc.append_from_scene(item,st)
		if err==OK:err=doc.write_to_filesystem(st,args[0])
		ck(err==OK,"actual native radio art export")
	item.free()
	print("[RADIO-DISPLAY] checks=%d failed=%d"%[checks,failed]);quit(int(failed>0))
