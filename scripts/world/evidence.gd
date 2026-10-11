class_name Evidence
extends StaticBody3D
## 桌上、床头柜上的物证：记账本、手机、毒品袋。
## 不收不影响胜负，但清了整屋嫌犯却没带走证据，这趟突袭只算干了一半。

var label := "物证"
var taken := false

var _visual: Node3D


func setup(kind_label: String, at: Vector3) -> void:
    label = kind_label
    position = at


func _ready() -> void:
    # 只留一条射线可打中的身体：layer 16 不在玩家/敌人的 mask 里，
    # 所以人走得到它、也不会被它绊住
    collision_layer = 16
    collision_mask = 0
    add_to_group("evidence")

    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(0.42, 0.30, 0.34)
    shape.shape = box
    add_child(shape)

    _visual = Node3D.new()
    add_child(_visual)
    var folder := _panel(Effects.mat(Color(0.72, 0.66, 0.5)), Vector3(0.30, 0.035, 0.22), Vector3.ZERO)
    folder.rotation.y = randf_range(-0.4, 0.4)
    _panel(Effects.mat(Color(0.86, 0.85, 0.8)), Vector3(0.24, 0.02, 0.18), Vector3(0.03, 0.045, -0.02))
    _panel(Effects.mat(Color(0.25, 0.16, 0.1)), Vector3(0.10, 0.012, 0.24), Vector3(-0.02, 0.06, 0.0))


func _panel(mat: Material, size: Vector3, at: Vector3) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    mi.material_override = mat
    mi.position = at + Vector3(0.0, 0.05, 0.0)
    _visual.add_child(mi)
    return mi


## 玩家按下交互键。收进证物袋就不再挡射线了
func take() -> void:
    if taken:
        return
    taken = true
    collision_layer = 0
    _visual.queue_free()
    AudioManager.play_3d("reload_click", global_position, -14.0, 1.5)
    EventBus.evidence_taken.emit(self)
    queue_free()
