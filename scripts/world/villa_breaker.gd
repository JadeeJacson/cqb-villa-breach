extends Node3D
## 别墅停电模式的总配电箱：地下设备间南墙，停电模式的电力总开关。
##
## 交互走玩家 F 键级联（player.gd _breaker_in_reach：组 villa_breaker，2.1m 内按距离
## 命中，门优先于闸）。箱体/闸刀/指示灯全是程序件；合闸后主照明经 prop_lamp_fx 的
## 白炽预热渐亮（透光罩 extras 一起爬亮），拉闸渐灭 0.85s 后整组 visible=false。
## 指示灯是独立电池回路：断电时也亮红光——黑地下室里它就是给玩家的信标。
##
## 纪律：只拨 visible / fx.set_on / 环境光，不碰 shadow_enabled 与 base_shadow
## meta（影子预算的对账账本不动）；不消耗任何 RNG。

const LEVER_ON := -0.14      # 闸刀竖起 = 合闸
const LEVER_OFF := 0.98      # 闸刀倒向箱门 = 分闸
const GREEN := Color(0.35, 1.0, 0.45)
const RED := Color(1.0, 0.16, 0.10)
const HIDE_DELAY := 0.85     # 拉闸后等白炽灯丝凉透再摘 visible

var powered := false
var _mains: Array = []
var _env: Environment = null
var _ambient_on := 0.0
var _ambient_off := 0.0
var _lever: Node3D = null
var _led_mat: StandardMaterial3D = null
var _led_light: OmniLight3D = null
var _hide_left := -1.0


func configure(mains: Array, env: Environment, ambient_on: float, ambient_off: float) -> void:
    _mains = mains
    _env = env
    _ambient_on = ambient_on
    _ambient_off = ambient_off
    _build()


func toggle() -> void:
    set_powered(not powered)


func set_powered(v: bool) -> void:
    if v == powered:
        return
    powered = v
    var tw := create_tween()
    tw.tween_property(_lever, "rotation:x", LEVER_ON if v else LEVER_OFF, 0.28) \
        .set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    var led_color := GREEN if v else RED
    _led_mat.albedo_color = led_color
    _led_mat.emission = led_color
    _led_light.light_color = led_color
    AudioManager.play_3d("door_close", global_position, -2.0, 0.55 if v else 0.72)
    for light in _mains:
        if not is_instance_valid(light):
            continue
        var fx: Node = light.get_node_or_null("BlackoutFx")
        if fx != null:
            fx.set_on(v)
        if v:
            light.visible = true
    _hide_left = -1.0 if v else HIDE_DELAY
    if _env != null:
        _env.ambient_light_energy = _ambient_on if v else _ambient_off


func _process(delta: float) -> void:
    if _hide_left <= 0.0:
        return
    _hide_left -= delta
    if _hide_left > 0.0:
        return
    for light in _mains:
        if not is_instance_valid(light):
            continue
        var fx: Node = light.get_node_or_null("BlackoutFx")
        if fx == null or not fx.on:
            light.visible = false


func _mat(color: Color, metal := 0.7, rough := 0.38) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.metallic = metal
    m.roughness = rough
    return m


func _box(parent: Node3D, n: String, at: Vector3, size: Vector3, m: Material) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.name = n
    var shape := BoxMesh.new()
    shape.size = size
    mesh.mesh = shape
    mesh.position = at
    mesh.material_override = m
    parent.add_child(mesh)
    return mesh


func _build() -> void:
    add_to_group("villa_breaker")
    # 箱体碰撞（layer 1）：交互射线能点到面板，当作墙挂件不参与门那套
    var body := StaticBody3D.new()
    body.name = "PanelBody"
    body.collision_layer = 1
    body.collision_mask = 0
    add_child(body)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(0.44, 0.62, 0.12)
    shape.shape = box
    body.add_child(shape)
    var shell := _mat(Color(0.34, 0.37, 0.39))
    _box(self, "Panel", Vector3.ZERO, Vector3(0.42, 0.60, 0.10), shell)
    _box(self, "PanelDoor", Vector3(0, -0.02, 0.055), Vector3(0.36, 0.52, 0.014),
        _mat(Color(0.28, 0.30, 0.32)))
    # 上方进线管
    var conduit := MeshInstance3D.new()
    conduit.name = "Conduit"
    var cyl := CylinderMesh.new()
    cyl.top_radius = 0.021
    cyl.bottom_radius = 0.021
    cyl.height = 0.22
    conduit.mesh = cyl
    conduit.position = Vector3(0, 0.38, -0.02)
    conduit.material_override = shell
    add_child(conduit)
    # 闸刀座 + 手柄（rotation.x：正 = 倒向玩家 = 分闸）
    _box(self, "LeverPlate", Vector3(0, 0.07, 0.058), Vector3(0.12, 0.24, 0.012),
        _mat(Color(0.16, 0.17, 0.18), 0.3, 0.6))
    _lever = Node3D.new()
    _lever.name = "Lever"
    _lever.position = Vector3(0, 0.07, 0.070)
    add_child(_lever)
    _box(_lever, "Handle", Vector3(0, 0.085, 0), Vector3(0.034, 0.17, 0.024),
        _mat(Color(0.55, 0.42, 0.18), 0.8, 0.32))
    var knob := MeshInstance3D.new()
    knob.name = "Knob"
    var sphere := SphereMesh.new()
    sphere.radius = 0.026
    sphere.height = 0.052
    knob.mesh = sphere
    knob.position = Vector3(0, 0.17, 0)
    knob.material_override = _mat(Color(0.12, 0.12, 0.13), 0.2, 0.5)
    _lever.add_child(knob)
    _lever.rotation.x = LEVER_OFF
    # 电池回路指示灯：红灯 = 断电，绿灯 = 合闸；一小粒 omni 当黑地下室信标
    _led_mat = StandardMaterial3D.new()
    _led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _led_mat.albedo_color = RED
    _led_mat.emission_enabled = true
    _led_mat.emission = RED
    _led_mat.emission_energy_multiplier = 2.2
    var led := MeshInstance3D.new()
    led.name = "Indicator"
    var lens := CylinderMesh.new()
    lens.top_radius = 0.011
    lens.bottom_radius = 0.011
    lens.height = 0.014
    led.mesh = lens
    led.position = Vector3(0.14, -0.18, 0.058)
    led.material_override = _led_mat
    add_child(led)
    _led_light = OmniLight3D.new()
    _led_light.name = "IndicatorGlow"
    _led_light.light_color = RED
    _led_light.light_energy = 0.22
    _led_light.omni_range = 1.7
    _led_light.shadow_enabled = false
    _led_light.position = Vector3(0.14, -0.18, 0.11)
    add_child(_led_light)
