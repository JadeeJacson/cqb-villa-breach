class_name PropOpenable
extends AnimatableBody3D
## 抽屉（滑动）/ 柜门（绕铰链转动）。状态驱动，不用 RigidBody / Joint / Tween：
## 只在移动时开启 _physics_process，静止时零开销。里面的可拾取物是它的子节点，会跟着一起动。

signal opened(part: PropOpenable)
signal closed(part: PropOpenable)
signal first_opened(part: PropOpenable)  # 第一次拉开：游戏层可据此触发"翻找"事件 / 声音
signal denied(part: PropOpenable, actor: Node)  # 锁着

enum Mode { SLIDE, HINGE }
@export var mode: Mode = Mode.SLIDE
@export var slide := Vector3(0, 0, 0.3)   # SLIDE：本地位移（米）
@export var open_degrees := 100.0         # HINGE：绕本地 Y 轴转动角度（带符号，决定开向）
@export var rotation_axis := Vector3.UP
@export var duration := 0.35
@export var locked := false
@export var key_id := ""
@export var label := "抽屉"
var is_open := false
var ever_opened := false
var _t := 0.0
var _closed_pos := Vector3.ZERO

func _init() -> void:
	collision_layer = PropLayers.STATIC
	collision_mask = 0
	sync_to_physics = true

func _ready() -> void:
	_closed_pos = position
	PropInteract.register(self, PropInteract.Tier.OPENABLE, label)
	set_physics_process(false)

func interact(actor: Node) -> bool:
	if locked:
		denied.emit(self, actor)
		return false
	return set_open(not is_open)

func unlock(by_key: String = "") -> bool:
	if locked and (key_id.is_empty() or key_id == by_key):
		locked = false
		return true
	return not locked

func set_open(open: bool) -> bool:
	if locked and open:
		return false
	if open == is_open:
		return true
	is_open = open
	if open:
		opened.emit(self)
		if not ever_opened:
			ever_opened = true
			first_opened.emit(self)
	else:
		closed.emit(self)
	set_physics_process(true)
	return true

func progress() -> float:
	return _t

func prompt() -> String:
	if locked:
		return label + "（锁着）"
	return ("关上 " if is_open else "打开 ") + label

func _physics_process(delta: float) -> void:
	var target := 1.0 if is_open else 0.0
	_t = move_toward(_t, target, delta / maxf(duration, 0.01))
	var e := _t * _t * (3.0 - 2.0 * _t)  # smoothstep
	if mode == Mode.SLIDE:
		position = _closed_pos + slide * e
	else:
		quaternion = Quaternion(rotation_axis.normalized(), deg_to_rad(open_degrees) * e)
	if is_equal_approx(_t, target):
		set_physics_process(false)
