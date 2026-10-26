extends Node3D
## 血迹只读物理世界，绝不参与伤害、遮挡、导航或全局随机数。
## V1使用逐格支撑验证的表面网格贴花，避免投射贴花染人/穿薄门。
const Textures = preload("res://assets/vfx/blood/blood_textures.gd")
const BLOOD_SHADER = preload("res://assets/vfx/blood/blood_surface.gdshader")
const WORLD_MASK := 1 | 4
const SPLAT_MAX := 96
const POOL_MAX := 24
const SPRAY_MAX := 8
const SPLASH_DISTANCE := 2.0
const POOL_DROP := 0.65
# 贴花悬高必须盖过二层楼板 +3mm 的防闪烁视觉抬升（villa_upper_builder）：
# 贴花锚在碰撞体上，抬升后的视觉楼板顶面 = 碰撞顶面 + 3mm，若贴花悬高 ≤3mm
# 两者共面、深度打平，走动时逐像素翻转闪烁（2026-10-25 实机帧差证实）。
const OFFSET := 0.008
# 制作人确认：墙血/血泊线性尺寸2倍（面积约4倍）；瞬时血滴维持克制。
const SIZE_SCALE := 2.0
# 世界空间采样密度不因放大而变稀，保留原门边/台阶支撑精度。
const SPLAT_CELLS := 8
const POOL_CELLS := 12

var quality := 2  # 0关闭 / 1少量 / 2标准
var queries := 0
var accepted_hits := 0
var _rng := RandomNumberGenerator.new()
var _splats: Array[MeshInstance3D] = []
var _pools: Array[MeshInstance3D] = []
var _sprays: Array[MeshInstance3D] = []
var _animations: Array[Dictionary] = []
var _recent: Dictionary = {}
var _last_prune := 0

func _ready() -> void:
    _rng.seed = 2026101501
    set_process(false)

func set_quality(value: int) -> void:
    quality = clampi(value, 0, 2)
    if quality == 0:
        clear()
    else:
        _trim(_splats, 32 if quality == 1 else SPLAT_MAX)
        _trim(_pools, 12 if quality == 1 else POOL_MAX)

func clear() -> void:
    for list in [_splats, _pools, _sprays]:
        for mark in list:
            if is_instance_valid(mark):
                mark.visible = false
                mark.queue_free()
        list.clear()
    _animations.clear()
    _recent.clear()
    set_process(false)

func _exit_tree() -> void:
    # 贴花跟随碰撞体而非本管理器，所以显式释放；重开没有静态池引用。
    clear()

func counts() -> Dictionary:
    _prune(_splats)
    _prune(_pools)
    _prune(_sprays)
    return {"splats": _splats.size(), "pools": _pools.size(), "sprays": _sprays.size()}

func _prune(list: Array) -> void:
    for i in range(list.size() - 1, -1, -1):
        if not is_instance_valid(list[i]) or list[i].is_queued_for_deletion():
            list.remove_at(i)

func _trim(list: Array, limit: int) -> void:
    _prune(list)
    while list.size() > limit:
        var oldest: Node3D = list.pop_front()
        oldest.visible = false
        oldest.queue_free()

func _ray(a: Vector3, b: Vector3) -> Dictionary:
    queries += 1
    var q := PhysicsRayQueryParameters3D.create(a, b, WORLD_MASK)
    return get_world_3d().direct_space_state.intersect_ray(q)

func hit_person(pos: Vector3, direction: Vector3, target_id: int = 0, shot_id: int = -1) -> bool:
    if quality == 0 or not pos.is_finite() or not direction.is_finite() or direction.length_squared() < 0.000001:
        return false
    # 同一发霰弹每目标只演一次；不修改逐弹丸伤害。-1为不合并的直接工具调用。
    if shot_id >= 0:
        var key := "%d:%d" % [target_id, shot_id]
        if _recent.has(key):
            return false
        var now := Time.get_ticks_msec()
        if now - _last_prune > 1000:
            for old in _recent.keys():
                if now - int(_recent[old]) > 2000:
                    _recent.erase(old)
            _last_prune = now
        _recent[key] = now
    accepted_hits += 1
    var dir := direction.normalized()
    _spray(pos, dir)
    # 首个遮挡即终止；不重用弹药穿透规则，也不穿越不接受血迹的表面。
    var hit := _ray(pos + dir * 0.01, pos + dir * SPLASH_DISTANCE)
    if not hit.is_empty():
        var distance := pos.distance_to(hit.position)
        var diameter := lerpf(0.26, 0.48, clampf(distance / SPLASH_DISTANCE, 0.0, 1.0)) * SIZE_SCALE
        if quality == 1:
            diameter *= 0.7
        var mark := _stamp(hit, diameter, false)
        if mark != null:
            _splats.append(mark)
            _trim(_splats, 32 if quality == 1 else SPLAT_MAX)
    return true

func death_pool(origin: Vector3) -> MeshInstance3D:
    if quality == 0 or not origin.is_finite():
        return null
    # 倒地后的躯干/伤口离支撑面很近，短探针不向下找别的楼层。
    var hit := _ray(origin + Vector3.UP * 0.12, origin + Vector3.DOWN * POOL_DROP)
    if hit.is_empty() or (hit.normal as Vector3).dot(Vector3.UP) < 0.65:
        return null
    var diameter := _rng.randf_range(0.7, 1.05) * SIZE_SCALE * (0.7 if quality == 1 else 1.0)
    var mark := _stamp(hit, diameter, true)
    if mark != null:
        _pools.append(mark)
        _trim(_pools, 12 if quality == 1 else POOL_MAX)
    return mark

func _basis(normal: Vector3) -> Basis:
    var n := normal.normalized()
    var reference := Vector3.UP if absf(n.y) < 0.95 else Vector3.FORWARD
    var x := reference.cross(n).normalized()
    # 独立随机旋转，不消耗游戏randf()。
    x = x.rotated(n, _rng.randf_range(-PI, PI))
    return Basis(x, n, x.cross(n)).orthonormalized()

func _supported(p: Vector3, normal: Vector3, owner_node: Object) -> Dictionary:
    var sample := _ray(p + normal * 0.035, p - normal * 0.035)
    if sample.is_empty() or sample.collider != owner_node:
        return {}
    if (sample.normal as Vector3).dot(normal) < 0.97:
        return {}
    if absf(((sample.position as Vector3) - p).dot(normal)) > 0.025:
        return {}
    return sample

func _stamp(hit: Dictionary, diameter: float, pool: bool) -> MeshInstance3D:
    var owner_node := hit.get("collider") as Node3D
    if not is_instance_valid(owner_node) or bool(owner_node.get_meta("blood_disabled", false)):
        return null
    var center: Vector3 = hit.position
    var n: Vector3 = hit.normal
    var basis := _basis(n)
    var inverse := basis.transposed()
    var offset := OFFSET
    if absf(n.dot(owner_node.global_basis.z.normalized())) > 0.9:
        offset += float(owner_node.get_meta("blood_surface_offset", 0.0))
    var cells := POOL_CELLS if pool else SPLAT_CELLS
    var samples: Array[Dictionary] = []
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()
    for z in range(cells + 1):
        for x in range(cells + 1):
            var uv := Vector2(float(x) / cells, float(z) / cells)
            var local := Vector3((uv.x - 0.5) * diameter, 0, (uv.y - 0.5) * diameter)
            var sample := _supported(center + basis * local, n, owner_node)
            samples.append(sample)
            vertices.append(inverse * ((sample.position as Vector3) - center) + Vector3.UP * offset if not sample.is_empty() else local)
            normals.append(Vector3.UP)
            uvs.append(uv)
    var stride := cells + 1
    for z in range(cells):
        for x in range(cells):
            var a := z * stride + x
            for tri in [[a, a + 1, a + stride], [a + 1, a + stride + 1, a + stride]]:
                if samples[tri[0]].is_empty() or samples[tri[1]].is_empty() or samples[tri[2]].is_empty():
                    continue
                var mid := (vertices[tri[0]] + vertices[tri[1]] + vertices[tri[2]]) / 3.0 - Vector3.UP * offset
                if _supported(center + basis * mid, n, owner_node).is_empty():
                    continue
                indices.append_array(PackedInt32Array(tri))
    if indices.is_empty():
        return null
    # 拒绝的三角形会留下锯齿边：只羽化保留网格的边界，不外扩支撑或补跨面三角形。
    # 不相连的全边界细三角形自然淡出，内部仍不透明；shader把过渡压在窄带内。
    var edges: Dictionary = {}
    for i in range(0, indices.size(), 3):
        for pair in [[indices[i], indices[i + 1]], [indices[i + 1], indices[i + 2]], [indices[i + 2], indices[i]]]:
            var key := Vector2i(mini(pair[0], pair[1]), maxi(pair[0], pair[1]))
            edges[key] = int(edges.get(key, 0)) + 1
    var colors := PackedColorArray()
    colors.resize(vertices.size())
    colors.fill(Color.WHITE)
    for key in edges:
        if int(edges[key]) == 1:
            colors[key.x] = Color(1, 1, 1, 0)
            colors[key.y] = Color(1, 1, 1, 0)
    # 极窄支撑可能整片都只有边界顶点；给已接受三角形加内部中心点，不能整片羽化消失。
    # 中心就是上面已经通过支撑检测的中点；只细分原三角形，不跨出原接受范围。
    var has_interior := false
    for index in indices:
        has_interior = has_interior or colors[index].a > 0.99
    if not has_interior:
        var original_indices := indices.duplicate()
        indices.clear()
        for i in range(0, original_indices.size(), 3):
            var a := original_indices[i]
            var b := original_indices[i + 1]
            var c := original_indices[i + 2]
            var mid_index := vertices.size()
            vertices.append((vertices[a] + vertices[b] + vertices[c]) / 3.0)
            normals.append(Vector3.UP)
            uvs.append((uvs[a] + uvs[b] + uvs[c]) / 3.0)
            colors.append(Color.WHITE)
            indices.append_array(PackedInt32Array([a, b, mid_index, b, c, mid_index, c, a, mid_index]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var mark := MeshInstance3D.new()
    mark.name = "BloodPool" if pool else "BloodSpatter"
    mark.mesh = mesh
    mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var material := ShaderMaterial.new()
    material.shader = BLOOD_SHADER
    material.set_shader_parameter("blood_tex", Textures.get_texture((2 if pool else 0) + _rng.randi_range(0, 1)))
    material.set_shader_parameter("growth", 0.22 if pool else 1.0)
    material.set_shader_parameter("opacity", 0.94 if pool else 0.9)
    mark.material_override = material
    # child of receiver: 门/平台随动，且不具物理碰撞。
    owner_node.add_child(mark)
    mark.global_transform = Transform3D(basis, center)
    mark.add_to_group("blood_pool" if pool else "blood_spatter")
    _animations.append({"node": mark, "time": 0.0, "pool": pool})
    set_process(true)
    return mark

func _spray(pos: Vector3, dir: Vector3) -> void:
    # GPUParticles3D构造器在4.7.2会消耗全局RNG，即使随后设置fixed_seed。
    # 一次喷血一个小网格、数个相机朝向四边形；速度/大小只来自本模块RNG。
    var camera := get_viewport().get_camera_3d()
    var right := camera.global_basis.x if camera != null else Vector3.RIGHT
    var up := camera.global_basis.y if camera != null else Vector3.UP
    var vertices := PackedVector3Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var normals := PackedVector3Array()
    var indices := PackedInt32Array()
    for i in range(4 if quality == 1 else 7):
        var travel := -dir * 0.65 if i < 2 else dir
        var velocity := (travel + Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.25, 0.35), _rng.randf_range(-0.35, 0.35))).normalized() * _rng.randf_range(0.8, 2.2)
        var size := _rng.randf_range(0.018, 0.042)
        var a := vertices.size()
        for uv in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]:
            vertices.append((right * (uv.x - 0.5) + up * (0.5 - uv.y)) * size)
            uvs.append(uv)
            normals.append(right.cross(up))
            colors.append(Color((velocity.x + 2.5) / 5.0, (velocity.y + 2.5) / 5.0, (velocity.z + 2.5) / 5.0, 1.0))
        indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 2, a + 3, a + 1]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var spray := MeshInstance3D.new()
    spray.mesh = mesh
    spray.extra_cull_margin = 0.6
    spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var material := ShaderMaterial.new()
    material.shader = BLOOD_SHADER
    material.set_shader_parameter("blood_tex", Textures.get_texture(1))
    material.set_shader_parameter("airborne", true)
    material.set_shader_parameter("growth", 1.0)
    spray.material_override = material
    add_child(spray)
    spray.global_position = pos
    _sprays.append(spray)
    _trim(_sprays, SPRAY_MAX)
    _animations.append({"node": spray, "time": 0.0, "pool": false, "spray": true})
    set_process(true)

func _process(delta: float) -> void:
    for i in range(_animations.size() - 1, -1, -1):
        var item: Dictionary = _animations[i]
        if not is_instance_valid(item.node):
            _animations.remove_at(i)
            continue
        var mark := item.node as MeshInstance3D
        if mark.is_queued_for_deletion():
            _animations.remove_at(i)
            continue
        item.time = float(item.time) + delta
        var material := mark.material_override as ShaderMaterial
        if bool(item.get("spray", false)):
            material.set_shader_parameter("age", item.time)
            if item.time >= 0.22:
                mark.visible = false
                mark.queue_free()
                _animations.remove_at(i)
            continue
        if bool(item.pool):
            material.set_shader_parameter("growth", lerpf(0.22, 1.0, smoothstep(0.0, 8.0, item.time)))
        material.set_shader_parameter("dry", smoothstep(5.0, 30.0, item.time))
        if item.time >= 30.0:
            _animations.remove_at(i)
    if _animations.is_empty():
        set_process(false)
