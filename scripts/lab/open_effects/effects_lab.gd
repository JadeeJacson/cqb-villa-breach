extends Node3D
## Source-only visual laboratory. Does not use gameplay autoloads, save files, AI or combat.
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
var enhanced := true
var planar := true
var use_assets := true
var materials_ready := false
var pitch := 0.0
var yaw := 0.0
var props: Node3D
var particle_effect: GPUParticles3D
var moving_sample: MeshInstance3D
var lights: Array[Light3D] = []
var spawned_count := 0
var cached_textures: Dictionary = {}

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
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_F1: enhanced = not enhanced; _apply_mode()
			KEY_F2: planar = not planar; _apply_mode()
			KEY_F3: use_assets = not use_assets; _apply_mode()
			KEY_F4: _drop_props()
			KEY_F5: _reset_props()

func _material(color: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat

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

func _light(pos: Vector3, color: Color, energy: float, radius: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.shadow_enabled = true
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
	wall_material.uv1_scale = Vector3(4, 2, 1)
	var floor_ok := _maps(floor_material, "tile")
	var wall_ok := _maps(wall_material, "wood")
	materials_ready = floor_ok and wall_ok
	var trim := _material(Color("#29333c"), 0.34, 0.7)
	var teal := _material(Color("#245b65"), 0.35, 0.25)
	var ceiling := _material(Color("#404a51"), 0.86)
	var emit := _material(Color("#e3d9bc"), 0.3)
	emit.emission_enabled = true
	emit.emission = Color("#ffe5af")
	emit.emission_energy_multiplier = 2.2
	_box("Floor", Vector3(0, -0.1, 0), Vector3(10, 0.2, 14), floor_material)
	_box("Back", Vector3(0, 1.9, -7), Vector3(10, 3.8, 0.2), wall_material)
	_box("Front", Vector3(0, 1.9, 7), Vector3(10, 3.8, 0.2), wall_material)
	for side in [-1, 1]:
		_box("Side", Vector3(side * 5, 1.9, 0), Vector3(0.2, 3.8, 14), wall_material)
		_box("KickPlate", Vector3(side * 4.88, 0.18, 0), Vector3(0.08, 0.36, 13.75), trim, false)
		for z in [-5.5, -2.5, 0.5, 3.5, 6.5]:
			_box("Rib", Vector3(side * 4.85, 1.9, z), Vector3(0.2, 3.8, 0.15), trim, false)
	_box("Ceiling", Vector3(0, 3.85, 0), Vector3(10, 0.2, 14), ceiling)
	for z in [-4.5, 0.0, 4.5]:
		_box("LightBar", Vector3(0, 3.68, z), Vector3(3.6, 0.09, 0.17), emit, false)
		_light(Vector3(0, 3.25, z), Color("#ffdfb5"), 2.9, 7.0)
	_light(Vector3(-4, 2.5, -4), Color("#83c5ec"), 1.1, 4.5)
	_light(Vector3(4, 2.5, -4), Color("#b1d1ff"), 1.1, 4.5)
	# Actual V-Sekai planar mirror; the alternate material is probe/SSR reflective.
	_box("MirrorBacking", Vector3(0, 1.95, -6.83), Vector3(4.3, 2.5, 0.12), trim)
	mirror = MIRROR.instantiate()
	mirror.position = Vector3(0, 1.95, -6.74)
	mirror.scale = Vector3(4.05, 2.25, 1.0)
	mirror.set("mirror_resolution_scale", 0.6)
	add_child(mirror)
	var fallback := _box("ProbeSurface", mirror.position - Vector3(0,0,0.015), Vector3(4.05, 2.25, 0.02), _material(Color("#bac4d5"), 0.035, 1.0), false)
	fallback.name = "ProbeSurface"
	probe = ReflectionProbe.new()
	probe.size = Vector3(9.6, 3.6, 13.6)
	probe.position = Vector3(0, 1.8, 0)
	probe.interior = true
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)
	for i in 4:
		var x := -3.6 + float(i) * 2.4
		_box("Display", Vector3(x, 0.48, -3.8), Vector3(0.9, 0.96, 0.9), teal)
		var mat := _material(Color("#d6b184") if i == 3 else Color("#a7c1ce"), 0.07 + float(i) * 0.23, 0.95 if i < 2 else 0.0)
		_sphere(Vector3(x, 1.32, -3.8), mat)
	moving_sample = _sphere(Vector3(1.4, 1.62, -5.5), _material(Color("#dc6949"), 0.18, 0.72), 0.24)
	_box("Bench", Vector3(3.5, 0.42, 2.2), Vector3(2.1, 0.84, 1.1), trim)
	# Native GPU particle example, independently resettable.
	particle_effect = GPUParticles3D.new()
	particle_effect.position = Vector3(3.5, 1.1, 2.2)
	particle_effect.amount = 40
	particle_effect.lifetime = 1.2
	particle_effect.one_shot = true
	particle_effect.explosiveness = 0.95
	particle_effect.emitting = false
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 70.0
	process.initial_velocity_min = 1.0
	process.initial_velocity_max = 3.0
	process.gravity = Vector3(0, -3.5, 0)
	process.scale_min = 0.4
	process.scale_max = 1.0
	particle_effect.process_material = process
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.025
	particle_mesh.height = 0.05
	particle_mesh.material = emit
	particle_effect.draw_pass_1 = particle_mesh
	add_child(particle_effect)
	props = Node3D.new()
	props.name = "PhysicsProps"
	add_child(props)
	player = CharacterBody3D.new()
	player.position = Vector3(0, 0.02, 5)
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
	camera.fov = 76
	camera.current = true
	player.add_child(camera)

func _apply_mode() -> void:
	environment.ssao_enabled = enhanced
	environment.ssil_enabled = enhanced
	environment.ssr_enabled = enhanced
	environment.glow_enabled = enhanced
	environment.volumetric_fog_enabled = enhanced
	environment.volumetric_fog_density = 0.012
	environment.sdfgi_enabled = enhanced
	probe.visible = enhanced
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
	_update_status()

func _drop_props() -> void:
	if spawned_count >= 36:
		_reset_props()
	for i in 9:
		var prop := RigidBody3D.new()
		prop.mass = 0.25 + float(i) * 0.08
		prop.position = Vector3(3.5 + float(i % 3) * 0.24 - 0.24, 1.25 + float(floori(float(i) / 3.0)) * 0.23, 2.2)
		props.add_child(prop)
		var box := BoxShape3D.new()
		box.size = Vector3(0.20, 0.20, 0.20)
		var col := CollisionShape3D.new()
		col.shape = box
		prop.add_child(col)
		_box("Ceramic", Vector3.ZERO, box.size, _material(Color("#d1b8a0"), 0.5), false, prop)
		spawned_count += 1
	particle_effect.restart()
	particle_effect.emitting = true

func _reset_props() -> void:
	for child in props.get_children():
		props.remove_child(child)
		child.queue_free()
	spawned_count = 0
	particle_effect.emitting = false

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
	status.text = "光照 %s  |  镜面 %s  |  材质 %s" % [
		"增强" if enhanced else "基础",
		"平面反射" if planar else "普通表面",
		"扫描纹理" if use_assets and materials_ready else ("未准备资产" if not materials_ready else "纯色"),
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
	panel.offset_left = 12
	panel.offset_top = 12
	panel.custom_minimum_size.x = 550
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
	help.text = "捕获鼠标：WASD / 鼠标观察；Esc 释放。F1–F5 快捷对照。"
	stack.add_child(help)
	var row := HBoxContainer.new()
	stack.add_child(row)
	_btn(row, "捕获 / 走动", func(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	_btn(row, "F1 光照", func(): enhanced = not enhanced; _apply_mode())
	_btn(row, "F2 镜面", func(): planar = not planar; _apply_mode())
	_btn(row, "F3 材质", func(): use_assets = not use_assets; _apply_mode())
	_btn(row, "F4 道具", _drop_props)
	_btn(row, "F5 清空", _reset_props)
	var row2 := HBoxContainer.new()
	stack.add_child(row2)
	_btn(row2, "主动布娃娃", func(): _launch_demo("ragdoll"))
	_btn(row2, "Motion Matching", func(): _launch_demo("motion"))
	_btn(row2, "第一人称手臂动画", func(): _launch_demo("arms"))
	_btn(row2, "关闭实验室", func(): get_tree().quit())
