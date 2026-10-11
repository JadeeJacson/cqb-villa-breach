extends Node3D
## 一次性快照探针（片 A 的证据链，用完即删）：
## 把六把枪视图模型上的**每一个网格与三个锚点**打成规范化的机器行，
## 供「表驱动重构前 / 后」两份快照做**多重集比对**（行排序后 diff，顺序无关、重数敏感）。
##
## 判据口径与 V4.9 家具套件那轮一致：片 A 是纯重构，
## 正确性不是「跑起来了」，而是「几何一个数没动」。
##
## 用法：godot --headless --path . res://tests/probe_kitdump.tscn | grep '^G>' | sort > kit_xxx.txt

const W = preload("res://scripts/weapons/weapon.gd")
const WD = preload("res://scripts/weapons/weapon_data.gd")


func _ready() -> void:
    for e in WD.CATALOG:
        _dump_gun(String((e as Dictionary)["id"]))
    get_tree().quit(0)


func _dump_gun(id: String) -> void:
    var d: Resource = WD.make(id)
    var w: Node3D = W.new()
    add_child(w)
    w.data = d
    w.call("_build_model")

    var model: Node3D = w.get("_model")
    _line(id, "META", "%s|%s|%d" % [String(d.model_kind), String(d.sound_key), int(d.slot)])
    _line(id, "HIP", _vec(d.hip_pos))
    _line(id, "ADSPOS", _vec(d.ads_pos))
    _line(id, "ADSPOSE", _vec(w.call("ads_pose")))
    _line(id, "ANCHOR_MUZ", _vec((w.get("_muzzle") as Node3D).position))
    _line(id, "ANCHOR_SIGHT", _vec((w.get("_sight") as Node3D).position))
    _line(id, "ANCHOR_PORT", _vec((w.get("_port") as Node3D).position))

    var n := 0
    for m in model.get_children():
        if not (m is MeshInstance3D):
            continue
        n += 1
        var mi := m as MeshInstance3D
        var mesh := mi.mesh
        var shape := _shape(mesh)
        var mat := _mat(mi, mesh)
        _line(id, "PART%02d" % n, "%s|%s|%s|%s|%d|%d|%s" % [
            mesh.get_class(), shape, _vec(mi.position), _vec(mi.rotation_degrees),
            mi.layers, mi.cast_shadow, mat])
    _line(id, "PARTCOUNT", str(n))
    w.queue_free()


## 形状：把每种 Mesh 的关键尺寸拉平成一个串。旋转、缩放不属于这里（网格本身对称）。
func _shape(mesh: Mesh) -> String:
    if mesh is BoxMesh:
        return _vec((mesh as BoxMesh).size)
    if mesh is CylinderMesh:
        var c := mesh as CylinderMesh
        return "%s|%s|%d|%s|%s" % [_f(c.top_radius), _f(c.bottom_radius),
                                   int(c.radial_segments), _f(c.height),
                                   "%d%d" % [int(c.cap_top), int(c.cap_bottom)]]
    if mesh is QuadMesh:
        # QuadMesh 的 size 是 Vector2（镜片那一小片），别塞给 _vec
        var q := (mesh as QuadMesh).size
        return "%s,%s,0.000000" % [_f(q.x), _f(q.y)]
    return "OTHER"


## 材质：视图模型的件全部没有 material_override 之外的来源，
## 所以直接把 StandardMaterial3D 的四个决定外观的字段量出来（含 alpha）。
func _mat(mi: MeshInstance3D, mesh: Mesh) -> String:
    var m: Material = null
    if mi.material_override != null:
        m = mi.material_override
    elif mesh is PrimitiveMesh and (mesh as PrimitiveMesh).material != null:
        m = (mesh as PrimitiveMesh).material
    if m == null:
        return "nomat"
    var sm := m as StandardMaterial3D
    if sm == null:
        return "other-mat:" + m.get_class()
    var em := "0"
    if sm.emission_enabled:
        em = sm.emission.to_html()
    return "%s|%s|%s|%s|%s|%s" % [sm.shading_mode, sm.transparency, sm.cull_mode,
                                  sm.albedo_color.to_html(true), em,
                                  "%s_%s" % [_f(sm.roughness), _f(sm.metallic)]]


func _vec(v: Vector3) -> String:
    return "%s,%s,%s" % [_f(v.x), _f(v.y), _f(v.z)]


## 六位小数：足够区分厘米级的挪动，又不会因为 float 尾数差异把 identical 的东西判成不同。
func _f(x: float) -> String:
    return "%.6f" % x


func _line(id: String, tag: String, body: String) -> void:
    print("G> %s %s %s" % [id, tag, body])
