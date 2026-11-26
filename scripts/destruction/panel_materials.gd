extends RefCounted
## Adapted from destruction-spike/scripts/cqb_lab/cqb_materials.gd.
## Materials are panel-owned; only immutable imported textures are shared.
##
## 墙体破坏丰富化（玩法维度）：材质不止外观，还定破坏手感——
## 石膏板轻脆（一炸一大片、粉尘大）、木板中等、混凝土硬（要多次/大当量、碎块重）。
## breach_profile 给 panel_wall 用：blast_resistance 抬高有效半径门槛、
## fragment_speed 缩放碎块飞溅、dust 缩放粉尘量。plaster/floor 旧角色逐字保留。

const TEX := "res://assets/environment/villa_rooms/batch1/"

## 材质破坏属性表：resistance=抗爆（越高越难炸，乘在半径门槛上）、
## frag_speed=碎块速度倍率、dust=粉尘量倍率、debris_mass=碎块质量倍率。
const BREACH_PROFILES := {
	"drywall": {"resistance": 0.7, "frag_speed": 1.25, "dust": 1.5, "debris_mass": 0.6, "family": "plaster", "tint": Color(0.93, 0.91, 0.87)},
	"plaster": {"resistance": 0.8, "frag_speed": 1.15, "dust": 1.3, "debris_mass": 0.7, "family": "plaster", "tint": Color(0.92, 0.90, 0.86)},
	"wood": {"resistance": 1.0, "frag_speed": 1.0, "dust": 0.7, "debris_mass": 0.9, "family": "oak", "tint": Color(0.85, 0.78, 0.66)},
	"concrete": {"resistance": 1.6, "frag_speed": 0.75, "dust": 1.0, "debris_mass": 1.6, "family": "stone", "tint": Color(0.72, 0.72, 0.70)},
	"brick": {"resistance": 1.35, "frag_speed": 0.85, "dust": 1.1, "debris_mass": 1.3, "family": "stone", "tint": Color(0.78, 0.62, 0.55)},
}


## 取材质破坏属性（未知角色回落 plaster，绝不空）。
static func breach_profile(role: String) -> Dictionary:
	if BREACH_PROFILES.has(role):
		return BREACH_PROFILES[role]
	if role == "floor":
		return BREACH_PROFILES["wood"]
	return BREACH_PROFILES["plaster"]


static func create(role: String = "plaster") -> StandardMaterial3D:
	var prof := breach_profile(role)
	var family := String(prof["family"])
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
	m.albedo_color = prof["tint"]
	var uv_scale := 2.2 if role == "floor" else 1.6
	m.uv1_scale = Vector3.ONE * uv_scale
	return m
