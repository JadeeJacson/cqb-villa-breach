extends RefCounted
## GPU dual-quaternion skinning for FPS shared sleeves（材质精修推广）。
## 移植自 shotgun/m870_sleeve_skin.gd（PR58 袖子同款机制，数学与数据布局逐字保留，
## AR 家族样板 fps_ar_sleeve_skin 同源），只换目标 shader 与 meta 名。
## 源网格/骨骼不变；绕开 Godot 线性混合蒙皮在前臂大扭转处的体积塌陷（candy-wrapper）。
const SHADER = preload("res://scripts/fps/arms/fps_arm_sleeve_surface.gdshader")
const LIMIT := 16
var mesh: MeshInstance3D
var skeleton: Skeleton3D
var source_skin: Skin
var source_arrays: Array
var bind_ids: Array[int] = []
var bone_ids: Array[int] = []
var material: ShaderMaterial
var report: Dictionary = {}
var source_box: AABB

func setup(mi: MeshInstance3D, sk: Skeleton3D) -> bool:
    if mi == null or mi.skin == null or not mi.material_override is ShaderMaterial: return false
    mesh = mi; skeleton = sk; source_skin = mi.skin
    source_box = mi.mesh.get_aabb()
    source_arrays = mi.mesh.surface_get_arrays(0).duplicate(true)
    var verts: PackedVector3Array = source_arrays[Mesh.ARRAY_VERTEX]
    var bones: PackedInt32Array = source_arrays[Mesh.ARRAY_BONES]
    var weights: PackedFloat32Array = source_arrays[Mesh.ARRAY_WEIGHTS]
    var per := bones.size() / verts.size()
    if per != 4: return false
    var indices := PackedFloat32Array(); indices.resize(bones.size())
    for i in bones.size():
        if weights[i] <= 0.0: continue
        var id := bind_ids.find(bones[i])
        if id < 0:
            id = bind_ids.size(); bind_ids.append(bones[i])
            var bone := sk.find_bone(source_skin.get_bind_name(bones[i]))
            if bone < 0: bone = source_skin.get_bind_bone(bones[i])
            if bone < 0: return false
            bone_ids.append(bone)
        if id >= LIMIT: return false
        indices[i] = float(id)
    var arrays := source_arrays.duplicate(true)
    arrays[Mesh.ARRAY_BONES] = null; arrays[Mesh.ARRAY_WEIGHTS] = null
    arrays[Mesh.ARRAY_CUSTOM0] = indices
    arrays[Mesh.ARRAY_CUSTOM1] = weights
    var derived := ArrayMesh.new()
    var flags: int = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
    derived.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
    derived.surface_set_material(0, mi.mesh.surface_get_material(0))
    material = mi.material_override.duplicate(); material.shader = SHADER
    mi.mesh = derived; mi.skin = null; mi.skeleton = NodePath(""); mi.material_override = material
    mi.set_meta("arm_dq_skin", true)
    report = {"vertices": verts.size(), "binds": bind_ids.size(), "topology_unchanged": arrays[Mesh.ARRAY_INDEX] == source_arrays[Mesh.ARRAY_INDEX], "uv_unchanged": arrays[Mesh.ARRAY_TEX_UV] == source_arrays[Mesh.ARRAY_TEX_UV], "source_arrays_preserved": true}
    update()
    return true

func transforms() -> Array[Transform3D]:
    var result: Array[Transform3D] = []
    var local := mesh.global_transform.affine_inverse() * skeleton.global_transform
    for i in bind_ids.size(): result.append(local * skeleton.get_bone_global_pose(bone_ids[i]) * source_skin.get_bind_pose(bind_ids[i]))
    return result

func update() -> void:
    var real := PackedVector4Array(); var dual := PackedVector4Array()
    real.resize(LIMIT); dual.resize(LIMIT)
    var xforms := transforms()
    var box: AABB
    for i in xforms.size():
        var q := xforms[i].basis.orthonormalized().get_rotation_quaternion()
        var t := xforms[i].origin
        var d := scale_q(Quaternion(t.x, t.y, t.z, 0.0) * q, 0.5)
        real[i] = Vector4(q.x, q.y, q.z, q.w); dual[i] = Vector4(d.x, d.y, d.z, d.w)
        # Conservative bound of all rigid influences. No cap, scale or rest edits.
        var at: AABB = xforms[i] * source_box
        box = at if i == 0 else box.merge(at)
    material.set_shader_parameter("real_q", real); material.set_shader_parameter("dual_q", dual)
    mesh.custom_aabb = box.grow(0.002)

static func scale_q(q: Quaternion, w: float) -> Quaternion: return Quaternion(q.x * w, q.y * w, q.z * w, q.w * w)
static func add_q(a: Quaternion, b: Quaternion) -> Quaternion: return Quaternion(a.x + b.x, a.y + b.y, a.z + b.z, a.w + b.w)
## CPU reference for numerical tests/audits; runtime vertices use the matching shader.
static func deform(point: Vector3, xforms: Array[Transform3D], weights: Array[float]) -> Vector3:
    var real := Quaternion(0, 0, 0, 0); var dual := Quaternion(0, 0, 0, 0)
    var reference := xforms[0].basis.orthonormalized().get_rotation_quaternion()
    for i in xforms.size():
        var q := xforms[i].basis.orthonormalized().get_rotation_quaternion()
        var t := xforms[i].origin
        var d := scale_q(Quaternion(t.x, t.y, t.z, 0) * q, 0.5)
        var w := weights[i] * (-1.0 if q.dot(reference) < 0.0 else 1.0)
        real = add_q(real, scale_q(q, w)); dual = add_q(dual, scale_q(d, w))
    var length := sqrt(real.dot(real))
    if length < 1e-8: return point
    real = scale_q(real, 1.0 / length); dual = scale_q(dual, 1.0 / length)
    dual = add_q(dual, scale_q(real, -real.dot(dual)))
    var translation := scale_q(dual * real.inverse(), 2.0)
    return real * point + Vector3(translation.x, translation.y, translation.z)
