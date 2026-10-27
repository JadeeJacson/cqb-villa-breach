extends RefCounted
## 训练幽灵弹着层（RANGE 参考 ghostShots）：上一轮练习的每发落点叠在当前视图上。
## 语义对齐 lessonHistory——本轮练习的弹着**边打边存**（训练场景随时可被关掉/重置，
## 重置是整场景 reload，事后再补存就来不及）；下一轮 start_practice 时读出来
## 以青色幽灵点重放，然后清账从头记。只服务训练，不写生涯、不参与任何评分。
##
## 与 training_progress.gd（完成次数）分键同文件族：进度是"练到哪了"，
## 弹着是"上轮打在哪"，都是训练自己的账。

const PATH := "user://training_ghost_shots.cfg"
const VERSION := 1
## 单课弹着上限：超出后丢最旧的。散弹枪一轮 8 丸也是 8 条，80 发足够看出散布。
const MAX_SHOTS := 80
const LESSON_RANGE := "range"
## 幽灵点贴面偏移：真弹孔（Effects.impact）也在表面上，幽灵点抬高一点避免深度打架
const SURFACE_OFFSET := 0.012

const GHOST_COLOR := Color(0.35, 0.85, 1.0, 0.55)


## 读取某课的上一轮弹着：Array[Dictionary]，项 {p: Vector3, n: Vector3}
static func load_shots(lesson_id: String) -> Array:
    var cfg := ConfigFile.new()
    if cfg.load(PATH) != OK:
        return []
    if int(cfg.get_value("meta", "version", 0)) != VERSION:
        return []
    var rows: Array = cfg.get_value(lesson_id, "shots", [])
    var out: Array = []
    for row in rows:
        if not (row is Array) or row.size() < 6:
            continue
        var p := Vector3(float(row[0]), float(row[1]), float(row[2]))
        var n := Vector3(float(row[3]), float(row[4]), float(row[5]))
        if p.is_finite() and n.is_finite():
            out.append({"p": p, "n": n})
    return out


## 记一条落点（pos=最终落点，normal=贴面方向；命中人体/脱靶时给射向反向量）。
## 每发即时落盘：重置/退出/关游戏任何时刻打断，下一轮都能拿到完整的一轮。
static func append(lesson_id: String, pos: Vector3, normal: Vector3) -> void:
    var cfg := ConfigFile.new()
    if cfg.load(PATH) == OK and int(cfg.get_value("meta", "version", 0)) != VERSION:
        cfg = ConfigFile.new()          # 版本不符：整档重开，不带着旧格式记账
    cfg.set_value("meta", "version", VERSION)
    var rows: Array = cfg.get_value(lesson_id, "shots", [])
    rows.append([snappedf(pos.x, 0.001), snappedf(pos.y, 0.001), snappedf(pos.z, 0.001),
        snappedf(normal.x, 0.001), snappedf(normal.y, 0.001), snappedf(normal.z, 0.001)])
    while rows.size() > MAX_SHOTS:
        rows.pop_front()
    cfg.set_value(lesson_id, "shots", rows)
    cfg.save(PATH)


## 开新一轮：先读出上一轮弹着（调用方拿去重放），再清掉存档从头记。
## 读与清必须一前一后原子完成——重放后不清账，下一轮就会把自己的弹着又叠一遍。
static func take_prev_session(lesson_id: String) -> Array:
    var shots := load_shots(lesson_id)
    var cfg := ConfigFile.new()
    cfg.set_value("meta", "version", VERSION)
    cfg.set_value(lesson_id, "shots", [])
    cfg.save(PATH)
    return shots


## 把一组弹着实例化为幽灵点（无碰撞、不投影、不受光照的青色小球）。
## 返回挂到 parent 下的 MeshInstance3D 数量；parent 建议是独立的 Node3D 容器，
## 下一轮重放前整容器 queue_free 即可，不用逐个找。
static func spawn_layer(parent: Node3D, shots: Array) -> int:
    if parent == null:
        return 0
    var mesh := SphereMesh.new()
    mesh.radius = 0.014
    mesh.height = 0.028
    mesh.radial_segments = 8
    mesh.rings = 4
    var mat := StandardMaterial3D.new()
    mat.albedo_color = GHOST_COLOR
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.disable_receive_shadows = true
    mat.no_depth_test = false
    var n := 0
    for shot in shots:
        var m := MeshInstance3D.new()
        m.name = "GhostShot_%d" % n
        m.mesh = mesh
        m.material_override = mat
        m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        parent.add_child(m)
        m.global_position = shot.p + shot.n.normalized() * SURFACE_OFFSET
        n += 1
    return n
