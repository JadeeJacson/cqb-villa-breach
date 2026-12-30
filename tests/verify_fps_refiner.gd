extends Node
## V4 手套/袖子运行时修形（scripts/fps/ak/fps_v4_refiner.gd）headless 回归：
## 关闭时不改动；开启时顶点数/索引/UV/切线/权重不变、无 NaN、位移有上界、法线不翻、重复 refine 不叠加、
## 不设 custom_aabb（否则会盖掉骨骼感知包围盒、导致第一人称视锥裁剪）。

const Refiner := preload("res://scripts/fps/ak/fps_v4_refiner.gd")
const ViewScript := "res://scripts/fps/ak/fps_ak_v4_view.gd"
const MAX_MOVE_MM := 12.0

var _checks := 0
var _failed := 0


func check(ok: bool, msg: String) -> void:
    _checks += 1
    if not ok:
        _failed += 1
        print("[FPS-REFINER] FAIL: ", msg)


func _ready() -> void:
    var base := await _build(false)
    var ref := await _build(true)
    if base.is_empty() or ref.is_empty():
        check(false, "V4 视图构建失败（资产缺失？）")
        return _finish()
    for nm in ["FPS_Gloves", "FPS_Sleeves"]:
        _compare(nm, base[nm], ref[nm])
    # 重复 refine 不叠加（META 守卫）
    var before: PackedVector3Array = ref["FPS_Gloves"]["verts"]
    var v2 = ref["view"]
    Refiner.enabled = true
    Refiner.refine(v2.arms, v2.skeleton)
    var again := _arrays(v2.arms, "FPS_Gloves")
    check(again["verts"] == before, "重复 refine 不应叠加形变")
    check(not ref["report"].is_empty() and ref["report"]["gloves"].has("max_move_mm"), "refine 返回报告")
    check(float(ref["report"]["gloves"].get("max_move_mm", 99)) <= MAX_MOVE_MM, "手套最大位移 ≤ %.0fmm" % MAX_MOVE_MM)
    check(float(ref["report"]["sleeves"].get("max_move_mm", 99)) <= MAX_MOVE_MM, "袖子最大位移 ≤ %.0fmm" % MAX_MOVE_MM)
    _finish()


func _finish() -> void:
    print("[FPS-REFINER] checks=%d failed=%d" % [_checks, _failed])
    get_tree().quit(1 if _failed > 0 else 0)


func _build(refine_on: bool) -> Dictionary:
    Refiner.enabled = refine_on
    var cam := Camera3D.new()
    add_child(cam)
    var v = load(ViewScript).new()
    v.automatic = false
    v.camera = cam
    add_child(v)
    await get_tree().process_frame
    if not v.failure.is_empty():
        return {}
    var out := {"view": v, "report": v.refine_report}
    for nm in ["FPS_Gloves", "FPS_Sleeves"]:
        out[nm] = _arrays(v.arms, nm)
    return out


func _arrays(arms: Node, nm: String) -> Dictionary:
    var mi := Refiner._find_named(arms, nm) as MeshInstance3D
    var mesh := mi.mesh as ArrayMesh
    var a := mesh.surface_get_arrays(0)
    return {"verts": a[Mesh.ARRAY_VERTEX], "normals": a[Mesh.ARRAY_NORMAL], "index": a[Mesh.ARRAY_INDEX],
        "uv": a[Mesh.ARRAY_TEX_UV], "tangent": a[Mesh.ARRAY_TANGENT], "bones": a[Mesh.ARRAY_BONES],
        "weights": a[Mesh.ARRAY_WEIGHTS], "color": a[Mesh.ARRAY_COLOR],
        "custom_aabb": mesh.custom_aabb, "material": mesh.surface_get_material(0) != null}


func _compare(nm: String, b: Dictionary, r: Dictionary) -> void:
    var bv: PackedVector3Array = b["verts"]
    var rv: PackedVector3Array = r["verts"]
    check(bv.size() == rv.size() and bv.size() > 0, "%s 顶点数不变" % nm)
    check(b["index"] == r["index"], "%s 索引不变" % nm)
    check(b["uv"] == r["uv"], "%s UV 不变" % nm)
    var bt: PackedFloat32Array = b["tangent"]
    var rt: PackedFloat32Array = r["tangent"]
    var tmax := 0.0
    for i in mini(bt.size(), rt.size()):
        tmax = maxf(tmax, absf(bt[i] - rt[i]))
    check(bt.size() == rt.size() and bt.size() > 0 and tmax < 0.02, "%s 切线保留（size %d/%d，最大差 %.4f，仅允许压缩量化误差）" % [nm, bt.size(), rt.size(), tmax])
    check(b["bones"] == r["bones"] and b["weights"] == r["weights"], "%s 蒙皮权重不变" % nm)
    check(b["color"] == r["color"], "%s 顶点色不变" % nm)
    check(r["material"], "%s 保留材质" % nm)
    check(r["custom_aabb"] == AABB(), "%s 不设 custom_aabb" % nm)
    var nan := 0
    var max_mm := 0.0
    var moved := 0
    for i in rv.size():
        if is_nan(rv[i].x) or is_nan(rv[i].y) or is_nan(rv[i].z):
            nan += 1
            continue
        var d := (rv[i] - bv[i]).length() * 1000.0
        max_mm = maxf(max_mm, d)
        if d > 0.001:
            moved += 1
    check(nan == 0, "%s 无 NaN" % nm)
    check(max_mm <= MAX_MOVE_MM, "%s 位移上界 %.2fmm ≤ %.0f" % [nm, max_mm, MAX_MOVE_MM])
    check(moved > rv.size() / 4, "%s 确有形变（moved=%d）" % [nm, moved])
    # 法线不翻：与基线法线（按位置焊接前的导入法线）平均点积为正且翻转极少
    var bn: PackedVector3Array = b["normals"]
    var rn: PackedVector3Array = r["normals"]
    var dot_sum := 0.0
    var flipped := 0
    for i in rn.size():
        var d := bn[i].dot(rn[i])
        dot_sum += d
        if d < 0.0:
            flipped += 1
    check(dot_sum / rn.size() > 0.9, "%s 法线平均点积 %.3f > 0.9" % [nm, dot_sum / rn.size()])
    check(flipped <= rn.size() / 200, "%s 法线翻转 %d" % [nm, flipped])
    print("[FPS-REFINER] %s moved=%d max=%.2fmm normal_dot=%.3f flipped=%d" % [nm, moved, max_mm, dot_sum / rn.size(), flipped])
