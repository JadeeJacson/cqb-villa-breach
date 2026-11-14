class_name NpcWeaponVisual
extends RefCounted

## NPC 按枪持枪视觉：把正式武器资产烘成一份共享网格，一把枪全场只烘一次，
## 每个 NPC 只挂一个 MeshInstance3D —— 不给每个 NPC 挂整套第一人称装配
## （ak 光 core 就 25 个网格节点，逐 NPC 实例化是白烧的节点与绘制）。
##
## 来源与契约（单一来源，不抄数字）：
## - ak / br01 / vk9：走 labs 装配器 RealisticWeaponAsset.instantiate_checked
##   （vk9 的正式家族是 smg），锚点读装配体里的 WPN_Grip_R / WPN_Muzzle 节点；
## - m870：装配器家族表里没有它，读 m870_user/interface.json 契约
##   （与 m870_model.gd 适配器同一份），GLB 按 source_rotation_y_degrees 摆正。
##
## 对位口径：模型不旋转、不缩放，WPN_Grip_R 平移到 HumanoidRig.GRIP_LOCAL
## （装配运行时轴与挂点轴同为 +X 右 / -Z 前 / +Y 上），右手位置由挂点反解
## 保证、不用动；左手目标 FORE_LOCAL 已按这批枪的 WPN_Support_L 锚点族
## 校准（见 humanoid_rig.gd）。枪口 z 由真锚点派生，调用方据此摆 _muzzle。
##
## 资产缺失或装配校验失败时 held_instance 返回 null，调用方回落旧方块枪，
## 行为与本模块引入前逐字一致（并给一条 warning，不静默）。

const RealisticWeaponAsset := preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")

const M870_DIR := "res://assets/models/weapons/m870_user/"
## gun_id -> realism_v1 家族（m870 不在装配器家族表内，单独走契约 GLB）。
const FAMILY := {"ak": "ak", "br01": "br01", "vk9": "smg"}

static var _cache := {}    # gun_id -> {"mesh","offset","muzzle_z"}；失败为空 Dictionary
static var _warned := {}


## 该 id 有没有手持视觉（查询用，不改装配行为）：m870 契约 GLB 或家族表内。
static func supported(gun_id: String) -> bool:
    return gun_id == "m870" or FAMILY.has(gun_id)


## 挂进 WeaponMount 的视觉节点（局部变换已含握把对位偏移）；失败返回 null。
static func held_instance(gun_id: String) -> MeshInstance3D:
    var baked := _bake(gun_id)
    if baked.is_empty():
        return null
    var mi := MeshInstance3D.new()
    mi.name = "NpcGun_" + gun_id
    mi.mesh = baked["mesh"]
    mi.position = baked["offset"]
    return mi


## 真枪管口在挂点空间里的 z（供 _muzzle 摆位）；无烘焙结果时返回 0。
static func muzzle_z(gun_id: String) -> float:
    var baked := _bake(gun_id)
    if baked.is_empty():
        return 0.0
    return float(baked["muzzle_z"])


static func _bake(gun_id: String) -> Dictionary:
    if _cache.has(gun_id):
        return _cache[gun_id]
    var result := {}
    var root: Node3D = null
    var grip := Vector3.ZERO
    var muzzle := Vector3.ZERO
    if gun_id == "m870":
        var built := _build_m870()
        root = built.get("root")
        grip = built.get("grip", Vector3.ZERO)
        muzzle = built.get("muzzle", Vector3.ZERO)
    elif FAMILY.has(gun_id):
        var res := RealisticWeaponAsset.instantiate_checked(FAMILY[gun_id])
        var assembled: Node3D = res.get("root")
        if assembled != null:
            var grip_node := RealisticWeaponAsset.find_named(assembled, "WPN_Grip_R")
            var muzzle_node := RealisticWeaponAsset.find_named(assembled, "WPN_Muzzle")
            if grip_node != null and muzzle_node != null:
                root = assembled
                grip = _xform_up(grip_node, assembled).origin
                muzzle = _xform_up(muzzle_node, assembled).origin
            else:
                assembled.free()
    if root != null:
        var mesh := _bake_mesh(root)
        root.free()
        if mesh != null:
            result = {
                "mesh": mesh,
                "offset": HumanoidRig.GRIP_LOCAL - grip,
                "muzzle_z": HumanoidRig.GRIP_LOCAL.z + (muzzle.z - grip.z),
            }
    if result.is_empty() and not _warned.has(gun_id):
        _warned[gun_id] = true
        push_warning("NpcWeaponVisual: '%s' 无烘焙视觉，NPC 回落方块枪" % gun_id)
    _cache[gun_id] = result
    return result


## m870：契约 JSON + GLB 直装（锚点在 WPN_Body 空间，源场景按契约旋转）。
static func _build_m870() -> Dictionary:
    var contract_path := M870_DIR.path_join("interface.json")
    if not FileAccess.file_exists(contract_path):
        return {}
    var data = JSON.parse_string(FileAccess.get_file_as_string(contract_path))
    if not data is Dictionary or data.get("interface_version", "") != "m870-user-v1":
        return {}
    var scene_path := M870_DIR.path_join(String(data.get("source_scene", "")))
    if not ResourceLoader.exists(scene_path):
        return {}
    var packed = load(scene_path)
    if not packed is PackedScene:
        return {}
    var root := Node3D.new()
    var src := packed.instantiate() as Node3D
    if src == null:
        root.free()
        return {}
    src.rotation.y = deg_to_rad(float(data.get("source_rotation_y_degrees", 0.0)))
    root.add_child(src)
    var anchors: Dictionary = data.get("anchors", {})
    return {
        "root": root,
        "grip": _anchor_pos(anchors, "WPN_Grip_R"),
        "muzzle": _anchor_pos(anchors, "WPN_Muzzle"),
    }


static func _anchor_pos(anchors: Dictionary, label: String) -> Vector3:
    var p: Array = (anchors.get(label, {}) as Dictionary).get("position", [])
    if p.size() != 3:
        return Vector3.ZERO
    return Vector3(float(p[0]), float(p[1]), float(p[2]))


## 节点在装配根空间里的变换（逐级合成局部变换，不依赖进树）。
static func _xform_up(node: Node, root: Node) -> Transform3D:
    var xf := Transform3D.IDENTITY
    var n: Node = node
    while n != null and n != root:
        if n is Node3D:
            xf = (n as Node3D).transform * xf
        n = n.get_parent()
    return xf


## 把装配体里全部可见网格按材质合并成一份 ArrayMesh（顶点变换进装配根空间）。
## 隐藏节点（如未选中的瞄具变体）整棵跳过——烘进去会几把瞄具叠在一起。
static func _bake_mesh(root: Node3D) -> ArrayMesh:
    var instances: Array = []
    _collect_meshes(root, root, false, instances)
    if instances.is_empty():
        return null
    var groups := {}   # Material -> {verts, normals, uvs, tangents, index, uv_ok}
    var fallback_mat: Material = null
    for mi in instances:
        var xf := _xform_up(mi, root)
        var src_mesh: Mesh = mi.mesh
        for s in src_mesh.get_surface_count():
            var mat: Material = mi.get_surface_override_material(s)
            if mat == null:
                mat = src_mesh.surface_get_material(s)
            if mat == null:
                if fallback_mat == null:
                    var fm := StandardMaterial3D.new()
                    fm.albedo_color = Color(0.15, 0.15, 0.17)
                    fm.roughness = 0.6
                    fallback_mat = fm
                mat = fallback_mat
            if not groups.has(mat):
                groups[mat] = {
                    "verts": PackedVector3Array(), "normals": PackedVector3Array(),
                    "uvs": PackedVector2Array(), "tangents": PackedFloat32Array(),
                    "index": PackedInt32Array(), "uv_ok": true, "tan_ok": true,
                }
            var g: Dictionary = groups[mat]
            var arrays := src_mesh.surface_get_arrays(s)
            # 缺失的属性槽是 null（无 UV/切线/索引的表面很常见）：强类型直赋会
            # 在运行时崩掉整把枪的烘焙——逐槽做类型判读，缺什么就按「没有」处理。
            var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] if arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array else PackedVector3Array()
            var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()
            var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array else PackedVector2Array()
            var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array else PackedFloat32Array()
            var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
            # 分组数组必须经局部变量追加：`(g["verts"] as Packed…).append()` 这种
            #  cast 表达式追加不写回 Dictionary（实测 size 恒 0，整把枪烘成空）。
            var gv: PackedVector3Array = g["verts"]
            var gn: PackedVector3Array = g["normals"]
            var gu: PackedVector2Array = g["uvs"]
            var gt: PackedFloat32Array = g["tangents"]
            var gi: PackedInt32Array = g["index"]
            var base: int = gv.size()
            var basis := xf.basis
            for i in verts.size():
                gv.append(xf * verts[i])
                if normals.size() == verts.size():
                    gn.append((basis * normals[i]).normalized())
            if uvs.size() == verts.size():
                gu.append_array(uvs)
            else:
                g["uv_ok"] = false
            if tangents.size() == verts.size() * 4:
                for i in verts.size():
                    var t := basis * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
                    gt.append(t.x)
                    gt.append(t.y)
                    gt.append(t.z)
                    gt.append(tangents[i * 4 + 3])
            else:
                g["tan_ok"] = false
            if index.size() > 0:
                for idx in index:
                    gi.append(base + idx)
            else:
                for i in verts.size():
                    gi.append(base + i)
            g["verts"] = gv
            g["normals"] = gn
            g["uvs"] = gu
            g["tangents"] = gt
            g["index"] = gi
    var out := ArrayMesh.new()
    for mat in groups:
        var g: Dictionary = groups[mat]
        if (g["verts"] as PackedVector3Array).is_empty():
            continue
        var arr := []
        arr.resize(Mesh.ARRAY_MAX)
        arr[Mesh.ARRAY_VERTEX] = g["verts"]
        if (g["normals"] as PackedVector3Array).size() == (g["verts"] as PackedVector3Array).size():
            arr[Mesh.ARRAY_NORMAL] = g["normals"]
        if g["uv_ok"]:
            arr[Mesh.ARRAY_TEX_UV] = g["uvs"]
        if g["tan_ok"]:
            arr[Mesh.ARRAY_TANGENT] = g["tangents"]
        arr[Mesh.ARRAY_INDEX] = g["index"]
        out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
        out.surface_set_material(out.get_surface_count() - 1, mat)
    return out if out.get_surface_count() > 0 else null


static func _collect_meshes(node: Node, root: Node, hidden: bool, out: Array) -> void:
    var now_hidden := hidden
    if node is Node3D and not (node as Node3D).visible:
        now_hidden = true
    if node is MeshInstance3D and not now_hidden:
        var mi := node as MeshInstance3D
        if mi.mesh != null:
            out.append(mi)
    for child in node.get_children():
        _collect_meshes(child, root, now_hidden, out)
