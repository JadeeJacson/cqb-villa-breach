extends Node3D
## Complete-map furnishing preview; deliberately not the production motel entry.
const LEVEL := "res://data/levels/motel_ring/motel.level.json"
var structure: MotelRingSiteBuilder
var props: MotelRingSiteProps
var explorer: CharacterBody3D
var camera: Camera3D
var overview: Camera3D
var hud: Label
var mode := 0
var build_counts: Dictionary
var geo: Dictionary
var level: Dictionary
var floor_tags: Dictionary = {}

func _ready() -> void:
	build_world()
	make_explorer()
	overview = Camera3D.new()
	overview.far = 160
	add_child(overview)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	hud = Label.new()
	hud.position = Vector2(22,18)
	hud.add_theme_font_size_override("font_size",20)
	hud.add_theme_color_override("font_shadow_color",Color.BLACK)
	hud.add_theme_constant_override("shadow_offset_x",2)
	hud.add_theme_constant_override("shadow_offset_y",2)
	canvas.add_child(hud)
	update_view(1)

func build_world(with_preview_doors: bool = true) -> void:
	level = JSON.parse_string(FileAccess.get_file_as_string(LEVEL))
	geo = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/motel_ring/motel.geometry.json"))
	var settings:=get_tree().root.get_node_or_null("GameState")
	var lighting_variant:int=int(settings.get("level_variant")) if settings!=null else 1
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = [Color("192c40"),Color("8196a1"),Color("515f66")][lighting_variant]
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b7cad3")
	environment.ambient_light_energy = [.32,.48,.38][lighting_variant]
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled=lighting_variant==2
	environment.fog_light_color=Color("64757a")
	environment.fog_density=.004
	env.environment = environment
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-32,0)
	sun.light_color = Color("ffe9cd")
	sun.light_energy = [.22,.72,.32][lighting_variant]
	sun.shadow_enabled = true
	add_child(sun)
	structure = MotelRingSiteBuilder.new()
	structure.build_on_ready = false
	structure.geometry_path = "res://data/levels/motel_ring/motel.geometry.json"
	structure.materials = {"wall_ext":mat("d3c6ab"),"wall_int":mat("dcd9ca"),"slab":mat("787f7b"),"roof":mat("5b6468"),"rail":mat("57706c"),"stair":mat("a1a69e"),"door":mat("72523c"),"glass":glass_mat(),"frame":mat("344d4f")}
	structure.create_preview_doors = with_preview_doors
	add_child(structure)
	build_counts = structure.build()
	props = MotelRingSiteProps.new()
	props.build_on_ready = false
	props.props_path = "res://data/levels/motel_ring/motel.props.json"
	add_child(props)
	build_counts["props"] = props.build()
	preload("res://scripts/motel_ring/furniture_scan.gd").apply(props.by_id)
	decorate()
	build_counts["tactical"] = preload("res://scripts/motel_ring/tactical_fitout.gd").build(self)
	build_counts["finish"] = preload("res://scripts/motel_ring/art_finish.gd").apply(self)

static func mat(hex: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = .85
	return m
static func glass_mat() -> StandardMaterial3D:
	var m := mat("93bac1")
	m.albedo_color.a = .24
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = .18
	return m

func decorate() -> void:
	var fixtures := preload("res://scripts/motel_ring/ceiling_fixtures.gd").new()
	var room_map: Dictionary = {}
	for r in level.rooms:room_map[r.id] = r
	var palettes := {"guest_room":mat("8c826e"),"guest_alcove":mat("8c826e"),"bathroom":mat("c2c5b9"),"corridor":mat("738b85"),"lobby":mat("b7a28a"),"dining":mat("b7a28a"),"courtyard":mat("8d9c80"),"street":mat("727b7d")}
	var body := structure.get_node("Structure")
	for slab in geo.slabs:
		var node := body.get_node_or_null(NodePath(String(slab.id).replace(".","_"))) as MeshInstance3D
		if node != null and not slab.get("roof",false):
			var purpose: String = room_map.get(slab.get("room",""),{}).get("purpose","")
			if palettes.has(purpose):node.material_override = palettes[purpose]
			if slab.get("outdoor",false) and purpose == "corridor":node.material_override = mat("adb4a8")
	for r in level.rooms:
		if r.get("outdoor",false):continue
		if r.purpose in ["guest_room","guest_alcove","bathroom","service","lobby","office","dining","lounge","hall","stairwell","corridor"]:
			var floor_y: float = 0 if r.floor == "f1" else 3.3
			var center := Vector3((r.bounds[0]+r.bounds[1])*.5, floor_y+2.65, (r.bounds[2]+r.bounds[3])*.5)
			# No shadow on interior omnis: first-pass illumination, not final light baking.
			var light := OmniLight3D.new()
			light.position = center
			light.omni_range = 4.5 if r.purpose == "bathroom" else 7.0
			light.light_color = Color("ffe8bf")
			light.light_energy = .42
			add_child(light)
			# Cosmetic diffuser attaches to a real authored ceiling. Keep the
			# original light at its existing position and settings.
			var fixture := fixtures.make(geo.slabs,center)
			if fixture != null:
				add_child(fixture)
				floor_tags[fixture] = r.floor
	# Room number belongs over the actual corridor entry, not an arbitrary room wall.
	for door in geo.doors:
		if not String(door.id).ends_with(".entry"):continue
		var room:Dictionary=room_map.get(door.rooms[0],{})
		if room.get("purpose","")=="guest_alcove":room=room_map.get(String(room.id).trim_suffix(".alcove"),{})
		if room.get("purpose","")!="guest_room":continue
		var along:=Vector3(door.along,0,0) if door.axis=="z" else Vector3(0,0,door.along)
		var inward:=Vector3(0,0,door.swing_side) if door.axis=="z" else Vector3(door.swing_side,0,0)
		var label:=Label3D.new();label.text=String(room.label)
		label.font_size=44;label.pixel_size=.004;label.outline_size=0
		label.modulate=Color("263f43")
		label.position=Vector3(door.hinge[0],door.hinge[1]+2.43,door.hinge[2])+along*door.width*.5-inward*.115
		label.rotation.y=atan2(-inward.x,-inward.z)
		add_child(label);floor_tags[label]=room.floor
	# Paint/trim only: flush to existing opaque wall lintels, never fake collision cover.
	for floor in ["f1","f2"]:
		var y:float=2.58+(0 if floor=="f1" else 3.3)
		var accent:=mat("526f69" if floor=="f1" else "9a7555")
		for row in [[Vector3(0,y,13.105),Vector3(32,.15,.018)], [Vector3(0,y,-13.105),Vector3(32,.15,.018)], [Vector3(-16.105,y,0),Vector3(.018,.15,26)], [Vector3(16.105,y,0),Vector3(.018,.15,26)]]:
			var trim:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=row[1];trim.mesh=box
			trim.position=row[0];trim.material_override=accent;add_child(trim);floor_tags[trim]=floor
	var sign:=MeshInstance3D.new();var sign_box:=BoxMesh.new();sign_box.size=Vector3(4.8,.52,.08)
	sign.mesh=sign_box;sign.material_override=mat("263f43");sign.position=Vector3(-1.8,2.64,13.13);sign.set_meta("motel_branding",true)
	add_child(sign);floor_tags[sign]="f1"
	var title:=Label3D.new();title.text="NIGHTFALL LODGE";title.font_size=44;title.pixel_size=.009
	title.outline_size=0;title.modulate=Color("efe3c6");title.position=Vector3(-1.8,2.64,13.18)
	add_child(title);floor_tags[title]="f1"

func make_explorer() -> void:
	explorer = CharacterBody3D.new()
	explorer.name = "PreviewExplorer"
	explorer.collision_layer = 2
	explorer.collision_mask = 1|4
	explorer.floor_max_angle = deg_to_rad(40)
	explorer.floor_snap_length = .35
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .34
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = .9
	explorer.add_child(collider)
	camera = Camera3D.new()
	camera.position.y = 1.65
	camera.fov = 78
	camera.far = 100
	explorer.add_child(camera)
	add_child(explorer)
	explorer.position = Vector3(-2, .1, 18)

func update_view(which: int) -> void:
	mode = which
	var is_walk := mode == 0
	camera.current = is_walk
	overview.current = not is_walk
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_walk else Input.MOUSE_MODE_VISIBLE
	var body := structure.get_node("Structure")
	for wall in geo.walls:
		var node := body.get_node_or_null(NodePath(String(wall.id).replace(".","_"))) as MeshInstance3D
		if node:node.visible = not (mode==1 and wall.floor=="f2")
	for slab in geo.slabs:
		var node := body.get_node_or_null(NodePath(String(slab.id).replace(".","_"))) as MeshInstance3D
		if node:node.visible = not (mode in [1,2] and (slab.get("roof",false) or (mode==1 and slab.floor=="f2")))
	for win in geo.windows:
		for n in body.get_children():
			if n is MeshInstance3D and String(n.name).begins_with(String(win.id).replace(".","_")):
				n.visible = not (mode==1 and win.floor=="f2")
	for st in geo.stairs:
		var n := body.get_node_or_null(NodePath(String(st.id).replace(".","_")+"_steps")) as MultiMeshInstance3D
		if n:n.visible = true
	for n in props.get_children():n.visible = not (mode==1 and n.get_meta("site_room","").begins_with("f2"))
	for n in structure.get_node("Doors").get_children():n.visible = not(mode==1 and n.door_id.contains("f2"))
	for n in floor_tags:n.visible = not(mode==1 and floor_tags[n]=="f2")
	if not is_walk:
		overview.position = Vector3(27,40,36) if mode in [1,2] else Vector3(0,8,3)
		overview.look_at(Vector3(0,1,0) if mode in [1,2] else Vector3(0,2,-8))
		overview.projection = Camera3D.PROJECTION_ORTHOGONAL if mode in [1,2] else Camera3D.PROJECTION_PERSPECTIVE
		overview.size = 47
	hud.text = "NIGHTFALL LODGE / COURTYARD RING\nF1 Walk   F2 1F cutaway   F3 2F cutaway   F4 Courtyard\nWASD + mouse · Shift sprint · E door · R reset · Esc release\nPreview explorer, NOT production Player / AI / combat acceptance"

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_F1,KEY_F2,KEY_F3,KEY_F4]:update_view(event.keycode-KEY_F1)
		if event.keycode == KEY_ESCAPE:Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if event.keycode == KEY_R:explorer.position = Vector3(-2,.1,18)
		if event.keycode == KEY_E and mode==0:interact_door()
	if event is InputEventMouseButton and event.pressed and mode==0:Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and mode==0 and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		explorer.rotation.y -= event.relative.x*.0022
		camera.rotation.x = clampf(camera.rotation.x-event.relative.y*.0022,-1.35,1.35)

func _physics_process(delta: float) -> void:
	if explorer == null or mode!=0:return
	var move := Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	move = explorer.basis*move.normalized() * (4.5 if Input.is_physical_key_pressed(KEY_SHIFT) else 2.8)
	explorer.velocity.x = move.x
	explorer.velocity.z = move.z
	explorer.velocity.y -= 20*delta
	explorer.move_and_slide()

func interact_door() -> void:
	var q := PhysicsRayQueryParameters3D.create(camera.global_position,camera.global_position-camera.global_basis.z*2.5,1|4)
	q.exclude = [explorer.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var parent: Node = hit.collider.get_parent()
		if parent is MotelRingSiteDoor:parent.interact(explorer)
