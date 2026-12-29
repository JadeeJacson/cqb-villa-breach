extends Node3D
const Curtain := preload("res://scripts/world/materials/folded_curtain_visual.gd")
const Props := preload("res://scripts/world/site/site_level_props.gd")
var checks := 0
var failures := 0
func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CURTAIN_FAIL ",label)

func _ready() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/tv_station/tv_station.props.json"))
	var geo: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/tv_station/tv_station.geometry.json"))
	var rows: Array = source.props.filter(func(rec): return rec.kind=="curtain_black")
	check(rows.size()==3,"three actual wall curtains")
	var props := Props.new()
	props.materials = {"black":StandardMaterial3D.new()}
	add_child(props)
	var counts := props.build({"props":rows})
	check(counts.total==3 and counts.failed==0,"actual source decor creation")
	var poses := {}
	var old_meshes := {}
	for rec: Dictionary in rows:
		var node: Node3D = props.by_id[rec.id]
		var visual := node.get_node("Visual") as MeshInstance3D
		poses[rec.id] = [node, node.global_transform,visual,visual.global_transform]
		old_meshes[rec.id] = visual.mesh
		check(Curtain.support_depth(rec,geo)==.110 or is_equal_approx(Curtain.support_depth(rec,geo),.110),"measured continuous wall at 110mm")
		check(node.find_children("*","CollisionObject3D",true,false).is_empty(),"source physical none")
		check(visual.mesh.get_faces().size()/3==96,"eight previous boxes")
	var old_switch := OS.get_environment("CQB_SITE_FOLDED_CURTAINS")
	OS.set_environment("CQB_SITE_FOLDED_CURTAINS","0")
	check(Curtain.install(props.by_id,rows,geo).is_empty(),"legacy toggle")
	for rec: Dictionary in rows:
		check(props.by_id[rec.id].get_node("Visual").mesh==old_meshes[rec.id],"toggle preserves original mesh")
	OS.set_environment("CQB_SITE_FOLDED_CURTAINS","1")
	var wrong: Dictionary = rows[0].duplicate(true)
	wrong.yaw_deg=90.0
	check(Curtain.support_depth(wrong,geo)<0,"unsupported yaw rejected")
	check(Curtain.support_depth(rows[0],{"walls":[]})<0,"missing support rejected")
	var doubled: Dictionary = geo.duplicate(true)
	doubled.walls.append_array(geo.walls)
	check(Curtain.support_depth(rows[0],doubled)<0,"ambiguous supports rejected")
	var missing := Curtain.install(props.by_id,rows,{"walls":[]})
	check(missing.fallback==3 and missing.replaced==0,"no unsupported floating brackets")
	for rec: Dictionary in rows:
		check(props.by_id[rec.id].get_node("Visual").mesh==old_meshes[rec.id],"no wall: original kept")
	var result := Curtain.install(props.by_id,rows,geo)
	check(result.matched==3 and result.replaced==3 and result.fallback==0 and result.unique_meshes==1,"all actual curtains share a mesh")
	var mesh: ArrayMesh = props.by_id[rows[0].id].get_node("Visual").mesh
	for rec: Dictionary in rows:
		var node: Node3D = props.by_id[rec.id]
		var visual := node.get_node("Visual") as MeshInstance3D
		check(node==poses[rec.id][0] and node.global_transform==poses[rec.id][1] and visual==poses[rec.id][2] and visual.global_transform==poses[rec.id][3],"same node and placement")
		check(visual.mesh==mesh and node.get_child_count()==1 and node.find_children("*","CollisionShape3D",true,false).is_empty(),"same single visual/no collision")
	check(mesh.get_surface_count()==2,"cloth plus small solid fixings")
	var cloth := mesh.surface_get_material(0) as StandardMaterial3D
	check(cloth!=null and cloth.albedo_texture!=null and cloth.normal_texture!=null and cloth.cull_mode==BaseMaterial3D.CULL_DISABLED and not cloth.uv1_triplanar and cloth.metallic==0.0,"two-sided actual cloth map with local UV")
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tangent: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check(verts.size()==(Curtain.X_STEPS+1)*(Curtain.Y_STEPS+1),"continuous indexed cloth grid")
	check(indices.size()/3==Curtain.X_STEPS*Curtain.Y_STEPS*2,"bounded cloth triangles")
	check(normals.size()==verts.size() and uv.size()==verts.size() and tangent.size()==verts.size()*4,"normal/UV/tangent streams")
	var top := 0
	var invalid := 0
	var valid_face_normals := true
	for index in verts.size():
		var v:=verts[index]
		if not v.is_finite() or v.x < -1.601 or v.x > 1.601 or v.y<.015 or v.y>3.001 or v.z<-.035 or v.z>.0801:
			invalid += 1
		if is_equal_approx(v.y,3.0):
			top += 1
		if not normals[index].is_finite() or not is_equal_approx(normals[index].length(),1.0) or normals[index].z<=0 or not uv[index].is_finite():
			valid_face_normals = false
	check(invalid==0,"cloth stays within old visual envelope")
	check(top==Curtain.X_STEPS+1,"all top vertices aligned at original header")
	check(valid_face_normals,"smooth front-facing unit normals and UV")
	var fixings := mesh.surface_get_arrays(1)
	var min_z := INF
	var max_z := -INF
	for point: Vector3 in fixings[Mesh.ARRAY_VERTEX]:
		min_z = minf(min_z,point.z)
		max_z = maxf(max_z,point.z)
	check(is_equal_approx(min_z,-.112) and max_z<=.08,"small fixings touch real wall and remain behind cloth")
	check(result.triangles==(Curtain.X_STEPS*Curtain.Y_STEPS*2+36)*3,"exact total triangle budget")
	if old_switch.is_empty(): OS.unset_environment("CQB_SITE_FOLDED_CURTAINS")
	else: OS.set_environment("CQB_SITE_FOLDED_CURTAINS",old_switch)
	print("SITE_CURTAIN_CONTRACT checks=%d failures=%d result=%s" % [checks,failures,JSON.stringify(result)])
	get_tree().quit(0 if failures==0 else 1)
