extends RigidBody3D
## 诱饵罐（潜行片 C，PLAN_stealth）：J 键手抛的噪音道具，落地连响四声把人从哨位上引开。
##
## 为什么是四连响：`_on_heard` 单次增量 = gain×(0.45+0.55×closeness)，NOISE_LURE
## 20 的增益在半径边缘一响只有 0.45×20=9，四次累计 36 ≥ 30 起疑线；贴脸四响
## 80 ≥ 70 直接戒备。数字自洽，不是拍的。
##
## NOISE_LURE 在 `enemy._react_to_sound` 里是「指名查证」类（A1 已留位）：跳过
## 锚点收束直奔声源——「被拽开 7.5m 然后他扭头回来了」对这个道具不是谨慎，是读不懂现场。
##
## 落地音乘地面材质的 STEP_LOUD（铁皮 1.45 / 草地 0.6）：玩家会学会往铁皮上扔。
## 声源匿名（source=null）：敌人查的是罐子，不该顺藤摸到玩家头上。

const LB = preload("res://scripts/world/level_builder.gd")

const PING_TIMES := [0.0, 0.35, 0.7, 1.05]
const LIFETIME := 2.0

var _elapsed := 0.0
var _pinged := 0
var _landed := false

func _ready() -> void:
    collision_layer = 16                 # 投掷物层，与闪光/破片同款
    collision_mask = 1 | 4 | 8
    mass = 0.35
    continuous_cd = true
    contact_monitor = true
    max_contacts_reported = 2
    body_entered.connect(_on_contact)
    var shape := CollisionShape3D.new()
    var s := CylinderShape3D.new()
    s.radius = 0.05
    s.height = 0.13
    shape.shape = s
    add_child(shape)
    var mesh := MeshInstance3D.new()
    var m := CylinderMesh.new()
    m.top_radius = 0.05
    m.bottom_radius = 0.05
    m.height = 0.13
    mesh.mesh = m
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.72, 0.66, 0.5)      # 旧铁皮罐
    mat.metallic = 0.6
    mat.roughness = 0.55
    mesh.material_override = mat
    add_child(mesh)
    var pm := PhysicsMaterial.new()
    pm.bounce = 0.5
    pm.friction = 0.55
    physics_material_override = pm

func _on_contact(_body: Node) -> void:
    if _landed:
        return
    _landed = true
    _ping()                              # 第一次触地立刻响，余下三声按表来

func _physics_process(delta: float) -> void:
    if not _landed:
        return
    _elapsed += delta
    while _pinged < PING_TIMES.size() and _elapsed >= float(PING_TIMES[_pinged]):
        _ping()
        _pinged += 1
    if _elapsed > LIFETIME:
        queue_free()

## 落点地面材质决定这一嗓门多响（step_gain 现成，免费联动）
func _ping() -> void:
    var surf := LB.surface_at(get_world_3d().direct_space_state, global_position)
    SoundBus.ping(global_position + Vector3.UP * 0.2, SoundBus.NOISE_LURE, SoundBus.step_gain(surf), null)
