extends RefCounted
## Continuous seek/step/play across bounded v1 files; no gameplay side effects.
const Playback = preload("res://scripts/replay/replay_player.gd")
var session: RefCounted
var inner = Playback.new()
var playing := false
var speed := 1.0
var last_error := ""
var _chunk := -1
var _cursor := 0
var _remainder := 0

func load_session(value: RefCounted) -> bool:
    if value.index.is_empty(): last_error = "empty session"; return false
    session = value; _chunk = -1; _cursor = 0; playing = false; speed = 1.0; _remainder = 0
    return not seek_us(0).is_empty()

func bounds() -> Dictionary:
    return {"start_us": 0, "end_us": session.index[-1].end if session != null and not session.index.is_empty() else 0}

func _switch(i: int) -> bool:
    if _chunk == i: return true
    var tape: Dictionary = session.read_chunk(i)
    if tape.is_empty() or not inner.load_tape(tape):
        last_error = "session chunk unavailable: " + session.last_error + inner.last_error
        playing = false; return false
    _chunk = i; return true

func seek_us(time_us: int) -> Dictionary:
    if session == null: last_error = "no session"; return {}
    _cursor = clampi(time_us, 0, bounds().end_us); _remainder = 0
    return _sample()

func _sample() -> Dictionary:
    var selected := -1
    for i in session.index.size():
        if session.index[i].start <= _cursor and session.index[i].end >= _cursor:
            selected = i; break
    if selected == -1 or not _switch(selected): return {}
    last_error = ""
    return inner.seek_us(_cursor)

func play() -> void:
    playing = session != null and _cursor < bounds().end_us

func pause() -> void:
    playing = false

func set_speed(value: float) -> bool:
    if not is_finite(value) or value < 0.25 or value > 4.0: last_error = "invalid speed"; return false
    speed = float(roundi(value * 1000000.0)) / 1000000.0; return true

func advance_us(delta_us: int) -> Dictionary:
    if session == null or delta_us < 0 or delta_us > 10000000: last_error = "invalid delta/session"; return {}
    if playing:
        var scaled := delta_us * roundi(speed * 1000000.0) + _remainder
        @warning_ignore("integer_division")
        _cursor = mini(bounds().end_us, _cursor + scaled / 1000000)
        _remainder = scaled % 1000000
        if _cursor == bounds().end_us: playing = false
    return _sample()

func step_frame(direction: int) -> Dictionary:
    if session == null or direction not in [-1, 1]: last_error = "invalid step"; return {}
    pause()
    var target: int = bounds().end_us if direction > 0 else 0
    # Overlapping chunks mean boundary samples can occur in either neighbor.
    # Read only the chunks touching this timestamp, never the entire match.
    for i in session.index.size():
        var c: Dictionary = session.index[i]
        if direction > 0 and c.end <= _cursor: continue
        if direction < 0 and c.start >= _cursor: continue
        if direction > 0 and c.start > target: break
        if direction < 0 and c.end < target: continue
        var tape: Dictionary = session.read_chunk(i)
        if tape.is_empty(): last_error = session.last_error; return {}
        for frame in tape.frames:
            if frame[0] < tape.start_us: continue
            if direction > 0 and frame[0] > _cursor: target = mini(target, frame[0])
            if direction < 0 and frame[0] < _cursor: target = maxi(target, frame[0])
    return seek_us(target)
