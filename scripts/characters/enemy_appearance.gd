extends RefCounted
## 角色的外观装配和状态标识。行为脚本只选择配色、切换标识，节点跟随骨架释放。
const Rig = preload("res://scripts/characters/locomotion/gameplay_rig.gd")
const CHARCOAL := {
    "cloth": Color(0.13, 0.13, 0.16), "eye": Color(0.5, 0.05, 0.05), "glow": Color(4.0, 0.4, 0.4),
}
const OCHRE := {
    "cloth": Color(0.32, 0.14, 0.08), "eye": Color(0.6, 0.25, 0.02), "glow": Color(4.5, 1.6, 0.3),
}
const NAVY := {
    "cloth": Color(0.06, 0.1, 0.24), "eye": Color(0.05, 0.3, 0.5), "glow": Color(0.3, 1.6, 3.0),
}

var _rig: HumanoidRig
var _cuffs: MeshInstance3D


func build(parent: Node3D, palette: Dictionary) -> HumanoidRig:
    var cloth: Color = palette.cloth
    _rig = Rig.new()
    _rig.name = "Rig"
    parent.add_child(_rig)
    _rig.build({
        "cloth": CharacterMaterials.fabric(cloth),
        "skin": Effects.mat(Color(0.55, 0.42, 0.34), Color.BLACK, 0.8),
        "vest": CharacterMaterials.fabric(cloth.darkened(0.35), true),
        "helmet": CharacterMaterials.rigid(cloth.lightened(0.12)),
        "boots": CharacterMaterials.rigid(Color(0.09, 0.09, 0.1), true),
    })
    var eye_mat := Effects.mat(palette.eye, palette.glow, 0.3)
    var head := _rig.joint("Head")
    for side in [-1.0, 1.0]:
        var eye := HumanoidRig.box_part(eye_mat, HumanoidRig.EYE_SIZE, Vector3(
            HumanoidRig.EYE_LOCAL_X * side, HumanoidRig.EYE_LOCAL_Y, HumanoidRig.EYE_LOCAL_Z))
        eye.name = "Eye_L" if side < 0 else "Eye_R"
        head.add_child(eye)
    return _rig


func show_flag() -> void:
    var head := _rig.joint("Head")
    var flag := HumanoidRig.box_part(Effects.mat(Color(0.92, 0.92, 0.92)),
        Vector3(0.22, 0.14, 0.01), Vector3(0, 0.46, 0))
    flag.name = "WhiteFlag"
    head.add_child(flag)
    var pole := HumanoidRig.box_part(Effects.mat(Color(0.8, 0.75, 0.65)),
        Vector3(0.02, 0.3, 0.02), Vector3(0.11, 0.36, 0))
    pole.name = "FlagPole"
    head.add_child(pole)


func remove_flag() -> void:
    var head := _rig.joint("Head")
    if head == null:
        return
    for name in ["WhiteFlag", "FlagPole"]:
        var child := head.get_node_or_null(name)
        if child != null:
            child.queue_free()


func add_cuffs() -> void:
    if is_instance_valid(_cuffs):
        return
    _cuffs = HumanoidRig.box_part(Effects.mat(Color(0.35, 0.32, 0.28)),
        Vector3(0.30, 0.07, 0.09), HumanoidRig.BIND_LOCAL)
    _cuffs.name = "Cuffs"
    _cuffs.visible = false
    _rig.joint("Hips").add_child(_cuffs)


func update_cuffs(arrested: bool) -> void:
    if not is_instance_valid(_cuffs):
        return
    _cuffs.visible = arrested and _rig.restraint.phase() == "cuffed_hold"
    if _cuffs.visible:
        _cuffs.global_position = (_rig.point_of("Hand_L") + _rig.point_of("Hand_R")) * .5
