extends RefCounted
## 材质工厂：把 props_tex 算出来的贴图组装成 StandardMaterial3D，并按参数缓存。
##
## 为什么单独一层：
## - 一件家具该用什么表面（木纹方向、瓷砖缝宽、布的新旧）应该由**成品素材**一句话决定，
##   而不是每个 builder 里手写七八行材质参数 —— 那正是白膜期"所有东西一样平"的根因。
## - 同一个 (种类, 参数) 必须拿到**同一个材质对象**：材质是资源，重复造等于重复占显存，
##   而且回归里"材质缓存条数"能当泄漏指标用。
##
## 实测过的事实（写在这里免得下次又照文档猜）：
## - 这台 4.7 的 Texture2D **没有** set_flag/Flags（贴图级过滤只能在材质侧设 texture_filter）。
## - 颜色图按线性采样会整体发白 → 开 `albedo_texture_force_srgb`（属性名以 get_property_list 为准）。
## - **没有** transmission / sheen / iridescence 这些属性：玻璃只能走 alpha + refraction_enabled。
## - 工程里 `rendering/lights_and_shadows/use_physical_light_units` = false，
##   所以灯的色温要在材质/灯色上自己给（props_tex.kelvin_to_rgb），设 lumens/temperature 不生效。

const Base = preload("res://scripts/props/props_tex.gd")
# _alloc(size, value) stores a flat roughness in RGB, with opaque alpha.
# Worn/painted roughness maps instead encode their varying values in alpha.
const GRAY_ROUGH := BaseMaterial3D.TEXTURE_CHANNEL_RED

static var _mats: Dictionary = {}


static func mat_count() -> int:
    return _mats.size()


static func clear() -> void:
    _mats.clear()


## 通用入口。kind 决定用哪张贴图与默认参数，p 里是能覆盖的参数：
##   tone / color / seed / uv(Vector3，x=平铺次数) / rough / metal / emission / emission_energy
##   alpha / unshaded / double_sided / refraction / clearcoat / triplanar / value(0..1 覆盖亮度)
static func surface(kind: String, p: Dictionary = {}) -> StandardMaterial3D:
    var key := _key(kind, p)
    if _mats.has(key):
        return _mats[key]
    var m := StandardMaterial3D.new()
    var uvv: Vector3 = p.get("uv", Vector3.ONE)
    m.uv1_scale = uvv
    m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    var maps: Dictionary = {}
    match kind:
        "wood":
            maps = Base.wood(p.get("tone", Color(0.48, 0.34, 0.22)), int(p.get("seed", 1)),
                int(p.get("planks", 4)), _size(p, Base.S_LARGE))
            _apply(m, maps, {"rough": 0.62, "metal": 0.0})
        "veneer":
            maps = Base.veneer(p.get("tone", Color(0.30, 0.20, 0.13)), int(p.get("seed", 2)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.34, "metal": 0.0})
        "crate":
            maps = Base.crate(p.get("tone", Color(0.30, 0.22, 0.13)), int(p.get("seed", 3)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.80})
        "fabric":
            maps = Base.fabric(p.get("color", Color(0.2, 0.28, 0.24)), int(p.get("seed", 5)),
                int(p.get("thread", 32)), _size(p, Base.S_STD), float(p.get("wear", 0.22)))
            _apply(m, maps, {"rough": 0.93}, GRAY_ROUGH)
        "leather":
            maps = Base.leather(p.get("color", Color(0.28, 0.17, 0.12)), int(p.get("seed", 6)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.48, "spec": 0.5})
        "carpet":
            maps = Base.carpet(p.get("color", Color(0.36, 0.27, 0.22)), int(p.get("seed", 7)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.96}, GRAY_ROUGH)
        "rug":
            maps = Base.rug(p.get("color", Color(0.36, 0.2, 0.18)),
                p.get("accent", Color(0.72, 0.58, 0.3)), int(p.get("seed", 8)),
                _size(p, Base.S_LARGE))
            _apply(m, maps, {"rough": 0.95}, GRAY_ROUGH)
        "plaster":
            maps = Base.plaster(p.get("color", Color(0.62, 0.6, 0.55)), int(p.get("seed", 9)),
                _size(p, Base.S_LARGE), float(p.get("bump", 1.0)))
            _apply(m, maps, {"rough": 0.88}, GRAY_ROUGH)
        "wall":
            maps = Base.wall_paint(p.get("color", Color(0.70, 0.68, 0.62)), int(p.get("seed", 10)),
                _size(p, Base.S_LARGE))
            _apply(m, maps, {"rough": 0.80}, GRAY_ROUGH)
        "tile":
            maps = Base.tile(p.get("color", Color(0.78, 0.80, 0.80)),
                p.get("grout", Color(0.50, 0.50, 0.48)), int(p.get("seed", 11)),
                int(p.get("grid", 6)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.22, "spec": 0.7})
        "marble":
            maps = Base.marble(p.get("color", Color(0.82, 0.82, 0.80)),
                p.get("vein", Color(0.40, 0.42, 0.45)), int(p.get("seed", 12)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.16, "spec": 0.8, "clearcoat": 0.3})
        "globe":
            # 地球仪 / 挂地图：清漆木球那种"半哑但反光一条"的手感，所以 rough 0.34 + spec 0.6。
            # 底色是按**夜战**定的：第一版海给 (0.13,0.26,0.40)，在 2700K 台灯下整颗球糊成
            # 一团黑（截图核对过），抬到下面这组之后白天/夜晚两种档都能读出大陆与经纬网。
            maps = Base.globe_map(p.get("ocean", Color(0.17, 0.33, 0.50)),
                p.get("land", Color(0.46, 0.48, 0.30)), int(p.get("seed", 32)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.34, "spec": 0.6})
        "concrete":
            maps = Base.concrete(p.get("color", Color(0.42, 0.42, 0.43)), int(p.get("seed", 13)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.9}, GRAY_ROUGH)
        "metal":
            maps = Base.brushed_metal(p.get("color", Color(0.62, 0.63, 0.66)), int(p.get("seed", 14)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.3, "metal": 1.0, "spec": 1.0})
        "rust":
            maps = Base.rusty_metal(p.get("color", Color(0.40, 0.42, 0.45)),
                p.get("rust", Color(0.36, 0.20, 0.10)), int(p.get("seed", 15)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.72, "metal": 0.65})
        "ceramic":
            maps = Base.ceramic(p.get("color", Color(0.86, 0.87, 0.88)), int(p.get("seed", 16)),
                _size(p, Base.S_PETITE))
            _apply(m, maps, {"rough": 0.14, "spec": 0.9, "clearcoat": 0.45})
        "paper":
            maps = Base.paper(p.get("color", Color(0.86, 0.84, 0.78)), int(p.get("seed", 17)),
                _size(p, Base.S_PETITE))
            _apply(m, maps, {"rough": 0.86}, GRAY_ROUGH)
        "spines":
            # 一整排书脊（见 props_tex.book_spines 那段注释：为什么画进贴图而不是逐本建模）。
            # uv 由调用方按"每本多宽"给，别让一张图被拉成一色条。
            maps = Base.book_spines(int(p.get("seed", 33)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.74, "spec": 0.35})
        "soil":
            maps = Base.soil(int(p.get("seed", 18)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.95}, GRAY_ROUGH)
        "leaf":
            maps = Base.leaf(String(p.get("kind", "broad")), p.get("color", Color(0.12, 0.34, 0.14)),
                int(p.get("seed", 19)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.55, "spec": 0.6})
            m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
            m.alpha_scissor_threshold = 0.42
            m.cull_mode = BaseMaterial3D.CULL_DISABLED
            m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
        "art":
            maps = Base.artwork(String(p.get("style", "landscape")), int(p.get("seed", 20)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.5}, GRAY_ROUGH)
        "glass":
            m = glass(p.get("tint", Color(0.62, 0.78, 0.86)), float(p.get("clarity", 0.16)))
        "cracked_glass":
            # 裂了但还立着的玻璃：裂纹处更不透明、更白。
            # 没用 detail 层，因为 detail 的 ADD 混合是把整面提亮，不是"只把裂纹画上去"。
            maps = Base.cracked_glass_map(p.get("tint", Color(0.62, 0.78, 0.86)),
                float(p.get("clarity", 0.13)), int(p.get("seed", 21)), _size(p, Base.S_PETITE))
            m = glass(p.get("tint", Color(0.62, 0.78, 0.86)), float(p.get("clarity", 0.13)))
            m.albedo_texture = maps["albedo"]
            m.albedo_texture_force_srgb = false
        "screen":
            # 电视画面：不参与光照（unshaded），亮部自己发 glow。
            var tex: Texture2D = Base.tv_frame(String(p.get("channel", "news")),
                int(p.get("phase", 0)), _size(p, Base.S_STD))["albedo"]
            m.albedo_texture = tex
            m.albedo_texture_force_srgb = true
            m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            m.emission_enabled = true
            m.emission_texture = tex
            m.emission = Color(1, 1, 1)
            m.emission_energy_multiplier = float(p.get("energy", 1.1))
            m.roughness = 0.12
            m.metallic = 0.0
            m.cull_mode = BaseMaterial3D.CULL_BACK
        "bulb":
            # 灯泡玻璃：本体近乎透明，只有点灯时靠自发光把玻璃"烧"亮
            var on := bool(p.get("on", true))
            m = glass(p.get("tint", Color(0.92, 0.88, 0.78)), 0.10)
            if on:
                m.emission_enabled = true
                m.emission = p.get("glow", Base.kelvin_to_rgb(2700.0))
                m.emission_energy_multiplier = float(p.get("energy", 3.2))
        "filament":
            m = StandardMaterial3D.new()
            m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            m.albedo_color = p.get("color", Base.kelvin_to_rgb(2700.0))
            m.emission_enabled = true
            m.emission = m.albedo_color
            m.emission_energy_multiplier = float(p.get("energy", 6.0))
        "emissive":
            m.albedo_color = p.get("color", Color(1, 1, 1))
            m.emission_enabled = true
            m.emission = m.albedo_color
            m.emission_energy_multiplier = float(p.get("energy", 1.6))
            m.roughness = float(p.get("rough", 0.5))
        "shade":
            # 灯罩：织物 + 从里面透出来的光（emission 强度由调用方按灯的状态给）
            maps = Base.fabric(p.get("color", Color(0.72, 0.6, 0.42)), int(p.get("seed", 22)),
                32, _size(p, Base.S_PETITE), 0.12)
            _apply(m, maps, {"rough": 0.9}, GRAY_ROUGH)
            m.emission_enabled = true
            m.emission = p.get("glow", Base.kelvin_to_rgb(2700.0))
            m.emission_energy_multiplier = float(p.get("glow_energy", 0.55))
            m.cull_mode = BaseMaterial3D.CULL_DISABLED
        "checker":
            maps = Base.checker_tile(p.get("color", Color(0.72, 0.72, 0.70)),
                p.get("color2", Color(0.24, 0.25, 0.27)),
                p.get("grout", Color(0.42, 0.42, 0.40)),
                int(p.get("cells", 6)), int(p.get("seed", 23)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.2, "spec": 0.85})
        "parquet":
            maps = Base.parquet(p.get("tone", Color(0.40, 0.27, 0.17)),
                int(p.get("seed", 24)), _size(p, Base.S_STD), int(p.get("blocks", 6)))
            _apply(m, maps, {"rough": 0.4})
        "brick":
            maps = Base.brick(p.get("color", Color(0.42, 0.24, 0.19)),
                p.get("mortar", Color(0.62, 0.60, 0.55)),
                int(p.get("seed", 25)), int(p.get("rows", 8)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.88}, GRAY_ROUGH)
        "flagstone":
            maps = Base.flagstone(p.get("color", Color(0.52, 0.51, 0.48)),
                p.get("color2", Color(0.44, 0.43, 0.40)),
                p.get("joint", Color(0.30, 0.29, 0.26)),
                int(p.get("cells", 5)), int(p.get("seed", 26)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.86}, GRAY_ROUGH)
        "conpanel":
            maps = Base.concrete_panel(p.get("color", Color(0.52, 0.52, 0.50)),
                int(p.get("seed", 27)), int(p.get("cells_x", 3)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.9}, GRAY_ROUGH)
        "roof_tile":
            maps = Base.roof_tile(p.get("color", Color(0.26, 0.28, 0.31)),
                int(p.get("seed", 28)), int(p.get("cols", 9)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.74}, GRAY_ROUGH)
        "pattern_carpet":
            maps = Base.pattern_carpet(p.get("color", Color(0.30, 0.14, 0.13)),
                p.get("accent", Color(0.62, 0.50, 0.30)), int(p.get("seed", 29)),
                _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.95}, GRAY_ROUGH)
        "plate":
            maps = Base.plate(String(p.get("text", "000")),
                p.get("color", Color(0.14, 0.24, 0.44)),
                p.get("accent", Color(0.92, 0.92, 0.90)), _size(p, Base.S_PETITE),
                bool(p.get("frame", true)), float(p.get("face_aspect", 0.0)))
            m.albedo_texture = maps["albedo"]
            m.albedo_texture_force_srgb = true
            m.roughness = 0.35
            m.metallic = 0.10
            m.metallic_specular = 0.6
        "peg":
            maps = Base.pegplate(p.get("color", Color(0.72, 0.68, 0.60)),
                p.get("hole", Color(0.16, 0.15, 0.14)), float(p.get("pitch", 0.10)),
                int(p.get("seed", 30)), _size(p, Base.S_STD))
            _apply(m, maps, {"rough": 0.72}, GRAY_ROUGH)
        "solid":
            m.albedo_color = p.get("color", Color(0.6, 0.6, 0.6))
            m.roughness = float(p.get("rough", 0.8))
            m.metallic = float(p.get("metal", 0.0))
            if p.has("emission"):
                m.emission_enabled = true
                m.emission = p["emission"]
                m.emission_energy_multiplier = float(p.get("emission_energy", 1.4))
        _:
            m.albedo_color = p.get("color", Color(0.6, 0.6, 0.6))
    _mats[key] = m
    return m


## 把 maps（albedo/normal/rough）装进材质
static func _apply(m: StandardMaterial3D, maps: Dictionary, o: Dictionary,
        rough_channel := BaseMaterial3D.TEXTURE_CHANNEL_ALPHA) -> void:
    var alb: Texture2D = maps.get("albedo", null)
    if alb != null:
        m.albedo_texture = alb
        m.albedo_texture_force_srgb = true
    var nrm: Texture2D = maps.get("normal", null)
    if nrm != null:
        m.normal_enabled = true
        m.normal_texture = nrm
        m.normal_scale = 1.0
    var rgh: Texture2D = maps.get("rough", null)
    if rgh != null:
        m.roughness_texture = rgh
        # 与生成器对齐：带变化的 1,1,1,a 图读 alpha；不透明灰阶图读红通道。
        # 只修正取样，不更改现有 .res 缓存，也不额外生成贴图。
        m.roughness_texture_channel = rough_channel
        m.roughness = 1.0
    else:
        m.roughness = float(o.get("rough", 0.8))
    m.metallic = float(o.get("metal", 0.0))
    m.metallic_specular = float(o.get("spec", 0.5))
    if float(o.get("clearcoat", 0.0)) > 0.0:
        m.clearcoat_enabled = true
        m.clearcoat = float(o["clearcoat"])
        m.clearcoat_roughness = 0.08


## 透明玻璃：alpha + 屏幕折射 + 低粗糙。thickness 只影响颜色深浅。
## 实测这台 4.7 的 StandardMaterial3D **没有** transmission / ior，折射只有 refraction_enabled。
static func glass(tint: Color = Color(0.62, 0.78, 0.86), clarity: float = 0.16,
        refraction: float = 0.035) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.albedo_color = Color(tint.r, tint.g, tint.b, clarity)
    m.roughness = 0.03
    m.metallic = 0.0
    m.metallic_specular = 1.0
    m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
    if refraction > 0.0:
        m.refraction_enabled = true
        m.refraction_scale = refraction
    m.shadow_to_opacity = true
    return m


## 参数化小工具：贴图尺寸档位可以被 p["size"] 覆盖
static func _size(p: Dictionary, dflt: int) -> int:
    return int(p.get("size", dflt))


## 缓存键：种类 + 全部参数。参数值用 String() 而不是 "%s" % 数组（那条写法会把数组当参数列表）。
static func _key(kind: String, p: Dictionary) -> String:
    var parts: Array = [kind]
    var ks := p.keys()
    ks.sort()
    for k in ks:
        parts.append("%s=%s" % [k, str(p[k])])
    return "|".join(parts)
