extends RefCounted
## Presentation-only camera state. Never stores a live Camera3D or actor reference.
const LEGACY_FOV := 75.0
var free_mode := false
var pose := Transform3D.IDENTITY
var fov := LEGACY_FOV
var recorded_pose := Transform3D.IDENTITY
var recorded_fov := LEGACY_FOV
var _angles := Vector3.ZERO
var last_error := ""

static func pack_fov(value: float) -> PackedByteArray:
    if not is_finite(value) or value < 1.0 or value > 179.0:
        return PackedByteArray()
    var bytes := PackedByteArray()
    bytes.resize(4)
    bytes.encode_float(0, value)
    return bytes

func observe(position: Vector3, rotation: Quaternion, payload: PackedByteArray) -> bool:
    # Empty payload is the original production camera contract, retained for old tapes.
    var value := LEGACY_FOV
    if not payload.is_empty():
        if payload.size() != 4:
            last_error = "camera FOV payload length"
            return false
        value = payload.decode_float(0)
    if not position.is_finite() or not rotation.is_finite() or rotation.length_squared() < 0.0001 or not is_finite(value) or value < 1.0 or value > 179.0:
        last_error = "invalid recorded camera"
        return false
    recorded_pose = Transform3D(Basis(rotation.normalized()), position)
    recorded_fov = value
    if not free_mode:
        pose = recorded_pose
        fov = recorded_fov
    last_error = ""
    return true

func set_free(enabled: bool) -> void:
    free_mode = enabled
    if enabled:
        _angles = pose.basis.get_euler()
    else:
        pose = recorded_pose
        fov = recorded_fov
    last_error = ""

func turn(relative: Vector2) -> bool:
    if not free_mode or not relative.is_finite():
        return false
    _angles.y = wrapf(_angles.y - relative.x * 0.003, -PI, PI)
    _angles.x = clampf(_angles.x - relative.y * 0.003, -PI * 0.49, PI * 0.49)
    _angles.z = 0.0
    pose.basis = Basis.from_euler(_angles)
    return true

func move_local(direction: Vector3, delta: float, fast := false) -> bool:
    if not free_mode or not direction.is_finite() or not is_finite(delta) or delta < 0.0 or delta > 1.0:
        return false
    # Normalize diagonals. Bound local movement without changing the recorded world.
    var movement := direction.limit_length(1.0) * delta * (12.0 if fast else 4.0)
    pose.origin = (pose.origin + pose.basis * movement).clamp(Vector3.ONE * -2000000.0, Vector3.ONE * 2000000.0)
    return true
