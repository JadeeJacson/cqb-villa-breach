extends Camera3D
## 死亡镜头 / 自由观战（P0+P1）：
##  - death：绕死亡点慢速环绕，视线钉在击杀者（没了就看尸体）；
##  - free：WASD 平移 + Q/E 升降 + 鼠标视角（与回放飞行同手感）。
## 由 match 持有与切换（camera_mode），重生即交还 player.cam。

var mode := "death"
var focus := Vector3.ZERO
var look_target := Vector3.ZERO
var follow_target: Node3D
var _orbit := 0.0
var _yaw := 0.0
var _pitch := -0.2
var _fly_speed := 7.0


func setup_death(pos: Vector3, target: Vector3) -> void:
    mode = "death"
    focus = pos
    look_target = target
    _orbit = 0.0
    far = 450.0


func setup_free(from: Transform3D) -> void:
    mode = "free"
    global_transform = from
    var euler := from.basis.get_euler()
    _yaw = euler.y
    _pitch = euler.x


func setup_follow(target: Node3D) -> void:
    mode = "follow"
    follow_target = target
    far = 450.0


func step(delta: float) -> void:
    if mode == "death":
        _orbit += delta * 0.35
        var eye := focus + Vector3(cos(_orbit) * 4.5, 2.2, sin(_orbit) * 4.5)
        global_position = eye
        look_at(look_target, Vector3.UP)
    elif mode == "follow" and is_instance_valid(follow_target):
        var forward := -follow_target.global_basis.z
        global_position = follow_target.global_position + Vector3.UP * 1.65 + forward * 0.28
        look_at(follow_target.global_position + Vector3.UP * 1.45 + forward * 8.0, Vector3.UP)
    # free 模式由 _unhandled_input 驱动，这里不做位移。


func _unhandled_input(event: InputEvent) -> void:
    if mode != "free":
        return
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _yaw -= event.relative.x * 0.0032
        _pitch = clampf(_pitch - event.relative.y * 0.0032, -1.5, 1.5)
        rotation = Vector3(_pitch, _yaw, 0.0)
    elif event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP:
            _fly_speed = clampf(_fly_speed * 1.25, 1.0, 40.0)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            _fly_speed = clampf(_fly_speed / 1.25, 1.0, 40.0)


func _physics_process(delta: float) -> void:
    if mode != "free":
        return
    var basis_ := global_transform.basis
    var motion := Vector3.ZERO
    if Input.is_key_pressed(KEY_W):
        motion -= basis_.z
    if Input.is_key_pressed(KEY_S):
        motion += basis_.z
    if Input.is_key_pressed(KEY_A):
        motion -= basis_.x
    if Input.is_key_pressed(KEY_D):
        motion += basis_.x
    if Input.is_key_pressed(KEY_E):
        motion += Vector3.UP
    if Input.is_key_pressed(KEY_Q):
        motion -= Vector3.UP
    if motion.length_squared() > 0.0001:
        global_position += motion.normalized() * _fly_speed * delta
