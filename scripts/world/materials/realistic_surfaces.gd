extends RefCounted
## Shared CC0, metre-scaled material resources. Does not create collision, navigation or light nodes.
const ARCH_SHADER := preload("res://scripts/world/materials/architectural_pbr.gdshader")
const SETS := {
	"tile": ["res://assets/environment/shared_pbr/v1/tile_albedo.webp", "res://assets/environment/shared_pbr/v1/tile_normal.webp", "res://assets/environment/shared_pbr/v1/tile_orm.webp"],
	"service_tile": ["res://assets/environment/shared_pbr/v1/service_tile_albedo.webp", "res://assets/environment/shared_pbr/v1/service_tile_normal.webp", "res://assets/environment/shared_pbr/v1/service_tile_orm.webp"],
	"plaster": ["res://assets/environment/shared_pbr/v1/plaster_albedo.webp", "res://assets/environment/shared_pbr/v1/plaster_normal.webp", "res://assets/environment/shared_pbr/v1/plaster_orm.webp"],
	"steel": ["res://assets/environment/shared_pbr/v1/steel_albedo.webp", "res://assets/environment/shared_pbr/v1/steel_normal.webp", "res://assets/environment/shared_pbr/v1/steel_orm.webp"],
	"wood": ["res://assets/environment/shared_pbr/v1/wood_albedo.webp", "res://assets/environment/shared_pbr/v1/wood_normal.webp", "res://assets/environment/shared_pbr/v1/wood_orm.webp"],
	"fabric": ["res://assets/environment/shared_pbr/v1/fabric_albedo.webp", "res://assets/environment/shared_pbr/v1/fabric_normal.webp", "res://assets/environment/shared_pbr/v1/fabric_orm.webp"],
	"cardboard": ["res://assets/environment/shared_pbr/v1/cardboard_albedo.webp", "res://assets/environment/shared_pbr/v1/cardboard_normal.webp", "res://assets/environment/shared_pbr/v1/cardboard_orm.webp"],
	"concrete": ["res://assets/environment/shared_pbr/v1/concrete_albedo.webp", "res://assets/environment/shared_pbr/v1/concrete_normal.webp", "res://assets/environment/shared_pbr/v1/concrete_orm.webp"],
}

## The source project exports all resources. Load lazily; the startup/menu
## does not retain 24 textures if neither mall nor lab is running. ResourceLoader
## reuses live resources automatically; material references own their lifetime.
static func texture_set(kind: String) -> Array:
	if not SETS.has(kind):
		return []
	var textures: Array = []
	for path in SETS[kind]:
		textures.append(ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_REUSE))
	return textures

static func finish(material: StandardMaterial3D, kind: String, metres: float, tint: Color, roughness: float, metallic: float, triplanar := true) -> void:
	if not SETS.has(kind):
		push_error("Unknown shared PBR material " + kind)
		return
	var textures: Array = texture_set(kind)
	material.albedo_color = tint
	material.albedo_texture = textures[0]
	material.normal_enabled = true
	material.normal_texture = textures[1]
	material.normal_scale = 0.65
	# ORM is shared by roughness, metalness, and AO. Do not duplicate image data.
	material.roughness_texture = textures[2]
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.metallic_texture = textures[2] if metallic > 0.0 else null
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	material.ao_enabled = true
	material.ao_texture = textures[2]
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.roughness = roughness
	material.metallic = metallic
	material.uv1_scale = Vector3.ONE / maxf(metres, 0.01)
	material.uv1_triplanar = triplanar
	material.uv1_world_triplanar = triplanar
	material.uv1_triplanar_sharpness = 12.0
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

static func plain(material: StandardMaterial3D) -> void:
	material.albedo_texture = null
	material.normal_enabled = false
	material.normal_texture = null
	material.roughness_texture = null
	material.metallic_texture = null
	material.ao_enabled = false
	material.ao_texture = null
	material.uv1_triplanar = false
	material.uv1_world_triplanar = false

static func solid(kind: String, metres: float, tint: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	finish(material, kind, metres, tint, roughness, metallic)
	return material

static func architecture(surface_kind: int, finish_v2 := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = ARCH_SHADER
	material.set_shader_parameter("surface_kind", surface_kind)
	material.set_shader_parameter("finish_v2", finish_v2)
	# Explicit zero mask preserves the historical paint response; commercial
	# wall planner sets it only on selected source faces.
	material.set_shader_parameter("commercial_wall_faces", Vector4.ZERO)
	material.set_shader_parameter("commercial_wall_base_y", 0.0)
	for entry in [["floor","tile"],["service","service_tile"],["plaster","plaster"],["concrete","concrete"]]:
		var textures: Array = texture_set(entry[1])
		material.set_shader_parameter(entry[0] + "_albedo", textures[0])
		material.set_shader_parameter(entry[0] + "_normal", textures[1])
		material.set_shader_parameter(entry[0] + "_orm", textures[2])
	return material
