class_name BreakableProp
extends RigidBody3D
## 可破坏小件（素材库 tier=breakable 的数据件）：桌上的碗碟水壶花盆。
## 一期 = vendored glTF（entry.model），二期 = catalog 纯 box/cyl 数据（entry.parts，
## 经 CatalogKit 渲染，零模型依赖）。
##
## 弹道互认走掉落枪那套 layer 128（weapon._shoot_ray 的 mask 里有它，nav 烘焙 mask=1
## 看不见它，玩家从旁边走过也不绊脚——它们本来就该摆在台面上）。
## 命中：扣 hp + 按命中方向给冲量（打得它满桌打转），血见底 → 整件碎裂：
## 模型藏掉、按材质撒碎渣（tween 重力，非物理，与 Effects 的碎屑同一思路）、
## 按材质放一声碎响（玻璃/陶瓷/金属各走已有的 impact_* 采样）。
## 破片雷：EventBus.explosion 里按距离补伤害——雷把桌子掀了小件也该碎。

const CatalogKit = preload("res://scripts/props/catalog_kit.gd")

const MAT_SOUND := {
    "glass": ["impact_glass", Color(0.75, 0.85, 0.9)],
    "ceramic": ["impact_tile", Color(0.82, 0.8, 0.76)],
    "metal": ["impact_metal", Color(0.5, 0.52, 0.55)],
}

var prop_id := ""
var hp := 2.0
var material_kind := "ceramic"
var broken := false

var _visual: Node3D
var _shape: CollisionShape3D


func _ready() -> void:
    EventBus.explosion.connect(_on_explosion)


## 破片雷/门后陷阱的冲击波：近处的小件跟着碎（exposure 不另查——小件不值一轮遮挡采样）
func _on_explosion(pos: Vector3, _is_flash: bool) -> void:
    if broken:
        return
    var d := global_position.distance_to(pos)
    if d < 6.0:
        hp -= 8.0 * (1.0 - d / 6.0)
        if hp <= 0.0:
            shatter()


## 从数据条目实例化一条。两种来源：
##   entry.model  = vendored glTF（一期，11 件真实模型）
##   entry.parts  = catalog 纯 box/cyl 数据（二期，residential 等包的杂物，零模型依赖）
## 失败返回 null（调用方跳过该点）。
static func create(parent: Node3D, entry: Dictionary, at: Vector3) -> BreakableProp:
    var p := BreakableProp.new()
    p.prop_id = String(entry["id"])
    p.hp = float(entry.get("hp", 2))
    p.material_kind = String(entry.get("material", "ceramic"))
    p.name = "Breakable_" + p.prop_id
    # 掉落枪同款位值：只被弹道/交互认（128），不进 nav、不挡人
    p.collision_layer = 128
    p.collision_mask = 1 | 4
    p.mass = 0.4
    if entry.has("model"):
        var scene: PackedScene = load(String(entry["model"]))
        if scene == null:
            p.free()
            return null
        p._visual = scene.instantiate()
        p.add_child(p._visual)
    elif entry.has("parts"):
        p._visual = CatalogKit.build_visual(entry)
        p.add_child(p._visual)
    else:
        p.free()
        return null
    var size: Array = entry["size"]
    var box := BoxShape3D.new()
    box.size = Vector3(size[0], size[1], size[2])
    p._shape = CollisionShape3D.new()
    p._shape.shape = box
    p._shape.position.y = size[1] * 0.5
    p.add_child(p._shape)
    p.set_meta("breakable", true)          # weapon.gd 的弹道分支认这个标记
    parent.add_child(p)
    p.global_position = at
    return p


## 弹道命中：冲量打在命中点上让它转，伤害按武器口径来（霰弹一丸也该能掀翻杯子）
func hit_by_bullet(damage: float, dir: Vector3, hit_pos: Vector3) -> void:
    if broken:
        return
    sleeping = false
    apply_impulse(dir.normalized() * clampf(damage * 0.045, 0.35, 2.6), hit_pos - global_position)
    hp -= damage
    if hp <= 0.0:
        shatter()


## 碎裂：模型藏掉、碰撞撤掉、撒碎渣、放声，2 秒后整件回收（碎渣自挂关卡根、自己淡掉）
func shatter() -> void:
    if broken:
        return
    broken = true
    var spec: Array = MAT_SOUND.get(material_kind, MAT_SOUND["ceramic"])
    AudioManager.play_3d(str(spec[0]), global_position, -2.0, randf_range(0.9, 1.1), 20.0)
    if _visual != null and is_instance_valid(_visual):
        _visual.visible = false
    if _shape != null and is_instance_valid(_shape):
        _shape.set_deferred("disabled", true)
    _spawn_shards(spec[1])
    var tw := create_tween()
    tw.tween_interval(1.6)
    tw.tween_callback(queue_free)


## 碎渣：6-9 片小方片，解析抛物线散开（起点/水平射程/上抛高各自随机），
## 不起真刚体——桌上一桌子刚体碎渣的性能账不值得；1.2s 内落地，0.7s 后开始淡出。
func _spawn_shards(tint: Color) -> void:
    var root := Effects.root()
    if root == null:
        return
    var mesh := BoxMesh.new()
    mesh.size = Vector3(0.032, 0.008, 0.026)
    var mat := Effects.mat(tint * 0.85)
    var n := 6 + int(randf() * 4)
    for i in n:
        var shard := MeshInstance3D.new()
        shard.mesh = mesh
        shard.material_override = mat
        shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(shard)
        var start := global_position + Vector3(randf_range(-0.05, 0.05), 0.06, randf_range(-0.05, 0.05))
        shard.global_position = start
        var horiz := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(0.2, 0.65)
        var apex := randf_range(0.3, 0.75)
        var spin := Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
        var dur := randf_range(0.5, 0.75)
        var flight := shard.create_tween()
        flight.set_parallel(true)
        flight.tween_method(func(t: float) -> void:
            shard.global_position = start + horiz * t + Vector3.UP * (apex * 4.0 * t * (1.0 - t) - 0.55 * t * t),
            0.0, 1.0, dur)
        flight.tween_property(shard, "rotation", spin, dur).as_relative()
        var fade := shard.create_tween()
        fade.tween_interval(0.7)
        fade.tween_property(shard, "transparency", 1.0, 0.5)
        fade.tween_callback(shard.queue_free)
