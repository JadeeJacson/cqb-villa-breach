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
	lab.use_assets = false
	lab._apply_mode()
	expect(lab.floor_material.albedo_texture == null and not lab.floor_material.normal_enabled, "asset toggle off")
	lab.use_assets = true
	lab._apply_mode()
	expect((lab.floor_material.albedo_texture != null) == prepared, "asset toggle restored only if prepared")
	lab._drop_props()
	await get_tree().physics_frame
	expect(lab.props.get_child_count() == 9, "rigid props created")
	for count in 5:
		lab._drop_props()
	expect(lab.props.get_child_count() <= 36, "prop budget")
	lab._reset_props()
	expect(lab.props.get_child_count() == 0 and lab.spawned_count == 0, "clear props")
	lab.enhanced = true
	lab.planar = true
	lab._apply_mode()
	expect(lab.environment.ssr_enabled and lab.mirror.visible, "enhanced restored")
	print("OPEN_EFFECTS_SMOKE checks=%d failures=%d prepared=%s" % [checks, failures, prepared])
	get_tree().quit(0 if failures == 0 else 1)
