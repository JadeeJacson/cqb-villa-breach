extends RefCounted
## 素材库 catalog 数据件的小读取器（cqb 侧）。
##
## 只复用**数据**（vendored 的 packs/*.json：parts/drawers/doors/surfaces 全是纯 box/cyl
## 描述，无模型依赖），不 vendor 素材库的 addon 运行时——那套（PropCatalog/CQBAssetBridge）
## 是 4.5.1 mock 口径且与游戏自带的命中/玻璃/音效栈重叠，按 INTERACTION-AND-CQB.md
## 自己的建议「先少量验证、逐批迁移」走自建小件。
##
## 材质名表逐字取自 asset-library props/prop_materials.gd 的 default()（色值/粗糙度/
## 金属度一致），只保留 residential 用到的名字——别墅家具是 catalog 件换不来，但
## 附加进来的 catalog 家具要用同一套配色才不违和。
## 坐标约定与素材库一致：**原点 = 底面中心，正面朝 +Z，米制**；parts 的 pos.y 是中心高。

const METALLIC := {
    "metal": [0.6, 0.4], "metal_dark": [0.6, 0.4], "steel": [0.7, 0.35],
    "grey_steel": [0.45, 0.5], "mirror": [0.9, 0.05],
}
const EMISSIVE := {"led_red": 1.5, "led_green": 1.2, "screen": 0.15, "screen_blue": 0.9}
const COLORS := {
    "wood": Color(0.55, 0.38, 0.24), "wood_dark": Color(0.33, 0.23, 0.16), "wood_light": Color(0.75, 0.6, 0.42),
    "metal": Color(0.62, 0.64, 0.66), "metal_dark": Color(0.2, 0.21, 0.23),
    "steel": Color(0.72, 0.74, 0.76), "grey_steel": Color(0.45, 0.47, 0.5),
    "fabric": Color(0.38, 0.42, 0.5), "fabric_dark": Color(0.17, 0.19, 0.23),
    "plastic": Color(0.75, 0.75, 0.72), "glass": Color(0.7, 0.85, 0.9, 0.35),
    "paper": Color(0.92, 0.9, 0.84), "ceramic": Color(0.9, 0.88, 0.82),
    "screen": Color(0.05, 0.12, 0.18), "cardboard": Color(0.66, 0.5, 0.33),
    "black": Color(0.06, 0.06, 0.07), "white": Color(0.88, 0.88, 0.86),
    "beige": Color(0.78, 0.74, 0.62), "mirror": Color(0.75, 0.82, 0.85),
    "red": Color(0.7, 0.08, 0.06), "led_red": Color(0.9, 0.1, 0.08), "led_green": Color(0.1, 0.85, 0.3),
    "screen_blue": Color(0.12, 0.3, 0.7), "cable_blue": Color(0.1, 0.25, 0.75), "cable_yellow": Color(0.9, 0.78, 0.15),
}

static var _mats: Dictionary = {}


## 名字 → StandardMaterial3D（与 Effects.mat 同一套缓存思路，但按 catalog 名字空间独立）
static func material(name: String) -> StandardMaterial3D:
    if _mats.has(name):
        return _mats[name]
    var m := StandardMaterial3D.new()
    var c: Color = COLORS.get(name, Color(0.6, 0.6, 0.6))
    m.albedo_color = c
    m.roughness = 0.75
    if c.a < 1.0:
        m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    if METALLIC.has(name):
        m.metallic = METALLIC[name][0]
        m.roughness = METALLIC[name][1]
    if EMISSIVE.has(name):
        m.emission_enabled = true
        m.emission = c
        m.emission_energy_multiplier = EMISSIVE[name]
    _mats[name] = m
    return m


## 读一个 vendored pack：返回 {kind 名: entry 字典}
static func load_pack(path: String) -> Dictionary:
    var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
    if not parsed is Dictionary or not parsed.has("kinds"):
        return {}
    var kinds: Variant = parsed["kinds"]
    if kinds is Dictionary:
        return kinds
    return {}


## 把 entry.parts 渲染成一个 Node3D（原点=底面中心）。box: [w,h,d]，cyl: [r,h]；
## pos 缺省 [0,0,0]（y=中心高）。负深度只在 villa 用到的一小撮材质里出现，按 0 处理。
static func build_visual(entry: Dictionary) -> Node3D:
    var root := Node3D.new()
    root.name = "CatalogVisual"
    for part: Dictionary in entry.get("parts", []):
        var node := MeshInstance3D.new()
        if part.has("box"):
            var size: Array = part["box"]
            var mesh := BoxMesh.new()
            mesh.size = Vector3(maxf(size[0], 0.001), maxf(size[1], 0.001), maxf(size[2], 0.001))
            node.mesh = mesh
        elif part.has("cyl"):
            var cyl: Array = part["cyl"]
            var cm := CylinderMesh.new()
            cm.top_radius = maxf(cyl[0], 0.001)
            cm.bottom_radius = cm.top_radius
            cm.height = maxf(cyl[1], 0.001)
            node.mesh = cm
        else:
            continue
        node.material_override = material(str(part.get("mat", "wood")))
        root.add_child(node)
        var pos: Array = part.get("pos", [0, 0, 0])
        node.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
    return root


## entry 的占地/碰撞尺寸：collision 字段优先（L 形等），缺省 = size 整盒
static func collision_size(entry: Dictionary) -> Vector3:
    var custom: Variant = entry.get("collision")
    if custom is Array and not (custom as Array).is_empty() and (custom[0] as Dictionary).has("box"):
        var b: Array = (custom[0] as Dictionary)["box"]
        return Vector3(float(b[0]), float(b[1]), float(b[2]))
    var size: Array = entry.get("size", [0.5, 0.5, 0.5])
    return Vector3(float(size[0]), float(size[1]), float(size[2]))
