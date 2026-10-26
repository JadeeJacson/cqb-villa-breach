extends RefCounted
## Presentation-only camera state. Never stores a live Camera3D or actor reference.
const LEGACY_FOV := 75.0
const FREE_SPEED := 4.0
const FREE_FAST_MULT := 3.0
const FLY_SPEED_MIN := 1.0
const FLY_SPEED_MAX := 60.0
const FOLLOW_MIN_DISTANCE := 1.5
const FOLLOW_MAX_DISTANCE := 40.0
const FOLLOW_PITCH_LIMIT := 0.45 * PI
const ORBIT_SENSITIVITY := 0.005
const ZOOM_STEP := 0.85
const SPEED_STEP := 1.25
var free_mode := false
var follow_mode := false
var fly_speed := FREE_SPEED
var pose := Transform3D.IDENTITY
var fov := LEGACY_FOV
var recorded_pose := Transform3D.IDENTITY
var recorded_fov := LEGACY_FOV
var follow_distance := 4.5
var _angles := Vector3.ZERO
var _follow_yaw := 0.0
var _follow_pitch := 0.0
var _follow_anchor := Vector3.ZERO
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
    follow_mode = false
    if enabled:
        _angles = pose.basis.get_euler()
    else:
        pose = recorded_pose
        fov = recorded_fov
    last_error = ""

func start_follow(target: Vector3, distance := 4.5, pitch_degrees := 18.0) -> bool:
    # Third-person follow is a free-camera variant: it never replays the recorded lens.
    if not target.is_finite() or not is_finite(distance) or not is_finite(pitch_degrees):
        last_error = "invalid follow target"
        return false
    free_mode = true
    follow_mode = true
    follow_distance = clampf(distance, FOLLOW_MIN_DISTANCE, FOLLOW_MAX_DISTANCE)
    _follow_pitch = clampf(deg_to_rad(pitch_degrees), -FOLLOW_PITCH_LIMIT, FOLLOW_PITCH_LIMIT)
    var forward := -recorded_pose.basis.z
    forward.y = 0.0
    if forward.length_squared() < 0.01:
        forward = Vector3.FORWARD
    _follow_yaw = atan2(forward.x, forward.z) + PI
    _apply_follow(target)
    last_error = ""
    return true

func update_follow(target: Vector3) -> void:
    if not follow_mode or not target.is_finite():
        return
    _apply_follow(target)

func orbit(relative: Vector2) -> bool:
    if not follow_mode or not relative.is_finite():
        return false
    _follow_yaw = wrapf(_follow_yaw - relative.x * ORBIT_SENSITIVITY, -PI, PI)
    _follow_pitch = clampf(_follow_pitch - relative.y * ORBIT_SENSITIVITY, -FOLLOW_PITCH_LIMIT, FOLLOW_PITCH_LIMIT)
    _apply_follow(_follow_anchor)
    return true

func zoom(steps: int) -> bool:
    if not follow_mode or steps == 0:
        return false
    follow_distance = clampf(follow_distance * pow(ZOOM_STEP, steps), FOLLOW_MIN_DISTANCE, FOLLOW_MAX_DISTANCE)
    _apply_follow(_follow_anchor)
    return true

func adjust_fly_speed(steps: int) -> bool:
    if not free_mode or steps == 0:
        return false
    fly_speed = clampf(fly_speed * pow(SPEED_STEP, steps), FLY_SPEED_MIN, FLY_SPEED_MAX)
    return true

func turn(relative: Vector2) -> bool:
    if not free_mode or not relative.is_finite():
        return false
    follow_mode = false
    # Re-derive from the live pose so detaching follow never snaps the view.
    _angles = pose.basis.get_euler()
    _angles.y = wrapf(_angles.y - relative.x * 0.003, -PI, PI)
    _angles.x = clampf(_angles.x - relative.y * 0.003, -PI * 0.49, PI * 0.49)
    _angles.z = 0.0
    pose.basis = Basis.from_euler(_angles)
    return true

func move_local(direction: Vector3, delta: float, fast := false) -> bool:
    if not free_mode or not direction.is_finite() or not is_finite(delta) or delta < 0.0 or delta > 1.0:
        return false
    # WASD free-fly detaches third-person follow in place.
    follow_mode = false
    # Normalize diagonals. Bound local movement without changing the recorded world.
    var movement := direction.limit_length(1.0) * delta * (fly_speed * (FREE_FAST_MULT if fast else 1.0))
    pose.origin = (pose.origin + pose.basis * movement).clamp(Vector3.ONE * -2000000.0, Vector3.ONE * 2000000.0)
    return true

func _apply_follow(target: Vector3) -> void:
    _follow_anchor = target
    var offset := Vector3(cos(_follow_pitch) * sin(_follow_yaw), sin(_follow_pitch), cos(_follow_pitch) * cos(_follow_yaw)) * follow_distance
    pose = Transform3D(Basis.looking_at(-offset.normalized(), Vector3.UP), target + offset)
    fov = recorded_fov
