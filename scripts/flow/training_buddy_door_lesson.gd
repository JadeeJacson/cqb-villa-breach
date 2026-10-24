extends RefCounted
## Observer only. The training controller explicitly resets the door BETWEEN
## exercises; this observer never commands actors, moves doors or creates blasts.
var step := 0
var door: Door
var projectile: Throwable
var _buddy: Buddy
var _id := -1
var _stock := -1
var _completed := false

func begin(buddy: Buddy, _player: Player) -> void:
    _buddy = buddy
    step = 0
    _id = -1
    projectile = null
    _completed = false

func command_changed(actor: Node, id: int, action: int, phase: String, _reason: String) -> void:
    if actor != _buddy or done() or not is_instance_valid(door): return
    var expected: int = Buddy.Order.BREACH if step == 0 else (Buddy.Order.CRACK_FLASH if step in [2,3] else Buddy.Order.THROW_FRAG)
    if phase == "executing" and action == expected and step in [0,2,4] and _buddy.cmd_door == door:
        # An already-open door cannot count as a new breach exercise.
        if step == 0 and not door.is_closed(): return
        _id = id
        _stock = _buddy.flash_count if step == 2 else _buddy.frag_count
        _completed = false
    if id != _id: return
    if phase in ["cancelled","failed"]:
        _id = -1
        projectile = null
        _completed = false
        if step == 3: step = 2
        if step == 5: step = 4
    elif phase == "completed" and action == expected:
        _completed = true
        if step == 0 and door.is_open:
            step = 1
            _id = -1

func begin_throws() -> bool:
    if step != 1 or not is_instance_valid(door) or not door.is_closed() or door.is_busy: return false
    step = 2
    _id = -1
    return true

func released(item: Throwable) -> bool:
    if step not in [2,4] or _id < 0 or not is_instance_valid(item): return false
    if item.instigator != _buddy or _buddy.command_id != _id or _buddy.command_phase != "executing" or _buddy.cmd_door != door: return false
    var kind := "flash" if step == 2 else "frag"
    var count: int = _buddy.flash_count if step == 2 else _buddy.frag_count
    if item.kind != kind or count != _stock-1 or not (door.is_cracked() or door.is_open): return false
    projectile = item
    step += 1
    return true

func detonated(item: Throwable) -> bool:
    if step not in [3,5] or item != projectile or not _completed or not is_instance_valid(item) or item.instigator != _buddy: return false
    step += 1
    projectile = null
    _id = -1
    return true

func done() -> bool:
    return step >= 6

func instruction(keys: Dictionary) -> String:
    match step:
        0: return "破门 1/3 · 让队友与门都在前方，按 %s 指挥破门；等他实际走近并打开训练门。" % keys.get("squad_breach","?")
        1: return "破门已完成；在准备页确认正常关闭训练门后，再练习开缝投掷。"
        2: return "闪光 2/3 · 退到门外安全位置，队友与门在前方，按 %s；需真实扣库存与实体起爆。" % keys.get("squad_flash","?")
        3: return "闪光已由队友出手；等待这枚实体的真实引信起爆，其他爆炸不算。"
        4: return "破片 3/3 · 站在门外、不要追随投掷物！按 %s 指挥队友开缝投掷并等真实起爆。" % keys.get("squad_frag","?")
        5: return "破片已由队友出手；留在门外远处等待，危险与库存均按正式机制执行。"
    return "破门与两类开缝投掷完成。"
