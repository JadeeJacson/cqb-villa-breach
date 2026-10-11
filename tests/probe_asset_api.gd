extends SceneTree
## 一次性引擎能力探针（用完即删，不进回归）：素材库要用到的 4.7.2 特性先问一遍，别照文档猜。
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_asset_api.gd

func _initialize() -> void:
	print("### StandardMaterial3D 属性")
	_props(StandardMaterial3D.new(), [
		"transmission", "refraction", "clearcoat", "anisotropy", "iridescence", "sheen",
		"backlight", "proximity_fade", "depth", "billboard", "emission", "emission_",
		"albedo", "roughness", "metallic", "specular", "vertex_","shader_param", "cull",
		"normal", "height", "ao", "corner", "sss", "halo", "detail", "unshaded", "shading",
		"two_sided", "flat", "blend_mode", "shadow", "render_priority"])

	print("### StandardMaterial3D 枚举常量名")
	for e in ["Transparency", "ShadeParam", "TransmissionSource", "Refraction", "BillboardMode",
			"SpecularMode", "RoughnessMode", "MetallicMode", "AntialiasedHint", "TextureFilter",
			"ShadingMode", "CullMode", "Feature", "UseVertexLight", "DepthPassMode",
			"ProximityFadeMode", "DistanceFadeMode"]:
		print("  enum ", e, " -> ", ClassDB.class_get_enum_constants("StandardMaterial3D", e))

	print("### PrimitiveMesh 子类与属性")
	for cls in ["BoxMesh", "SphereMesh", "CylinderMesh", "CapsuleMesh", "PrismMesh", "TorusMesh", "QuadMesh", "PlaneMesh"]:
		var res: PrimitiveMesh = ClassDB.instantiate(cls) as PrimitiveMesh
		print("  ", cls, " exists=", res != null)
		if res != null:
			_props(res, ["size", "radius", "height", "top_radius", "bottom_radius", "radial_segments",
				"ring_only", "subdivide", "center", "inner_radius", "outer_radius", "size_2"])
			print("     aabb=", res.get_aabb(), " surfaces=", res.get_surface_count(),
				" mat_slots=", res.surface_material_override.size())

	print("### SurfaceTool 方法")
	_methods(SurfaceTool.new(), ["begin", "add_vertex", "set_normal", "set_uv", "set_uv2",
		"set_color", "generate_normals", "generate_tangents", "index", "deindex", "commit",
		"set_material", "create_from_primitive", "transform", "invert_cylindrical_normals",
		"add_triangle", "set_custom_format"])

	print("### Image 方法")
	_methods(Image.new(), ["create", "set_pixel", "get_pixel", "resize", "generate_mipmaps",
		"flip_y", "blend_rect", "fill", "convert", "crop", "get_region", "clamp", "normalize",
		"set_pixelv", "blit_rect", "blend_rect_mask", "get_used_rect", "set_data"])
	print("  Image.create static -> ", Image.create(4, 4, false, Image.FORMAT_RGBA8) != null)
	print("  ImageTexture.create_from_image -> ", ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8)) != null)

	print("### FastNoiseLite 属性")
	_props(FastNoiseLite.new(), ["noise_type", "seed", "frequency", "fractal_", "cellular_",
		"domain_warp", "noise_", "height_", "periodicity", "tiling", "remap"])

	print("### ShaderMaterial / Shader")
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nvoid fragment(){ ALBEDO = vec3(1.0); }\n"
	print("  Shader.from_code ok -> ", sh.code.length() > 0)
	var sm := ShaderMaterial.new()
	sm.shader = sh
	print("  set_shader_parameter -> ", sm.has_method("set_shader_parameter"))
	var vs := Shader.new()
	vs.code = "shader_type spatial;\nvoid vertex(){ POSITION += vec3(0.0, 0.0, 0.0); }\n"
	print("  vertex-mode shader built -> ", vs != null)

	print("### Light3D 派生")
	_props(OmniLight3D.new(), ["omni_range", "light_energy", "light_color", "shadow_enabled",
		"distance_fade", "light_indirect", "volumetric", "light_cull", "light_angular", "light_bake"])
	_props(SpotLight3D.new(), ["spot_range", "spot_angle", "spot_angle_attenuation",
		"light_projector", "light_energy", "shadow_enabled", "distance_decay", "specular"])

	print("### 物理/碰撞")
	_props(PhysicsMaterial.new(), ["bounce", "friction", "roughness", "absorbent", "blend_mode", "density"])
	_methods(RigidBody3D.new(), ["apply_impulse", "add_central_impulse", "apply_force",
		"set_state", "get_state", "freeze", "integrate_forces", "reset_physics_interpolation"])
	print("  ConvexPolygonShape3D.set_points -> ", ClassDB.instantiate("ConvexPolygonShape3D").has_method("set_points"))
	print("  CollisionShape3D disabled prop -> ", ("disabled" in _names(ClassDB.instantiate("CollisionShape3D"))))

	print("### 文本/标签")
	_props(ClassDB.instantiate("Label3D"), ["text", "font_size", "pixel_size", "outline_size",
		"modulate", "billboard", "alpha_sort_enabled", "thickness", "double_side", "shadow_size"])
	_props(ClassDB.instantiate("TextMesh"), ["text", "font_size", "outline_size", "centered", "mesh_type"])

	print("### 其它网格/装饰")
	_props(ClassDB.instantiate("Decal"), ["texture_albedo", "texture_normal", "size", "upper_fade", "lower_fade"])
	print("  GPUParticles3D -> ", ClassDB.instantiate("GPUParticles3D") != null,
		" CPUParticles3D -> ", ClassDB.instantiate("CPUParticles3D") != null)
	print("  SeparationRayShape3D -> ", ClassDB.instantiate("SeparationRayShape3D") != null)
	print("  WorldBoundaryMesh -> ", ClassDB.instantiate("WorldBoundaryMesh") != null)
	print("  OccluderInstance3D -> ", ClassDB.instantiate("OccluderInstance3D") != null)
	print("  import 完成")
	quit(0)


func _props(obj: Object, keys: Array) -> void:
	var got := _names(obj)
	var hit: Array = []
	for k in keys:
		for g in got:
			if g.begins_with(k) or g.contains(k):
				if not g in hit:
					hit.append(g)
	hit.sort()
	print("   ", hit)


func _methods(obj: Object, keys: Array) -> void:
	var out: Array = []
	for k in keys:
		out.append("%s=%s" % [k, obj.has_method(k)])
	print("   ", out)


func _names(obj: Object) -> Array:
	var out: Array = []
	for p in obj.get_property_list():
		out.append(String(p["name"]))
	return out
