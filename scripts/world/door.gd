class_name Door
extends Node3D
# Dedicated presence bit: rescued civilians stay damage-protected and do not
# obstruct tactical bodies, but still participate in door anti-pinch queries.
const SAFE_ACTOR_LAYER := 512
## CQB 门系统 —— 脚本控制的铰链门（不用物理铰链：物理门会被 AI 卡住、被玩家推得乱晃）。
## 开法（对应制作人要的手感）：
##   点按 F  → 只推开一条小缝（几乎无声）
##   再往前挤 → 身体推多少，门开多少（`push_door_by`）
##   双击 F  → 直接开到底
##   对着已开的门按 F → 关上（门是能关的：关着才有"门缝下听动静"的价值）
##   V 砸门 / 冲刺撞门 → 踹开（0.13 秒甩开 + 巨响，半径 25m 内 AI 全部警觉）
##   AI 走到关着的门前 → 自己推门（中等噪音），玩家能听见隔壁房间有人出来
## 门板往哪一侧摆由「来人在哪一侧」现场决定（`push_dir`），所以两侧都能开：
## 站对面再推一次就是从这一侧「拉开」——同一扇门的两个方向都可用，不再被关卡写死。
## 上锁的门（`locked`）推不开也拉不开，只有踹（概率逐脚累加）或霰弹打门锁位能破。
## 门板在碰撞层 4：既挡视线也挡子弹；木板厚度可被高速步枪弹击穿（Weapon.MATERIAL_PEN）。

enum Mode { IDLE, HOLD, SWING, CLOSE, PUSH }

## 门后陷阱种类。NONE = 没装。HANDLE_* = 挂在门把手上，门转过 5° 引信；
## TRIPWIRE = 门后 1m 处的绊线，玩家/AI 走进那一截区域就引信。
## 枚举值写进 res://，builder 与将来的 enemy 布置逻辑都靠这名字来指派。
enum Trap { NONE, HANDLE_GRENADE, HANDLE_FLASH, TRIPWIRE }

const FULL_ANGLE := deg_to_rad(100.0)
const CRACK_ANGLE := deg_to_rad(28.0)      # 点按 F 的那条「小缝」：实际净空取决于宽度/转角/身体，不能把旧“13cm”注释当事实
const PEEK_ANGLE := deg_to_rad(18.0)       # 低姿门缝观察的开度
const HOLD_RATE := deg_to_rad(30.0)        # 按住缓开的角速度：约 3.3 秒推到底
const PUSH_RATE := deg_to_rad(520.0)       # 身体前推时门跟得上手：略快于一步换算出的角速度，否则「推多少开多少」会滞后成「推了才慢慢开」
const SWING_TIME := 0.38
const KICK_TIME := 0.13
const AI_TIME := 0.30
const AI_CLOSE_TIME := 0.75               # AI 随手关门比推门慢：它是"带上门"不是"摔门"
const GAP_BOTTOM := 0.12                 # 门下沿留缝：镜头压到地面时能从门下看出去
const PANEL_HEIGHT := 2.08 - GAP_BOTTOM
## 上锁的门：每踹一脚的开锁概率，逐脚累加，第 6 脚必开。
## 制作人的口径是「可能 2 次到 6 次」：前两脚大概率不开（门是真的锁着），
## 但一定有尽头 —— 踹不开的门既卡玩家也卡 AI，最后那一脚不赌运气。
const KICK_ODDS := [0.12, 0.22, 0.32, 0.45, 0.62, 1.0]
## 霰弹破锁：弹着点离门锁这么近才算打在锁上
const BREACH_RANGE := 0.45
## 门后陷阱：绊线触发区距铰链这么远（门后那一侧），覆盖门口宽 1.6m × 深 0.6m
const TRIPWIRE_BEHIND := 1.0
const TRIPWIRE_HALF_W := 0.8
const TRIPWIRE_HALF_D := 0.3
## 门把手挂雷：门转过这几度就算「打开了」，引信开始倒数
const TRAP_TRIGGER_ANGLE := deg_to_rad(5.0)

## 逻辑开合态：导航、AI「要不要开门」、HUD 提示都读这几个派生值 ——
## 全部由当前开度 _a 现场算出来，不会有"动画还没落定、标记已经过期"的窗口。
var is_open: bool:
    get:
        return _a > FULL_ANGLE * 0.5
## 是否还在转动
var is_busy: bool:
    get:
        return _rate > 0.0
## 0 关 .. 1 全开（测试与 UI 用）
var open_frac: float:
    get:
        return clampf(_a / FULL_ANGLE, 0.0, 1.0)
var mode: int = Mode.IDLE

var _a := 0.0                    # 当前开度（0..FULL_ANGLE，不带符号）
var _target := 0.0
var _rate := 0.0                 # rad/s，朝 _target 逼近
var _open_sign := 1.0
var _dir := 1.0                  # 本局实际摆向：±1，相对 _open_sign（1＝关卡默认那侧，-1＝拉开）
var _base_rot := 0.0             # 门在墙里的朝向，开合角度在此之上叠加
var _width := 0.9
var _body: StaticBody3D
var _door_mat_key := "wood_door"
var _latch: MeshInstance3D
## 上锁：真值来自关卡；破开后永久解锁（踹开/打 opening 都算进去了）
var locked := false
var _kicks := 0

## 门后陷阱状态（arm_trap / disarm_trap 控制）。trap_armed ＝ 视觉与触发逻辑都
## 就绪；trap_detonate_at = 0 ＝ 等待触发，> 0 ＝ 引信已起、还有 trap_fuse 秒。
## 玩家解雷后 trap_disarmed=true 且 trap_armed=false：再 arm 也没用 —— 门被看穿。
var trap_kind: int = Trap.NONE
var trap_pos: Vector3 = Vector3.ZERO
var trap_radius: float = 0.0
var trap_dmg: float = 0.0
var trap_flash: bool = false
var trap_fuse: float = 0.0
var trap_detonate_at: float = 0.0       # 绝对时间，0 = 未触发
var trap_armed: bool = false
var trap_disarmed: bool = false
var _trap_vis: Node3D = null            # 视觉表达（手雷 / 绊线 mesh 组）


## 创建一扇门。hinge_pos 为铰链全局位置；width 门宽；
## rot_y 门初始朝向（门板沿枢轴局部 +X 展开）；open_sign 默认开合方向 ±1。
## panel_gap/height 允许重制地图使用真实尺寸；默认保留旧关卡兼容，不把 12cm 门缝当现实规范。
static func create(parent: Node, hinge_pos: Vector3, width: float, rot_y: float, open_sign: float = 1.0, is_locked: bool = false, panel_gap: float = GAP_BOTTOM, panel_height: float = PANEL_HEIGHT) -> Door:
    var d := Door.new()
    d._width = width
    d._open_sign = open_sign
    d._base_rot = rot_y
    d.locked = is_locked
    parent.add_child(d)
    d.global_position = hinge_pos
    d.rotation.y = rot_y

    var body := StaticBody3D.new()
    body.collision_layer = 4
    body.collision_mask = 0
    d.add_child(body)
    d._body = body

    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(width, panel_height, 0.06)
    shape.shape = box
    body.add_child(shape)
    shape.position = Vector3(width * 0.5, panel_gap + panel_height * 0.5, 0)

    var panel := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3(width, panel_height, 0.06)
    panel.mesh = mesh
    panel.material_override = Effects.mat(Color(0.42, 0.3, 0.19), Color.BLACK, 0.85)
    body.add_child(panel)
    panel.position = shape.position

    for z_off in [-0.035, 0.035]:
        var trim := MeshInstance3D.new()
        var tm := BoxMesh.new()
        tm.size = Vector3(width, panel_height, 0.012)
        trim.mesh = tm
        trim.material_override = Effects.mat(Color(0.25, 0.18, 0.11))
        body.add_child(trim)
        trim.position = Vector3(width * 0.5, panel_gap + panel_height * 0.5, z_off)

    var knob := MeshInstance3D.new()
    var km := SphereMesh.new()
    km.radius = 0.032
    km.height = 0.064
    knob.mesh = km
    knob.material_override = Effects.mat(Color(0.85, 0.72, 0.35), Color(0.35, 0.28, 0.1), 0.3, 0.8)
    body.add_child(knob)
    knob.position = Vector3(width - 0.1, 1.02, 0.06)
    d._latch = knob
    if is_locked:
        # 上了锁的门在锁位挂一块铁片：玩家要有地方可打，也一眼看得出这扇不一样
        var plate := MeshInstance3D.new()
        var pm := BoxMesh.new()
        pm.size = Vector3(0.16, 0.2, 0.03)
        plate.mesh = pm
        plate.material_override = Effects.mat(Color(0.46, 0.47, 0.5), Color(0.2, 0.2, 0.22), 0.6, 0.5)
        body.add_child(plate)
        plate.position = Vector3(width - 0.12, 1.02, -0.045)

    # 门饰面比碰撞面外凸11mm；表面贴花需要贴可见饰面，不改门碰撞厚度。
    body.set_meta("blood_surface_offset", 0.012)
    body.set_meta("door", d)
    # 子弹穿透判定用：门板是 4cm 松木门板
    body.set_meta("pen_mat", d._door_mat_key)
    d.add_to_group("doors")
    return d


## 回归夹具用完后把门放回原样：位置、开度、摆向三样一起。
## 只"关回去"是不够的 —— 后面的步骤（迈障碍、动线通行）走的是关卡原本的状态，
## 一扇被测试强行关上的门会让玩家被堵在门外，报出来的红跟门本身无关。
func restore_to(pos: Vector3, angle: float, dir: float) -> void:
    global_position = pos
    _dir = dir
    _a = angle
    _target = angle
    _rate = 0.0
    mode = Mode.IDLE
    rotation.y = _base_rot + _a * _open_sign * _dir


func _physics_process(delta: float) -> void:
    if _rate > 0.0:
        var step := _rate * delta
        var proposed := clampf(_a + step, 0.0, _target) if _a < _target else maxf(_target, _a - step)
        # Furnished-villa static leaf animation must not sweep through live
        # capsules. Check the real next panel pose, never a shrunken proxy.
        # Keep the motion pending so it resumes after the doorway clears.
        var opening := _target > _a + 0.0001
        if not has_meta("ai_open_from") or not _panel_pose_occupied(proposed):
            _a = proposed
        elif opening and _shove_hostages_clear_of_sweep(proposed, delta):
            pass                       # 人质被推离弧区，下一帧放行；战术人员仍挡门
        if absf(_a - _target) <= 0.0001:
            _a = _target
            _rate = 0.0
            mode = Mode.IDLE
            _shoved_ids.clear()
        rotation.y = _base_rot + _a * _open_sign * _dir
    # 门后陷阱：先判触发（HANDLE_* 看开度，TRIPWIRE 看脚下），
    # 再判引爆（绝对时间到期）。两件事都靠 _physics_process 自然推进，
    # 不开新计时器 —— Godot 4.7 自带的 Timer 在 process_mode=Pausable 下不会
    # 跟物理步走，跨帧精度反而差。
    if trap_armed:
        _check_trap_trigger()
    if trap_detonate_at > 0.0:
        _check_trap_detonate()


# ============================================================
#  摆向：默认是「推」—— 门板朝远离来人的那侧倒；想要拉就明确拉
# ============================================================

func _panel_pose_occupied(angle: float, actor: Node = null) -> bool:
    var hits:=_panel_pose_hits(angle)
    if actor==null:return not hits.is_empty()
    for hit in hits:
        if hit.collider==actor:return true
    return false


func _panel_pose_hits(angle: float) -> Array:
    if _body==null:return []
    var shape:=_body.get_child(0) as CollisionShape3D
    var q:=PhysicsShapeQueryParameters3D.new()
    q.shape=shape.shape
    var local:=Transform3D(Basis(Vector3.UP,_base_rot+angle*_open_sign*_dir),position)
    var parent:=get_parent_node_3d()
    q.transform=(parent.global_transform*local if parent!=null else local)*shape.transform
    q.collision_mask=2|8|SAFE_ACTOR_LAYER
    return get_world_3d().direct_space_state.intersect_shape(q,32)


## 门开被挡时的「只推人质」特例（制作人 2026-10-26 指令：人质不许把门焊死）。
## 反夹检查命中的角色若**全部**是人质（绑着/已解救都算，组 hostages），门照常驱动
## 动画，把他们沿「铰链→人质」的径向缓推出门板可及半径（panel 长度 + 胶囊），
## 用 move_and_collide 硬挪：不碰 body.velocity（撤离中的人质每帧自写 velocity，
## 外部写会被覆盖），也不穿家具。战术人员（玩家/搭档/嫌犯，layer 2/8 的非人质）
## 仍然照旧挡门——那是真的该挡。关门方向不走这条：ai_close 本就有 doorway_occupied
## 前置，把人往门洞里拖是错的。累计推出量有上限，推够了还挡就回到「挡门」语义。
const SHOVE_RATE := 1.6          # 径向推出速度 m/s
const SHOVE_MAX := 2.4           # 单次开启内累计推出上限（米）

var _shoved_ids: Dictionary = {}   # instance_id -> 本次开启已累计推出的距离

func _shove_hostages_clear_of_sweep(angle: float, delta: float) -> bool:
    var hits:=_panel_pose_hits(angle)
    if hits.is_empty():
        return false
    for hit in hits:
        var col: Object = hit.get("collider")
        if col == null or not is_instance_valid(col) or not (col is Hostage):
            return false
    for hit in hits:
        var h := hit.get("collider") as Hostage
        if h == null or h.state == Hostage.State.DEAD:
            continue
        var id := h.get_instance_id()
        var moved := float(_shoved_ids.get(id, 0.0))
        if moved >= SHOVE_MAX:
            return false
        var dir := Vector3(h.global_position.x - global_position.x, 0.0, h.global_position.z - global_position.z)
        if dir.length() < 0.25:
            dir = h.global_position - opening_center()
            dir.y = 0.0
        if dir.length_squared() < 0.0001:
            dir = -_closed_world_basis().z
        var push := dir.normalized() * minf(SHOVE_RATE * delta, SHOVE_MAX - moved)
        h.move_and_collide(push)
        _shoved_ids[id] = moved + push.length()
    return true


## 来人站在 from 这一点时门该往哪一侧摆（默认＝推）。
## 符号依据（这处上一版算反了，玩家按 F 得到的是"门朝自己怀里来"）：
## 绕 Y 转 θ 把门板的 +X 端送到 (cosθ, 0, −sinθ)，也就是 θ>0 时门尖往 −Z 走；
## 所以人在 +Z 侧（dot>0）时要"推开"就必须让有效角度为正，即 _open_sign × _dir = +1。
func push_dir(from: Vector3) -> float:
    return _side_of_point(from)


## 拉开：门板朝来人自己这一侧倒（后退着开门时用）
func pull_dir(from: Vector3) -> float:
    return -_side_of_point(from)


## _base_rot is LOCAL to the level wrapper, not a world-space yaw.
## Keep the closed frame separate from the moving leaf; imported room instances
## may rotate their parent even when the original code-built maps did not.
func _closed_world_basis() -> Basis:
    var local_closed := Basis(Vector3.UP, _base_rot)
    var parent := get_parent_node_3d()
    return parent.global_transform.basis * local_closed if parent != null else local_closed


func _side_of_point(from: Vector3) -> float:
    var n := _closed_world_basis().z.normalized()
    var s := signf((from - global_position).dot(n))
    if s == 0.0:
        return 1.0                                   # 正好站在门平面上：按关卡默认那侧
    return s * _open_sign


## 门尖此刻在世界里的位置。断言"门是往人对面倒的"要拿它比，
## 不能只断言两侧摆向相反 —— 后者符号整体反了也照样绿（v3.6 就是这么漏掉的）。
func tip_world() -> Vector3:
    return to_global(Vector3(_width, 0.0, 0.0))


## 从 from 这一点看，门现在是「推开的」还是「拉着打开的」
func swing_side() -> int:
    return int(signf(_open_sign * _dir))


func latch_world() -> Vector3:
    return _latch.global_position if _latch != null else global_position


## 洞口中心（按**闭合态**算，不随门板摆动而移动）。
## 「我到门口了」必须用这个点：把手长在门板上，门开到一半它已经侧移一米多，
## 拿它当目标点的人会追着一把摆动的门把手绕圈，命令永远完不成。
func opening_center() -> Vector3:
    return global_position + _closed_world_basis() * Vector3(_width * 0.5, 1.0, 0.0)


func is_locked() -> bool:
    return locked


# ============================================================
#  操作入口
# ============================================================

## 点按 F：只推开一条小缝（几乎无声，够观察也够往里丢闪光弹，但挡着大部分身体截面）。
## pull＝真（玩家后退着按）时门板朝来人自己这侧倒 —— 默认永远是推。
func crack_open(from: Vector3 = Vector3.INF, pull: bool = false) -> void:
    if locked:
        return locked_refuse()
    _dir = _dir_for(from, pull)
    if _a >= CRACK_ANGLE - 0.001:
        return
    _emit_open_sfx(SoundBus.DOOR_SLOW, -20.0, "door_creak", 0.8)
    EventBus.door_nudged.emit(self)
    _swing_to(CRACK_ANGLE, CRACK_ANGLE / SWING_TIME, Mode.SWING)


## 按住 F：开到底
func swing_open(from: Vector3 = Vector3.INF, pull: bool = false) -> void:
    if locked:
        return locked_refuse()
    _dir = _dir_for(from, pull)
    if _a >= FULL_ANGLE - 0.001:
        return
    _emit_open_sfx(SoundBus.DOOR_PUSH, -10.0, "door_creak", 1.0)
    EventBus.door_opened.emit(self)
    _swing_to(FULL_ANGLE, FULL_ANGLE / SWING_TIME, Mode.SWING)


## 身体推门：把人往门里挤的位移换成开度（制作人的「推了多少，门开多少」）。
## 后退着挤就是「拉多少开多少」，同一条换算、方向由 pull 决定。
## 返回这一帧真的推进了多少弧度，调用方据此判断「门在跟着我走」还是「推不动（锁着/已到底/在关门中）」。
## 关门动画中（mode == CLOSE）身体推门被忽略 —— 玩家点 F 关上门的同时朝门走近，
## 不该因为 walking intent 又把门推开（v5.4 之前 _tick_door_push 没有这个护栏，
## 复现路径：F 关门 → 同时按 W → 门关不上、来回抖）。
func push_door_by(rad: float, from: Vector3 = Vector3.INF, pull: bool = false) -> float:
    if locked or rad <= 0.0:
        if locked:
            locked_refuse()
        return 0.0
    if mode == Mode.CLOSE:
        return 0.0
    _dir = _dir_for(from, pull)
    var before := _a
    var want := minf(FULL_ANGLE, _a + rad)
    if want <= before + 0.00005:
        return 0.0
    _target = want
    _rate = maxf(_rate, PUSH_RATE)
    mode = Mode.PUSH
    return want - before


## 抓门自由推拉（2026-10-31 制作人：不管门往哪边开，开缝状态都要 180° 自由推拉）。
## away=true：门板远离玩家（推开）；away=false：门板朝玩家来（收拢）。
## 门开在目标侧的对侧时，先沿当前摆向收回过闭合面，翻到目标侧把剩下的开度用掉
## —— 同一扇门两面都是路。返回 true = 这一帧真的驱动了门（玩家侧据此判定
## 「推动过」，抓门松手时没推动过 = 点按关门）。
func drive(rad: float, from: Vector3, away: bool) -> bool:
    if rad <= 0.0 or locked:
        return false
    var target_side := push_dir(from) if away else pull_dir(from)
    if _dir == target_side:
        var want := minf(FULL_ANGLE, _a + rad)
        if want <= _a + 0.00005:
            return false
        _target = want
        _rate = maxf(_rate, PUSH_RATE)
        mode = Mode.PUSH
        return true
    if _a > 0.001:
        var remain := _a - rad
        if remain > 0.0005:
            _target = remain                  # 沿当前摆向收回（朝闭合面走）
            _rate = maxf(_rate, PUSH_RATE)
            mode = Mode.PUSH
            return true
        _dir = target_side                    # 收过闭合面：翻到目标侧继续
        _a = 0.0
        _target = -remain
        _rate = maxf(_rate, PUSH_RATE)
        mode = Mode.PUSH
        return true
    _dir = target_side
    _target = rad
    _rate = maxf(_rate, PUSH_RATE)
    mode = Mode.PUSH
    return true


## 摆向取哪个：给了来人坐标就按推/拉现算，没给（老调用点/测试）就沿用手上的那一侧
func _dir_for(from: Vector3, pull: bool) -> float:
    # A real hinged leaf cannot jump through its closed plane. Retain the
    # selected side until fully closed, including no-op pushes at full angle.
    if _a > 0.001:
        return _dir
    if from == Vector3.INF:
        return _dir if _a > 0.0 else 1.0
    return pull_dir(from) if pull else push_dir(from)


## AI 遇到挡路的门时走的唯一入口。返回它这一步做了什么（回归据此判断"有没有人真的在处理门"）。
## 半开的门板是最糟的几何：既不够宽让人过去，又把洞口横切成两半 ——
## 开度不到四成时先把它**关回来**（下一帧就变成一扇能正常推开的门），够开了才继续推到底。
## 原来 AI 只在 `is_closed()` 时才动手，玩家留的那条 28° 缝就成了死路（制作人实机撞到的就是这个）。
func ai_clear_way(from: Vector3) -> StringName:
    if locked:
        ai_open(from)
        return &"kick"
    if is_busy:
        return &"busy"                    # 正在转，别去抢它的动画
    if is_closed():
        ai_open(from)
        return &"open"
    if is_open:
        return &"none"                    # 够开了，走得通
    if _a >= FULL_ANGLE * 0.4:
        ai_open(from)
        return &"open"
    ai_close()
    return &"close"


## AI 随手关门（安静版）：关上是"带上门"，不该像踹门那样惊动整层楼。
## 用途有两个：把半开的门板关回去好走，以及穿过门口之后把门带上、切断身后的视线。
func ai_close() -> void:
    if _a <= 0.001:
        return
    if doorway_occupied():
        return            # 门板是静态盒，把人夹在门板里等于把他钉在门框上
    SoundBus.ping(global_position + Vector3.UP * 1.0, SoundBus.DOOR_PUSH, 0.3, self)
    AudioManager.play_3d("door_close", global_position, -14.0, randf_range(0.9, 1.1), 12.0)
    EventBus.door_closed.emit(self)
    _swing_to(0.0, _a / AI_CLOSE_TIME, Mode.CLOSE)


## 洞口里现在有没有人/尸/人质：只问角色层与判定层，不问几何层（门框本来就贴在那里）。
## 球的半径 0.42 ≈ 一个胶囊，取在洞口中心（胸高），碰不到地板也碰不到门框。
func doorway_occupied() -> bool:
    var space := get_world_3d().direct_space_state
    if space == null:
        return false
    var shp := SphereShape3D.new()
    shp.radius = 0.42
    var q := PhysicsShapeQueryParameters3D.new()
    q.shape = shp
    q.transform = Transform3D(Basis(), opening_center())
    q.collision_mask = 2 | 8 | SAFE_ACTOR_LAYER
    q.collide_with_bodies = true
    q.collide_with_areas = true
    return not space.intersect_shape(q, 2).is_empty()


## 人在门的哪一侧：+1 / -1（正站在门板上算 0）。
## 「穿过去之后把门带上」靠的就是这个符号从一侧翻到另一侧。
func side_of(p: Vector3) -> int:
    var n := _closed_world_basis().z.normalized()
    var d := (p - global_position).dot(n)
    if d > 0.05:
        return 1
    if d < -0.05:
        return -1
    return 0


func _dir_from(from: Vector3) -> float:
    return _dir_for(from, false)


## 按住交互键：匀速缓推向全开。途中松手就停在当前开度 = 门缝观察。
func hold_open() -> void:
    if locked or _a >= FULL_ANGLE - 0.001:
        return
    _emit_open_sfx(SoundBus.DOOR_SLOW, -20.0, "door_creak", 0.85)
    EventBus.door_opened.emit(self)
    mode = Mode.HOLD
    _target = FULL_ANGLE
    _rate = HOLD_RATE


## 松开交互键：门停在当前开度（缝）；还没顶开缝就松手则弹回闭合。
func hold_stop() -> void:
    if mode != Mode.HOLD:
        return
    mode = Mode.IDLE
    _rate = 0.0
    _shoved_ids.clear()
    if _a < deg_to_rad(4.0):
        _a = 0.0
        _target = 0.0
    else:
        _target = _a


## 点按交互键：推到底（旧入口，等价于 swing_open）
func push_open() -> void:
    if is_open:
        close_door()
        return
    swing_open()


## 低姿门缝观察：只开到 PEEK_ANGLE 就停
func peek_open() -> void:
    if locked or _a >= PEEK_ANGLE - 0.001:
        return
    _emit_open_sfx(SoundBus.DOOR_SLOW, -21.0, "door_creak", 0.8)
    _swing_to(PEEK_ANGLE, (PEEK_ANGLE - _a) / 0.5, Mode.SWING)


## 踹门 / 枪托砸门 / 冲刺撞门：暴力甩开 + 巨响。上锁的门按 KICK_ODDS 逐脚累加概率。
func kick(from: Vector3 = Vector3.INF) -> void:
    if is_open and _a >= FULL_ANGLE - 0.001:
        return
    EventBus.door_kicked.emit(self)
    if locked:
        _dir = _dir_from(from)
        _kicks += 1
        SoundBus.ping(global_position + Vector3.UP * 1.0, SoundBus.DOOR_KICK, 1.0, self)
        AudioManager.play_3d("door_kick", global_position, -4.0, randf_range(0.9, 1.0), 40.0)
        var odds: float = KICK_ODDS[mini(_kicks - 1, KICK_ODDS.size() - 1)]
        if randf() >= odds:
            # 没踹开：门板震一下就停住（4° 仍在 is_closed 之内），锁还在，但全屋子都听见了这一脚
            _swing_to(deg_to_rad(4.0), deg_to_rad(4.0) / 0.06, Mode.SWING)
            return
        _unlock("踹开（第 %d 脚）" % _kicks)
        EventBus.door_opened.emit(self)
        _swing_to(FULL_ANGLE, FULL_ANGLE / KICK_TIME, Mode.SWING)
        return
    if is_open and _a >= FULL_ANGLE - 0.001:
        return
    _dir = _dir_from(from)
    SoundBus.ping(global_position + Vector3.UP * 1.0, SoundBus.DOOR_KICK, 1.0, self)
    AudioManager.play_3d("door_kick", global_position, -2.0, randf_range(0.95, 1.05), 45.0)
    EventBus.door_opened.emit(self)
    _swing_to(FULL_ANGLE, FULL_ANGLE / KICK_TIME, Mode.SWING)


## 霰弹打门锁位：一发给开（要的就是这声巨响）
func breach() -> void:
    if not locked:
        return
    EventBus.door_kicked.emit(self)
    SoundBus.ping(global_position + Vector3.UP * 1.0, SoundBus.DOOR_KICK, 1.0, self)
    AudioManager.play_3d("door_kick", global_position, 0.0, randf_range(0.85, 0.95), 50.0)
    _unlock("霰弹破锁")
    EventBus.door_opened.emit(self)
    _swing_to(FULL_ANGLE, FULL_ANGLE / KICK_TIME, Mode.SWING)


var unlock_how := ""      # 哪条路把这扇锁门打开的（回归用它区分「踹开」与「霰弹破锁」）

## 玩家破锁计数（成就第 2 波「三脚门 / 破门专家」）：unlock_how 的两条玩家路径各计一扇。
## AI 自己踹开（"AI 踹开…"）不计——那不是玩家的操作，口径与 stats_shot_fired 一致。
static var kick_unlocks := 0
static var breach_unlocks := 0


func _unlock(how: String) -> void:
    locked = false
    unlock_how = how
    if how.begins_with("踹开"):
        kick_unlocks += 1
    elif how.begins_with("霰弹破锁"):
        breach_unlocks += 1


## 推不动的锁门：给一次「哐」的反馈（小声，不致整个屋子警觉），也不改变开度
func locked_refuse() -> void:
    SoundBus.ping(global_position + Vector3.UP * 1.0, SoundBus.DOOR_PUSH, 0.4, self)
    AudioManager.play_3d("melee_hit", global_position, -10.0, randf_range(0.7, 0.8), 16.0)


## AI 自己推门（玩家听得见 —— 隔壁房间有人出来的紧张感）。
## 遇到上锁的门就一脚一脚踹：踹门声比推门响得多，玩家隔着两间房都知道有人要出来。
func ai_open(from: Vector3 = Vector3.INF) -> void:
    # Optional authored pull/push side in furnished narrow corridors. Only AI;
    # Player still controls both directions. Legacy doors have no such policy.
    var approach: Variant = get_meta("ai_open_from", from)
    if approach is Vector3:
        from = approach
    if locked:
        _dir = _dir_from(from)
        _kicks += 1
        EventBus.door_kicked.emit(self)
        SoundBus.ping(global_position + Vector3.UP * 1.0, SoundBus.DOOR_KICK, 1.0, self)
        AudioManager.play_3d("door_kick", global_position, -3.0, randf_range(0.92, 1.02), 42.0)
        if randf() < float(KICK_ODDS[mini(_kicks - 1, KICK_ODDS.size() - 1)]):
            _unlock("AI 踹开（第 %d 脚）" % _kicks)
        else:
            return
    if is_open:
        return
    _dir = _dir_from(from)
    _emit_open_sfx(SoundBus.DOOR_PUSH, -8.0, "door_creak", 0.95)
    EventBus.door_opened.emit(self)
    _swing_to(FULL_ANGLE, FULL_ANGLE / AI_TIME, Mode.SWING)


func close_door() -> void:
    if _a <= 0.001:
        return
    SoundBus.ping(global_position + Vector3.UP * 1.0, SoundBus.DOOR_PUSH, 0.55, self)
    AudioManager.play_3d("door_close", global_position, -10.0, randf_range(0.9, 1.1), 18.0)
    EventBus.door_closed.emit(self)
    _swing_to(0.0, _a / SWING_TIME, Mode.CLOSE)


## 调试用：打开后每次门被驱动都会打印调用栈（自动化测试定位"谁把我的门推开了"）
var trace := false


func _swing_to(target: float, rate: float, m: int) -> void:
    if trace:
        print("       [门 trace] _swing_to 目标 %.0f%% 模式 %d 调用者 %s" % [
            rad_to_deg(target) * 100.0 / 100.0, m, " <- ".join(get_stack())])
    _target = clampf(target, 0.0, FULL_ANGLE)
    _rate = maxf(rate, 0.001)
    mode = m


func _emit_open_sfx(kind: StringName, db: float, sample: String, pitch: float) -> void:
    SoundBus.ping(global_position + Vector3.UP * 1.0, kind, 1.0, self)
    AudioManager.play_3d(sample, global_position, db, randf_range(pitch * 0.95, pitch * 1.05), 25.0)


# ============================================================
#  查询
# ============================================================

## 门板是否还挡在洞口（AI/玩家决定要不要开）
func is_closed() -> bool:
    return _a < deg_to_rad(6.0)


func is_cracked() -> bool:
    return _a >= deg_to_rad(4.0) and _a <= CRACK_ANGLE + deg_to_rad(12.0)


## 门缝此刻留给「往里丢东西」的那道空档。
## 门板绕铰链转 _a，于是它在洞口方向上盖住 width×cos(_a)，剩下没盖住的那截就是缝；
## 出手点取那截的中点、再往「来人对面」推 0.45m，保证闪光弹一出现就已经在门里。
## 返回 {} 表示没有可用的缝（锁着、或开度还不到 5°）。
func gap_slot(from: Vector3) -> Dictionary:
    if locked or _a < deg_to_rad(5.0):
        return {}
    var rot := _closed_world_basis()
    var n: Vector3 = rot.z.normalized()
    var covered := _width * cos(_a)
    var open_len := maxf(_width - covered, 0.02)
    var slot_mid := global_position + rot * Vector3(covered + open_len * 0.5, 1.05, 0.0)
    var side := signf((from - global_position).dot(n))
    if side == 0.0:
        side = -signf(_open_sign * _dir)
    var into: Vector3 = n * -side                    # 朝来人对面（门里那一侧）
    return {"at": slot_mid + into * 0.45, "dir": into, "slot_m": open_len}


# ============================================================
#  门后陷阱（V5.4 制作人新加的战术维度）
# ============================================================
## 布置一个门后陷阱。kind 见 Trap 枚举（HANDLE_GRENADE / HANDLE_FLASH / TRIPWIRE）。
## fuse 引信秒数，默认按 kind 取值（HANDLE_GRENADE=1.5s / HANDLE_FLASH=0.4s / TRIPWIRE=1.0s）。
## 失败返回 false：已布置过 / 已被解过 / 门已经开过一点（看着像被打开过的门不能藏雷）。
## builder 与未来的 enemy 布置逻辑都靠这个 API。
func arm_trap(kind: int, fuse: float = -1.0) -> bool:
    if trap_armed or trap_disarmed:
        return false
    if _a > 0.05:
        return false
    trap_kind = kind
    # 注意：不要读 _latch.global_position —— builder 在 Door.create 后立刻调
    # arm_trap 时 latch 还没入树。knob 在 body 局部坐标 = (width - 0.1, 1.02, 0.06)，
    # body 又是 door 的 identity 子节点，所以用 door 自身 transform 计算。
    var knob_local := Vector3(_width - 0.1, 1.02, 0.06)
    var handle_pos := to_global(knob_local + Vector3(0, -0.08, 0))
    match kind:
        Trap.HANDLE_GRENADE:
            trap_fuse = fuse if fuse > 0.0 else 1.5
            trap_pos = handle_pos
            trap_radius = 5.0
            trap_dmg = 90.0
            trap_flash = false
        Trap.HANDLE_FLASH:
            trap_fuse = fuse if fuse > 0.0 else 0.4
            trap_pos = handle_pos
            trap_radius = 6.0
            trap_dmg = 0.0
            trap_flash = true
        Trap.TRIPWIRE:
            trap_fuse = fuse if fuse > 0.0 else 1.0
            trap_pos = global_position + _closed_world_basis() * Vector3(0, 0.06, -TRIPWIRE_BEHIND)
            trap_radius = 4.0
            trap_dmg = 80.0
            trap_flash = false
        _:
            trap_kind = Trap.NONE
            return false
    trap_detonate_at = 0.0
    trap_armed = true
    _show_trap_visual()
    return true


## 随机布置一个门后陷阱：按 weights 概率抽取 Trap 枚举之一（包括 NONE）。
## weights 是字典 {Trap.HANDLE_GRENADE: 0.15, Trap.HANDLE_FLASH: 0.05, Trap.TRIPWIRE: 0.25}
## —— 总和不要求为 1，会按总和归一化。返回最终布置的 kind（Trap.NONE 表示这次没布置）。
## 失败（门已 armed / 已 disarmed / 已开过）返回 Trap.NONE。
## 默认权重：30% 绊线 + 12% 把手挂雷 + 5% 把手挂闪 + 53% 不布置（多数门是干净的）。
func arm_trap_random(weights: Dictionary = {}) -> int:
    if trap_armed or trap_disarmed or _a > 0.05:
        return Trap.NONE
    var w := weights
    if w.is_empty():
        w = {
            Trap.HANDLE_GRENADE: 0.12,
            Trap.HANDLE_FLASH: 0.05,
            Trap.TRIPWIRE: 0.30,
        }
    var total := 0.0
    for k in w:
        total += float(w[k])
    if total <= 0.0:
        return Trap.NONE
    var pick := randf() * total
    var acc := 0.0
    for kind in w:
        acc += float(w[kind])
        if pick <= acc:
            if kind == Trap.NONE:
                return Trap.NONE
            arm_trap(int(kind))
            return int(kind)
    return Trap.NONE


## 批量随机布置：遍历 doors 列表，每个按 chance 概率决定要不要 arm_trap_random。
## 返回实际布置成功的数量。
## 用途：builder 在所有门建好后调一次，给一关"随机几扇门后面有拌雷"。
##   Door.random_fill(_door_list, 0.18)   # 18% 的门随机有 trap
## 锁门（door.locked=true）默认会被跳过 —— 锁门是已知危险，再藏雷不合理。
## 传 locked_also=true 可让锁门也参与（旅舍图那 7 把锁里可能也想随机藏雷）。
static func random_fill(doors: Array, chance: float, weights: Dictionary = {}, locked_also: bool = false) -> int:
    if chance <= 0.0 or doors.is_empty():
        return 0
    var n := 0
    for d in doors:
        var door := d as Door
        if door == null:
            continue
        if door.locked and not locked_also:
            continue
        if randf() > chance:
            continue
        var kind := door.arm_trap_random(weights)
        if kind != Trap.NONE:
            n += 1
    return n


## 解除门后陷阱。玩家近距离（1.5m）按住交互键 2s 解雷（解雷逻辑由 player 那波
## 接入；这里只给 API）。trap_disarmed=true 后 arm_trap 永远返回 false。
func disarm_trap() -> bool:
    if not trap_armed or trap_disarmed:
        return false
    trap_armed = false
    trap_disarmed = true
    trap_kind = Trap.NONE
    _hide_trap_visual()
    return true


## 清掉当前陷阱布置，但不设 trap_disarmed —— **专用于 builder 重摇 / 程序路径**，
## 与玩家「解雷」语义（disarm_trap）不同：clear_trap 之后 arm_trap_random 还能继续抽，
## disarm_trap 之后门被「看穿」再也藏不了雷。
## 已 unarmed 的门调这个也安全（幂等）。
func clear_trap() -> void:
    if not trap_armed:
        return
    trap_armed = false
    trap_kind = Trap.NONE
    trap_detonate_at = 0.0
    _hide_trap_visual()


## 内部：检查触发条件（HANDLE_* 看开度，TRIPWIRE 看玩家/AI 是否踩进区域）。
## 已经在引信倒计时就直接 return，避免重复触发。
func _check_trap_trigger() -> void:
    if trap_detonate_at > 0.0:
        return
    var now := float(Time.get_ticks_msec()) / 1000.0
    match trap_kind:
        Trap.HANDLE_GRENADE, Trap.HANDLE_FLASH:
            if _a > TRAP_TRIGGER_ANGLE:
                trap_detonate_at = now + trap_fuse
                SoundBus.ping(global_position + Vector3.UP * 1.0, SoundBus.DOOR_KICK, 0.5, self)
                AudioManager.play_3d("throw_pin", global_position, -10.0, 1.0, 8.0)
        Trap.TRIPWIRE:
            var mid := global_position + _closed_world_basis() * Vector3(0, 1.0, -TRIPWIRE_BEHIND)
            if _count_bodies_in(mid, 2 | 8) > 0:
                trap_detonate_at = now + trap_fuse
                AudioManager.play_3d("throw_pin", trap_pos, -8.0, 1.0, 6.0)
        _:
            pass


## 内部：引信到期就引爆。复用 Effects.explosion + EventBus.explosion 这条路径，
## 与手雷/闪光弹是同一套演出。trap_dmg > 0 时对范围内 collider 按角色类型打伤害：
## Player.damage / Enemy.take_damage（5 参数签名：amount, is_head=false, from_pos, attacker=null, part="grenade"）。
func _check_trap_detonate() -> void:
    var now := float(Time.get_ticks_msec()) / 1000.0
    if now < trap_detonate_at:
        return
    var pos := trap_pos
    var dmg := trap_dmg
    var radius := trap_radius
    var is_flash := trap_flash
    if is_flash:
        EventBus.explosion.emit(pos, true)
        AudioManager.play_3d("flash_bang", pos, 2.0, 1.0, 55.0)
        Effects.explosion(pos, true)
    else:
        EventBus.explosion.emit(pos, false)
        AudioManager.play_3d("explosion", pos, 1.0, 1.0, 50.0)
        Effects.explosion(pos, false)
    if dmg > 0.0 and radius > 0.0:
        var space := get_world_3d().direct_space_state
        if space != null:
            var q := PhysicsShapeQueryParameters3D.new()
            var shp := SphereShape3D.new()
            shp.radius = radius
            q.shape = shp
            q.transform = Transform3D(Basis(), pos)
            q.collision_mask = 2 | 8 | SAFE_ACTOR_LAYER
            var hits := space.intersect_shape(q, 32)
            for h in hits:
                var coll: Object = h.get("collider")
                if coll == null or not is_instance_valid(coll):
                    continue
                if coll.has_meta("player") and coll.has_method("damage"):
                    coll.damage(dmg, pos)
                elif coll.is_in_group("enemies") and coll.has_method("take_damage"):
                    coll.take_damage(dmg, false, pos, null, "grenade")
    trap_armed = false
    trap_kind = Trap.NONE
    trap_detonate_at = 0.0
    _hide_trap_visual()


## 内部：在 mid 点附近宽 w×2m 范围内的角色数（用于 TRIPWIRE 触发判定）
func _count_bodies_in(mid: Vector3, mask: int) -> int:
    var space := get_world_3d().direct_space_state
    if space == null:
        return 0
    var q := PhysicsShapeQueryParameters3D.new()
    var shp := BoxShape3D.new()
    shp.size = Vector3(TRIPWIRE_HALF_W * 2.0, 2.0, TRIPWIRE_HALF_D * 2.0)
    q.shape = shp
    q.transform = Transform3D(_closed_world_basis(), mid)
    q.collision_mask = mask
    q.collide_with_bodies = true
    var hits := space.intersect_shape(q, 8)
    return hits.size()


## 内部：陷阱视觉表达。HANDLE_* = 门把手下挂红色 cylinder（手雷）+ emission 灯；
## TRIPWIRE = 门后 1m 处地面上方 0.04m 拉一根细 cylinder 横跨门口。
## 把手挂件随门板移动；固定绊线使用闭合态世界框架，不得随门板摆动或重复旋转。
func _show_trap_visual() -> void:
    _hide_trap_visual()
    if trap_kind == Trap.NONE:
        return
    _trap_vis = Node3D.new()
    add_child(_trap_vis)
    match trap_kind:
        Trap.HANDLE_GRENADE:
            _make_handle_grenade_visual(_trap_vis, Color(0.55, 0.18, 0.18))
        Trap.HANDLE_FLASH:
            _make_handle_grenade_visual(_trap_vis, Color(0.85, 0.72, 0.32))
        Trap.TRIPWIRE:
            _make_tripwire_visual(_trap_vis)
        _:
            _trap_vis.queue_free()
            _trap_vis = null
            return


func _make_handle_grenade_visual(parent: Node3D, body_color: Color) -> void:
    var body := MeshInstance3D.new()
    var bm := CylinderMesh.new()
    bm.top_radius = 0.018
    bm.bottom_radius = 0.018
    bm.height = 0.045
    body.mesh = bm
    body.material_override = Effects.mat(body_color, body_color * 1.2, 0.4, 0.5)
    body.position = Vector3(0, -0.025, 0)
    parent.add_child(body)
    var pin := MeshInstance3D.new()
    var pm := BoxMesh.new()
    pm.size = Vector3(0.014, 0.014, 0.014)
    pin.mesh = pm
    pin.material_override = Effects.mat(Color(0.85, 0.78, 0.4), Color(0.4, 0.34, 0.1), 0.3, 0.9)
    pin.position = Vector3(0, 0.005, 0.02)
    parent.add_child(pin)
    var glow := MeshInstance3D.new()
    var gm := SphereMesh.new()
    gm.radius = 0.012
    gm.height = 0.024
    glow.mesh = gm
    glow.material_override = Effects.mat(Color(1, 0.3, 0.2), Color(2.5, 0.8, 0.6), 0.2)
    glow.position = Vector3(0, -0.04, 0)
    parent.add_child(glow)
    # 定位到门把手位置（door 局部坐标）：knob.position = (width-0.1, 1.02, 0.06)，
    # body 又是 door 的 identity 子节点，所以 door 局部坐标同值。手雷挂在把手下方 0.08m。
    parent.position = Vector3(_width - 0.1, 1.02 - 0.08, 0.06)


func _make_tripwire_visual(parent: Node3D) -> void:
    parent.set_as_top_level(true)
    var closed := _closed_world_basis()
    parent.global_transform = Transform3D(closed,
        global_position + closed * Vector3(0, 0.04, -TRIPWIRE_BEHIND))
    # 两端桩子（parent 局部坐标）
    for side in [-1, 1]:
        var stake := MeshInstance3D.new()
        var sm := BoxMesh.new()
        sm.size = Vector3(0.04, 0.08, 0.04)
        stake.mesh = sm
        stake.material_override = Effects.mat(Color(0.18, 0.15, 0.12))
        parent.add_child(stake)
        stake.position = Vector3(_width * 0.5 + 0.05, 0.0, 0.0) * float(side)
    # 绊线：box mesh 沿 +X 方向，长 _width + 0.2，薄 0.006
    var line := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(_width + 0.2, 0.006, 0.006)
    line.mesh = bm
    line.material_override = Effects.mat(Color(0.85, 0.7, 0.4), Color(0.3, 0.2, 0.1), 0.6, 0.7)
    parent.add_child(line)


func _hide_trap_visual() -> void:
    if _trap_vis != null:
        _trap_vis.queue_free()
        _trap_vis = null

