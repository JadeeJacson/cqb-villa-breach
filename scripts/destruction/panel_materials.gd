extends RefCounted
## Adapted from destruction-spike/scripts/cqb_lab/cqb_materials.gd.
## Materials are panel-owned; only immutable imported textures are shared.

const TEX := "res://assets/environment/villa_rooms/batch1/"

static func create(role: String = "plaster") -> StandardMaterial3D:
	var family := "oak" if role == "floor" else "plaster"
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TEX + "material_%s_%s_color.jpg" % [family, family])
	m.normal_texture = load(TEX + "material_%s_%s_normal.jpg" % [family, family])
	m.normal_enabled = true
	var orm: Texture2D = load(TEX + "material_%s_%s_orm.jpg" % [family, family])
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_enabled = true
	m.albedo_color = Color(0.85, 0.78, 0.66) if role == "floor" else Color(0.92, 0.90, 0.86)
	var uv_scale := 2.2 if role == "floor" else 1.6
	m.uv1_scale = Vector3.ONE * uv_scale
	return m
