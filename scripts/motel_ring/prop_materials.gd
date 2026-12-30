class_name MotelRingMaterials
extends RefCounted
## 默认灰盒材质（按目录里的材质名）。风格层（写实 / 二次元）传入同名键的字典即可整体替换，组件不关心具体外观。
## 键 = 目录（含摆件包）里 materials 列出的名字；未列出的材质名会得到 null（目录自检会报错）。
static var _cache: Dictionary = {}

## 自发光材质的强度（名字 → emission_energy_multiplier）；其余材质不发光
const EMISSIVE := {"led": 0.6, "screen": 0.15, "bulb": 2.0, "light_panel": 1.5, "led_red": 1.5, "led_green": 1.2,
	"led_warm": 1.0, "screen_blue": 0.9, "chroma_green": 0.25, "chroma_blue": 0.25}
## 金属感材质（名字 → [metallic, roughness]）
const METALLIC := {"metal": [0.6, 0.4], "metal_dark": [0.6, 0.4], "steel": [0.7, 0.35], "grey_steel": [0.45, 0.5], "mirror": [0.9, 0.05]}

static func default() -> Dictionary:
	if _cache.is_empty():
		var defs := {
			"wood": Color(0.55, 0.38, 0.24), "wood_dark": Color(0.33, 0.23, 0.16), "wood_light": Color(0.75, 0.6, 0.42),
			"metal": Color(0.62, 0.64, 0.66), "metal_dark": Color(0.2, 0.21, 0.23),
			"steel": Color(0.72, 0.74, 0.76), "grey_steel": Color(0.45, 0.47, 0.5),
			"fabric": Color(0.38, 0.42, 0.5), "fabric_dark": Color(0.17, 0.19, 0.23),
			"plastic": Color(0.75, 0.75, 0.72), "glass": Color(0.7, 0.85, 0.9, 0.35),
			"paper": Color(0.92, 0.9, 0.84), "ceramic": Color(0.9, 0.88, 0.82),
			"screen": Color(0.05, 0.12, 0.18), "cardboard": Color(0.66, 0.5, 0.33),
			"led": Color(0.1, 0.9, 0.35), "gold": Color(0.85, 0.7, 0.25),
			"black": Color(0.06, 0.06, 0.07), "white": Color(0.88, 0.88, 0.86),
			"beige": Color(0.78, 0.74, 0.62), "foam": Color(0.07, 0.07, 0.08), "grey_panel": Color(0.5, 0.52, 0.54),
			"mirror": Color(0.75, 0.82, 0.85), "red": Color(0.7, 0.08, 0.06),
			"bulb": Color(1.0, 0.85, 0.55), "light_panel": Color(0.95, 0.95, 0.9),
			"led_red": Color(0.9, 0.1, 0.08), "led_green": Color(0.1, 0.85, 0.3), "led_warm": Color(1.0, 0.7, 0.35),
			"screen_blue": Color(0.12, 0.3, 0.7), "chroma_green": Color(0.05, 0.62, 0.18), "chroma_blue": Color(0.05, 0.2, 0.7),
			"cable_blue": Color(0.1, 0.25, 0.75), "cable_yellow": Color(0.9, 0.78, 0.15), "cable_orange": Color(0.9, 0.4, 0.1)}
		for k in defs:
			var m := StandardMaterial3D.new()
			m.albedo_color = defs[k]
			m.roughness = 0.75
			if defs[k].a < 1.0:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			if METALLIC.has(k):
				m.metallic = METALLIC[k][0]
				m.roughness = METALLIC[k][1]
			if EMISSIVE.has(k):
				m.emission_enabled = true
				m.emission = defs[k]
				m.emission_energy_multiplier = EMISSIVE[k]
			_cache[k] = m
		# 摆件包里数据化的材质：{color:[r,g,b(,a)], rough, metallic, emissive}
		var extra: Dictionary = MotelRingPropFactory.material_defs()
		for k in extra:
			var e: Dictionary = extra[k]
			var c: Array = e.get("color", [0.6, 0.6, 0.6])
			var col := Color(c[0], c[1], c[2], c[3] if c.size() > 3 else 1.0)
			var m := StandardMaterial3D.new()
			m.albedo_color = col
			m.roughness = float(e.get("rough", 0.75))
			m.metallic = float(e.get("metallic", 0.0))
			if col.a < 1.0:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			if float(e.get("emissive", 0.0)) > 0.0:
				m.emission_enabled = true
				m.emission = col
				m.emission_energy_multiplier = float(e.emissive)
			_cache[k] = m
	return _cache
