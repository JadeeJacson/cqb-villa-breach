extends RefCounted
## Session-local visual prototype. No duplicate(), scripts, physics, AI or signals.
## Binary payloads are bounded before inflate, validated completely before mutation.
const MAX_RAW := 131072
const MAX_PAYLOAD := 8192
var source: Node3D
var puppet: Node3D
var nodes: Array[Node3D] = []
var copies: Array[Node3D] = []
var skeletons: Array[Skeleton3D] = []
var skeleton_copies: Array[Skeleton3D] = []
var bone_counts := PackedInt32Array()
var bone_versions := PackedInt64Array()
var playback_bone_versions := PackedInt64Array()
var float_count := 0
var last_error := ""

func build(actor: Node3D) -> void:
    dispose()
    source = actor
    puppet = _clone(actor, true)
    puppet.transform = Transform3D.IDENTITY
    float_count = nodes.size() * 13
    for j in skeletons.size():
        var sk := skeletons[j]
        bone_counts.append(sk.get_bone_count())
        bone_versions.append(sk.get_version())
        playback_bone_versions.append(skeleton_copies[j].get_version())
        float_count += sk.get_bone_count() * 10


func adopt(root: Node3D) -> void:
    # A validated disk prototype already is an inert graph. Preserve wire order.
    dispose()
    puppet = root
    _adopt_nodes(root)
    float_count = copies.size() * 13
    for sk in skeleton_copies:
        bone_counts.append(sk.get_bone_count())
        playback_bone_versions.append(sk.get_version())
        float_count += sk.get_bone_count() * 10

func _adopt_nodes(n: Node3D) -> void:
    nodes.append(n)
    copies.append(n)
    if n is Skeleton3D: skeleton_copies.append(n)
    for child in n.get_children():
        if child is Node3D: _adopt_nodes(child)

func _clone(n: Node, track: bool) -> Node3D:
    var out: Node3D
    if n is Skeleton3D:
        var sk := Skeleton3D.new()
        for i in n.get_bone_count():
            sk.add_bone(n.get_bone_name(i))
            sk.set_bone_parent(i, n.get_bone_parent(i))
            sk.set_bone_rest(i, n.get_bone_rest(i))
        out = sk
        if track:
            skeletons.append(n)
            skeleton_copies.append(sk)
    elif n is MeshInstance3D:
        var mesh := MeshInstance3D.new()
        mesh.mesh = n.mesh
        mesh.skin = n.skin
        mesh.skeleton = n.skeleton
        mesh.material_override = n.material_override
        mesh.material_overlay = n.material_overlay
        mesh.cast_shadow = n.cast_shadow
        mesh.layers = n.layers
        for i in n.get_surface_override_material_count():
            mesh.set_surface_override_material(i, n.get_surface_override_material(i))
        out = mesh
    elif n is BoneAttachment3D:
        var attachment := BoneAttachment3D.new()
        attachment.bone_name = n.bone_name
        out = attachment
    else:
        out = Node3D.new()
    out.name = n.name
    if n is Node3D:
        out.transform = n.transform
        out.visible = n.visible
        if track:
            nodes.append(n)
            copies.append(out)
    for child in n.get_children():
        # Keep only visual hierarchy. Cameras/lights/particles/audio and every
        # non-Node3D child are omitted; collision/nav nodes become inert wrappers.
        if child is Node3D and not (child is Camera3D or child is Light3D or child is AudioStreamPlayer3D or child is GPUParticles3D or child is CPUParticles3D):
            out.add_child(_clone(child, track))
    return out

func layout_matches(actor: Node3D) -> bool:
    var current: Array[Node3D] = []
    _layout_nodes(actor, current)
    if current.size() != nodes.size(): return false
    for i in current.size():
        if current[i] != nodes[i]: return false
    for j in skeletons.size():
        if not is_instance_valid(skeletons[j]) or skeletons[j].get_version() != bone_versions[j]: return false
    return true

func _layout_nodes(n: Node3D, into: Array[Node3D]) -> void:
    into.append(n)
    for child in n.get_children():
        if child is Node3D and not (child is Camera3D or child is Light3D or child is AudioStreamPlayer3D or child is GPUParticles3D or child is CPUParticles3D): _layout_nodes(child, into)

func capture() -> PackedByteArray:
    if float_count * 4 > MAX_RAW or not is_instance_valid(source):
        last_error = "visual layout/raw budget"
        return PackedByteArray()
    # Allocate one contiguous float buffer, not a temporary packed array per node/bone.
    # Keep Float32 rounding before fixed-point conversion for wire compatibility.
    var values := PackedFloat32Array()
    values.resize(float_count)
    var offset := 0
    for n in nodes:
        if not is_instance_valid(n):
            last_error = "visual topology changed"
            return PackedByteArray()
        var t := n.transform if n != source else Transform3D.IDENTITY
        values[offset] = t.basis.x.x
        values[offset+1] = t.basis.x.y
        values[offset+2] = t.basis.x.z
        values[offset+3] = t.basis.y.x
        values[offset+4] = t.basis.y.y
        values[offset+5] = t.basis.y.z
        values[offset+6] = t.basis.z.x
        values[offset+7] = t.basis.z.y
        values[offset+8] = t.basis.z.z
        values[offset+9] = t.origin.x
        values[offset+10] = t.origin.y
        values[offset+11] = t.origin.z
        values[offset+12] = 1.0 if n.visible else 0.0
        offset += 13
    for j in skeletons.size():
        var sk := skeletons[j]
        if not is_instance_valid(sk):
            last_error = "skeleton removed"
            return PackedByteArray()
        if sk.get_bone_count() != bone_counts[j] or sk.get_version() != bone_versions[j]:
            last_error = "skeleton topology changed"
            return PackedByteArray()
        for i in bone_counts[j]:
            var p := sk.get_bone_pose_position(i)
            var q := sk.get_bone_pose_rotation(i)
            var s := sk.get_bone_pose_scale(i)
            values[offset] = p.x
            values[offset+1] = p.y
            values[offset+2] = p.z
            values[offset+3] = q.x
            values[offset+4] = q.y
            values[offset+5] = q.z
            values[offset+6] = q.w
            values[offset+7] = s.x
            values[offset+8] = s.y
            values[offset+9] = s.z
            offset += 10
    # 1e-4 local-space precision (0.1 mm); fixed-point integers compress actual
    # 164-bone rigs without relaxing the existing 8 KiB/64 KiB format budgets.
    var quantized := PackedInt32Array()
    quantized.resize(float_count)
    for i in float_count:
        var value := values[i]
        if not is_finite(value) or absf(value) > 214748.0:
            last_error = "nonfinite/out-of-range visual pose"
            return PackedByteArray()
        quantized[i] = roundi(value * 10000.0)
    var raw := quantized.to_byte_array()
    var payload := PackedByteArray()
    payload.resize(4)
    payload.encode_u32(0, raw.size())
    payload.append_array(raw.compress(FileAccess.COMPRESSION_GZIP))
    if payload.size() > MAX_PAYLOAD:
        last_error = "visual actor payload exceeds 8192 bytes"
        return PackedByteArray()
    last_error = ""
    return payload

# A decoded payload must not mutate any earlier node before discovering a stale
# later copy. Validate playback independently of source: recorded visuals can
# remain usable after the live actor has been freed. get_version catches bone
# identity changes (including same-count clear/rebuild), NOT rest/parent edits.
func _playback_layout_valid() -> bool:
    if not is_instance_valid(puppet) or float_count <= 0:
        last_error = "playback prototype removed/disposed"
        return false
    for n in copies:
        if not is_instance_valid(n):
            last_error = "playback node removed"
            return false
    for j in skeleton_copies.size():
        var sk := skeleton_copies[j]
        if not is_instance_valid(sk) or sk.get_bone_count() != bone_counts[j] or sk.get_version() != playback_bone_versions[j]:
            last_error = "playback skeleton topology changed"
            return false
    return true

func apply(payload: PackedByteArray) -> bool:
    if not _playback_layout_valid():
        return false
    if payload.size() < 5 or payload.size() > MAX_PAYLOAD or payload.decode_u32(0) != float_count * 4 or float_count * 4 > MAX_RAW:
        return false
    var raw := payload.slice(4).decompress(float_count * 4, FileAccess.COMPRESSION_GZIP)
    if raw.size() != float_count * 4:
        return false
    var integers := raw.to_int32_array()
    var values := PackedFloat32Array()
    values.resize(float_count)
    for i in float_count:
        values[i] = float(integers[i]) / 10000.0
    for value in values:
        if not is_finite(value) or absf(value) > 2000000.0:
            return false
    # Validate all visibility bits and quaternion norms before touching any node.
    for j in nodes.size():
        if values[j * 13 + 12] != 0.0 and values[j * 13 + 12] != 1.0:
            return false
    var offset := nodes.size() * 13
    for sk in skeleton_copies:
        for i in sk.get_bone_count():
            var q := Quaternion(values[offset+3],values[offset+4],values[offset+5],values[offset+6])
            if absf(q.length_squared() - 1.0) > 0.01:
                return false
            offset += 10
    offset = 0
    for n in copies:
        n.transform = Transform3D(Basis(Vector3(values[offset],values[offset+1],values[offset+2]),Vector3(values[offset+3],values[offset+4],values[offset+5]),Vector3(values[offset+6],values[offset+7],values[offset+8])),Vector3(values[offset+9],values[offset+10],values[offset+11]))
        n.visible = values[offset+12] == 1.0
        offset += 13
    for sk in skeleton_copies:
        for i in sk.get_bone_count():
            sk.set_bone_pose_position(i, Vector3(values[offset],values[offset+1],values[offset+2]))
            sk.set_bone_pose_rotation(i, Quaternion(values[offset+3],values[offset+4],values[offset+5],values[offset+6]).normalized())
            sk.set_bone_pose_scale(i, Vector3(values[offset+7],values[offset+8],values[offset+9]))
            offset += 10
    return true

func dispose() -> void:
    if is_instance_valid(puppet):
        puppet.free()
    nodes.clear()
    copies.clear()
    skeletons.clear()
    skeleton_copies.clear()
    bone_counts.clear()
    bone_versions.clear()
    playback_bone_versions.clear()
    float_count = 0
    source = null
    puppet = null
