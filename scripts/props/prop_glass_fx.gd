extends Node3D
## 可碎玻璃的行为件：一块完整的玻璃 → 一次破碎 → 边缘残留的锯齿 + 一地会落地的碎片。
##
## 三条与现有系统对得上的做法（这是刻意选的，不是顺手）：
## 1) **碎片复用弹壳那套物理约定**：collision_layer=0、collision_mask=1|4（世界 + 门板）。
##    层 0 意味着谁都不会被一地玻璃渣挡住 —— 与弹壳"永远不会变成路障"是同一条纪律。
## 2) **声音走 SoundBus**：`SoundBus.ping(pos, SoundBus.GLASS)`。GLASS 这个 kind 在总线上
##    早已存在（半径 18m、警觉 +26）但**运行期一次都没被发过** —— 碎玻璃就是它该被发的那一刻。
##    AI 因此天然听见破窗，不需要新系统。
## 3) **只关碰撞、不删节点**：`body.collision_layer = 0` 让子弹与人都穿过去（洞口打开了），
##    残片留在框上；`Rooms.windows` / 遮挡剔除这些按几何算的东西不动，所以不会因碎玻璃而误判房间连通。
##
## 触发口（现在）：`shatter(点, 方向)` 是公开入口。
## 待制作人点头的接线：weapon.gd 命中有 `glass_fx` meta 的碰撞体时调它（两行）。
## 本件不预先改 weapon.gd —— 那是并行 agent 正在动的文件。

const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")

## 全局碎片上限（与 Effects 的 CASING_MAX 同一思路：宁少不卡）
const GLASS_KIND := &"glass"
const SHARD_MAX := 64
const SHARD_LIFE := 7.0

static var _shards: Array[RigidBody3D] = []
static var _shard_pm: PhysicsMaterial = null

var pane_visual: MeshInstance3D = null
var pane_body: StaticBody3D = null
var frame_visuals: Array = []          # 碎完之后留在框上的锯齿（builder 填好、先藏起来）
var shard_source: MeshInstance3D = null # 用来做碎片外观的网格（复制它的材质）
var width := 1.2
var height := 1.1
var broken := false
var shards_made := 0
var break_gain := 1.0


func _ready() -> void:
    if pane_body != null:
        pane_body.set_meta("glass_fx", self)
        # 碎玻璃要能被"爆炸"问到：订阅现成的 EventBus，不新造事件
        var bus := get_node_or_null("/root/EventBus")
        if bus != null and bus.has_signal("explosion"):
            bus.explosion.connect(_on_explosion)


func _exit_tree() -> void:
    var bus := get_node_or_null("/root/EventBus")
    if bus != null and bus.has_signal("explosion"):
        if bus.explosion.is_connected(_on_explosion):
            bus.explosion.disconnect(_on_explosion)


func _on_explosion(pos: Vector3, _is_flash: bool) -> void:
    if broken or pane_body == null:
        return
    var d: float = pos.distance_to(global_position)
    if d <= 4.6:                    # 破片雷/闪光弹的破窗半径（4.6m ≈ 一个房间）
        shatter(pos, (global_position - pos).normalized(), 0.8)


## 公开入口：从哪个点、往哪个方向被打碎、响度倍率
func shatter(at: Vector3 = Vector3.INF, dir: Vector3 = Vector3.ZERO, gain: float = 1.0) -> bool:
    if broken:
        return false
    broken = true
    break_gain = gain
    if pane_visual != null:
        pane_visual.visible = false
    if pane_body != null:
        pane_body.collision_layer = 0
        pane_body.set_meta("broken", true)
    for f in frame_visuals:
        var n := f as Node3D
        if n != null:
            n.visible = true
    _spawn_shards(at, dir)
    var sb := get_node_or_null("/root/SoundBus")
    if sb != null:
        # 用字面量而不是 SoundBus.GLASS：autoload 标识符在 --script 模式下解析不到，
        # 而这一层要能在无 autoload 的探针里被 parse 过。值与 SoundBus.GLASS 必须一致（回归断言）。
        sb.ping(global_position, GLASS_KIND, clampf(gain, 0.02, 4.0) * break_gain)
    return true


## 碎片：从整块面的网格里挑出靠撞击点的一批三角形，各自变成一小片玻璃
func _spawn_shards(at: Vector3, dir: Vector3) -> void:
    if pane_visual == null or pane_visual.mesh == null:
        return
    var root: Node3D = get_tree().current_scene as Node3D
    if root == null:
        root = get_parent() as Node3D
    if root == null:
        return
    var center: Vector3 = global_position
    # 碎片按**这块玻璃自己的朝向**铺开：原来直接用世界轴，窗子只要不是正对 X/Y
    # （比如沿 Z 展开的那排窗），碎片就会横着铺到墙里去。
    var basis := global_transform.basis.orthonormalized()
    var hit: Vector3 = at if at != Vector3.INF else center
    var out: Vector3 = dir if dir != Vector3.ZERO else (center - hit).normalized()
    if out == Vector3.ZERO:
        out = Vector3(0, 0, 1)
    var glass_mat: Material = pane_visual.material_override
    var n := 14
    for i in n:
        # 位置在整块面上按黄金角散开，靠撞击点的先动、飞得也快
        var t := float(i) / float(n)
        var a := float(i) * 2.39996
        var rr := sqrt(t) * 0.46
        var lp := Vector3(cos(a) * rr * width, sin(a) * rr * height, 0.0)
        var world := center + basis * lp
        var near := 1.0 - clampf(world.distance_to(hit) / maxf(width, height), 0.0, 1.0)
        var b := RigidBody3D.new()
        b.collision_layer = 0
        b.collision_mask = 1 | 4
        b.mass = 0.05 + 0.05 * near
        if _shard_pm == null:
            _shard_pm = PhysicsMaterial.new()
            _shard_pm.bounce = 0.12
            _shard_pm.friction = 0.9
        b.physics_material_override = _shard_pm
        var mi := MeshInstance3D.new()
        var sz := Vector3(0.045 + 0.05 * near, 0.05 + 0.06 * near, 0.004)
        mi.mesh = G.mesh_box(sz)
        mi.material_override = glass_mat
        mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        b.add_child(mi)
        var col := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = sz
        col.shape = shape
        b.add_child(col)
        root.add_child(b)
        b.global_position = world
        var spread := basis * Vector3(cos(a), sin(a) * 0.4 + 0.35, 0.0)
        b.linear_velocity = out * (1.1 + 2.6 * near) + spread * (0.7 + 0.9 * near)
        var h := absi(hash(get_instance_id() * 31 + i)) % 1000
        b.angular_velocity = Vector3(sin(float(h)) * 9.0, cos(float(h) * 1.7) * 9.0,
            sin(float(h) * 0.6) * 7.0)
        var tm: SceneTreeTimer = get_tree().create_timer(SHARD_LIFE)
        tm.timeout.connect(b.queue_free)
        _shards.append(b)
    while _shards.size() > SHARD_MAX:
        var oldest: RigidBody3D = _shards.pop_front()
        if is_instance_valid(oldest):
            oldest.queue_free()
    shards_made = n


static func alive_shards() -> int:
    var n := 0
    for s in _shards:
        if is_instance_valid(s):
            n += 1
    return n


static func reset_shards() -> void:
    _shards.clear()

