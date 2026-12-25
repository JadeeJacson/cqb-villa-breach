extends Node3D
## Source-only visual laboratory. Does not use gameplay autoloads, save files, AI or combat.
const SharedSurfaces = preload("res://scripts/world/materials/realistic_surfaces.gd")
const GALLERY = preload("res://scripts/lab/open_effects/gallery.gd")
const MIRROR = preload("res://scripts/lab/open_effects/mirror/mirror.tscn")
const RUNTIME = "res://tools/open_effects_lab/runtime"
const DEMOS = {
	"ragdoll": "demo/demo.tscn",
	"motion": "demo/demo.tscn",
	"arms": "viewer.tscn",
}
var environment: Environment
var camera: Camera3D
var player: CharacterBody3D
var mirror: MeshInstance3D
var probe: ReflectionProbe
var status: Label
var floor_material: StandardMaterial3D
var wall_material: StandardMaterial3D
var metal_material: StandardMaterial3D
var metal_ready := false
var wet_floor := false
var cloth: SoftBody3D
var cloth_pins: PackedInt32Array = []
var cloth_release := false
var hud_panel: PanelContainer
var compact_help: Label
var reflected_environment: Environment
var enhanced := true
var planar := true
var use_assets := true
var materials_ready := false
var pitch := 0.0
var yaw := 0.0
var props: Node3D
var particle_effect: GPUParticles3D
var dust_effect: GPUParticles3D
var contact_fx_count := 0
var last_contact_fx_ms := -1000
var moving_sample: MeshInstance3D
var lights: Array[Light3D] = []
var spawned_count := 0
var cached_textures: Dictionary = {}
var shared_finished_materials: Array[Dictionary] = []

func _ready() -> void:
	_build()
	_build_ui()
	_apply_mode()
	# Keep mouse visible until the user clicks Capture.
	print("OPEN_EFFECTS_LAB_READY")

func _process(delta: float) -> void:
	if is_instance_valid(moving_sample):
		moving_sample.rotation.y += delta * 0.6
		moving_sample.position.x = 1.4 + sin(Time.get_ticks_msec() / 1100.0) * 0.65

func _physics_process(delta: float) -> void:
	if player == null:
		return
	var direction := Vector3.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var input := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).limit_length()
		direction = player.basis * Vector3(input.x, 0, input.y)
	player.velocity.x = direction.x * 3.5
	player.velocity.z = direction.z * 3.5
	player.velocity.y = -1.0 if player.is_on_floor() else player.velocity.y - 9.8 * delta
	player.move_and_slide()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0025
		pitch = clampf(pitch - event.relative.y * 0.0025, -1.4, 1.4)
		player.rotation.y = yaw
		camera.rotation.x = pitch
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE: _capture_mouse(false)
			KEY_F1: enhanced = not enhanced; _apply_mode()
			KEY_F2: planar = not planar; _apply_mode()
			KEY_F3: use_assets = not use_assets; _apply_mode()
			KEY_F4: _drop_props()
			KEY_F5: _reset_props()
			KEY_F6: wet_floor = not wet_floor; _apply_mode()
			KEY_F7: _toggle_cloth()

func _material(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat

func register_shared_finish(material: StandardMaterial3D, kind: String, metres: float, tint: Color, roughness: float, metallic: float, triplanar := true) -> void:
	shared_finished_materials.append({"material":material,"kind":kind,"metres":metres,"tint":tint,"roughness":roughness,"metallic":metallic,"triplanar":triplanar,
		"base_color":material.albedo_color,"base_roughness":material.roughness,"base_metallic":material.metallic})

func _apply_shared_finishes() -> void:
	for row in shared_finished_materials:
		var mat: StandardMaterial3D = row.material
		if use_assets:
			SharedSurfaces.finish(mat,row.kind,row.metres,row.tint,row.roughness,row.metallic,row.triplanar)
		else:
			SharedSurfaces.plain(mat)
			mat.albedo_color = row.base_color
			mat.roughness = row.base_roughness
			mat.metallic = row.base_metallic

func _texture(relative_path: String) -> Texture2D:
	if cached_textures.has(relative_path):
		return cached_textures[relative_path]
	var path := ProjectSettings.globalize_path(RUNTIME.path_join("materials").path_join(relative_path))
	if not FileAccess.file_exists(path):
		return null
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return null
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	cached_textures[relative_path] = texture
	return texture

func _maps(material: StandardMaterial3D, prefix: String) -> bool:
	var base := _texture(prefix + "_color.png")
	var normal := _texture(prefix + "_normal.png")
	var roughness := _texture(prefix + "_rough.png")
	if base == null or normal == null or roughness == null:
		return false
	material.albedo_texture = base
	material.normal_enabled = true
	material.normal_texture = normal
	material.roughness_texture = roughness
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return true

func _box(name_: String, pos: Vector3, size: Vector3, mat: Material, collision := true, parent: Node = self) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = name_
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.material_override = mat
	if collision:
		var body := StaticBody3D.new()
		body.position = pos
		body.name = name_ + "Body"
		parent.add_child(body)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		col.shape = box
		body.add_child(col)
		body.add_child(mesh)
	else:
		mesh.position = pos
		parent.add_child(mesh)
	return mesh

func _light(pos: Vector3, color: Color, energy: float, radius: float, shadows := true) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.shadow_enabled = shadows
	light.light_size = 0.18
	add_child(light)
	lights.append(light)

func _sphere(pos: Vector3, mat: Material, radius := 0.34) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2
	obj.mesh = shape
	obj.position = pos
	obj.material_override = mat
	add_child(obj)
	return obj

func _build() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#182331")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b4c8e0")
	environment.ambient_light_energy = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	floor_material = _material(Color("#8b9293"), 0.24)
	wall_material = _material(Color("#8b9293"), 0.78)
	floor_material.uv1_scale = Vector3(5, 7, 1)
	wall_material.uv1_scale = Vector3(1.0, 1.4, 1)
	var floor_ok := _maps(floor_material, "tile")
	var wall_ok := _maps(wall_material, "wood")
	materials_ready = floor_ok and wall_ok
	metal_material = _material(Color("#6a747b"), 0.36, 0.85)
	metal_material.uv1_scale = Vector3(1.5, 1.0, 1)
	metal_ready = _maps(metal_material, "steel") and _texture("steel_metal.png") != null
	# The optional steel scan is additive; existing tile/wood preparations remain usable.
	GALLERY.shell(self)
	mirror = MIRROR.instantiate()
	mirror.position = Vector3(0, 1.92, -6.58)
	mirror.scale = Vector3(4.86, 2.48, 1.0)
	mirror.set("mirror_resolution_scale", 0.8)
	add_child(mirror)
	reflected_environment = environment.duplicate()
	for viewport_name in ["LeftViewport", "RightViewport"]:
		mirror.get_node(viewport_name + "/Camera3D").environment = reflected_environment
	var fallback := _box("ProbeSurface", mirror.position - Vector3(0,0,0.015), Vector3(4.86, 2.48, 0.02), _material(Color("#bac4d5"), 0.035, 1.0), false)
	fallback.name = "ProbeSurface"
	probe = ReflectionProbe.new()
	probe.size = Vector3(9.6, 3.6, 13.6)
	probe.position = Vector3(0, 1.8, 0)
	probe.interior = true
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)
	GALLERY.displays(self)
	_create_cloth()
	var emit := GALLERY.emission(Color("#ffcb87"), 1.8)
	# Native GPU particle example, independently resettable.
	particle_effect = GPUParticles3D.new()
	particle_effect.position = Vector3(3.5, 1.1, 2.2)
	particle_effect.amount = 20
	particle_effect.lifetime = 0.55
	particle_effect.one_shot = true
	particle_effect.explosiveness = 0.95
	particle_effect.emitting = false
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 70.0
	process.initial_velocity_min = 0.65
	process.initial_velocity_max = 1.6
	process.gravity = Vector3(0, -3.5, 0)
	process.scale_min = 0.4
	process.scale_max = 1.0
	particle_effect.process_material = process
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.009
	particle_mesh.height = 0.018
	particle_mesh.material = emit
	particle_effect.draw_pass_1 = particle_mesh
	add_child(particle_effect)
	_create_dust()
	props = Node3D.new()
	props.name = "PhysicsProps"
	add_child(props)
	player = CharacterBody3D.new()
	player.position = Vector3(0, 0.02, 4.6)
	add_child(player)
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.75
	capsule.radius = 0.3
	var col := CollisionShape3D.new()
	col.shape = capsule
	col.position.y = 0.875
	player.add_child(col)
	camera = Camera3D.new()
	camera.position.y = 1.65
	camera.fov = 69
	camera.current = true
	player.add_child(camera)

func _apply_mode() -> void:
	_apply_shared_finishes()
	environment.ssao_enabled = enhanced
	environment.ssil_enabled = enhanced
	environment.ssr_enabled = enhanced
	environment.glow_enabled = enhanced
	environment.volumetric_fog_enabled = enhanced
	environment.volumetric_fog_density = 0.008
	environment.sdfgi_enabled = enhanced
	probe.visible = enhanced
	# Keep the reflected camera exposure/ambient consistent while avoiding nested SSR.
	reflected_environment.ssao_enabled = enhanced
	reflected_environment.ssil_enabled = enhanced
	reflected_environment.ssr_enabled = false
	reflected_environment.glow_enabled = enhanced
	reflected_environment.volumetric_fog_enabled = enhanced
	reflected_environment.volumetric_fog_density = environment.volumetric_fog_density
	reflected_environment.sdfgi_enabled = false
	for light in lights:
		light.light_volumetric_fog_energy = 1.0 if enhanced else 0.0
	mirror.visible = planar
	for viewport in [mirror.get_node("LeftViewport"), mirror.get_node("RightViewport")]:
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if planar and DisplayServer.get_name() != "headless" and viewport.name == "LeftViewport" else SubViewport.UPDATE_DISABLED
	floor_material.albedo_color = Color.WHITE if use_assets and materials_ready else Color("#8b9293")
	wall_material.albedo_color = Color.WHITE if use_assets and materials_ready else Color("#8b9293")
	for pair in [[floor_material, "tile"], [wall_material, "wood"]]:
		var mat: StandardMaterial3D = pair[0]
		if use_assets and materials_ready:
			_maps(mat, pair[1])
		else:
			mat.albedo_texture = null
			mat.normal_enabled = false
			mat.roughness_texture = null
		mat.roughness = 0.24 if mat == floor_material else 0.78
		if use_assets and materials_ready:
			mat.roughness = 1.0
	if use_assets and metal_ready:
		_maps(metal_material, "steel")
		metal_material.metallic = 1.0
		metal_material.roughness = 1.0
		metal_material.metallic_texture = _texture("steel_metal.png")
		metal_material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		metal_material.albedo_color = Color.WHITE
	else:
		metal_material.albedo_texture = null
		metal_material.normal_enabled = false
		metal_material.roughness_texture = null
		metal_material.metallic_texture = null
		metal_material.metallic = 0.85
		metal_material.roughness = 0.36
		metal_material.albedo_color = Color("#6a747b")
	if wet_floor:
		floor_material.roughness *= 0.32
		floor_material.albedo_color = floor_material.albedo_color.darkened(0.18)
	_update_status()

func _create_cloth() -> void:
	cloth = SoftBody3D.new()
	cloth.name = "PinnedFabric"
	var fabric_mesh := PlaneMesh.new()
	fabric_mesh.size = Vector2(1.65, 1.35)
	fabric_mesh.subdivide_width = 18
	fabric_mesh.subdivide_depth = 14
	var fabric := _material(Color("#7b989d"), 0.93)
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	register_shared_finish(fabric,"fabric",0.4,Color("#9bb9be"),1.0,0.0,false)
	if use_assets: SharedSurfaces.finish(fabric,"fabric",0.4,Color("#9bb9be"),1.0,0.0,false)
	fabric_mesh.material = fabric
	cloth.mesh = fabric_mesh
	cloth.position = Vector3(-3.5, 1.71, 2.15)
	cloth.rotation.x = PI * 0.5
	cloth.total_mass = 0.35
	cloth.linear_stiffness = 0.65
	cloth.damping_coefficient = 0.08
	cloth.simulation_precision = 8
	cloth_pins.clear()
	var points: PackedVector3Array = fabric_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for point_index in points.size():
		var point := points[point_index]
		if point.z < -0.66 and absf(point.x) > 0.79:
			cloth.set_point_pinned(point_index, true)
			cloth_pins.append(point_index)
	add_child(cloth)
	cloth_release = false

func _toggle_cloth() -> void:
	if cloth_release:
		var old_material: Material = cloth.mesh.surface_get_material(0)
		shared_finished_materials = shared_finished_materials.filter(func(row): return row.material != old_material)
		remove_child(cloth)
		cloth.queue_free()
		_create_cloth()
	elif not cloth_pins.is_empty():
		cloth.set_point_pinned(cloth_pins[cloth_pins.size() - 1], false)
		cloth_release = true
	_update_status()

func _capture_mouse(capture: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(hud_panel):
		hud_panel.visible = not capture
	if is_instance_valid(compact_help):
		compact_help.visible = capture

func _create_dust() -> void:
	dust_effect = GPUParticles3D.new()
	dust_effect.name = "ContactDust"
	dust_effect.amount = 18
	dust_effect.lifetime = 1.15
	dust_effect.one_shot = true
	dust_effect.explosiveness = 0.85
	dust_effect.emitting = false
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.UP
	motion.spread = 78.0
	motion.initial_velocity_min = 0.18
	motion.initial_velocity_max = 0.65
	motion.gravity = Vector3(0, 0.12, 0)
	motion.scale_min = 0.5
	motion.scale_max = 1.6
	var fade_gradient := Gradient.new()
	fade_gradient.colors = PackedColorArray([Color(0.85,0.78,0.65,0.48),Color(0.65,0.60,0.53,0)])
	var fade := GradientTexture1D.new()
	fade.gradient = fade_gradient
	motion.color_ramp = fade
	dust_effect.process_material = motion
	var radial_gradient := Gradient.new()
	radial_gradient.colors = PackedColorArray([Color(1,1,1,0.55),Color(1,1,1,0)])
	var radial := GradientTexture2D.new()
	radial.width = 64
	radial.height = 64
	radial.gradient = radial_gradient
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5,0.5)
	radial.fill_to = Vector2(1.0,0.5)
	var dust_material := StandardMaterial3D.new()
	dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dust_material.vertex_color_use_as_albedo = true
	dust_material.albedo_texture = radial
	var quad := QuadMesh.new()
	quad.size = Vector2(0.20,0.20)
	quad.material = dust_material
	dust_effect.draw_pass_1 = quad
	add_child(dust_effect)

func _on_prop_contact(_other: Node, prop: RigidBody3D) -> void:
	if not is_instance_valid(prop) or prop.get_parent() != props or prop.has_meta("first_contact"):
		return
	prop.set_meta("first_contact", true)
	contact_fx_count += 1
	# The first real contact event triggers a burst near the body center, not an exact manifold point.
	var now := Time.get_ticks_msec()
	if now - last_contact_fx_ms < 100:
		return
	last_contact_fx_ms = now
	var contact_center := prop.global_position - Vector3(0, 0.08, 0)
	particle_effect.global_position = contact_center
	dust_effect.global_position = contact_center
	particle_effect.restart()
	particle_effect.emitting = true
	dust_effect.restart()
	dust_effect.emitting = true

func _drop_props() -> void:
	if spawned_count >= 36:
		_reset_props()
	for index in 9:
		var prop := RigidBody3D.new()
		prop.mass = 0.25 + float(index) * 0.08
		prop.position = Vector3(3.5 + float(index % 3) * 0.29 - 0.29, 1.33 + float(floori(float(index) / 3.0)) * 0.24, 2.2)
		var surface := PhysicsMaterial.new()
		surface.friction = 0.25 + float(index % 3) * 0.28
		surface.bounce = 0.1 + float(index % 3) * 0.18
		prop.physics_material_override = surface
		prop.contact_monitor = true
		prop.max_contacts_reported = 4
		prop.body_entered.connect(_on_prop_contact.bind(prop))
		props.add_child(prop)
		var col := CollisionShape3D.new()
		var visual := MeshInstance3D.new()
		if index % 3 == 0:
			var sphere := SphereShape3D.new()
			sphere.radius = 0.105
			col.shape = sphere
			var sphere_mesh := SphereMesh.new()
			sphere_mesh.radius = sphere.radius
			sphere_mesh.height = sphere.radius * 2
			visual.mesh = sphere_mesh
			visual.material_override = _material(Color("#d0d3d4"), 0.18, 0.85)
		elif index % 3 == 1:
			var cylinder := CylinderShape3D.new()
			cylinder.radius = 0.10
			cylinder.height = 0.18
			col.shape = cylinder
			var cylinder_mesh := CylinderMesh.new()
			cylinder_mesh.top_radius = cylinder.radius
			cylinder_mesh.bottom_radius = cylinder.radius
			cylinder_mesh.height = cylinder.height
			visual.mesh = cylinder_mesh
			visual.material_override = _material(Color("#bd976b"), 0.46)
		else:
			var box := BoxShape3D.new()
			box.size = Vector3(0.20, 0.20, 0.20)
			col.shape = box
			var box_mesh := BoxMesh.new()
			box_mesh.size = box.size
			visual.mesh = box_mesh
			visual.material_override = _material(Color("#778b91"), 0.65)
		prop.add_child(col)
		prop.add_child(visual)
		spawned_count += 1

func _reset_props() -> void:
	for child in props.get_children():
		props.remove_child(child)
		child.queue_free()
	spawned_count = 0
	contact_fx_count = 0
	last_contact_fx_ms = -1000
	particle_effect.emitting = false
	dust_effect.emitting = false

func _launch_demo(kind: String) -> void:
	var folder := ProjectSettings.globalize_path(RUNTIME.path_join(kind))
	if not FileAccess.file_exists(folder.path_join("project.godot")) or not FileAccess.file_exists(folder.path_join(DEMOS[kind])):
		status.text = "尚未准备 %s：先运行 tools/open_effects_lab/prepare.py（见 docs）。" % kind
		return
	var pid := OS.create_process(OS.get_executable_path(), ["--path", folder, DEMOS[kind]])
	status.text = "已打开独立 %s 实验，关闭该窗口返回。" % kind if pid > 0 else "启动失败，请查阅准备日志。"

func _update_status() -> void:
	if status == null:
		return
	status.text = "光照 %s  |  镜面 %s  |  材质 %s  |  地面 %s" % [
		"增强" if enhanced else "基础",
		"平面反射" if planar else "普通表面",
		("扫描纹理+金属" if metal_ready else "扫描纹理") if use_assets and materials_ready else ("共享扫描/扩展未准备" if use_assets else "纯色"),
		"湿润对照" if wet_floor else "干燥",
	]

func _btn(parent: Node, label: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.pressed.connect(cb)
	parent.add_child(b)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	hud_panel = panel
	panel.offset_left = 12
	panel.offset_top = 12
	panel.custom_minimum_size.x = 550
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.045, 0.065, 0.08, 0.87)
	panel_style.border_color = Color("#74898e")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(7)
	panel_style.content_margin_left = 16
	panel_style.content_margin_right = 16
	panel_style.content_margin_top = 12
	panel_style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", panel_style)
	layer.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	var title := Label.new()
	title.text = "VILLA BREACH  /  OPEN EFFECTS LAB"
	title.add_theme_font_size_override("font_size", 23)
	stack.add_child(title)
	status = Label.new()
	stack.add_child(status)
	var help := Label.new()
	help.text = "捕获鼠标：WASD / 鼠标观察；Esc 释放。F1–F7 快捷对照。"
	stack.add_child(help)
	var row := HBoxContainer.new()
	stack.add_child(row)
	_btn(row, "捕获 / 走动", func(): _capture_mouse(true))
	_btn(row, "F1 光照", func(): enhanced = not enhanced; _apply_mode())
	_btn(row, "F2 镜面", func(): planar = not planar; _apply_mode())
	_btn(row, "F3 材质", func(): use_assets = not use_assets; _apply_mode())
	_btn(row, "F4 道具", _drop_props)
	_btn(row, "F5 清空", _reset_props)
	var row2 := HBoxContainer.new()
	stack.add_child(row2)
	_btn(row2, "F6 干/湿", func(): wet_floor = not wet_floor; _apply_mode())
	_btn(row2, "F7 布料释放/复位", _toggle_cloth)
	_btn(row2, "主动布娃娃", func(): _launch_demo("ragdoll"))
	_btn(row2, "Motion Matching", func(): _launch_demo("motion"))
	_btn(row2, "第一人称手臂动画", func(): _launch_demo("arms"))
	_btn(row2, "关闭实验室", func(): get_tree().quit())

	compact_help = Label.new()
	compact_help.text = "ESC · 释放鼠标  /  F1–F7 · 实验开关"
	compact_help.position = Vector2(16, 16)
	compact_help.add_theme_color_override("font_outline_color", Color.BLACK)
	compact_help.add_theme_constant_override("outline_size", 5)
	compact_help.visible = false
	layer.add_child(compact_help)
