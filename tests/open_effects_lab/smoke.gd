extends Node
const LAB = preload("res://scenes/labs/open_effects_lab.tscn")
const REGISTRY = preload("res://scripts/lab/lab_registry.gd")
var checks := 0
var failures := 0

func expect(condition: bool, name_: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("OPEN_EFFECTS_FAIL ", name_)

func _ready() -> void:
	var entries: Array = REGISTRY.browse("featured", "Open Effects")
	expect(entries.size() == 1, "exactly one lab entry")
	if entries.size() == 1:
		expect(entries[0]["source_only"], "source-only")
		expect(entries[0]["scene"] == "res://scenes/labs/open_effects_lab.tscn", "real scene path")
	var lab = LAB.instantiate()
	add_child(lab)
	await get_tree().process_frame
	expect(is_instance_valid(lab.camera) and lab.camera.current, "walkable camera")
	expect(lab.environment.ssr_enabled and lab.environment.ssao_enabled and lab.environment.ssil_enabled, "enhanced enabled")
	expect(lab.environment.volumetric_fog_enabled and lab.environment.sdfgi_enabled, "enhanced GI/fog")
	expect(lab.mirror.visible, "mirror visible")
	var mirror_camera: Camera3D = lab.mirror.get_node("LeftViewport/Camera3D")
	expect(mirror_camera.environment == lab.reflected_environment and not lab.reflected_environment.ssr_enabled, "mirror matched environment without nested SSR")
	expect(lab.get_node_or_null("InspectionLane") != null, "gallery modular architecture")
	expect(lab.get_node_or_null("GalleryTitle") is Label3D, "in-world signage")
	expect(lab.shared_finished_materials.size() >= 10, "shared gallery surfaces registered")
	var ceiling: MeshInstance3D = lab.get_node("CeilingBody/Ceiling")
	var bench: MeshInstance3D = lab.get_node("WorkbenchTopBody/WorkbenchTop")
	expect(ceiling.material_override.albedo_texture != null and ceiling.material_override.normal_enabled, "ceiling actual PBR scan")
	expect(bench.material_override.albedo_texture != null and bench.material_override.normal_enabled, "workbench actual PBR scan")
	var shared_count: int = lab.shared_finished_materials.size()
	lab.use_assets = false
	lab._apply_mode()
	expect(ceiling.material_override.albedo_texture == null and bench.material_override.albedo_texture == null, "gallery PBR comparison off")
	lab.use_assets = true
	lab._apply_mode()
	expect(ceiling.material_override.albedo_texture != null and bench.material_override.albedo_texture != null, "gallery PBR comparison restored")
	expect(lab.cloth is SoftBody3D and lab.cloth_pins.size() == 2, "cloth and two corner pins")
	if lab.cloth_pins.size() == 2:
		await get_tree().physics_frame
		var released: int = lab.cloth_pins[1]
		var initial_point: Vector3 = lab.cloth.get_point_transform(released)
		expect(lab.cloth.is_point_pinned(released), "corner initially pinned")
		lab._toggle_cloth()
		expect(lab.cloth_release and not lab.cloth.is_point_pinned(released) and lab.cloth.is_point_pinned(lab.cloth_pins[0]), "release only one corner")
		for step in 30:
			await get_tree().physics_frame
		var free_point: Vector3 = lab.cloth.get_point_transform(released)
		expect(free_point.is_finite() and free_point.distance_to(initial_point) > 0.04, "free cloth corner physically moves")
		lab._toggle_cloth()
		expect(not lab.cloth_release and lab.cloth.is_point_pinned(lab.cloth_pins[1]), "reset repins fabric")
		expect(lab.shared_finished_materials.size() == shared_count, "fabric reset retires old material registration")
	var dry_rough: float = lab.floor_material.roughness
	lab.wet_floor = true
	lab._apply_mode()
	expect(lab.floor_material.roughness < dry_rough, "wet comparison reduces roughness")
	lab.wet_floor = false
	lab._apply_mode()
	expect(is_equal_approx(lab.floor_material.roughness,dry_rough), "dry setting restores roughness")
	lab._capture_mouse(true)
	expect(not lab.hud_panel.visible and lab.compact_help.visible, "capture unobstructed view")
	lab._capture_mouse(false)
	expect(lab.hud_panel.visible and not lab.compact_help.visible, "restore full controls")
	lab.enhanced = false
	lab.planar = false
	lab._apply_mode()
	expect(not lab.environment.ssr_enabled and not lab.environment.ssil_enabled and not lab.environment.sdfgi_enabled, "baseline disables enhanced effects")
	expect(not lab.mirror.visible, "mirror off")
	expect(lab.mirror.get_node("LeftViewport").render_target_update_mode == SubViewport.UPDATE_DISABLED, "off halts render")
	var prepared := FileAccess.file_exists(ProjectSettings.globalize_path("res://tools/open_effects_lab/runtime/PREPARED.json"))
	expect(lab.materials_ready == prepared, "asset status accurate")
	if prepared:
		expect(lab.floor_material.albedo_texture != null and lab.wall_material.normal_texture != null, "scan maps loaded")
	var steel_present := FileAccess.file_exists(ProjectSettings.globalize_path("res://tools/open_effects_lab/runtime/materials/steel_metal.png"))
	expect(lab.metal_ready == steel_present, "optional metal availability")
	if steel_present:
		expect(lab.metal_material.metallic_texture != null and lab.metal_material.normal_enabled, "steel metalness and normal map")

	lab.use_assets = false
	lab._apply_mode()
	expect(lab.floor_material.albedo_texture == null and not lab.floor_material.normal_enabled, "asset toggle off")
	lab.use_assets = true
	lab._apply_mode()
	expect((lab.floor_material.albedo_texture != null) == prepared, "asset toggle restored only if prepared")
	lab._drop_props()
	await get_tree().physics_frame
	expect(lab.props.get_child_count() == 9, "rigid props created")
	if lab.props.get_child_count() == 9:
		expect(lab.props.get_child(0).get_child(0).shape is SphereShape3D and lab.props.get_child(1).get_child(0).shape is CylinderShape3D and lab.props.get_child(2).get_child(0).shape is BoxShape3D, "three collider shapes")
		expect(lab.props.get_child(0).physics_material_override.friction != lab.props.get_child(2).physics_material_override.friction, "different physical surfaces")
	for physics_step in 60:
		await get_tree().physics_frame
	expect(lab.contact_fx_count > 0, "actual rigid contact triggers visual event")
	for count in 5:
		lab._drop_props()
	expect(lab.props.get_child_count() <= 36, "prop budget")
	lab._reset_props()
	expect(lab.props.get_child_count() == 0 and lab.spawned_count == 0 and lab.contact_fx_count == 0, "clear props")
	lab.enhanced = true
	lab.planar = true
	lab._apply_mode()
	expect(lab.environment.ssr_enabled and lab.mirror.visible, "enhanced restored")
	print("OPEN_EFFECTS_SMOKE checks=%d failures=%d prepared=%s" % [checks, failures, prepared])
	get_tree().quit(0 if failures == 0 else 1)
