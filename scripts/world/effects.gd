class_name Effects
## 视觉特效工具（全静态）：曳光、弹孔、火花、血渍、爆炸、枪口焰、抛壳。
## 所有节点挂到关卡根节点（LevelBuilder 注入），用 Tween/Timer 自动回收。

const BloodSurface = preload("res://scripts/vfx/blood_surface.gd")
## 按材质的命中声 / 弹壳落地声表（S6-5 / S6-9）
const SurfaceFeel = preload("res://scripts/vfx/surface_feel.gd")
static var _blood_system: Node3D = null
static var _blood_shot_serial := 0

const TRACER_LIFE := 0.055
const FLASH_LIFE := 0.05

## 门板所在的碰撞层（door.gd 里 body.collision_layer = 4）：弹壳与掉落道具要能被它接住
const DOOR_LAYER := 4

static var _hole_pool: Array[MeshInstance3D] = []
static var _hole_index := 0

# 材质缓存
static var _mats: Dictionary = {}

## 关卡根节点（Node3D），由 LevelBuilder.build 注入
static var level_root: Node3D = null


## 特效挂载点：优先关卡根节点，回退当前场景根（须为 Node3D 才能挂 3D 特效）
static func root() -> Node3D:
    if level_root != null and is_instance_valid(level_root):
        return level_root
    var tree := Engine.get_main_loop() as SceneTree
    if tree != null and tree.current_scene is Node3D:
        return tree.current_scene as Node3D
    return null


static func _root() -> Node3D:
    return root()


## look_at 的 up 参考轴：与朝向共线时引擎会报退化警告，这里换一条轴
static func _safe_up(dir: Vector3) -> Vector3:
    return Vector3.RIGHT if absf(dir.normalized().dot(Vector3.UP)) > 0.98 else Vector3.UP


static func mat(color: Color, emission: Color = Color.BLACK, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
    var key := "%s|%s|%s|%s" % [color.to_html(), emission.to_html(), rough, metal]
    if _mats.has(key):
        return _mats[key]
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = rough
    m.metallic = metal
    if emission != Color.BLACK:
        m.emission_enabled = true
        m.emission = emission
        m.emission_energy_multiplier = 1.6
    _mats[key] = m
    return m


static func _box_mesh(size: Vector3) -> BoxMesh:
    var b := BoxMesh.new()
    b.size = size
    return b


static func _free_later(node: Node, delay: float) -> void:
    var root := _root()
    if root == null:
        return
    var tw := root.create_tween()
    tw.tween_interval(delay)
    tw.tween_callback(node.queue_free)


# ============================================================
#  曳光
# ============================================================

static func tracer(from: Vector3, to: Vector3, enemy: bool = false) -> void:
    var root := _root()
    if root == null:
        return
    var dir := to - from
    if dir.length() < 0.5:
        return
    var m := MeshInstance3D.new()
    m.mesh = _box_mesh(Vector3(0.012, 0.012, dir.length()))
    m.material_override = mat(
        Color(1, 0.75, 0.35) if not enemy else Color(1, 0.4, 0.3),
        Color(1, 0.7, 0.3), 0.4, 0.0)
    root.add_child(m)
    m.global_position = (from + to) * 0.5
    m.look_at(to, _safe_up(dir))
    m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _free_later(m, TRACER_LIFE)


# ============================================================
#  弹孔 + 火花
# ============================================================

## 打在木板上、混凝土上、车皮上，留下的坑不该是同一个黑方块。
## 键与碰撞体上的 meta "surf" 对齐（level_builder 打的标）；表里没有的材质走 concrete。
## 尺寸/颜色/碎片数/扬尘分开，是为了让玩家"听声+看坑"就能判断面前是什么东西——
## 这套材质差同时已经在脚步（SoundBus.STEP_LOUD）和穿透（weapon.MATERIAL_PEN）里了。
const IMPACT := {
    "wood": {"hole": Vector3(0.055, 0.055, 0.014), "color": Color(0.13, 0.075, 0.035),
        "spark": Color(0.62, 0.42, 0.2), "bits": 5, "dust": 0.0},
    "wood_door": {"hole": Vector3(0.06, 0.06, 0.016), "color": Color(0.15, 0.085, 0.04),
        "spark": Color(0.66, 0.46, 0.22), "bits": 6, "dust": 0.0},
    "concrete": {"hole": Vector3(0.05, 0.05, 0.019), "color": Color(0.065, 0.065, 0.065),
        "spark": Color(1, 0.8, 0.4), "bits": 4, "dust": 3.0},
    "metal": {"hole": Vector3(0.03, 0.03, 0.012), "color": Color(0.45, 0.47, 0.5),
        "spark": Color(1, 0.96, 0.75), "bits": 8, "dust": 0.0},
    "grass": {"hole": Vector3(0.042, 0.042, 0.01), "color": Color(0.09, 0.15, 0.06),
        "spark": Color(0.5, 0.7, 0.32), "bits": 4, "dust": 0.0},
    # S6-5 补齐关卡里已经打了标、却一直落到 concrete 兜底的几种面：
    # 瓷砖崩白瓷片、石材掉灰、玻璃溅亮渣、布面几乎没有碎屑（只有闷响）。
    "tile": {"hole": Vector3(0.038, 0.038, 0.008), "color": Color(0.3, 0.3, 0.28),
        "spark": Color(0.93, 0.93, 0.9), "bits": 7, "dust": 1.0, "bit": 0.014},
    "stone": {"hole": Vector3(0.05, 0.05, 0.018), "color": Color(0.08, 0.075, 0.07),
        "spark": Color(0.72, 0.69, 0.63), "bits": 5, "dust": 3.0},
    "glass": {"hole": Vector3(0.032, 0.032, 0.004), "color": Color(0.7, 0.78, 0.82),
        "spark": Color(0.85, 0.95, 1.0), "bits": 9, "dust": 0.0, "bit": 0.012},
    "fabric": {"hole": Vector3(0.03, 0.03, 0.006), "color": Color(0.05, 0.045, 0.045),
        "spark": Color(0.42, 0.4, 0.37), "bits": 2, "dust": 0.0},
}

## 碎屑自发光（火花）只给硬面：木屑、草屑、瓷片自己发光看着像小灯泡
const HOT_SURF := ["concrete", "metal"]


## 从射线命中结果里取材质标；没打标的面（家具、门板本体）按混凝土算
static func surf_of(hit: Dictionary) -> String:
    var col := hit.get("collider") as Object
    if col == null:
        return "concrete"
    return String(col.get_meta("surf", "concrete"))


static func impact(pos: Vector3, normal: Vector3, surf: String = "concrete") -> void:
    var spec: Dictionary = IMPACT.get(surf, IMPACT["concrete"])
    _bullet_hole(pos, normal, spec)
    _sparks(pos, normal, spec["spark"], spec["bits"], HOT_SURF.has(surf) or not IMPACT.has(surf),
            float(spec.get("bit", 0.02)))
    if float(spec["dust"]) > 0.0:
        _dust(pos, normal)
    _impact_sound(pos, surf)


## 打在掉落武器上的弹着：只有火花与金属叮。刻意不走 impact()——弹孔池以世界为父级，
## 枪被打飞后弹孔会悬空留在原地。
static func prop_impact(pos: Vector3, normal: Vector3) -> void:
    var spec: Dictionary = IMPACT["metal"]
    _sparks(pos, normal, spec["spark"], spec["bits"], true, float(spec.get("bit", 0.02)))
    _impact_sound(pos, "metal")


## 命中声：每种面一声（木头闷、混凝土脆、金属叮、瓷砖咔、玻璃碎、布面噗），同一物理帧限流
static func _impact_sound(pos: Vector3, surf: String) -> void:
    if not SurfaceFeel.allow_impact_sound(Engine.get_physics_frames()):
        return
    var tree := Engine.get_main_loop() as SceneTree
    if tree == null or tree.root == null or not tree.root.has_node("AudioManager"):
        return
    var snd: Array = SurfaceFeel.impact_sound(surf)
    AudioManager.play_3d(String(snd[0]), pos, float(snd[1]), SurfaceFeel.pitch(), float(snd[2]))


static func _bullet_hole(pos: Vector3, normal: Vector3, spec: Dictionary) -> void:
    var root := _root()
    if root == null:
        return
    # 池化：50 个循环复用。单位立方体 + scale，这样一个池子能装下所有尺寸的坑。
    # 结算后重开走的是 reload scene：整池弹孔跟着旧根一起被释放，而这条 static 数组还攥着它们。
    # 原来这里只 clear() + return —— 重开后的第一发弹孔被白白吞掉，而且吞得不留痕迹。
    # 剔死引用再补满，与弹壳/掉落道具那两处同一套写法。
    for i in range(_hole_pool.size() - 1, -1, -1):
        if not is_instance_valid(_hole_pool[i]):
            _hole_pool.remove_at(i)
    while _hole_pool.size() < 50:
        var h := MeshInstance3D.new()
        h.mesh = _box_mesh(Vector3.ONE)
        h.visible = false
        root.add_child(h)
        _hole_pool.append(h)
    if _hole_index >= _hole_pool.size():
        _hole_index = 0
    var hole := _hole_pool[_hole_index]
    _hole_index = (_hole_index + 1) % _hole_pool.size()
    var size: Vector3 = spec["hole"]
    hole.scale = size
    hole.material_override = mat(spec["color"])
    hole.visible = true
    hole.global_position = pos + normal * (size.z * 0.5)
    hole.look_at(pos + normal, _safe_up(normal))


## 混凝土被打穿表层会崩出一蓬灰：慢、往上飘、缩掉收场（不做半透明，避免排序问题）
static func _dust(pos: Vector3, normal: Vector3) -> void:
    var root := _root()
    if root == null:
        return
    for i in 3:
        var d := MeshInstance3D.new()
        d.mesh = _box_mesh(Vector3(0.05, 0.05, 0.05))
        d.material_override = mat(Color(0.42, 0.4, 0.36))
        d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(d)
        d.global_position = pos + normal * 0.03
        var target := pos + (normal + Vector3(randf_range(-0.5, 0.5), randf_range(0.4, 1.0), randf_range(-0.5, 0.5))).normalized() * randf_range(0.25, 0.55)
        var tw := root.create_tween()
        tw.set_parallel(true)
        tw.tween_property(d, "global_position", target, 0.55)
        tw.tween_property(d, "scale", Vector3(0.001, 0.001, 0.001), 0.55)
        tw.chain().tween_callback(d.queue_free)


## 墙体破坏丰富化（效果维度）：破墙粉尘爆发 + 碎屑 + 闪光 + 声响。
## dust_mul 按材质粉尘量缩放（石膏板粉尘大、混凝土碎块重粉尘少）。
## 与弹着点 _dust 的区别：量大、扩散广、持续久，配破墙低频闷响。
static func breach_burst(pos: Vector3, normal: Vector3, dust_mul: float = 1.0) -> void:
    var root := _root()
    if root == null:
        return
    var n := clampi(int(10 * dust_mul), 4, 26)
    for i in n:
        var d := MeshInstance3D.new()
        var sz := randf_range(0.08, 0.2)
        d.mesh = _box_mesh(Vector3(sz, sz, sz))
        var shade := randf_range(0.36, 0.5)
        d.material_override = mat(Color(shade, shade * 0.96, shade * 0.9))
        d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(d)
        d.global_position = pos + normal * 0.05
        var spread := Vector3(randf_range(-1, 1), randf_range(0.1, 1.2), randf_range(-1, 1))
        var target := pos + (normal * 1.2 + spread).normalized() * randf_range(0.6, 1.8)
        var dur := randf_range(0.6, 1.1)
        var tw := root.create_tween()
        tw.set_parallel(true)
        tw.tween_property(d, "global_position", target, dur)
        tw.tween_property(d, "scale", Vector3(0.001, 0.001, 0.001), dur)
        tw.chain().tween_callback(d.queue_free)
    # 爆心闪光（短促）
    _flash_light(root, pos)
    # 破墙低频闷响（复用爆炸音）
    AudioManager.play_3d("explosion", pos, -4.0, 1.0, 40.0)


static func _sparks(pos: Vector3, normal: Vector3, color: Color, count: int, hot: bool = true, size: float = 0.02) -> void:
    var root := _root()
    if root == null:
        return
    for i in count:
        var s := MeshInstance3D.new()
        s.mesh = _box_mesh(Vector3(size, size, size))
        s.material_override = mat(color, color * 1.5, 0.4) if hot else mat(color, Color.BLACK, 0.8)
        s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(s)
        s.global_position = pos
        var target := pos + (normal + Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1))).normalized() * randf_range(0.15, 0.5)
        var tw := root.create_tween()
        tw.set_parallel(true)
        tw.tween_property(s, "global_position", target, 0.18)
        tw.tween_property(s, "scale", Vector3.ZERO, 0.18)
        tw.chain().tween_callback(s.queue_free)


# ============================================================
#  血
# ============================================================

## 每次射击（非每颗霰弹丸）一个序号；不读取全局随机源。
static func next_blood_shot() -> int:
    _blood_shot_serial += 1
    return _blood_shot_serial


static func blood_system() -> Node3D:
    var owner_root := root()
    if owner_root == null:
        return null
    if not is_instance_valid(_blood_system) or _blood_system.get_parent() != owner_root:
        if is_instance_valid(_blood_system):
            _blood_system.clear()
            _blood_system.queue_free()
        _blood_system = BloodSurface.new()
        _blood_system.name = "BloodEffects"
        owner_root.add_child(_blood_system)
    _blood_system.set_quality(GameState.blood_level)
    return _blood_system


static func set_blood_level(value: int) -> void:
    if is_instance_valid(_blood_system):
        _blood_system.set_quality(value)


## 兼容旧工具入口；不再在每次中弹时造地面圆柱。
static func blood(pos: Vector3, dir: Vector3, target_id: int = 0, shot_id: int = -1) -> void:
    if GameState.blood_level == 0:
        return
    var system := blood_system()
    if system != null:
        system.hit_person(pos, dir, target_id, shot_id)


static func death_blood(origin: Vector3) -> void:
    if GameState.blood_level == 0:
        return
    var system := blood_system()
    if system != null:
        system.death_pool(origin)


# ============================================================
#  枪口焰
# ============================================================

#  枪口余烟（P4 开火表现）：焰光之后一小撮灰烟。纯 mesh + per-instance
#  transparency 淡出，不建灯（灯池纪律：灯是最贵的一类）。
#  2026-10-31 制作人反馈"浅白色方块效果不好"：换成径向渐变软贴图（运行时生成，
#  中心实、边缘透），一枪三瓣错峰、各自随机漂移与缩放——读作烟而不是几何方块。
const SMOKE_LIFE := 0.6
static var _smoke_mat: StandardMaterial3D = null
static var _smoke_tex: GradientTexture2D = null

static func _smoke_material() -> StandardMaterial3D:
    if _smoke_mat == null:
        var g := Gradient.new()
        g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
        g.colors = PackedColorArray([
            Color(0.52, 0.52, 0.56, 0.6),
            Color(0.44, 0.44, 0.48, 0.28),
            Color(0.42, 0.42, 0.46, 0.0),
        ])
        var t := GradientTexture2D.new()
        t.gradient = g
        t.fill = GradientTexture2D.FILL_RADIAL
        t.fill_from = Vector2(0.5, 0.5)
        t.fill_to = Vector2(0.5, 0.0)
        t.width = 64
        t.height = 64
        _smoke_tex = t
        _smoke_mat = StandardMaterial3D.new()
        _smoke_mat.albedo_texture = _smoke_tex
        _smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        _smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
        _smoke_mat.no_depth_test = false
    return _smoke_mat

static func muzzle_smoke(pos: Vector3, dir: Vector3 = Vector3.ZERO, scale_mul: float = 1.0) -> void:
    var root := _root()
    if root == null:
        return
    for k in 3:
        var p := MeshInstance3D.new()
        var qm := QuadMesh.new()
        var sz := (0.11 + 0.05 * float(k)) * scale_mul
        qm.size = Vector2(sz, sz)
        p.mesh = qm
        p.material_override = _smoke_material()
        p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        p.transparency = 0.15 + 0.12 * float(k)      # 后面的瓣更淡，堆出层次
        root.add_child(p)
        var jitter := Vector3(randf() - 0.5, randf() * 0.4, randf() - 0.5) * 0.06
        p.global_position = pos + Vector3.UP * 0.04 + jitter
        var drift := dir * (0.18 + 0.06 * float(k)) + Vector3.UP * (0.4 + 0.12 * float(k))             + Vector3(randf() - 0.5, 0.0, randf() - 0.5) * 0.22
        var life := SMOKE_LIFE + 0.08 * float(k)
        var tw := p.create_tween()
        tw.set_parallel(true)
        tw.tween_property(p, "global_position", p.global_position + drift, life).set_ease(Tween.EASE_OUT)
        tw.tween_property(p, "scale", Vector3.ONE * (2.2 - 0.3 * float(k)) * scale_mul, life).set_ease(Tween.EASE_OUT)
        tw.tween_property(p, "transparency", 1.0, life)
        tw.chain().tween_callback(p.queue_free)


static func muzzle_flash(pos: Vector3) -> void:
    var root := _root()
    if root == null:
        return
    var flash := MeshInstance3D.new()
    flash.mesh = _box_mesh(Vector3(0.06, 0.06, 0.12))
    flash.material_override = mat(Color(1, 0.9, 0.5), Color(3.5, 2.4, 1.0), 0.3)
    flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(flash)
    flash.global_position = pos
    _flash_light(root, pos)
    _free_later(flash, FLASH_LIFE)


# ============================================================
#  枪口焰的灯（池化）
# ==================================================
# 原来每发枪都在世界上建一盏灯、0.07 秒后再销毁。七八个 AI 同时开火时
# 同屏能堆十来盏，而 forward+ 里灯是最贵的一类（每盏都要进簇列表、范围内每像素都算）。
# 一盏焰光只活 FLASH_LIFE(0.05s)，4 盏轮着用足够错开；第 5 发抢最旧的那盏，
# 抢的时候顺手掐掉它上一轮还没跑完的补间，免得两条补间一起改同一个亮度。

const FLASH_LIGHT_MAX := 4
static var _flash_lights: Array = []
static var _flash_tweens: Array = []
static var _flash_index := 0
static var _flash_root: Node3D = null
## 池子满了之后又来啦、被抢用的次数（回归读它：为 0 说明这局根本没打到需要限流）
static var flash_steals := 0


static func _flash_light(root: Node3D, pos: Vector3) -> void:
    if _flash_root != root:
        _flash_lights.clear()
        _flash_tweens.clear()
        _flash_index = 0
        _flash_root = root
    if _flash_lights.size() < FLASH_LIGHT_MAX:
        var l := OmniLight3D.new()
        l.light_color = Color(1, 0.82, 0.5)
        l.omni_range = 4.0
        l.shadow_enabled = false
        l.visible = false
        l.add_to_group("flash_lights")
        root.add_child(l)
        _flash_lights.append(l)
        _flash_tweens.append(null)
    var i := _flash_index
    _flash_index = (_flash_index + 1) % _flash_lights.size()
    var light := _flash_lights[i] as OmniLight3D
    if _flash_lights.size() >= FLASH_LIGHT_MAX and light.visible:
        flash_steals += 1
    var prev := _flash_tweens[i] as Tween
    if prev != null and prev.is_valid():
        prev.kill()
    light.global_position = pos
    light.light_energy = 1.6
    light.visible = true
    # 补间绑在这盏灯自己身上：关卡重载把灯连人一起释放时，补间跟着被杀，
    # 不会回头去动一盏已经不存在的灯。
    var tw := light.create_tween()
    tw.tween_property(light, "light_energy", 0.0, FLASH_LIFE)
    # 得真的藏起来才算省下这盏：亮度 0 的灯照样占着簇列表里的位置
    tw.tween_callback(func() -> void: light.visible = false)
    _flash_tweens[i] = tw


# ============================================================
#  爆炸
# ============================================================

static func explosion(pos: Vector3, is_flash: bool) -> void:
    var root := _root()
    if root == null:
        return
    # 火球 / 闪体。**独立材质**（不用 mat() 的缓存）：这颗球要淡出，
    # 改缓存材质会把别的爆炸一起变成透明的。
    var ball := MeshInstance3D.new()
    var sph := SphereMesh.new()
    sph.radius = 0.3
    sph.height = 0.6
    ball.mesh = sph
    var ball_mat := StandardMaterial3D.new()
    ball_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    ball_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    ball_mat.emission_enabled = true
    if is_flash:
        ball_mat.albedo_color = Color(1, 1, 1)
        ball_mat.emission = Color(8, 8, 7)
    else:
        ball_mat.albedo_color = Color(1, 0.45, 0.1)
        ball_mat.emission = Color(3, 1.2, 0.2)
    ball.material_override = ball_mat
    ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(ball)
    ball.global_position = pos
    var light := OmniLight3D.new()
    light.light_color = Color(1, 0.9, 0.7) if not is_flash else Color(2.5, 2.5, 2.4)
    light.light_energy = 4.0 if not is_flash else 8.0
    light.omni_range = 12.0
    light.shadow_enabled = true # short-lived flash must not illuminate through solid rooms
    root.add_child(light)
    light.global_position = pos
    var tw := root.create_tween()
    tw.set_parallel(true)
    tw.tween_property(ball, "scale", Vector3.ONE * (2.6 if not is_flash else 1.6), 0.22)
    # 原来 0.22s 到了直接消失：加上淡出，火球是"收"掉的不是"啪"一下没的。
    tw.tween_property(ball_mat, "albedo_color:a", 0.0, 0.22)
    tw.tween_property(light, "light_energy", 0.0, 0.3)
    tw.chain().tween_callback(ball.queue_free)
    _free_later(light, 0.35)
    if is_flash:
        return
    # 破片雷的四件套（2026-12-08 制作人第 6 条，对所有模式生效）：
    # 火星 / 冲击波环 / 烟 / 焦痕。闪光弹只有上面那团白光，不加这些。
    _explosion_sparks(root, pos)
    _explosion_ring(root, pos)
    _explosion_smoke(root, pos)
    _explosion_scorch(root, pos)


## 火星 / 破片：向四面八方喷一批发光小条，带重力落回地上。CPUParticles3D 不吃着色器
## 编译（兼容渲染器与 headless 都稳），一次性爆开后自己收。
static func _explosion_sparks(root: Node3D, pos: Vector3) -> void:
    var p := CPUParticles3D.new()
    p.one_shot = true
    p.emitting = false
    p.amount = 28
    p.lifetime = 0.55
    p.explosiveness = 0.95
    p.direction = Vector3.UP
    p.spread = 180.0
    p.initial_velocity_min = 5.0
    p.initial_velocity_max = 13.0
    p.gravity = Vector3(0, -14.0, 0)
    p.scale_amount_min = 0.4
    p.scale_amount_max = 1.0
    var strip := BoxMesh.new()
    strip.size = Vector3(0.035, 0.035, 0.12)
    p.mesh = strip
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.albedo_color = Color(1.0, 0.72, 0.28)
    m.emission_enabled = true
    m.emission = Color(4.0, 2.2, 0.6)
    p.material_override = m
    p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(p)
    p.global_position = pos
    p.emitting = true
    _free_later(p, 1.2)


## 冲击波环：贴地一圈快速扩开的亮环，0.3s 内淡掉。环要细、要淡 —— 粗了就是一张盘子。
static func _explosion_ring(root: Node3D, pos: Vector3) -> void:
    var ring := MeshInstance3D.new()
    var torus := TorusMesh.new()
    torus.inner_radius = 0.93
    torus.outer_radius = 1.0
    torus.rings = 40
    torus.ring_segments = 6
    ring.mesh = torus
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    m.albedo_color = Color(1.0, 0.88, 0.68, 0.38)
    ring.material_override = m
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(ring)
    ring.global_position = pos + Vector3.UP * 0.12
    ring.scale = Vector3(0.4, 0.4, 0.4)
    var tw := root.create_tween()
    tw.set_parallel(true)
    tw.tween_property(ring, "scale", Vector3(5.5, 0.3, 5.5), 0.3) \
        .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    tw.tween_property(m, "albedo_color:a", 0.0, 0.3)
    tw.chain().tween_callback(ring.queue_free)


## 烟：五团朝天的软片（与枪口余烟同一张径向渐变贴图 + 逐实例 transparency），
## 原来那颗不透明的黑球是"几何方块"，改成会散会淡的烟。
static func _explosion_smoke(root: Node3D, pos: Vector3) -> void:
    for k in 5:
        var puff := MeshInstance3D.new()
        var quad := QuadMesh.new()
        quad.size = Vector2(1.6, 1.6)
        puff.mesh = quad
        puff.material_override = _blast_smoke_material()
        puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(puff)
        var ang := float(k) * 1.2566
        puff.global_position = pos + Vector3(cos(ang) * 0.35, 0.3 + 0.25 * float(k), sin(ang) * 0.35)
        puff.scale = Vector3.ONE * (0.7 + 0.15 * float(k))
        puff.transparency = 0.1
        var tw := root.create_tween()
        tw.set_parallel(true)
        tw.tween_property(puff, "scale", Vector3.ONE * (2.4 + 0.3 * float(k)), 1.4) \
            .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
        tw.tween_property(puff, "global_position",
            puff.global_position + Vector3(cos(ang) * 0.5, 1.5, sin(ang) * 0.5), 1.4)
        tw.tween_property(puff, "transparency", 1.0, 1.4) \
            .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
        tw.chain().tween_callback(puff.queue_free)


static var _blast_smoke_mat: StandardMaterial3D = null

## 爆炸烟的软片材质：比枪口余烟那套更黑、更暖（烧过的东西）。
static func _blast_smoke_material() -> StandardMaterial3D:
    if _blast_smoke_mat == null:
        var g := Gradient.new()
        g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
        g.colors = PackedColorArray([
            Color(0.26, 0.24, 0.22, 0.85),
            Color(0.21, 0.20, 0.19, 0.5),
            Color(0.18, 0.18, 0.18, 0.0),
        ])
        var t := GradientTexture2D.new()
        t.gradient = g
        t.fill = GradientTexture2D.FILL_RADIAL
        t.fill_from = Vector2(0.5, 0.5)
        t.fill_to = Vector2(0.5, 0.0)
        t.width = 64
        t.height = 64
        _blast_smoke_mat = StandardMaterial3D.new()
        _blast_smoke_mat.albedo_texture = t
        _blast_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _blast_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        _blast_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    return _blast_smoke_mat


## 焦痕：往下打一条射线找地面，贴一张**中心实、边缘虚**的黑圆片，几秒后淡掉。
## 找不到地面（半空引爆）就什么都不留 —— 不在空中画一块悬空的影子。
static func _explosion_scorch(root: Node3D, pos: Vector3) -> void:
    if not root.is_inside_tree():
        return
    var space := root.get_world_3d().direct_space_state
    var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, pos + Vector3.DOWN * 2.5, 1)
    var hit := space.intersect_ray(query)
    if hit.is_empty():
        return
    var disc := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = 1.25
    cyl.bottom_radius = 1.25
    cyl.height = 0.02
    cyl.radial_segments = 24
    disc.mesh = cyl
    disc.material_override = _scorch_material()
    disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(disc)
    var n: Vector3 = hit.normal
    var basis := Basis.IDENTITY if absf(n.dot(Vector3.UP)) > 0.99 else Basis(Quaternion(Vector3.UP, n))
    disc.global_transform = Transform3D(basis, hit.position + n * 0.02)
    var tw := root.create_tween()
    tw.tween_interval(6.0)
    tw.tween_property(disc, "transparency", 1.0, 2.0)
    tw.tween_callback(disc.queue_free)


static var _scorch_mat: StandardMaterial3D = null

## 焦痕材质：圆片的端面 UV 是一张内接圆，径向渐变正好把硬边化成烧灼的虚边。
static func _scorch_material() -> StandardMaterial3D:
    if _scorch_mat == null:
        var g := Gradient.new()
        g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
        g.colors = PackedColorArray([
            Color(0.02, 0.02, 0.02, 0.62),
            Color(0.03, 0.03, 0.03, 0.42),
            Color(0.04, 0.04, 0.04, 0.0),
        ])
        var t := GradientTexture2D.new()
        t.gradient = g
        t.fill = GradientTexture2D.FILL_RADIAL
        t.fill_from = Vector2(0.5, 0.5)
        t.fill_to = Vector2(0.5, 0.0)
        t.width = 64
        t.height = 64
        _scorch_mat = StandardMaterial3D.new()
        _scorch_mat.albedo_texture = t
        _scorch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _scorch_mat.roughness = 1.0
    return _scorch_mat


# ============================================================
#  弹壳
# ============================================================

const CASING_LIFE := 2.6
const CASING_MAX := 24
static var _casings: Array = []
static var _casing_pm: PhysicsMaterial = null


## 抛壳：从抛壳口往枪身右侧甩一枚会自由落体的黄铜壳，弹一下地、叮一声，然后消失。
## 碰撞 layer 0 / mask 1 —— 它会被地面和家具接住，但没有任何东西（包括 AI 和玩家）
## 会撞上它，所以壳堆永远不会变成路障。
const CasingBody = preload("res://scripts/world/casing_body.gd")

static func eject_casing(from: Vector3, right: Vector3, big: bool = false) -> void:
    var root := _root()
    if root == null:
        return
    for i in range(_casings.size() - 1, -1, -1):
        if not is_instance_valid(_casings[i]):
            _casings.remove_at(i)
    while _casings.size() >= CASING_MAX:
        var oldest := _casings.pop_front() as RigidBody3D
        if is_instance_valid(oldest):
            oldest.queue_free()      # 寿命计时器是它的子节点，一起消失，不会有悬空回调
    if _casing_pm == null:
        _casing_pm = PhysicsMaterial.new()
        _casing_pm.bounce = 0.35
        _casing_pm.friction = 0.7

    var r := 0.0075 if not big else 0.011
    var h := 0.024 if not big else 0.058
    var b := CasingBody.new()
    b.collision_layer = 0
    # 1 = 世界几何，4 = 门板。以前只碰 1：弹壳会直接穿过关着的门与门板落下去，
    # 看着像掉进了门里。layer 仍留 0 —— 谁也不会被一枚壳挡住，它永远不成路障。
    b.collision_mask = 1 | DOOR_LAYER
    b.mass = 0.015
    b.contact_callback = _on_casing_touch
    b.max_contacts_reported = 1
    b.physics_material_override = _casing_pm
    var mi := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = r
    cyl.bottom_radius = r
    cyl.height = h
    mi.mesh = cyl
    mi.material_override = mat(Color(0.72, 0.55, 0.2), Color(0.16, 0.1, 0.02), 0.35, 0.85)
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    b.add_child(mi)
    var col := CollisionShape3D.new()
    var shape := CylinderShape3D.new()
    shape.radius = r
    shape.height = h
    col.shape = shape
    b.add_child(col)
    var t := Timer.new()
    t.one_shot = true
    t.wait_time = CASING_LIFE
    t.autostart = true
    b.add_child(t)
    t.timeout.connect(b.queue_free)
    root.add_child(b)
    b.global_position = from
    b.linear_velocity = right * randf_range(1.7, 2.6) + Vector3(0, randf_range(0.9, 1.6), 0)
    b.angular_velocity = Vector3(randf_range(-16, 16), randf_range(-16, 16), randf_range(-16, 16))
    b.set_meta("clinked", false)
    _casings.append(b)


## 掉在地上的道具的寿命与同时存在数量：一局的死亡数就十来个，超了先回收最老的一件
const PROP_LIFE := 9.0
const PROP_MAX := 10
static var _props: Array = []
static var _prop_pm: PhysicsMaterial = null


## 回归用：最后一枚弹壳的碰撞层与掩码（验它接得住门板、又谁也不挡）
static func casing_layers() -> Dictionary:
    for i in range(_casings.size() - 1, -1, -1):
        var b := _casings[i] as RigidBody3D
        if b != null and is_instance_valid(b):
            return {"layer": b.collision_layer, "mask": b.collision_mask}
    return {}


## 场上还活着几件掉落道具（回归用它确认「枪真的被丢出去了」）
static func props_alive() -> int:
    var n := 0
    for p in _props:
        if is_instance_valid(p):
            n += 1
    return n


## 落定兜底定时器。慢速才冻结：还在明显翻滚的道具宁可多晃一会儿，
## 也不能被强行冻住 —— 冻住的瞬间姿态就是玩家看到的姿态。
static func _settle_at(b: RigidBody3D, wait: float, lin_max: float, ang_max: float) -> void:
    var t := Timer.new()
    t.one_shot = true
    t.wait_time = wait
    t.autostart = true
    b.add_child(t)
    t.timeout.connect(func() -> void:
        if not is_instance_valid(b) or b.sleeping or b.freeze:
            return
        if b.linear_velocity.length() < lin_max and b.angular_velocity.length() < ang_max:
            b.linear_velocity = Vector3.ZERO
            b.angular_velocity = Vector3.ZERO
            b.sleeping = true)


## 一件道具在**自身局部空间**里的网格包围盒。碰撞盒由它反算。
## 要逐层累积变换，不能直接拿 mi.transform —— 那样只对「网格都是直接子节点」成立。
static func _mesh_bounds(node: Node3D) -> AABB:
    var out := AABB()
    var first := true
    var stack: Array = [[node, Transform3D.IDENTITY]]     # [节点, 相对 node 的变换]
    while not stack.is_empty():
        var item: Array = stack.pop_back()
        var nd: Node = item[0]
        var xf: Transform3D = item[1]
        if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null:
            var mi := nd as MeshInstance3D
            var box := mi.get_aabb()
            var mn := Vector3(INF, INF, INF)
            var mx := Vector3(-INF, -INF, -INF)
            for i in 8:
                var corner := Vector3(
                    box.position.x if (i & 1) else box.end.x,
                    box.position.y if (i & 2) else box.end.y,
                    box.position.z if (i & 4) else box.end.z)
                # xf 已经含了本节点的变换（入栈时乘进去的），这里不能再乘一次 ——
                # 乘两次会让弹匣这类「既有位移的子节点」被平移两次，
                # 包围盒凭空长出一截，碰撞盒跟着错位，枪就有半截插进地里。
                var w := xf * corner
                mn = mn.min(w)
                mx = mx.max(w)
            var a := AABB(mn, mx - mn)
            out = a if first else out.merge(a)
            first = false
        for ch in nd.get_children():
            var c := ch as Node3D
            if c != null:
                stack.append([c, xf * c.transform])
    return out


## 把某个节点复制出来套一层 RigidBody3D，让它真的落到板上。
## 死人手里的枪走这条 —— 以前只把身体按倒，枪是身体的子节点，于是停在离地约 0.4m 的
## 持枪姿态上，看着就是尸体旁边悬着一把枪（制作人的第 6 条）。
## collision_layer 0 / mask 1 与弹壳同一套：只与地面和墙碰撞，不挡人（AI 不会把它当障碍）也不挡子弹。
## size 传 Vector3.ZERO（默认）表示按网格自动算碰撞盒，只有特殊形状才需要显式指定。
static func drop_prop(src: Node3D, size := Vector3.ZERO) -> RigidBody3D:
    var root := _root()
    if root == null or src == null:
        return null
    for i in range(_props.size() - 1, -1, -1):
        if not is_instance_valid(_props[i]):
            _props.remove_at(i)
    while _props.size() >= PROP_MAX:
        var oldest := _props.pop_front() as RigidBody3D
        if is_instance_valid(oldest):
            oldest.queue_free()
    if _prop_pm == null:
        _prop_pm = PhysicsMaterial.new()
        _prop_pm.friction = 1.0
        _prop_pm.bounce = 0.02        # 枪掉地上是「啪」不是「当」，不能像罐头那样弹
    var b := RigidBody3D.new()
    b.collision_layer = 0
    b.collision_mask = 1 | DOOR_LAYER     # 与弹壳同一套：能被门板接住，但不挡任何人
    b.mass = 1.4
    b.physics_material_override = _prop_pm
    # 刻意**不开** continuous_cd。实测两种代价都更大：
#   1) CCD 的形状投射让方盒在静止接触上和求解器较劲，枪会卡在某个倾角上以 3+ rad/s
#      一直转，停不下来（只能靠「强行归零速度」兜底，而那会把枪冻在插进地板的倾斜姿态里）。
#   2) 场上常驻 10 件道具 = 每物理步多 10 次形状投射，帧时间被拖慢之后，
#      逐物理步量的避让模拟节奏跟着偏：「两个 AI 最近距离」断言从 ≥0.60 掉到 0.55，4/4 必红。
# 穿透的风险其实不存在：从胸高（≈1.05m）掉下来，末速约 4.2m/s，一个物理步（1/60s）
# 只位移 7cm，而地板/墙体碰撞盒都是几十厘米厚的实体。
    b.continuous_cd = false
    # 刚体默认阻尼只有 0.1，实测一把枪掉下去 3 秒还在以 3.9 rad/s 翻滚、
    # sleeping 永远是 false，画面上就是枪在地上原地抽搐停不下来。
    b.linear_damp = 1.2
    b.angular_damp = 6.0

    # 碰撞盒按网格反算，不再手写尺寸。手写的那份和网格是两处独立的字面量，
    # 改一边另一边不跟着动：实测网格是 (0.05, 0.18, 0.55) 最长边在 Z，
    # 手写碰撞盒是 (0.62, 0.12, 0.07) 最长边在 X —— 差了 90°，
    # 枪躺在地上时支着它的是一根横过来的扁条，枪管三分之一悬空、枪托插进地板。
    var bounds := _mesh_bounds(src)
    var box_size := size if size != Vector3.ZERO else bounds.size
    if box_size.length_squared() < 1e-8:
        box_size = Vector3(0.1, 0.1, 0.3)      # 源节点一个网格都没有时的兜底
    var col := CollisionShape3D.new()
    var box := BoxShape3D.new()
    # 留 2cm 余量：盒子与网格严丝合缝时接触点正好落在面上，物理求解容易抖
    box.size = box_size + Vector3(0.02, 0.02, 0.02)
    col.shape = box
    col.position = bounds.get_center()
    b.add_child(col)
    var vis := src.duplicate() as Node3D
    if vis != null:
        # 关键：duplicate() 会把 src **自己的局部变换**一起带过来，而刚体又取了
        # src 的 global_transform —— 挂点被算了两遍。实测网格副本因此偏离碰撞体原点
        # 0.291m（正好是枪挂点的长度），枪悬在自己碰撞体的前面。
        # 刚体已经站在 src 的世界位置上了，副本必须回到原点。
        vis.transform = Transform3D.IDENTITY
        b.add_child(vis)
        # 复制件要显形：来源可能因为「枪已经丢过一次」而被隐藏，那样掉下去的只是个看不见的盒子
        var stack: Array[Node] = [vis]
        while not stack.is_empty():
            var nd: Node = stack.pop_back()
            if nd is GeometryInstance3D:
                (nd as GeometryInstance3D).visible = true
            for ch in nd.get_children():
                stack.append(ch)
    var t := Timer.new()
    t.one_shot = true
    t.wait_time = PROP_LIFE
    t.autostart = true
    b.add_child(t)
    t.timeout.connect(b.queue_free)
    root.add_child(b)
    b.global_transform = src.global_transform
    # 初速要克制：实测甩到 ±2.2/±3.0 rad/s 时，4 把里有 1 把落地后还在以 3.3 rad/s
    # 转（接触点一直在给能量，阻尼压不住），画面上就是枪在地上原地抽搐。
    # 枪从 1m 掉下来本来就翻不了几下，甩得轻一点既自然又可靠。
    b.linear_velocity = Vector3(randf_range(-0.25, 0.25), randf_range(0.15, 0.45), randf_range(-0.25, 0.25))
    b.angular_velocity = Vector3(randf_range(-1.0, 1.0), randf_range(-1.3, 1.3), randf_range(-1.0, 1.0))
    # 落定兜底跑两遍，都是**慢速才冻结**，绝不提前冻：
    #   2.0s 那遍抓「落地了还在原地抽」，阈值放宽（这时仍在小幅翻滚很正常）；
    #   3.2s 那遍抓「卡在某个倾角来回摇」，阈值收紧。
    # 阈值必须够高：如果在枪还在翻滚时强行归零速度，它会被冻在**倾斜且插进地板**的姿态里 ——
    # 实测把兜底提到 1.2s/6 rad/s 就有两把落定时枪身有 4cm 埋在地里。
    _settle_at(b, 2.0, 0.6, 4.0)
    _settle_at(b, 3.2, 0.25, 1.0)
    _props.append(b)
    return b


## 只在第一次着地响一声；clinked 门禁阻止后续接触重复发声。
## CasingBody 直接采样首次物理接触，不启用 contact_monitor 的场景信号记账。
## 原有刚体运动、寿命和数量上限不变。
## S6-9：音色按落到的面选（木地板闷、瓷砖脆且多弹一下、金属带余振、地毯/草地几乎没声）。
static func _on_casing_touch(body: Node, b: RigidBody3D) -> void:
    if not is_instance_valid(b) or bool(b.get_meta("clinked", false)):
        return
    b.set_meta("clinked", true)
    var snd: Array = SurfaceFeel.casing_sound(SurfaceFeel.surf_of_body(body))
    AudioManager.play_3d(String(snd[0]), b.global_position, float(snd[1]), randf_range(0.85, 1.2), 10.0)


# ============================================================
#  池子体检（回归读这两个数，不看引擎私有字段）
# ============================================================

## 弹孔池一共几格
static func pool_size() -> int:
    return _hole_pool.size()


## 弹孔池里还活着几格 —— 与 pool_size() 不等就说明静态池攥着已随旧根释放的节点
static func pool_alive() -> int:
    var n := 0
    for h in _hole_pool:
        if is_instance_valid(h):
            n += 1
    return n
