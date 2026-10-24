extends RefCounted
## Observer only: never moves actors, issues orders, changes health or awards.
## Each step requires a fresh executing command from the bound production Buddy
## AND sustained physical behavior. Events from other actors cannot satisfy it.
var step := 0
var stable_seconds := 0.0
var _buddy: Buddy
var _player: Player
var _id := -1
var _anchor := Vector3.ZERO
var _initial_distance := 0.0

func begin(buddy: Buddy, player: Player) -> void:
    _buddy = buddy
    _player = player
    step = 0
    _id = -1
    stable_seconds = 0.0

func expected_order() -> int:
    return [Buddy.Order.HOLD,Buddy.Order.FOLLOW,Buddy.Order.SECTOR][mini(step,2)]

func command_changed(actor: Node, id: int, action: int, phase: String, _reason: String) -> void:
    if actor != _buddy or done(): return
    if id == _id and phase in ["cancelled","failed","completed"]:
        _id = -1
        stable_seconds = 0.0
    if phase != "executing" or action != expected_order(): return
    _id = id
    _anchor = _buddy.global_position
    _initial_distance = _anchor.distance_to(_player.global_position)
    stable_seconds = 0.0

func observe(delta: float) -> void:
    if done() or not is_instance_valid(_buddy) or not is_instance_valid(_player): return
    if _buddy.is_dead or _buddy.is_downed or _player.is_dead: return
    if _id < 0 or _buddy.command_id != _id or _buddy.command_phase != "executing" or int(_buddy.order) != expected_order():
        stable_seconds = 0.0
        return
    var distance := _buddy.global_position.distance_to(_player.global_position)
    var travelled := _buddy.global_position.distance_to(_anchor)
    var valid := false
    match step:
        0: valid = travelled <= 0.65 and distance >= 5.0
        1: valid = _initial_distance >= 5.0 and travelled >= 2.5 and distance <= 3.5
        2: valid = travelled <= 2.0 and distance >= 5.0 and _buddy.sector_at.distance_to(_anchor) <= 0.05
    stable_seconds = stable_seconds + maxf(delta,0.0) if valid else 0.0
    if stable_seconds >= 1.0:
        step += 1
        _id = -1
        stable_seconds = 0.0

func done() -> bool:
    return step >= 3

func instruction(keys: Dictionary) -> String:
    match step:
        0: return "队友 1/3 · 按 %s 待命，然后离开队友至少 5 米；观察他原地守候 1 秒。" % keys.get("squad_hold","?")
        1: return "队友 2/3 · 保持至少 5 米距离，按 %s 归队；等他真实走近，不要迎上去代替他走。" % keys.get("squad_follow","?")
        2: return "队友 3/3 · 按 %s 就地占区，再离开至少 5 米；观察他留在原区域 1 秒。" % keys.get("squad_area","?")
    return "待命、归队与就地占区练习完成。"
