extends Node3D
## 素材实验场：单独启动的一张"检视用"地图，不进任务表、不改主菜单、不动任何共享文件。
##
## 跑法：cqb\start-lab.bat（或 start-game.bat res://scenes/prop_lab.tscn）
##
## 这个场景回答三个问题，其余一概不管：
## 1) 每件成品在**别墅那种暗环境**里长什么样（默认夜间，灯全亮；N 切白天看材质）；
## 2) 它的体积与白模盒对不对得上 —— 按 C 切"白模对照"，成品隐去、原位出现半透明盒，
##    盒子就是 furniture_kit 会占的那个盒；
## 3) 动态行为对不对（灯预热与微闪、电视画面与屏幕光、叶子的风、钟的针、玻璃碎）——
##    按 F 聚焦到面前那件，它会绕着你慢慢转，近到能看叶脉。
##
## 陈列是**自动**的：按 props_lib 的 venue 分组，每个场景一条翼（wing），翼内每 5 件一行。
## 壁挂件自带一小面样墙、吸顶件自带一块样顶板 —— 不然排到第二第三行就没东西可挂了。
## 所以新加一件成品只要进注册表 + 标 venue，就会出现在实验场里，不需要改这个文件。
##
## 场景里的每一件都从注册表来，没有任何"只在实验场存在"的手工摆放（样板间除外，
## 那三处是"搬进关卡会长什么样"的演示，用的也全是注册表里的件）。

const Props = preload("res://scripts/props/props_lib.gd")
const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Tex = preload("res://scripts/props/props_tex.gd")
const Screens = preload("res://scripts/props/prop_screen.gd")
const Glass = preload("res://scripts/props/prop_glass.gd")
const Plant = preload("res://scripts/props/prop_plant.gd")

## 翼与行的尺寸（米）
const WING_W := 21.0
const COLS := 5
const SLOT_DX := 3.9
const ROW_DZ := 3.8
const ROW_Z0 := -7.6
const WALL_H := 3.1
const PODIUM_H := 0.92
const DIORAMA_Z := 6.2           # 样板间排在翼的前面（+Z 那侧）

var _venues: Array = []
var _wing_x := {}                # venue -> 中心 x
var _hall_w := 40.0
var _hall_d := 34.0

var _cam: Camera3D
var _cam_pivot: Node3D
var _inspect: SpotLight3D = null        # 跟着相机的检视灯（V 开关，默认开）
var _yaw := 0.0
var _pitch := 0.0
var _vel := Vector3.ZERO
var _focus: Node3D = null
var _focus_ang := 0.0
var _focus_r := 1.5
var _night := true
var _lamps_on := true
var _whitebox := false
var _help := true
var _tags_on := true
var _lights: Array = []
var _props: Array = []
var _tags: Array = []
var _boxes_root: Node3D = null
var _hud: CanvasLayer = null
var _help_label: Label = null
var _stat_label: Label = null
var _target_label: Label3D = null
var _tasks: Array = []
var _task_i := 0
var _t0 := 0
var _built_at := 0
var _shot_at := -1.0
var _pose := {}


func _ready() -> void:
    for a in OS.get_cmdline_user_args():
        if String(a) == "--day":
            _night = false
        if String(a).begins_with("--shot="):
            _shot_at = float(String(a).get_slice("=", 1))
        if String(a).begins_with("--cam="):
            # --cam=x,y,z,yaw,pitch[,检视灯能量]：截图位点写进命令行，别人能原样复现我看到的画面
            var parts: PackedStringArray = String(a).get_slice("=", 1).split(",")
            if parts.size() >= 3:
                _pose["x"] = float(parts[0])
                _pose["y"] = float(parts[1])
                _pose["z"] = float(parts[2])
            if parts.size() >= 5:
                _pose["yaw"] = float(parts[3])
                _pose["pitch"] = float(parts[4])
            if parts.size() >= 6:
                _pose["lamp"] = float(parts[5])
    _t0 = Time.get_ticks_msec()
    _layout()
    _environment()
    _hall()
    _camera()
    _hud_layers()
    _tasks.append(func(): _build_bays())
    for k in Props.keys():
        _tasks.append(_make_task(String(k)))
    _tasks.append(func(): _build_dioramas())
    _tasks.append(func(): _finish_build())
    set_process(true)


## 一条任务 = 造一件成品。逐帧造的原因：程序化贴图首次生成很慢（冷启动整表实测 222 秒），
## 一口气做完会把开局卡死；分帧做能显示进度，也让"哪一件慢"看得见。
func _make_task(key: String) -> Callable:
    return func(): _place_prop(key)


func _layout() -> void:
    _venues = []
    for v in Props.venues():
        if Props.of_venue(String(v)).size() > 0:
            _venues.append(String(v))
    var n := maxi(_venues.size(), 1)
    _hall_w = float(n) * WING_W + 6.0
    _hall_d = 34.0
    for i in n:
        _wing_x[_venues[i]] = (float(i) - float(n - 1) * 0.5) * WING_W


## 规格名 -> 它该站的位置：按 venue 内序号排成 COLS 列一行
func _slot_of(key: String) -> Dictionary:
    var v := Props.venue_of(key)
    var list := Props.of_venue(v)
    var idx := list.find(key)
    if idx < 0:
        idx = 0
    var col := idx % COLS
    var row := int(idx / COLS)
    var cx := float(_wing_x.get(v, 0.0))
    return {"x": cx + (float(col) - float(COLS - 1) * 0.5) * SLOT_DX,
        "z": ROW_Z0 + float(row) * ROW_DZ, "wing": cx}


# ============================================================
#  环境 / 大厅
# ============================================================

func _environment() -> void:
    var we := WorldEnvironment.new()
    we.name = "WorldEnvironment"
    var e := Environment.new()
    e.background_mode = Environment.BG_COLOR
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    e.glow_enabled = true
    e.fog_enabled = true
    we.environment = e
    add_child(we)
    _apply_env()
    var sun := DirectionalLight3D.new()
    sun.name = "Sun"
    add_child(sun)
    _apply_sun(sun)


## 与游戏里 ENV_NIGHT / ENV_DAY 同组数值（照 LevelBuilder 那两档），
## 这样"在场里看着行"就等于"在别墅里看着行"。
func _apply_env() -> void:
    var we := get_node_or_null("WorldEnvironment")
    if we == null:
        return
    var e: Environment = we.environment
    if _night:
        e.background_color = Color(0.030, 0.040, 0.060)
        e.background_energy_multiplier = 1.0
        e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        e.ambient_light_color = Color(0.36, 0.42, 0.52)
        e.ambient_light_energy = 0.55
        e.glow_intensity = 0.80
        e.glow_bloom = 0.05
        e.fog_light_color = Color(0.16, 0.20, 0.26)
        e.fog_density = 0.012
    else:
        e.background_color = Color(0.74, 0.78, 0.84)
        e.background_energy_multiplier = 1.0
        e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        e.ambient_light_color = Color(0.74, 0.78, 0.84)
        e.ambient_light_energy = 1.35
        e.glow_intensity = 0.22
        e.glow_bloom = 0.03
        e.fog_light_color = Color(0.75, 0.79, 0.85)
        e.fog_density = 0.004


func _apply_sun(sun: DirectionalLight3D) -> void:
    if _night:
        sun.light_color = Color(0.62, 0.70, 0.86)
        sun.light_energy = 0.22
        sun.rotation_degrees = Vector3(-48, 30, 0)
    else:
        sun.light_color = Color(1.0, 0.96, 0.86)
        sun.light_energy = 1.1
        sun.rotation_degrees = Vector3(-58, 140, 0)
    sun.shadow_enabled = true


func _hall() -> void:
    var floor_mat := M.surface("wood", {"tone": Color(0.42, 0.30, 0.20), "seed": 3001,
        "planks": 6, "uv": Vector3(_hall_w / 3.2, _hall_d / 3.2, 1)})
    var wall_mat := M.surface("plaster", {"color": Color(0.56, 0.55, 0.52), "seed": 3002,
        "uv": Vector3(_hall_w / 3.0, 1.6, 1)})
    var ceil_mat := M.surface("wall", {"color": Color(0.62, 0.62, 0.60), "seed": 3003,
        "uv": Vector3(_hall_w / 3.0, _hall_d / 3.0, 1)})
    _box_body(Vector3(_hall_w, 0.2, _hall_d), Vector3(0, -0.1, 0), floor_mat, "wood")
    _box_body(Vector3(_hall_w, WALL_H, 0.2), Vector3(0, WALL_H * 0.5, -_hall_d * 0.5), wall_mat)
    _box_body(Vector3(_hall_w, WALL_H, 0.2), Vector3(0, WALL_H * 0.5, _hall_d * 0.5), wall_mat)
    _box_body(Vector3(0.2, WALL_H, _hall_d), Vector3(-_hall_w * 0.5, WALL_H * 0.5, 0), wall_mat)
    _box_body(Vector3(0.2, WALL_H, _hall_d), Vector3(_hall_w * 0.5, WALL_H * 0.5, 0), wall_mat)
    _box_body(Vector3(_hall_w, 0.2, _hall_d), Vector3(0, WALL_H, 0), ceil_mat)
    # 踢脚线：墙根一条深木色，房间立刻不像"无限大的灰盒"
    var skirt := M.surface("veneer", {"tone": Color(0.20, 0.15, 0.11), "seed": 3004})
    for zz in [-_hall_d * 0.5 + 0.06, _hall_d * 0.5 - 0.06]:
        add_child(G.node(G.mesh_box(Vector3(_hall_w - 0.2, 0.11, 0.025)), skirt,
            Vector3(0, 0.055, zz)))
    for xx in [-_hall_w * 0.5 + 0.06, _hall_w * 0.5 - 0.06]:
        add_child(G.node(G.mesh_box(Vector3(0.025, 0.11, _hall_d - 0.2)), skirt,
            Vector3(xx, 0.055, 0)))
    # 每条翼：一块大标题 + 一条地面导引线（暗房里"往哪边走"要有读数）
    for i in _venues.size():
        var v := String(_venues[i])
        var cx := float(_wing_x[v])
        _wing_title(String(Props.VENUE_CN.get(v, v)), Vector3(cx, 2.62, -_hall_d * 0.5 + 0.34))
        add_child(G.node(G.mesh_box(Vector3(WING_W - 2.0, 0.012, 0.10)),
            M.surface("emissive", {"color": Color(0.55, 0.44, 0.20), "energy": 0.55}),
            Vector3(cx, 0.008, ROW_Z0 - 1.5)))
    _boxes_root = Node3D.new()
    _boxes_root.name = "WhiteboxCompare"
    add_child(_boxes_root)


func _box_body(size: Vector3, pos: Vector3, mat: Material, surf := "") -> StaticBody3D:
    var b := StaticBody3D.new()
    b.collision_layer = 1
    b.collision_mask = 0
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    mi.material_override = mat
    b.add_child(mi)
    var cs := CollisionShape3D.new()
    cs.name = "CollisionShape3D"
    var sh := BoxShape3D.new()
    sh.size = size
    cs.shape = sh
    b.add_child(cs)
    add_child(b)
    b.position = pos
    if surf != "":
        b.set_meta("surf", surf)
    return b


func _wing_title(text: String, at: Vector3) -> void:
    var l := Label3D.new()
    l.text = text
    l.font_size = 76
    l.pixel_size = 0.0090
    l.modulate = Color(0.96, 0.88, 0.62)
    l.outline_size = 16
    l.outline_modulate = Color(0.03, 0.03, 0.04, 0.92)
    l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    l.double_sided = true
    add_child(l)
    l.position = at
    l.rotation_degrees = Vector3(-90, 0, 0)


# ============================================================
#  陈列：每条翼一行五个，壁挂自带样墙、吸顶自带样顶板
# ============================================================

func _build_bays() -> void:
    pass                       # 布局现在是算出来的（_slot_of），留着给回归当钩子


func _place_prop(key: String) -> void:
    var d := Props.info(key)
    var anchor := String(d["anchor"])
    var slot := _slot_of(key)
    var x := float(slot["x"])
    var z := float(slot["z"])
    var base_y := 0.0
    var pos := Vector3(x, 0.0, z)
    if anchor == "surface":
        _podium(x, z)
        base_y = PODIUM_H
        pos = Vector3(x, PODIUM_H, z)
        _ghost_box(key, Vector3(x, PODIUM_H, z))
    elif anchor == "hang":
        _sample_wall(x, z)
        base_y = 1.45
        pos = Vector3(x, base_y, z - 0.085)
        _ghost_box(key, pos)
    elif anchor == "ceiling":
        _sample_ceiling(x, z)
        base_y = WALL_H - 0.16
        pos = Vector3(x, base_y, z)
        _ghost_box(key, pos)
    else:
        _ghost_box(key, Vector3(x, 0.0, z))
    var n := Props.spawn(self, key, pos, 0.0, {"size": 128})
    if n == null:
        return
    # 标记"这是自动布局摆出来的槽位"。样板间里重复摆的件不带这个标记 ——
    # 台灯站在床头柜上、电视站在电视柜上，那是演示，不是布局撞位，
    # 回归查重只该看槽位（见 verify_props 的"实验场没有两件成品站在同一个位置"）。
    n.set_meta("lab_slot", Vector2(x, z))
    _props.append(n)
    for l in Props.lights_in(n):
        _lights.append(l)
    _tag(Props.label(key), pos, anchor, d)


## 展台：给"摆在台面上"的小件用
func _podium(x: float, z: float) -> void:
    var mat := M.surface("solid", {"color": Color(0.30, 0.30, 0.32), "rough": 0.75})
    add_child(G.node(G.mesh_box(Vector3(1.1, PODIUM_H, 0.8)), mat, Vector3(x, PODIUM_H * 0.5, z)))
    add_child(G.node(G.mesh_box(Vector3(1.18, 0.035, 0.88)),
        M.surface("veneer", {"tone": Color(0.22, 0.17, 0.13), "seed": 4001}),
        Vector3(x, PODIUM_H - 0.018, z)))
    var b := _box_body(Vector3(1.1, PODIUM_H, 0.8), Vector3(x, PODIUM_H * 0.5, z), mat)
    b.set_meta("lab_podium", true)


## 样墙：一块 1.9×2.3 的独立墙板，壁挂件挂它上面
func _sample_wall(x: float, z: float) -> void:
    var mat := M.surface("plaster", {"color": Color(0.58, 0.57, 0.53), "seed": 4101,
        "uv": Vector3(2, 2, 1), "size": 128})
    _box_body(Vector3(1.9, 2.3, 0.10), Vector3(x, 1.15, z - 0.14), mat)
    add_child(G.node(G.mesh_box(Vector3(1.96, 0.05, 0.16)),
        M.surface("veneer", {"tone": Color(0.22, 0.17, 0.13), "seed": 4102}),
        Vector3(x, 0.025, z - 0.14)))


## 样顶板：吸顶件（吊灯/灯管）总得有个天花板可挂
func _sample_ceiling(x: float, z: float) -> void:
    add_child(G.node(G.mesh_box(Vector3(1.5, 0.10, 1.5)),
        M.surface("wall", {"color": Color(0.60, 0.60, 0.58), "seed": 4201, "size": 128}),
        Vector3(x, WALL_H - 0.11, z)))


## 白模对照：按注册表声明的外接盒放一个半透明盒，位置与成品一致
func _ghost_box(key: String, center: Vector3) -> void:
    if _boxes_root == null:
        return
    var d := Props.info(key)
    var size: Vector3 = d["size"]
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    var m := StandardMaterial3D.new()
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.albedo_color = Color(0.85, 0.30, 0.25, 0.22)
    m.emission_enabled = true
    m.emission = Color(0.85, 0.30, 0.25)
    m.emission_energy_multiplier = 0.55
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    mi.material_override = m
    mi.visible = false
    _boxes_root.add_child(mi)
    var anchor := String(d["anchor"])
    var c := center
    if anchor == "floor":
        c = center + Vector3(0, size.y * 0.5, 0)
    elif anchor == "ceiling":
        c = center - Vector3(0, size.y * 0.5, 0)
    mi.position = c


func _tag(text: String, at: Vector3, anchor: String, d: Dictionary) -> void:
    var l := Label3D.new()
    l.text = text
    l.font_size = 19
    l.pixel_size = 0.0040
    l.modulate = Color(0.86, 0.90, 0.94)
    l.outline_size = 7
    l.outline_modulate = Color(0.02, 0.02, 0.03, 0.92)
    l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    # 不开 no_depth_test：开了之后每件的名字都会穿墙糊在屏幕上（截图里 20 多个标签叠成一团）
    add_child(l)
    _tags.append(l)
    l.visible = _tags_on
    var y := at.y + 0.10
    if anchor == "floor":
        y = float(d["size"].y) + 0.24
    elif anchor == "ceiling":
        y = at.y - float(d["size"].y) - 0.18
    elif anchor == "surface":
        y = at.y + float(d["size"].y) + 0.16
    else:
        y = at.y + float(d["size"].y) * 0.5 + 0.20
    l.position = Vector3(at.x, y, at.z + (0.10 if anchor != "hang" else 0.42))


# ============================================================
#  样板间：三个真实房间角落（决定"搬进关卡长什么样"）
# ============================================================

func _build_dioramas() -> void:
    var z := DIORAMA_Z
    var x0 := float(_wing_x.get("villa", 0.0)) - 9.0
    _diorama_title("客厅一角 · 电视 + 沙发 + 台灯 + 挂画 + 植物", Vector3(x0 + 4.0, 2.40, z - 3.3))
    var wall_mat := M.surface("plaster", {"color": Color(0.58, 0.56, 0.50), "seed": 5001,
        "uv": Vector3(4, 2, 1)})
    _box_body(Vector3(9.0, 2.8, 0.2), Vector3(x0 + 4.4, 1.4, z - 2.5), wall_mat)
    Props.spawn(self, "rug_oriental", Vector3(x0 + 3.2, 0.0, z), 0.0, {"size": 128})
    Props.spawn(self, "sofa_3seat", Vector3(x0 + 3.2, 0.0, z + 1.5), 180.0, {"size": 128})
    Props.spawn(self, "table_coffee", Vector3(x0 + 3.2, 0.0, z - 0.2), 0.0, {"size": 128})
    Props.spawn(self, "tv_console", Vector3(x0 + 3.2, 0.0, z - 2.28), 0.0, {"size": 128})
    Props.spawn(self, "tv_flat", Vector3(x0 + 3.2, 0.46, z - 2.24), 0.0,
        {"size": 128, "channel": "news"})
    Props.spawn(self, "armchair", Vector3(x0 + 6.4, 0.0, z + 0.4), -110.0, {"size": 128})
    Props.spawn(self, "lamp_floor", Vector3(x0 + 7.1, 0.0, z + 1.5), 0.0, {"size": 128})
    Props.spawn(self, "plant_monstera", Vector3(x0 + 0.6, 0.0, z - 1.4), 0.0, {"size": 128})
    Props.spawn(self, "bookshelf", Vector3(x0 + 8.2, 0.0, z - 1.0), -90.0, {"size": 128})
    Props.spawn(self, "paint_landscape", Vector3(x0 + 2.0, 1.62, z - 2.34), 0.0,
        {"size": 128, "tilt_deg": 2.6})
    Props.spawn(self, "paint_portrait", Vector3(x0 + 5.4, 1.70, z - 2.34), 0.0, {"size": 128})
    Props.spawn(self, "lamp_sconce", Vector3(x0 + 7.0, 1.85, z - 2.30), 0.0, {"size": 128})
    Props.spawn(self, "clock_wall", Vector3(x0 + 4.0, 2.10, z - 2.30), 0.0, {"size": 128})
    Props.spawn(self, "glass_pane", Vector3(x0 + 1.2, 1.55, z - 2.34), 0.0,
        {"size": 128, "w": 1.0, "h": 0.9})
    Props.spawn(self, "bottle_wine", Vector3(x0 + 2.9, 0.44, z - 0.3), 0.0, {"size": 128})
    Props.spawn(self, "mug_ceramic", Vector3(x0 + 3.5, 0.44, z - 0.1), 0.0, {"size": 128})
    Props.spawn(self, "books_stack", Vector3(x0 + 3.2, 0.44, z + 0.12), 0.3, {"size": 128})
    # 卧室角
    var x1 := x0 + 11.6
    _diorama_title("卧室角 · 床 + 床头柜 + 台灯 + 挂衣", Vector3(x1 + 2.6, 2.40, z - 3.3))
    _box_body(Vector3(7.0, 2.8, 0.2), Vector3(x1 + 2.6, 1.4, z - 2.5), wall_mat)
    Props.spawn(self, "bed_double", Vector3(x1 + 2.2, 0.0, z - 1.1), 0.0, {"size": 128})
    Props.spawn(self, "nightstand", Vector3(x1 + 3.8, 0.0, z - 1.9), 0.0, {"size": 128})
    Props.spawn(self, "lamp_table", Vector3(x1 + 3.8, 0.66, z - 1.9), 0.0, {"size": 128})
    Props.spawn(self, "radio_alarm", Vector3(x1 + 3.72, 0.66, z - 1.72), 0.5, {"size": 128})
    Props.spawn(self, "wardrobe", Vector3(x1 + 5.6, 0.0, z + 0.6), -90.0, {"size": 128})
    Props.spawn(self, "dresser_4draw", Vector3(x1 + 0.6, 0.0, z + 1.1), 0.0, {"size": 128})
    Props.spawn(self, "plant_snake", Vector3(x1 + 1.0, 0.0, z - 2.1), 0.0, {"size": 128})
    Props.spawn(self, "mirror_wall", Vector3(x1 + 0.6, 1.70, z - 2.34), 0.0, {"size": 128})
    Props.spawn(self, "paint_abstract", Vector3(x1 + 2.0, 1.75, z - 2.34), 0.0, {"size": 128})
    Props.spawn(self, "glass_pane_cracked", Vector3(x1 + 4.4, 1.55, z - 2.34), 0.0,
        {"size": 128, "w": 0.9, "h": 1.0})
    Props.spawn(self, "chair_wood", Vector3(x1 + 0.9, 0.0, z + 0.2), 130.0, {"size": 128})
    # 走廊
    var x2 := x0 + 20.5
    _diorama_title("走廊 · 吸顶与壁灯 + 搁板 + 枯掉的盆栽", Vector3(x2 + 2.6, 2.40, z - 3.3))
    Props.spawn(self, "tube_fluorescent", Vector3(x2 + 1.2, WALL_H - 0.16, z - 1.0), 0.0,
        {"size": 128})
    Props.spawn(self, "bulb_bare", Vector3(x2 + 3.0, WALL_H - 0.16, z - 1.6), 0.0, {"size": 128})
    Props.spawn(self, "lamp_pendant", Vector3(x2 + 4.4, WALL_H - 0.16, z - 0.6), 0.0,
        {"size": 128})
    Props.spawn(self, "shelf_board", Vector3(x2 + 1.6, 1.55, z - 2.30), 0.0, {"size": 128})
    Props.spawn(self, "plant_dead", Vector3(x2 + 2.4, 0.0, z - 2.0), 0.0, {"size": 128})
    Props.spawn(self, "plant_hanging", Vector3(x2 + 3.6, WALL_H - 0.40, z - 1.2), 0.0,
        {"size": 128})
    Props.spawn(self, "trash_pile", Vector3(x2 + 4.0, 0.0, z - 2.0), 0.4, {"size": 128})
    Props.spawn(self, "glass_case", Vector3(x2 + 5.4, 0.0, z - 1.8), -20.0, {"size": 128})
    Props.spawn(self, "vase_ceramic", Vector3(x2 + 0.6, 0.0, z - 2.1), 0.0, {"size": 128})
    Props.spawn(self, "glass_tumbler", Vector3(x2 + 1.6, 1.63, z - 2.22), 0.0, {"size": 128})


func _diorama_title(text: String, at: Vector3) -> void:
    var l := Label3D.new()
    l.text = text
    l.font_size = 34
    l.pixel_size = 0.0060
    l.modulate = Color(0.80, 0.88, 0.98)
    l.outline_size = 10
    l.outline_modulate = Color(0.02, 0.02, 0.03, 0.9)
    l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(l)
    l.position = at


func _finish_build() -> void:
    _built_at = Time.get_ticks_msec() - _t0
    _help_label.text = _help_text()
    # 进度条那行要在收尾时清掉：它之后要给"翼：商场""频道 → 广告"这类操作反馈用，
    # 不清就会一直挂着"生成中 102/103"，截图里看着像还没摆完（实际早就摆完了）。
    _stat_label.text = ""
    print("LAB_READY 翼=", _venues.size(), " 件数=", _props.size(), " 灯=", _lights.size(),
        " 贴图=", Tex.cached_count(), " 材质=", M.mat_count(),
        " 生成耗时=", _built_at, "ms")


# ============================================================
#  相机与操作
# ============================================================

func _camera() -> void:
    _cam_pivot = Node3D.new()
    _cam_pivot.name = "CamPivot"
    add_child(_cam_pivot)
    _cam = Camera3D.new()
    _cam.name = "Camera3D"
    _cam.fov = 74
    _cam.current = true
    _cam.far = 160.0
    _cam_pivot.add_child(_cam)
    _inspect = SpotLight3D.new()
    _inspect.name = "InspectLight"
    _inspect.light_color = Color(0.92, 0.95, 1.0)
    _inspect.light_energy = float(_pose.get("lamp", 2.4))
    _inspect.spot_range = 18.0
    _inspect.spot_angle = 30.0 * 0.0174532925199433   # 这台没有 degrees_to_rad()
    _inspect.shadow_enabled = false
    _inspect.light_specular = 0.6
    _cam.add_child(_inspect)
    _inspect.position = Vector3(0.12, -0.08, 0)
    _cam_pivot.position = Vector3(_pose.get("x", -_hall_w * 0.5 + 3.0),
        _pose.get("y", 1.62), _pose.get("z", _hall_d * 0.5 - 4.0))
    _yaw = float(_pose.get("yaw", 0.0))
    _pitch = float(_pose.get("pitch", -0.05))
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _shot_at > 0.0 else Input.MOUSE_MODE_CAPTURED


func _unhandled_input(ev: InputEvent) -> void:
    if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        if _focus == null:
            _yaw -= ev.relative.x * 0.0026
            _pitch = clampf(_pitch - ev.relative.y * 0.0026, -1.35, 1.35)
        else:
            _focus_ang += ev.relative.x * 0.005
            _pitch = clampf(_pitch - ev.relative.y * 0.0022, -1.1, 1.1)
        return
    if ev is not InputEventKey or not ev.pressed:
        return
    # 数字键 1..8 跳到对应翼：翼多了以后"走过去"太慢
    if ev.keycode >= KEY_1 and ev.keycode <= KEY_1 + _venues.size() - 1:
        _goto_wing(int(ev.keycode - KEY_1))
        return
    match ev.keycode:
        KEY_ESCAPE:
            if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
                Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
            else:
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
        KEY_F:
            _toggle_focus()
        KEY_C:
            _toggle_whitebox()
        KEY_N:
            _night = not _night
            _apply_env()
            _apply_sun(get_node("Sun"))
        KEY_L:
            _toggle_lamps()
        KEY_T:
            _cycle_tv()
        KEY_G:
            _break_glass()
        KEY_V:
            _inspect.visible = not _inspect.visible
        KEY_Y:
            _tags_on = not _tags_on
            for t in _tags:
                (t as Node3D).visible = _tags_on
        KEY_H:
            _help = not _help
            _help_label.visible = _help
        KEY_R:
            _goto_wing(0)
        KEY_B:
            get_tree().quit()


func _goto_wing(i: int) -> void:
    if i < 0 or i >= _venues.size():
        return
    var v := String(_venues[i])
    _focus = null
    _cam_pivot.position = Vector3(float(_wing_x[v]), 1.62, ROW_Z0 + 5.4)
    _yaw = 0.0
    _pitch = -0.06
    _stat_label.text = "翼：%s" % String(Props.VENUE_CN.get(v, v))


func _toggle_focus() -> void:
    if _focus != null:
        _focus = null
        _stat_label.text = ""
        return
    var t := _ray_target()
    if t == null:
        return
    _focus = t
    _focus_r = clampf(_cam.global_position.distance_to(_focus.global_position), 0.6, 3.2)


## 屏幕中心那条射线指向的成品（用来聚焦 / 开关电视 / 打碎玻璃）
func _ray_target() -> Node3D:
    var space := get_world_3d().direct_space_state
    var from := _cam.global_position
    var to := from + _cam.global_transform.basis.z * -16.0
    var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4 | 8)
    q.collide_with_areas = true
    var hit := space.intersect_ray(q)
    if hit.is_empty():
        return null
    var n: Node = hit.get("collider")
    while n != null:
        if n is Node3D and n.has_meta("prop"):
            return n as Node3D
        n = n.get_parent()
    return null


func _toggle_whitebox() -> void:
    _whitebox = not _whitebox
    for p in _props:
        var n := p as Node3D
        if n != null:
            n.visible = not _whitebox
    for c in _boxes_root.get_children():
        (c as MeshInstance3D).visible = _whitebox


func _toggle_lamps() -> void:
    _lamps_on = not _lamps_on
    for p in _props:
        var fx := _fx_in(p as Node, "LampFx")
        if fx != null:
            fx.call("set_on", _lamps_on)
    # 电视的光单独跟 TvFx 走，不跟着灯开关灭（现实中遥控器关的是画面）


func _cycle_tv() -> void:
    var t := _ray_target()
    if t == null:
        return
    var fx := _fx_in(t, "TvFx")
    if fx != null:
        var nxt: String = fx.call("toggle_channel")
        _stat_label.text = "频道 → %s" % nxt


func _break_glass() -> void:
    var t := _ray_target()
    if t == null:
        return
    for f in Glass.panes_in(t):
        f.call("shatter", _cam.global_position,
            (t.global_position - _cam.global_position).normalized())
        _stat_label.text = "已击碎 %s（AI 听见了玻璃：SoundBus GLASS）" % t.get_meta("prop")
        return


func _fx_in(n: Node, target: String) -> Node:
    if n.name == target:
        return n
    for c in n.get_children():
        var r := _fx_in(c, target)
        if r != null:
            return r
    return null


func _move(delta: float) -> void:
    var spd := 6.0 if Input.is_key_pressed(KEY_SHIFT) else 2.6
    var f := Vector3(-sin(_yaw), 0, -cos(_yaw))
    var r := Vector3(cos(_yaw), 0, -sin(_yaw))
    var want := Vector3.ZERO
    if Input.is_key_pressed(KEY_W):
        want += f
    if Input.is_key_pressed(KEY_S):
        want -= f
    if Input.is_key_pressed(KEY_D):
        want += r
    if Input.is_key_pressed(KEY_A):
        want -= r
    if Input.is_key_pressed(KEY_E):
        want += Vector3.UP
    if Input.is_key_pressed(KEY_Q):
        want -= Vector3.UP
    if _focus != null:
        # 聚焦模式：绕着那件转，鼠标左右拖是转体、滚轮是距离
        _focus_ang += delta * 0.22
        _cam_pivot.position = _focus.global_position + Vector3(0, 0.30, 0)
        _yaw = -_focus_ang
        _pitch = clampf(_pitch, -0.9, 0.9)
        var look := Vector3(cos(_focus_ang), 0.0, sin(_focus_ang)) * _focus_r
        _cam.global_position = _cam_pivot.global_position + look + Vector3(0, _focus_r * _pitch, 0)
        _cam.look_at(_cam_pivot.global_position + Vector3(0, 0.10, 0), Vector3.UP)
        return
    var acc := want.normalized() * spd
    _vel = _vel.lerp(acc, clampf(delta * 9.0, 0.0, 1.0))
    var p := _cam_pivot.position + _vel * delta
    p.x = clampf(p.x, -_hall_w * 0.5 + 0.6, _hall_w * 0.5 - 0.6)
    p.z = clampf(p.z, -_hall_d * 0.5 + 0.6, _hall_d * 0.5 - 0.6)
    p.y = clampf(p.y, 0.7, WALL_H - 0.4)
    _cam_pivot.position = p
    _cam_pivot.rotation = Vector3(0, _yaw, 0)
    _cam.rotation = Vector3(_pitch, 0, 0)


func _aim_readout() -> void:
    var t := _ray_target()
    if _target_label == null:
        _target_label = Label3D.new()
        _target_label.font_size = 22
        _target_label.pixel_size = 0.0045
        _target_label.no_depth_test = true
        _target_label.modulate = Color(0.98, 0.94, 0.72)
        add_child(_target_label)
    if t == null:
        _target_label.visible = false
        return
    var key := String(t.get_meta("prop"))
    var d := Props.info(key)
    _target_label.visible = true
    _target_label.text = "%s  ·  %s" % [key, d.get("cn", "")]
    _target_label.global_position = t.global_position + Vector3(0, float(d["size"].y) + 0.42, 0.2)


func _input(ev: InputEvent) -> void:
    if ev is InputEventMouseButton and ev.pressed and _focus != null:
        if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
            _focus_r = clampf(_focus_r - 0.25, 0.5, 4.0)
        elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            _focus_r = clampf(_focus_r + 0.25, 0.5, 4.0)


# ============================================================
#  HUD
# ============================================================

func _hud_layers() -> void:
    _hud = CanvasLayer.new()
    _hud.layer = 20
    add_child(_hud)
    _help_label = Label.new()
    _help_label.text = "生成中…"
    _help_label.position = Vector2(18, 14)
    _help_label.add_theme_font_size_override("font_size", 15)
    _help_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
    _help_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03))
    _help_label.add_theme_constant_override("outline_size", 4)
    _hud.add_child(_help_label)
    _stat_label = Label.new()
    _stat_label.position = Vector2(18, 690)
    _stat_label.add_theme_font_size_override("font_size", 17)
    _stat_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.52))
    _stat_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03))
    _stat_label.add_theme_constant_override("outline_size", 4)
    _hud.add_child(_stat_label)


func _help_text() -> String:
    var wings := ""
    for i in _venues.size():
        wings += "%d=%s " % [i + 1, String(Props.VENUE_CN.get(String(_venues[i]), ""))]
    return "\n".join([
        "素材实验场 · 全部来自 props_lib 注册表（没有手工摆放的孤品）",
        "WASD 移动　Q/E 降升　Shift 快　鼠标转视角　Esc 释放/捕获鼠标　B 退出",
        "F 聚焦面前那件（自动慢转，滚轮推近拉远）　C 白模对照（红盒=furniture_kit 的外接盒）",
        "N 夜间/白天　L 灯具开关　T 换台　G 碎玻璃　V 检视灯　Y 标签　H 收起说明",
        "跳翼：" + wings.strip_edges() + "（R 回第一翼）",
        "生成耗时 %d ms ｜ 成品 %d 件 ｜ 实时灯 %d 盏 ｜ 贴图缓存命中 %d 张" % [
            _built_at, _props.size(), _lights.size(), int(Tex.cache_stats()["disk_hits"])],
    ])


func _process(_d: float) -> void:
    if _shot_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _shot_at and _task_i >= _tasks.size():
        var img := get_viewport().get_texture().get_image()
        var out := "user://lab_shot.png"
        img.save_png(out)
        print("LAB_SHOT ", out, " 件=", _props.size(), " 灯=", _lights.size(),
            " 耗时=", Time.get_ticks_msec(), "ms")
        get_tree().quit()
        return
    if _task_i < _tasks.size():
        var budget_end := Time.get_ticks_msec() + 45
        while _task_i < _tasks.size() and Time.get_ticks_msec() < budget_end:
            var c: Callable = _tasks[_task_i]
            _task_i += 1
            c.call()
            if _task_i < _tasks.size():
                _stat_label.text = "生成中 %d/%d …" % [_task_i, _tasks.size()]
        return
    _move(_d)
    _aim_readout()
