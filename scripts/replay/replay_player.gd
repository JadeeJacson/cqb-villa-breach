extends RefCounted
## Data-only playback. Returns presentation events; never emits gameplay signals.
const Format = preload("res://scripts/replay/replay_format.gd")
var last_error := ""
var playing := false
var speed := 1.0
var _tape: Dictionary = {}
var _cursor := 0

func load_tape(tape: Dictionary) -> bool:
    var error := Format.validate(tape)
    if not error.is_empty():
        last_error = error
        return false # Invalid input cannot replace an already loaded replay.
    _tape = tape.duplicate(true)
    _cursor = _tape["start_us"]
    playing = false
    speed = 1.0
    last_error = ""
    return true

func set_speed(value: float) -> bool:
    if not is_finite(value) or value < 0.25 or value > 4.0:
        last_error = "speed outside 0.25..4"
        return false
    speed = value
    last_error = ""
    return true

func bounds() -> Vector2i:
    return Vector2i(_tape.get("start_us", 0), _tape.get("end_us", 0))

func play() -> void:
    playing = not _tape.is_empty() and _cursor < int(_tape["end_us"])

func pause() -> void:
    playing = false

func seek_us(time_us: int) -> Dictionary:
    if _tape.is_empty():
        last_error = "no replay loaded"
        return {}
    _cursor = clampi(time_us, _tape["start_us"], _tape["end_us"])
    last_error = ""
    return _sample(_cursor) # Seek never replays transient sound/shot events.

func advance_us(real_delta_us: int) -> Dictionary:
    if _tape.is_empty() or real_delta_us < 0 or real_delta_us > 10000000:
        last_error = "no replay or invalid delta"
        return {}
    var previous := _cursor
    if playing:
        _cursor = mini(_tape["end_us"], _cursor + roundi(real_delta_us * speed))
        if _cursor == _tape["end_us"]:
            playing = false
    var result := _sample(_cursor)
    for event in _tape["events"]:
        if event[0] > previous and event[0] <= _cursor:
            result["events"].append(event.duplicate(true))
    last_error = ""
    return result

func _sample(time_us: int) -> Dictionary:
    var frames: Array = _tape["frames"]
    var left := 0
    for i in range(frames.size()):
        if frames[i][0] <= time_us:
            left = i
        else:
            break
    var right := mini(left + 1, frames.size() - 1)
    var a: Array = frames[left]
    var b: Array = frames[right]
    var alpha := 0.0 if left == right else float(time_us - a[0]) / float(b[0] - a[0])
    var next := {}
    for row in b[1]:
        next[row[0]] = row
    var actors: Array = []
    for row in a[1]:
        var actor: Dictionary = Format.unpack_actor(row)
        if next.has(row[0]) and left != right and alpha > 0.0:
            var other: Dictionary = Format.unpack_actor(next[row[0]])
            actor["position"] = actor["position"].lerp(other["position"], alpha)
            actor["rotation"] = actor["rotation"].slerp(other["rotation"], alpha)
        actors.append(actor) # Payload and existence are discrete, never predicted.
    var key := left
    while key > 0 and frames[key][2] == null:
        key -= 1
    var effects: Dictionary = frames[key][2].duplicate(true)
    for event in _tape["events"]:
        if event[0] >= frames[key][0] and event[0] <= time_us and not event[5].is_empty():
            if event[6]:
                effects.erase(event[5])
            else:
                effects[event[5]] = event[4].duplicate()
    return {"time_us": time_us, "actors": actors, "effects": effects, "events": []}
