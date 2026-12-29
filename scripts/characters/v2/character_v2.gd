extends Node3D
## Isolated skinned-character study. No Enemy/Buddy/Hitboxes inheritance.
## AnimationPlayer is the only bone writer in this study, not a gameplay adapter.
signal study_loaded
signal study_failed(reason: String)
# Only the standalone original V2 character viewer opts into this social clip.
var enable_greeting_study := false
const Greeting := preload("res://scripts/characters/v2/greeting_study.gd")
const NeutralIdle := preload("res://scripts/characters/v2/neutral_idle_study.gd")
@export var asset_root := "res://assets/characters/v2/"
@export var initial_clip := "ready_idle"
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var meshes: Array[MeshInstance3D] = []
var manifest: Dictionary = {}
var current_clip := ""
var load_failure := ""
var weapon_meshes: Array[MeshInstance3D] = []
var cuff_meshes: Array[MeshInstance3D] = []

func _ready() -> void:
    manifest = JSON.parse_string(FileAccess.get_file_as_string(asset_root + "manifest.json"))
    if manifest.is_empty():
        _fail("Missing/invalid character manifest")
        return
    var primary: Node3D
    for entry: Dictionary in manifest["modules"]:
        if not bool(entry["primary"]):
            continue
        primary = _instantiate_module(entry)
        if primary == null:
            return
        skeleton = _find(primary, "Skeleton3D") as Skeleton3D
        animation_player = _find(primary, "AnimationPlayer") as AnimationPlayer
        if skeleton == null or animation_player == null:
            _fail("Primary glTF has no skeleton/animation player")
            return
        _collect_meshes(primary)
    if skeleton == null or skeleton.get_bone_count() != int(manifest["expected_bones"]):
        _fail("Skeleton does not match character contract")
        return
    for entry: Dictionary in manifest["modules"]:
        if bool(entry["primary"]):
            continue
        var module := _instantiate_module(entry)
        if module == null:
            return
        var duplicate := _find(module, "Skeleton3D") as Skeleton3D
        if duplicate == null or not _same_rig(duplicate):
            _fail("Incompatible skeleton in %s" % entry["path"])
            return
        var imported: Array[MeshInstance3D] = []
        _scan_meshes(module, imported)
        for mesh in imported:
            if not _same_bind_table(mesh):
                _fail("Incompatible inverse-bind table in %s" % entry["path"])
                return
            # Preserve imported global mesh transform; don't silently reset it.
            mesh.reparent(skeleton, true)
            mesh.skeleton = mesh.get_path_to(skeleton)
            meshes.append(mesh)
        module.free()
    for mesh in meshes:
        if String(mesh.name).begins_with("TrainingRifle"):
            weapon_meshes.append(mesh)
        elif String(mesh.name).begins_with("Cuffs"):
            cuff_meshes.append(mesh)
    CharacterMaterials.apply_study_meshes(meshes)
    for clip in manifest["clips"]:
        if not animation_player.has_animation(clip):
            _fail("Required clip is missing: " + clip)
            return
        animation_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
    if not animation_player.has_animation(initial_clip):
        _fail("Required initial clip is missing: " + initial_clip)
        return
    # Optional original V2 art-only library; derivative study rigs and all
    # original baked clips keep their existing contracts.
    if asset_root == "res://assets/characters/v2/":
        if NeutralIdle.install(skeleton, animation_player) and enable_greeting_study:
            Greeting.install(skeleton, animation_player)
    study_loaded.emit()
    play_study_clip(initial_clip, 0.0)

func _instantiate_module(entry: Dictionary) -> Node3D:
    var path: String = asset_root + String(entry["path"])
    if not ResourceLoader.exists(path):
        _fail("Required glTF module is missing: " + path)
        return null
    var packed := load(path) as PackedScene
    if packed == null:
        _fail("Cannot import glTF module: " + path)
        return null
    var instance := packed.instantiate() as Node3D
    add_child(instance)
    return instance

func _same_rig(other: Skeleton3D) -> bool:
    if other.get_bone_count() != skeleton.get_bone_count():
        return false
    if not other.global_transform.is_equal_approx(skeleton.global_transform):
        return false
    for i in skeleton.get_bone_count():
        if other.get_bone_name(i) != skeleton.get_bone_name(i):
            return false
        if other.get_bone_parent(i) != skeleton.get_bone_parent(i):
            return false
        if not other.get_bone_rest(i).is_equal_approx(skeleton.get_bone_rest(i)):
            return false
    return true

func _same_bind_table(mesh: MeshInstance3D) -> bool:
    if meshes.is_empty() or mesh.skin == null or meshes[0].skin == null:
        return false
    var reference: Skin = meshes[0].skin
    if mesh.skin.get_bind_count() != reference.get_bind_count():
        return false
    for i in reference.get_bind_count():
        if mesh.skin.get_bind_bone(i) != reference.get_bind_bone(i):
            return false
        if mesh.skin.get_bind_name(i) != reference.get_bind_name(i):
            return false
        if not mesh.skin.get_bind_pose(i).is_equal_approx(reference.get_bind_pose(i)):
            return false
    return true

func _find(node: Node, type_name: String) -> Node:
    if node.is_class(type_name):
        return node
    for child in node.get_children():
        var found := _find(child, type_name)
        if found != null:
            return found
    return null

func _scan_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
    if node is MeshInstance3D:
        output.append(node)
    for child in node.get_children():
        _scan_meshes(child, output)

func _collect_meshes(node: Node) -> void:
    _scan_meshes(node, meshes)

func _fail(reason: String) -> void:
    load_failure = reason
    push_error("CHARACTER_V2: " + reason)
    study_failed.emit(reason)

func play_study_clip(clip: String, blend_seconds := 0.12) -> bool:
    if not load_failure.is_empty() or animation_player == null or not animation_player.has_animation(clip):
        return false
    current_clip = clip
    var armed := not clip in ["kneel_hands_up", "cuffed_idle", "finger_articulation", str(NeutralIdle.CLIP), str(Greeting.CLIP)]
    for mesh in weapon_meshes:
        mesh.visible = armed
    for mesh in cuff_meshes:
        mesh.visible = clip == "cuffed_idle"
    animation_player.play(clip, blend_seconds)
    return true

func make_bone_attachment(bone_name: String) -> BoneAttachment3D:
    if skeleton == null or skeleton.find_bone(bone_name) < 0:
        return null
    var socket := BoneAttachment3D.new()
    socket.bone_name = bone_name
    skeleton.add_child(socket)
    return socket
