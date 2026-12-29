extends SceneTree
## Original neutral head only: verify real Godot glTF import and material bindings.
const MODULE := "res://assets/characters/v2/parts/00_Skin_HeadNeck.gltf"
var checks := 0
var failures := 0

func _ok(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("SKIN_DETAIL_FAIL ", message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var resource := load(MODULE) as PackedScene
	_ok(resource != null, "production packaged neutral head loads")
	if resource == null:
		quit(1)
		return
	var model := resource.instantiate()
	root.add_child(model)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	_ok(meshes.size() == 1, "same single neutral head mesh")
	if meshes.size() != 1:
		quit(1)
		return
	var mesh := (meshes[0] as MeshInstance3D).mesh
	var skin: StandardMaterial3D
	var lips: StandardMaterial3D
	for idx in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(idx) as StandardMaterial3D
		if mat and mat.resource_name == "Skin_PBR":
			skin = mat
			var attrs := mesh.surface_get_arrays(idx)
			var vertices: PackedVector3Array = attrs[Mesh.ARRAY_VERTEX]
			var tangents: PackedFloat32Array = attrs[Mesh.ARRAY_TANGENT]
			_ok(tangents.size() == vertices.size() * 4 and vertices.size() > 3000, "imported original UV surface has tangent space")
		if mat and mat.resource_name == "Lip":
			lips = mat
	_ok(skin != null and lips != null and mesh.get_surface_count() == 2, "original skin and lip surfaces remain separate")
	if skin == null or lips == null:
		quit(1)
		return
	_ok(skin.albedo_texture != null and skin.metallic == 0.0, "artist skin albedo and nonmetal remain")
	_ok(skin.normal_enabled and skin.normal_texture != null, "real skin surface binds detail normal map")
	_ok(skin.normal_scale > 0.0 and skin.normal_scale < 1.0, "normal perturbation intentionally attenuated")
	_ok(skin.roughness_texture != null, "real skin surface binds regional roughness map")
	_ok(is_equal_approx(skin.roughness, 1.0), "linear roughness pixels used at intended full range")
	_ok(not lips.normal_enabled and lips.normal_texture == null and lips.roughness_texture == null and absf(lips.roughness-0.68)<0.001, "lip surface not overridden")
	if skin.normal_texture != null and skin.roughness_texture != null:
		print("[SKIN-TEXTURES] normal=", skin.normal_texture.get_size(), " roughness=", skin.roughness_texture.get_size(), " channel=", skin.roughness_texture_channel, " normal_scale=", skin.normal_scale)
		_ok(skin.normal_texture.get_size()==Vector2(1024,1024) and skin.roughness_texture.get_size()==Vector2(512,512), "real imported 1024/512-pixel assets")
		_ok(skin.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_GREEN, "glTF linear green channel selected")
		_ok(skin.normal_texture != skin.roughness_texture and skin.albedo_texture != skin.normal_texture and skin.albedo_texture != skin.roughness_texture, "three independent semantic textures")
		var ni := skin.normal_texture.get_image()
		var ri := skin.roughness_texture.get_image()
		_ok(ni != null and ri != null and ni.has_mipmaps() and ri.has_mipmaps(), "both bound textures contain imported mip levels")
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	_ok(skeletons.size()==1 and (skeletons[0] as Skeleton3D).get_bone_count()==164, "original skinned character retained")
	model.free()
	print("[NEUTRAL-SKIN] checks=", checks, " failed=", failures)
	quit(1 if failures else 0)
