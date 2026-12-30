class_name SiteLevelBuilder
extends Node3D
## site 关卡几何构建器：读 sitegen 导出的 geometry.json 数据，生成墙（含窗台墙 / 过梁 /
## 护栏）/ 楼板 / 楼梯台阶 / 窗玻璃与窗框的网格 + 静态碰撞。
## 移植自 procedural-city 预览工程的 site_builder.gd，按 CQB 约定调整：
##   - 碰撞层 1（静态结构），碰撞掩码 0；网格与碰撞同体（一个 StaticBody3D 汇总）。
##   - 材质走 CQB 的 Effects.mat 缓存（按部位配色，观感后调）；外部可用 materials 覆盖同名键。
##   - 门不在这里：门是游戏系统（见 site_level_doors.gd / door.gd），不属静态几何。
## 楼梯可见为逐级台阶，碰撞为连续坡面（角色与导航不会卡台阶边），与预览口径一致。
## 输入是已解析的 Dictionary（IO 归装配器 site_level.gd），本文件不读盘、不依赖摆件库。

const LAYER_STATIC := 1

## 键：wall_ext / wall_int / slab / roof / rail / stair / glass / frame。为空的键用默认配色。
@export var materials: Dictionary = {}

var _glass_mat: Material = null

func _default_material(key: String) -> Material:
    if materials.has(key):
        return materials[key]
    match key:
        "wall_ext":
            return Effects.mat(Color(0.78, 0.76, 0.72))
        "wall_int":
            return Effects.mat(Color(0.92, 0.91, 0.88))
        "slab":
            return Effects.mat(Color(0.55, 0.52, 0.48))
        "roof":
            return Effects.mat(Color(0.4, 0.4, 0.42))
        "rail":
            return Effects.mat(Color(0.2, 0.2, 0.22), Color.BLACK, 0.8, 0.8)
        "stair":
            return Effects.mat(Color(0.6, 0.58, 0.55))
        "frame":
            return Effects.mat(Color(0.25, 0.25, 0.27), Color.BLACK, 0.8, 0.3)
        "glass":
            if _glass_mat == null:
                var m := StandardMaterial3D.new()
                m.albedo_color = Color(0.7, 0.85, 0.95, 0.28)
                m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
                m.roughness = 0.1
                _glass_mat = m
            return _glass_mat
    return null


## 建一遍几何（重复调用先清旧子节点）。返回计数 {walls, slabs, windows, stairs}。
func build(geometry: Dictionary) -> Dictionary:
    for c in get_children():
        c.free()
    var structure := StaticBody3D.new()
    structure.name = "Structure"
    structure.collision_layer = LAYER_STATIC
    structure.collision_mask = 0
    add_child(structure)
    var counts := {"walls": 0, "slabs": 0, "windows": 0, "stairs": 0}
    for w in geometry.get("walls", []):
        var key := "rail" if w.part == "rail" else ("wall_ext" if w.exterior else "wall_int")
        _box(structure, w.id, _v(w.min), _v(w.max), key)
        counts.walls += 1
    for s in geometry.get("slabs", []):
        _box(structure, s.id, _v(s.min), _v(s.max), "roof" if s.get("roof", false) else "slab")
        counts.slabs += 1
    for win in geometry.get("windows", []):
        _window(structure, win)
        counts.windows += 1
    for st in geometry.get("stairs", []):
        _stairs(structure, st)
        counts.stairs += 1
    return counts


func _v(a: Array) -> Vector3:
    return Vector3(a[0], a[1], a[2])


func _box(body: StaticBody3D, id: String, mn: Vector3, mx: Vector3, mat_key: String) -> void:
    var size := mx - mn
    var centre := (mn + mx) * 0.5
    var mesh := MeshInstance3D.new()
    mesh.name = id
    var bm := BoxMesh.new()
    bm.size = size
    mesh.mesh = bm
    mesh.material_override = _default_material(mat_key)
    mesh.position = centre
    body.add_child(mesh)
    var shape := CollisionShape3D.new()
    shape.name = id + "_col"
    var bs := BoxShape3D.new()
    bs.size = size
    shape.shape = bs
    shape.position = centre
    body.add_child(shape)


## 窗：玻璃（有碰撞，挡人 / 挡导航，可见）+ 四根窗框（只可见）。墙洞由 geometry 的 sill / lintel 墙段形成。
func _window(body: StaticBody3D, win: Dictionary) -> void:
    _box(body, win.id + "_glass", _v(win.min), _v(win.max), "glass")
    var ax: bool = win.axis == "z"
    var c: float = win.c
    var lo: float = win.centre - win.width * 0.5
    var hi: float = win.centre + win.width * 0.5
    var y0: float = win.min[1]
    var y1: float = win.max[1]
    var f := 0.05
    var d := 0.06  # 窗框半进深
    var bars := [[lo, y0, hi, y0 + f], [lo, y1 - f, hi, y1], [lo, y0, lo + f, y1], [hi - f, y0, hi, y1]]
    for i in bars.size():
        var b: Array = bars[i]
        var mn := Vector3(b[0], b[1], c - d) if ax else Vector3(c - d, b[1], b[0])
        var mx := Vector3(b[2], b[3], c + d) if ax else Vector3(c + d, b[3], b[2])
        var mesh := MeshInstance3D.new()
        mesh.name = "%s_frame%d" % [win.id, i]
        var bm := BoxMesh.new()
        bm.size = mx - mn
        mesh.mesh = bm
        mesh.material_override = _default_material("frame")
        mesh.position = (mn + mx) * 0.5
        body.add_child(mesh)


func _stairs(body: StaticBody3D, st: Dictionary) -> void:
    var run: Array = st.run
    var asc: String = st.ascend
    var along_z := asc.ends_with("z")
    var sign := -1.0 if asc.begins_with("-") else 1.0
    var length: float = (run[3] - run[2]) if along_z else (run[1] - run[0])
    var width: float = st.width
    var y0: float = st.y0
    var rise: float = st.y1 - st.y0
    var steps: int = st.steps
    # 可见：逐级台阶（MultiMesh 一次绘制）
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    var step_mesh := BoxMesh.new()
    var tread := length / steps
    var riser := rise / steps
    step_mesh.size = Vector3(width, riser, tread) if along_z else Vector3(tread, riser, width)
    mm.mesh = step_mesh
    mm.instance_count = steps
    var start := Vector3((run[0] + run[1]) * 0.5, y0, (run[2] + run[3]) * 0.5)
    for i in steps:
        var k := (i + 0.5) * tread - length * 0.5
        var p := start + Vector3(0, riser * (i + 0.5), 0)
        if along_z:
            p.z += sign * k
        else:
            p.x += sign * k
        mm.set_instance_transform(i, Transform3D(Basis(), p))
    var mmi := MultiMeshInstance3D.new()
    mmi.name = st.id + "_steps"
    mmi.multimesh = mm
    mmi.material_override = _default_material("stair")
    body.add_child(mmi)
    # 碰撞：连续坡面（角色与导航不会卡台阶边）
    var slope := sqrt(length * length + rise * rise)
    var shape := CollisionShape3D.new()
    shape.name = st.id + "_ramp"
    var bs := BoxShape3D.new()
    bs.size = Vector3(width, 0.1, slope) if along_z else Vector3(slope, 0.1, width)
    shape.shape = bs
    var angle := atan2(rise, length)
    shape.position = start + Vector3(0, rise * 0.5 - 0.05 / cos(angle), 0)  # 顶面与踏步齐平
    if along_z:
        shape.rotation.x = -angle * sign  # -z 上楼：绕 X 正转（-Z 端抬高）
    else:
        shape.rotation.z = angle * sign
    body.add_child(shape)
