extends RefCounted
## Explicit opt-in death-replay buffer: 8 s plus the preceding 5 s keyframe.
## Callers supply copied state/results; this module never touches live actors.
const Format = preload("res://scripts/replay/replay_format.gd")
var last_error := ""
var _frames: Array = []
var _events: Array = []
var _effects: Dictionary = {}
var _metadata: Dictionary = {}
var _clock := -1
var _key_time := -1
var _sequence := 0
var _next_trim_us := -1

func begin(metadata: Dictionary = {}) -> bool:
    if metadata.size() > 16:
        return _fail("metadata budget")
    for key in metadata:
        if not Format.identifier(key) or typeof(metadata[key]) != TYPE_STRING or metadata[key].length() > 256:
            return _fail("metadata must contain bounded strings only")
    _frames.clear()
    _events.clear()
    _effects.clear()
    _metadata = metadata.duplicate(true)
    _clock = -1
    _key_time = -1
    _sequence = 0
    _next_trim_us = -1
    last_error = ""
    return true

func _fail(reason: String) -> bool:
    last_error = reason
    return false

func should_sample(time_us: int) -> bool:
    return time_us >= _clock and time_us >= 0 and time_us <= 86400000000 and (_frames.is_empty() or time_us - int(_frames[-1][0]) >= 33333)

func record_frame(time_us: int, actors: Array) -> bool:
    if not should_sample(time_us):
        return _fail("nonmonotonic time or sample rate exceeds 30 Hz")
    if not _frames.is_empty() and time_us - int(_frames[-1][0]) > 1000000:
        return _fail("sample gap exceeds 1 s; begin a new replay")
    if actors.size() > Format.MAX_ACTORS:
        return _fail("actor count budget")
    var rows: Array = []
    var seen := {}
    for actor in actors:
        if typeof(actor) != TYPE_DICTIONARY:
            return _fail("actor must be a dictionary")
        var row: Array = Format.pack_actor(actor)
        if row.is_empty() or seen.has(row[0]):
            return _fail("invalid or duplicate actor")
        seen[row[0]] = true
        rows.append(row)
    var key := _key_time < 0 or time_us - _key_time >= Format.KEY_US
    var frame: Array = [time_us, rows, _effects.duplicate(true) if key else null]
    if var_to_bytes(rows).size() > Format.MAX_ACTOR_FRAME_BYTES or var_to_bytes(frame).size() > Format.MAX_FRAME_BYTES:
        return _fail("frame byte budget")
    _frames.append(frame)
    _clock = time_us
    if key:
        # The next recorded keyframe only becomes the retention anchor 8 s later.
        # Do not scan hundreds of old frames every 30-Hz sample before then.
        if _key_time >= 0 and _next_trim_us < 0:
            _next_trim_us = time_us + Format.WINDOW_US
        _key_time = time_us
    _trim()
    last_error = ""
    return true

func record_event(time_us: int, kind: String, target: String, payload: PackedByteArray,
        effect_key: String = "", remove: bool = false) -> bool:
    if _frames.is_empty() or time_us < _clock or time_us > 86400000000:
        return _fail("event needs initial frame and monotonic time")
    if not Format.identifier(kind) or not Format.identifier(target) or payload.size() > Format.MAX_EVENT_PAYLOAD or (not effect_key.is_empty() and not Format.identifier(effect_key)) or (remove and effect_key.is_empty()):
        return _fail("invalid event")
    if _events.size() >= Format.MAX_EVENTS or _sequence >= 2147483647:
        return _fail("event count budget")
    if not effect_key.is_empty() and not remove and not _effects.has(effect_key) and _effects.size() >= Format.MAX_EFFECTS:
        return _fail("persistent effect budget")
    if not effect_key.is_empty() and not remove:
        var candidate: Dictionary = _effects.duplicate(true)
        candidate[effect_key] = payload
        if not Format.valid_effects(candidate):
            return _fail("persistent effect byte budget")
    var copy := payload.duplicate()
    _events.append([time_us, _sequence, kind, target, copy, effect_key, remove, Format.VERSION])
    _sequence += 1
    _clock = time_us
    if not effect_key.is_empty():
        if remove:
            _effects.erase(effect_key)
        else:
            _effects[effect_key] = copy.duplicate()
    last_error = ""
    return true

func _trim() -> void:
    if _next_trim_us < 0 or int(_frames[-1][0]) < _next_trim_us:
        return
    var cutoff := int(_frames[-1][0]) - Format.WINDOW_US
    var anchor := 0
    for i in range(_frames.size()):
        if _frames[i][0] <= cutoff and _frames[i][2] != null:
            anchor = i
    if anchor > 0:
        _frames = _frames.slice(anchor)
        var keep := 0
        while keep < _events.size() and _events[keep][0] < _frames[0][0]:
            keep += 1
        _events = _events.slice(keep)
    _next_trim_us = -1
    for i in range(1, _frames.size()):
        if _frames[i][2] != null:
            _next_trim_us = int(_frames[i][0]) + Format.WINDOW_US
            break

func snapshot() -> Dictionary:
    if _frames.is_empty():
        last_error = "no frames"
        return {}
    # Events after the last completed sample wait for that sample to arrive.
    # Never silently discard them when freezing a death replay: flush a final
    # frame at a legal sample time before taking the snapshot.
    if _clock > int(_frames[-1][0]):
        last_error = "unframed events: flush final frame"
        return {}
    last_error = ""
    return {"format": "cqb.snapshot", "version": Format.VERSION,
        "metadata": _metadata.duplicate(true), "start_us": maxi(_frames[0][0], _frames[-1][0] - Format.WINDOW_US),
        "end_us": _frames[-1][0], "frames": _frames.duplicate(true), "events": _events.duplicate(true)}
