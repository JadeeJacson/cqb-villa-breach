extends RefCounted
## Visual state only: never owns/changes ammunition or writes the weapon root.
## Call shot() only after Weapon confirms a shot and supplies remaining rounds.
const TRAVEL := 0.032
const CYCLE := 0.105
var time := CYCLE
var locked := false
var _last_round := false

func shot(ammo_after: int) -> bool:
    if ammo_after < 0 or locked or time < CYCLE:
        return false
    time = 0.0
    _last_round = ammo_after == 0
    return true

func advance(delta: float) -> void:
    if not is_finite(delta) or delta < 0.0:
        return
    time = minf(time + delta, CYCLE)
    if _last_round and time >= 0.035:
        locked = true

func release_slide(ammo_now: int, reload_committed: bool) -> bool:
    # Seating a magazine alone does NOT unlock the slide.
    if not reload_committed or ammo_now <= 0 or not locked:
        return false
    locked = false
    _last_round = false
    # Begin the return segment at full rear travel.
    time = 0.035
    return true

func reset_from_weapon(ammo_now: int) -> void:
    # Switch/death/cancel discard transient travel, not empty-lock semantics.
    time = CYCLE
    locked = ammo_now <= 0
    _last_round = false

func sample() -> Dictionary:
    var p := 0.0
    if locked:
        p = 1.0
    elif time < 0.035:
        p = smoothstep(0.0, 0.035, time)
    elif time < CYCLE:
        p = 1.0 - smoothstep(0.035, CYCLE, time)
    return {"slide": Vector3(0, 0, TRAVEL * p),
        "barrel": Vector3(0, -0.0015 * p, 0.004 * p),
        "locked": locked}
