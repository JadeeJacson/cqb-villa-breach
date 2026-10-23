extends Node3D
## Producer M870 rigid-part adapter. Visuals only: never changes ammo or damage.
## One writer for moving parts; imported animations are kept but not auto-played.
signal eject_requested

const BASE := "res://assets/models/weapons/m870_user/"
const Catalog := preload("res://scripts/weapons/weapon_attachment_catalog.gd")
const REQUIRED := ["WPN_Grip_R", "WPN_Support_L", "WPN_Muzzle", "WPN_EjectionPort",
    "WPN_OpticSocket", "WPN_StockContact", "WPN_SightRear", "WPN_SightFront", "WPN_ShellLoadPort"]
const MOVING := ["M870_FRM_PumpForend", "M870_FRM_ForendRingFront", "M870_FRM_ForendRingRear"]
var contract: Dictionary = {}
var failure := ""
var source: Node3D
var body: Node3D
var optic: Node3D
var scope_mount: MeshInstance3D
var _parts: Array[Node3D] = []
var _rest: Array[Vector3] = []
var _trigger: Node3D
var _clock := 1.0e9
var _pending_eject := false

func build(asset_path: String = BASE) -> bool:
    if body != null:
        failure = "adapter already built"
        return false
    if not FileAccess.file_exists(asset_path.path_join("interface.json")):
        failure = "missing M870 interface"
        return false
    var parsed = JSON.parse_string(FileAccess.get_file_as_string(asset_path.path_join("interface.json")))
    if not parsed is Dictionary or parsed.get("interface_version", "") != "m870-user-v1":
        failure = "invalid M870 interface"
        return false
    contract = parsed
    for label in REQUIRED:
        var row: Dictionary = contract.get("anchors", {}).get(label, {})
        if row.get("parent", "") != "WPN_Body" or row.get("position", []).size() != 3:
            failure = "invalid required anchor " + label
            return false
    var path := asset_path.path_join(String(contract.get("source_scene", "")))
    if not ResourceLoader.exists(path):
        failure = "missing imported M870 scene"
        return false
    var packed = load(path)
    if not packed is PackedScene:
        failure = "M870 source is not a scene"
        return false
    body = Node3D.new()
    body.name = "WPN_Body"
    add_child(body)
    source = packed.instantiate() as Node3D
    source.name = "M870_Source"
    body.add_child(source)
    source.rotation.y = deg_to_rad(float(contract["source_rotation_y_degrees"]))
    for label in contract["anchors"]:
        var row: Dictionary = contract["anchors"][label]
        var anchor := Node3D.new()
        anchor.name = label
        var p: Array = row["position"]
        anchor.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
        body.add_child(anchor)
    var expected: Array = contract.get("mesh_parts", [])
    var actual: Array = []
    for mesh in source.find_children("*", "MeshInstance3D", true, false):
        actual.append(String(mesh.name))
    actual.sort()
    expected.sort()
    if expected.size() != 45 or actual != expected:
        failure = "M870 mesh-part inventory mismatch"
        return false
    for label in MOVING:
        var part := source.find_child(label, true, false) as Node3D
        if part == null:
            failure = "missing moving part " + label
            return false
        _parts.append(part)
        _rest.append(part.position)
    _trigger = source.find_child("M870_TRG_Trigger", true, false) as Node3D
    var cap := source.find_child("M870_BAR_MagazineCap", true, false) as Node3D
    if _trigger == null or cap == null:
        failure = "missing trigger or cap"
        return false
    # The supplied GLB exports cap_off/trigger_pull terminal poses as defaults.
    cap.position.x = 0.466
    cap.rotation = Vector3.ZERO
    _trigger.rotation = Vector3.ZERO
    for node in source.find_children("*", "AnimationPlayer", true, false):
        (node as AnimationPlayer).stop()
        (node as AnimationPlayer).active = false
    for node in source.find_children("M870_AMMO_*", "Node3D", true, false):
        (node as Node3D).visible = false
    return true

func anchor(label: String) -> Node3D:
    return find_child(label, true, false) as Node3D

func install_dot() -> bool:
    if optic != null:
        return true
    optic = Catalog.instantiate_optic("sq02_thinframe")
    if optic == null:
        failure = "missing shared sq02 optic"
        return false
    optic.name = "WPN_OpticAttachment"
    anchor("WPN_OpticSocket").add_child(optic)
    optic.transform = Transform3D.IDENTITY
    return optic.find_child("OPTIC_Aperture", true, false) != null

func add_legacy_scope_mount() -> void:
    var spec: Dictionary = contract["legacy_scope_mount"]
    var p: Array = spec["position"]
    var s: Array = spec["size"]
    scope_mount = MeshInstance3D.new()
    scope_mount.name = "WPN_LegacyScopeMount"
    var mesh := BoxMesh.new()
    mesh.size = Vector3(float(s[0]), float(s[1]), float(s[2]))
    scope_mount.mesh = mesh
    scope_mount.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.10, 0.11, 0.12)
    material.metallic = 0.7
    material.roughness = 0.45
    scope_mount.material_override = material
    body.add_child(scope_mount)


func begin_cycle(eject := true) -> void:
    _clock = 0.0
    _pending_eject = eject
    _sample()

func reset_motion() -> void:
    _clock = 1.0e9
    _pending_eject = false
    _sample()

func tick(delta: float) -> void:
    if _clock >= float(contract["motion"]["pump_duration_s"]):
        return
    var previous := _clock
    _clock += maxf(delta, 0.0)
    var at := float(contract["motion"]["eject_s"])
    # Nanosecond guard avoids a one-frame slip when decimal steps sum to 0.339999999999.
    if _pending_eject and previous < at and _clock + 1.0e-9 >= at:
        _pending_eject = false
        eject_requested.emit()
    _sample()

func _sample() -> void:
    var m: Dictionary = contract["motion"]
    var amount := 0.0
    var begin := float(m["pump_start_s"])
    var rear := float(m["pump_rear_s"])
    var end := float(m["pump_end_s"])
    if _clock >= begin and _clock < rear:
        amount = smoothstep(begin, rear, _clock)
    elif _clock >= rear and _clock < end:
        amount = 1.0 - smoothstep(rear, end, _clock)
    for i in _parts.size():
        _parts[i].position = _rest[i] - Vector3.RIGHT * float(m["pump_travel_m"]) * amount
    var trigger_amount := 0.0
    if _clock < 0.08:
        trigger_amount = smoothstep(0.0, 0.04, _clock)
    elif _clock < 0.16:
        trigger_amount = 1.0 - smoothstep(0.08, 0.16, _clock)
    _trigger.rotation.z = -float(m["trigger_radians"]) * trigger_amount

## External action-clock sampling: no event/time advancement in the visual adapter.
func sample_external_cycle(seconds: float) -> void:
    _clock=seconds
    _pending_eject=false
    _sample()

func pump_displacement() -> float:
    return _rest[0].x-_parts[0].position.x if not _parts.is_empty() else 0.0
