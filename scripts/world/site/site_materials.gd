class_name SiteMaterials
extends RefCounted
## site 关卡建筑面程序化 PBR 材质（P2 精品化）：打破纯色白盒的塑料感。
## 素材库无现成墙/地/顶贴图，用程序化噪点纹理给反照率加细微变化 + 粗糙度贴图，
## 让墙面/楼板在灯光下有真实的材质颗粒而非均匀纯色。恐怖氛围靠三态灯光，
## 本模块只补「表面不塑料」这一层，不改变色调口径（仍走原 Effects.mat 配色）。
## 纹理用小尺寸 NoiseTexture2D（64×64），成本可忽略；按 key 缓存共享。

static var _cache: Dictionary = {}


## 生成一套建筑面材质（wall_ext/wall_int/slab/roof/rail/stair/frame），
## 基色沿用 site_level_builder 默认配色，叠加噪点反照率/粗糙度变化。
static func building_set() -> Dictionary:
	if _cache.has("set"):
		return _cache["set"]
	var out := {
		"wall_ext": _surface(Color(0.78, 0.76, 0.72), 0.92, 0.0, 0.05),
		"wall_int": _surface(Color(0.92, 0.91, 0.88), 0.9, 0.0, 0.04),
		"slab": _surface(Color(0.55, 0.52, 0.48), 0.85, 0.0, 0.07),
		"roof": _surface(Color(0.4, 0.4, 0.42), 0.9, 0.0, 0.06),
		"stair": _surface(Color(0.6, 0.58, 0.55), 0.88, 0.0, 0.06),
		"rail": _surface(Color(0.2, 0.2, 0.22), 0.8, 0.8, 0.03),
		"frame": _surface(Color(0.25, 0.25, 0.27), 0.8, 0.3, 0.03),
	}
	_cache["set"] = out
	return out


## 单表面材质：基色 + 噪点反照率微变化 + 粗糙度贴图。
## variation=反照率噪点强度（0..1，越小越均匀）。
static func _surface(base: Color, rough: float, metal: float, variation: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = base
	m.roughness = rough
	m.metallic = metal
	# 反照率噪点：白底 + 细微明暗颗粒，乘上基色后是「不均匀的墙」而非纯色塑料。
	var albedo_noise := NoiseTexture2D.new()
	albedo_noise.width = 64
	albedo_noise.height = 64
	albedo_noise.seamless = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.08
	albedo_noise.noise = fn
	albedo_noise.color_ramp = _ramp(Color(1.0 - variation, 1.0 - variation, 1.0 - variation), Color.WHITE)
	m.albedo_texture = albedo_noise
	# 粗糙度噪点：让高光在表面有细微变化（灯光下的材质颗粒）。
	var rough_noise := NoiseTexture2D.new()
	rough_noise.width = 64
	rough_noise.height = 64
	rough_noise.seamless = true
	var fn2 := FastNoiseLite.new()
	fn2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn2.frequency = 0.12
	rough_noise.noise = fn2
	rough_noise.color_ramp = _ramp(Color(rough - 0.08, rough - 0.08, rough - 0.08), Color(minf(rough + 0.08, 1.0), minf(rough + 0.08, 1.0), minf(rough + 0.08, 1.0)))
	m.roughness_texture = rough_noise
	return m


static func _ramp(lo: Color, hi: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, lo)
	g.set_color(1, hi)
	return g