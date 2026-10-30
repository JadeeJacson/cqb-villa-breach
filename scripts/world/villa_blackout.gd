extends RefCounted
## 别墅停电模式（时段第 4 档「停电」，只由 villa_mission_builder.initialize 接入正式别墅）。
##
## 进图时大部分灯是灭的，三条回路把灯分成三类：
##   应急回路（KEEP_ON）——客厅落地灯 + 两盏新摆的台灯，昏暗、不受电闸控制，撑起基本方位感；
##   故障回路（FLICKER）——厨房 + 地下设备间的坏灯，挂 FAULTY 行为件一直闪（独立回路，
##                         断电也闪，顺便当配电箱的指路标）；
##   主照明（其余 practical 灯）——全部由地下设备间南墙的总配电箱控制，进图默认全灭，
##                         玩家可以摸黑下去合闸（白炽预热渐亮），也可以全程夜视/手电打。
## 环境光压到规格书的 moon_ambient_energy，夜视镜在黑暗里才有用武之地。
##
## 灯罩/透光罩的自发光面按「最近灯」做空间归属绑定（_bind_emissives）：灯灭罩也灭，
## 合闸时罩跟着预热一起爬亮。屏幕/玻璃窗/钟面等无主发光面不碰（名字排除 + 半径外不认领）。
##
## 纪律（与 prop_lamp_fx / shadow_budget 同源）：
## - 不抽全局 randf()：闪烁全部 hash 派生，verify 门禁的随机流不被扰动；
## - 关灯走 visible=false（light_budget 的同一开关），不碰 shadow_enabled
##   （影子预算靠 base_shadow meta 对账，投影照常由它管）；
## - 灯的能量渐变全交 prop_lamp_fx（白炽热惯性 0.45s），本文件只拨开关。

const Fx = preload("res://scripts/props/prop_lamp_fx.gd")
const Lamp = preload("res://scripts/props/prop_light.gd")
const Breaker = preload("res://scripts/world/villa_breaker.gd")

## 应急回路：拉闸也亮的灯（进 sample.lights 的名字）
const KEEP_ON := ["LivingFloorLamp"]
## 故障回路：坏灯闪烁的房间（1F 厨房 + B1 设备间——设备间那盏正好照着配电箱）
const FLICKER := ["ServiceKitchen", "B1Light_b1_utility"]
## 无主发光面排除：这些名字的网格的 emission 不属于任何一盏室内灯
const UNBOUND_HINTS := ["Screen", "TV", "Monitor", "Display", "Window", "Glass", "Clock",
    "Bulb", "Filament", "LampFx", "Label"]
## 配电箱位置：B1 设备间南墙（房间 x -9..-4.5 / z -14..-11）。南墙已有明装管（x=-6.75）
## 与档案铭牌（x≈-2.95），落在 x=-8.1 避开；箱面朝 +z（室内）。
const BREAKER_AT := Vector3(-8.1, -2.05, -13.84)


static func is_active() -> bool:
    return GameState.level_variant == 3


static func apply(sample: Dictionary) -> Dictionary:
    var env: Environment = sample.environment
    var ambient_on := env.ambient_light_energy
    var ambient_off := float(sample.definition.data.environment.get("moon_ambient_energy",
        ambient_on * 0.35))
    var keep: Array = []
    var flicker: Array = []
    var mains: Array = []
    var lights: Array = []
    lights.append_array(sample.lights)
    lights.append_array(sample.get("exterior_lights", []))
    for light in lights:
        if not is_instance_valid(light):
            continue
        # moon 组（月光窗/花园低灯）是夜景，不吃室内电，停电也不灭
        if String(light.get_meta("art_light_group", "")) != "practical":
            continue
        var light_name := String(light.name)
        if light_name in KEEP_ON:
            _attach_fx(light, Fx.Mode.INCANDESCENT, true)
            keep.append(light)
        elif light_name in FLICKER:
            _attach_fx(light, Fx.Mode.FAULTY, true)
            flicker.append(light)
        else:
            _attach_fx(light, Fx.Mode.INCANDESCENT, false)
            light.visible = false
            mains.append(light)
    if mains.is_empty():
        return {"ok": false, "error": "blackout_no_main_lights"}
    var extras := _bind_emissives(sample, keep + flicker + mains)
    env.ambient_light_energy = ambient_off
    var lamp_west := _table_lamp(sample, Vector3(-5.65, 0.812, -10.35), 2350.0, 0.5, 2.9, "WestStudy")
    var lamp_hall := _table_lamp(sample, Vector3(-0.35, 4.212, -6.3), 2450.0, 0.5, 2.9, "UpperHall")
    var breaker := Breaker.new()
    breaker.name = "VillaBreaker"
    breaker.position = BREAKER_AT
    breaker.configure(mains, env, ambient_on, ambient_off)
    sample.root.add_child(breaker)
    # 台灯锚点随 meta 暴露：villa_breakable_props 据此避让（果盘和台灯曾叠在二层条案同一点）
    return {"ok": true, "breaker": breaker, "main": mains, "keep_on": keep,
        "flicker": flicker, "ambient_on": ambient_on, "ambient_off": ambient_off,
        "emissive_bound": extras,
        "lamps": [lamp_west.position, lamp_hall.position]}


## 给一盏规格灯挂行为件：能量渐变/闪烁全由 fx 驱动，本文件只管 visible。
static func _attach_fx(light: Light3D, mode: int, on: bool) -> void:
    var fx := Fx.new()
    fx.name = "BlackoutFx"
    fx.light = light
    fx.base_energy = light.light_energy
    fx.mode = mode
    fx.on = on
    light.add_child(fx)


## 把透光罩/扩散板的自发光面按「最近灯」绑到那盏灯的 BlackoutFx 上：
## 灯灭罩也灭、合闸预热时罩一起爬亮。半径外或命中排除名的发光面一律不认领。
static func _bind_emissives(sample: Dictionary, lights: Array) -> int:
    var bound := 0
    var stack: Array = [sample.visual]
    while not stack.is_empty():
        var node: Node = stack.pop_back()
        for child in node.get_children():
            stack.append(child)
        if not (node is MeshInstance3D):
            continue
        var mi := node as MeshInstance3D
        if mi.mesh == null or _hinted(String(mi.name)):
            continue
        var home := _nearest_light(mi.global_position, lights)
        if home.is_empty():
            continue
        var fx: Node = (home["light"] as Node).get_node_or_null("BlackoutFx")
        if fx == null:
            continue
        for surface in mi.mesh.get_surface_count():
            var mat := mi.get_active_material(surface)
            if not (mat is StandardMaterial3D):
                continue
            var std := mat as StandardMaterial3D
            if not std.emission_enabled:
                continue
            var copy: StandardMaterial3D = std.duplicate()
            copy.resource_name = std.resource_name + "_Blackout"
            copy.emission_enabled = false
            var base := std.emission_energy_multiplier
            if mi.material_override == std:
                mi.material_override = copy
            else:
                mi.set_surface_override_material(surface, copy)
            fx.extras.append({"mat": copy, "base": base})
            bound += 1
    return bound


static func _hinted(name: String) -> bool:
    var lower := name.to_lower()
    for hint in UNBOUND_HINTS:
        if hint.to_lower() in lower:
            return true
    return false


static func _nearest_light(at: Vector3, lights: Array) -> Dictionary:
    var best := {}
    var best_d := INF
    for light in lights:
        if not is_instance_valid(light):
            continue
        var l := light as Light3D
        var d := at.distance_to((light as Node3D).global_position)
        var reach := 0.9
        if l is OmniLight3D:
            reach = maxf(0.9, (l as OmniLight3D).omni_range * 0.55)
        elif l is SpotLight3D:
            reach = maxf(0.9, (l as SpotLight3D).spot_range * 0.55)
        if d < reach and d < best_d:
            best_d = d
            best = {"light": light}
    return best


## 应急回路的新台灯：prop_light 的成品件（陶瓷座 + 透光布罩 + 罩内小灯泡，
## 自带 LampFx 白炽微闪）。西书房那盏就在「交易名单」物证旁边——停电局里
## 玩家摸到书房时第一眼看见的东西。
static func _table_lamp(sample: Dictionary, at: Vector3, kelvin: float, energy: float,
        range_m: float, room: String) -> Node3D:
    var lamp := Lamp.lamp_table({"on": true, "energy": energy, "range": range_m,
        "kelvin": kelvin, "seed": 31 + room.length()})
    lamp.name = "BlackoutTableLamp_" + room
    lamp.position = at
    sample.visual.add_child(lamp)
    return lamp
