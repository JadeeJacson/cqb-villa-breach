extends RefCounted
## Object-free, bounded snapshot format. No input resimulation or game singletons.
const VERSION := 1
const HZ := 30
const WINDOW_US := 8000000
const KEY_US := 5000000
const MAX_ACTORS := 64
const MAX_FRAMES := 420
const MAX_EVENTS := 4096
const MAX_EFFECTS := 128
const MAX_PAYLOAD := 8192
const MAX_FRAME_BYTES := 131072
const MAX_ACTOR_FRAME_BYTES := 65536
const MAX_EFFECT_BYTES := 60000
const MAX_FILE_BYTES := 67108864
const MAX_EVENT_PAYLOAD := 2048

# Compiled once in native PCRE, not a Variant-heavy per-character GDScript loop.
# \z is a true end anchor: trailing newlines must NOT be accepted.
static var _identifier_pattern: RegEx = RegEx.create_from_string("\\A[A-Za-z0-9_.:-]{1,64}\\z")

static func identifier(value: Variant) -> bool:
    return typeof(value) == TYPE_STRING and value.length() >= 1 and value.length() <= 64 and _identifier_pattern.search(value) != null

static func integer(value: Variant, lo: int, hi: int) -> bool:
    return typeof(value) == TYPE_INT and value >= lo and value <= hi

static func pack_actor(actor: Dictionary) -> Array:
    if not identifier(actor.get("id")):
        return []
    var position: Variant = actor.get("position")
    var rotation: Variant = actor.get("rotation")
    var payload: Variant = actor.get("payload", PackedByteArray())
    if typeof(position) != TYPE_VECTOR3 or not position.is_finite():
        return []
    if position.abs().max_axis_index() < 0 or position.abs()[position.abs().max_axis_index()] > 2000000.0:
        return []
    if typeof(rotation) != TYPE_QUATERNION or not rotation.is_finite() or rotation.length_squared() < 0.0001:
        return []
    if typeof(payload) != TYPE_PACKED_BYTE_ARRAY or payload.size() > MAX_PAYLOAD:
        return []
    var q: Quaternion = rotation.normalized()
    return [actor["id"], roundi(position.x * 1000), roundi(position.y * 1000), roundi(position.z * 1000),
        roundi(q.x * 32767), roundi(q.y * 32767), roundi(q.z * 32767), roundi(q.w * 32767), payload.duplicate()]

static func valid_actor(row: Variant) -> bool:
    if typeof(row) != TYPE_ARRAY or row.size() != 9 or not identifier(row[0]):
        return false
    for i in range(1, 4):
        if not integer(row[i], -2000000000, 2000000000):
            return false
    var norm := 0.0
    for i in range(4, 8):
        if not integer(row[i], -32767, 32767):
            return false
        norm += pow(float(row[i]) / 32767.0, 2)
    return absf(norm - 1.0) < 0.001 and typeof(row[8]) == TYPE_PACKED_BYTE_ARRAY and row[8].size() <= MAX_PAYLOAD

static func unpack_actor(row: Array) -> Dictionary:
    return {"id": row[0], "position": Vector3(row[1], row[2], row[3]) / 1000.0,
        "rotation": Quaternion(float(row[4]) / 32767, float(row[5]) / 32767, float(row[6]) / 32767, float(row[7]) / 32767).normalized(),
        "payload": row[8].duplicate()}

static func valid_effects(effects: Variant) -> bool:
    if typeof(effects) != TYPE_DICTIONARY or effects.size() > MAX_EFFECTS:
        return false
    for key in effects:
        if not identifier(key) or typeof(effects[key]) != TYPE_PACKED_BYTE_ARRAY or effects[key].size() > MAX_EVENT_PAYLOAD:
            return false
    return var_to_bytes(effects).size() <= MAX_EFFECT_BYTES

static func validate(tape: Dictionary) -> String:
    if tape.size() != 7:
        return "unexpected top-level fields"
    if tape.get("format") != "cqb.snapshot" or tape.get("version") != VERSION or typeof(tape.get("version")) != TYPE_INT:
        return "unsupported format/version"
    var meta: Variant = tape.get("metadata")
    if typeof(meta) != TYPE_DICTIONARY or meta.size() > 16:
        return "invalid metadata"
    for key in meta:
        if not identifier(key) or typeof(meta[key]) != TYPE_STRING or meta[key].length() > 256:
            return "metadata must contain bounded strings only"
    var frames: Variant = tape.get("frames")
    var events: Variant = tape.get("events")
    if typeof(frames) != TYPE_ARRAY or frames.is_empty() or frames.size() > MAX_FRAMES:
        return "invalid frame count"
    if typeof(events) != TYPE_ARRAY or events.size() > MAX_EVENTS:
        return "invalid event count"
    var previous := -1
    var previous_key := -1
    for frame in frames:
        if typeof(frame) != TYPE_ARRAY or frame.size() != 3 or not integer(frame[0], 0, 86400000000) or frame[0] <= previous:
            return "invalid frame time"
        if previous >= 0 and (frame[0] - previous < 33333 or frame[0] - previous > 1000000):
            return "sample rate/gap outside contract"
        previous = frame[0]
        if typeof(frame[1]) != TYPE_ARRAY or frame[1].size() > MAX_ACTORS:
            return "invalid actor/frame budget"
        var seen := {}
        for row in frame[1]:
            if not valid_actor(row) or seen.has(row[0]):
                return "invalid or duplicate actor"
            seen[row[0]] = true
        if var_to_bytes(frame[1]).size() > MAX_ACTOR_FRAME_BYTES or var_to_bytes(frame).size() > MAX_FRAME_BYTES:
            return "frame byte budget"
        if frame[2] != null:
            if not valid_effects(frame[2]):
                return "invalid keyframe effects"
            previous_key = frame[0]
        if previous_key < 0 or frame[0] - previous_key > KEY_US + 1000000:
            return "missing keyframe"
    var first: int = frames[0][0]
    var last: int = frames[-1][0]
    var start := maxi(first, last - WINDOW_US)
    if not integer(tape.get("start_us"), first, last) or tape["start_us"] != start or tape.get("end_us") != last or typeof(tape.get("end_us")) != TYPE_INT:
        return "invalid timeline bounds"
    if start - first > KEY_US + 1000000:
        return "retention exceeds keyframe anchor budget"
    var event_time := first
    var sequence := -1
    for event in events:
        if typeof(event) != TYPE_ARRAY or event.size() != 8 or not integer(event[0], first, last) or event[0] < event_time or not integer(event[1], 0, 2147483647) or event[1] <= sequence:
            return "invalid event order"
        if not identifier(event[2]) or not identifier(event[3]) or typeof(event[4]) != TYPE_PACKED_BYTE_ARRAY or event[4].size() > MAX_EVENT_PAYLOAD:
            return "invalid event payload"
        if typeof(event[5]) != TYPE_STRING or not (event[5].is_empty() or identifier(event[5])) or typeof(event[6]) != TYPE_BOOL or event[7] != VERSION or typeof(event[7]) != TYPE_INT:
            return "invalid persistent event"
        if event[6] and event[5].is_empty():
            return "removal requires effect key"
        event_time = event[0]
        sequence = event[1]
    return ""
