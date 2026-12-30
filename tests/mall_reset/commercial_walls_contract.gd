extends SceneTree
const Walls := preload("res://scripts/world/mall_reset/mall_commercial_walls.gd")
const Builder := preload("res://scripts/world/mall_reset/site/site_builder.gd")
const Profile := preload("res://scripts/world/mall_reset/mall_visual_profile.gd")
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
const DATA := "res://data/levels/mall_reset/mall_reset."
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MALL_COMMERCIAL_WALL_FAIL ",label)

func build(root_: Node3D, overrides: Dictionary) -> Dictionary:
	var builder := Builder.new()
	builder.geometry_path = DATA+"geometry.json"
	builder.build_on_ready = false
	for key in ["wall_int","wall_ext","slab","roof","rail","stair","door","glass","frame"]:
		builder.materials[key] = StandardMaterial3D.new()
	Profile.install_structure(builder.materials,true)
	builder.wall_material_overrides = overrides
	root_.add_child(builder)
	var counts := builder.build()
	return {"builder":builder,"counts":counts}

func signature(node: Node3D) -> Array:
	var rows := []
	for child in node.get_children():
		if child is MeshInstance3D:
			rows.append([str(child.name),str(child.global_transform),str(child.mesh.get_aabb())])
		elif child is CollisionShape3D:
			rows.append([str(child.name),str(child.global_transform),str(child.shape.size)])
		elif child is MultiMeshInstance3D:
			rows.append([str(child.name),str(child.global_transform),str(child.multimesh.mesh.get_aabb()),child.multimesh.instance_count])
	return rows

func run() -> void:
	var wall := {"floor":"1f","part":"wall","min":[-.09,0.0,0.0],"max":[.09,4.2,4.0]}
	var east := {"id":"1f.gallery_n","floor":"1f","bounds":[0,6,0,4]}
	var west := {"id":"1f.shop_wn","floor":"1f","bounds":[-6,0,0,4]}
	var utility := {"id":"1f.staff","floor":"1f","bounds":[-6,0,0,4]}
	check(Walls.face_mask(wall,[east,utility],0)==1,"only public positive face coated")
	check(Walls.face_mask(wall,[east,west],0)==3,"both public faces coated")
	check(Walls.face_mask(wall,[west],0)==2,"negative face coated")
	check(Walls.face_mask(wall,[utility],0)==0,"utility face untouched")
	var short := east.duplicate(true)
	short.bounds=[0,6,0,1]
	check(Walls.face_mask(wall,[short,short,short,short],0)==0,"duplicates cannot inflate span coverage")
	var other := east.duplicate(true)
	other.bounds=[0,6,1,4]
	check(Walls.face_mask(wall,[short,other],0)==1,"union of neighboring commercial rooms covers actual span")
	var lintel := wall.duplicate(true)
	lintel.min[1]=2.4
	check(Walls.face_mask(lintel,[east],0)==0,"above skirt not decorated")
	var rail := wall.duplicate(true)
	rail.part="rail"
	check(Walls.face_mask(rail,[east],0)==0,"rail untouched")
	var z_wall := {"floor":"1f","part":"wall","min":[0,0,-.09],"max":[4,4.2,.09]}
	var north := {"id":"1f.gallery_s","floor":"1f","bounds":[0,4,0,6]}
	check(Walls.face_mask(z_wall,[north],0)==4,"other world axis")
	var cellar := wall.duplicate(true)
	cellar.floor="b1"
	check(Walls.face_mask(cellar,[east],-3.6)==0,"basement remains original")
	check(Walls.face_vector(9)==Vector4(1,0,0,1),"per-face mask vector")
	var level: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA+"level.json"))
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA+"geometry.json"))
	var prepared := Walls.install(level,geometry)
	var plan := Walls.plan(level,geometry)
	check(prepared.stats.walls==95 and prepared.stats.faces==137 and prepared.stats.materials==18,"actual public surface count and shared bounded palette")
	check(prepared.overrides.size()==plan.size(),"plan and applied mapping count agree")
	var world := Node3D.new()
	root.add_child(world)
	var prior := build(world,{})
	var next := build(world,prepared.overrides)
	var a: Node3D = prior.builder.get_node("Structure")
	var b: Node3D = next.builder.get_node("Structure")
	check(prior.counts==next.counts,"actual walls/slabs/windows/doors/stairs counts identical")
	check(signature(a)==signature(b),"all structure mesh/shape names, transforms and AABBs identical")
	var used := {}
	for row: Dictionary in geometry.walls:
		var node_name: String = String(row.id).replace(".","_") # Godot sanitizes node names.
		var original := a.get_node_or_null(node_name) as MeshInstance3D
		var replacement := b.get_node_or_null(node_name) as MeshInstance3D
		if original == null or replacement == null:
			check(false,"missing built wall "+row.id)
			continue
		if plan.has(row.id):
			var spec: Dictionary = plan[row.id]
			var surface: Material = replacement.material_override
			check(surface==prepared.overrides[row.id] and surface is ShaderMaterial,"actual keyed wall override "+row.id)
			check(surface.get_shader_parameter("commercial_wall_faces")==Walls.face_vector(spec.mask) and is_equal_approx(float(surface.get_shader_parameter("commercial_wall_base_y")),float(spec.base_y)),"correct actual floor datum/mask "+row.id)
			check(surface.get_shader_parameter("floor_albedo")==Surfaces.texture_set("tile")[0],"existing tile scan reused "+row.id)
			used[surface.get_instance_id()]=true
		else:
			var key := "rail" if row.part=="rail" else ("wall_ext" if row.exterior else "wall_int")
			check(replacement.material_override==next.builder.materials[key],"non-selected wall uses normal palette "+row.id)
	check(used.size()==18,"floor/face palettes reused")
	var old_mat: ShaderMaterial = prior.builder.materials.wall_int
	check(old_mat.get_shader_parameter("commercial_wall_faces")==Vector4.ZERO,"M1–M5 wall branch unchanged")
	var prev := OS.get_environment("CQB_MALL_COMMERCIAL_WALLS")
	OS.set_environment("CQB_MALL_COMMERCIAL_WALLS","0")
	check(not Walls.enabled(),"M5 fallback")
	OS.set_environment("CQB_MALL_COMMERCIAL_WALLS","1")
	check(Walls.enabled(),"M6 opt-in")
	if prev.is_empty(): OS.unset_environment("CQB_MALL_COMMERCIAL_WALLS")
	else: OS.set_environment("CQB_MALL_COMMERCIAL_WALLS",prev)
	print("MALL_COMMERCIAL_WALL_CONTRACT checks=%d failures=%d stats=%s structure=%s" % [checks,failures,JSON.stringify(prepared.stats),JSON.stringify(next.counts)])
	world.free()
	quit(0 if failures==0 else 1)
