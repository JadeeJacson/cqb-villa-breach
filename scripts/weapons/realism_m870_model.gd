extends "res://scripts/weapons/m870_model.gd"

const Realism = preload("res://scripts/weapons/labs/realistic_shotgun_asset.gd")
const REALISM_BASE := "res://assets/models/weapons/realism_v1/shotgun/"
var hip_extra := Vector3(0.0, -0.02, -0.14)
var ads_extra := Vector3(0.0, 0.0, -0.14)

func build(_asset_path: String = "") -> bool:
    if body != null:
        failure = "adapter already built"
        return false
    var result := Realism.instantiate_checked(REALISM_BASE, {"optic": "none"})
    if result.root == null:
        failure = str(result.failures)
        return false
    contract = (result.contract as Dictionary).duplicate(true)
    contract["motion"] = {
        "pump_duration_s": 0.42,
        "eject_s": 0.20,
        "pump_start_s": 0.08,
        "pump_rear_s": 0.18,
        "pump_end_s": 0.42,
        "pump_travel_m": 0.105,
        "trigger_radians": 0.10,
    }
    contract["legacy_scope_mount"] = {"position": [0.0, 0.105, -0.025], "size": [0.03, 0.02, 0.08]}
    body = result.root as Node3D
    source = body
    add_child(body)
    for label in ["WPN_Pump", "WPN_Bolt"]:
        var part := Realism.SharedAsset.find_named(source, label) as Node3D
        if part == null:
            failure = "missing moving part " + label
            return false
        _parts.append(part)
        _rest.append(part.position)
    _trigger = Realism.SharedAsset.find_named(source, "WPN_Trigger") as Node3D
    if _trigger == null:
        _trigger = Node3D.new()
        body.add_child(_trigger)
    return true

func _sample() -> void:
    var motion: Dictionary = contract["motion"]
    var amount := 0.0
    var begin := float(motion["pump_start_s"])
    var rear := float(motion["pump_rear_s"])
    var end := float(motion["pump_end_s"])
    if _clock >= begin and _clock < rear:
        amount = smoothstep(begin, rear, _clock)
    elif _clock >= rear and _clock < end:
        amount = 1.0 - smoothstep(rear, end, _clock)
    for i in _parts.size():
        _parts[i].position = _rest[i] + Vector3.FORWARD * float(motion["pump_travel_m"]) * amount
    var trigger_amount := 0.0
    if _clock < 0.08:
        trigger_amount = smoothstep(0.0, 0.04, _clock)
    elif _clock < 0.16:
        trigger_amount = 1.0 - smoothstep(0.08, 0.16, _clock)
    _trigger.rotation.z = -float(motion["trigger_radians"]) * trigger_amount

func pump_displacement() -> float:
    return _parts[0].position.z - _rest[0].z if not _parts.is_empty() else 0.0
