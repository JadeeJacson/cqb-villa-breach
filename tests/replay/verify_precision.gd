extends SceneTree
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
const Player = preload("res://scripts/replay/replay_player.gd")
var checks := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] ", label)
func _initialize() -> void:
    var recorder := Recorder.new()
    recorder.begin()
    recorder.record_frame(0, [])
    recorder.record_event(4, "shot", "player", PackedByteArray([4]))
    recorder.record_frame(100000, [])
    recorder.record_frame(200000, [])
    var tape: Dictionary = recorder.snapshot()
    for rate in [0.25, 0.3, 0.5, 1.0, 1.25, 2.0, 4.0]:
        var fragmented := Player.new()
        var single := Player.new()
        check(fragmented.load_tape(tape) and single.load_tape(tape), "partition fixtures load")
        fragmented.set_speed(rate)
        single.set_speed(rate)
        fragmented.play()
        single.play()
        var actual: Dictionary = {}
        var emitted := 0
        for i in range(1000):
            actual = fragmented.advance_us(1)
            emitted += actual["events"].size()
        var expected: Dictionary = single.advance_us(1000)
        check(actual["time_us"] == expected["time_us"], "1000 fragmented deltas equal one delta at " + str(rate))
        check(actual["time_us"] == roundi(rate * 1000), "expected total clock at " + str(rate))
        check(emitted == 1, "fractional playback crosses event exactly once at " + str(rate))
    var player := Player.new()
    player.load_tape(tape)
    player.set_speed(0.25)
    player.play()
    check(player.advance_us(3)["time_us"] == 0, "fractional time cannot run ahead")
    player.pause()
    check(player.advance_us(999)["time_us"] == 0, "pause preserves fractional remainder without consuming real delta")
    player.play()
    check(player.advance_us(1)["time_us"] == 1, "resume retains remainder")
    player.seek_us(0)
    player.play()
    check(player.advance_us(3)["time_us"] == 0, "seek resets remainder")
    player.seek_us(0)
    player.play()
    player.advance_us(3)
    player.set_speed(0.5)
    check(player.advance_us(1)["time_us"] == 1, "rate change preserves elapsed fractional microseconds")
    var long_tape: Dictionary = tape.duplicate(true)
    var offset := 3600000000
    long_tape["start_us"] += offset
    long_tape["end_us"] += offset
    for frame in long_tape["frames"]:
        frame[0] += offset
    for event in long_tape["events"]:
        event[0] += offset
    check(player.load_tape(long_tape), "one-hour session offset remains valid")
    var bounds: Variant = player.bounds()
    check(typeof(bounds) == TYPE_DICTIONARY, "bounds uses full-width integer fields, not Vector2i")
    if typeof(bounds) == TYPE_DICTIONARY:
        check(bounds.get("start_us") == offset, "long-session start is exact int64")
        check(bounds.get("end_us") == offset + 200000, "long-session end is exact int64")
    else:
        check(false, "long-session start is exact int64")
        check(false, "long-session end is exact int64")
    check(player.seek_us(offset + 100001)["time_us"] == offset + 100001, "long-session seek exact")
    player.seek_us(offset)
    player.play()
    check(player.advance_us(10)["time_us"] == offset + 10, "new load resets rate and fractional remainder")
    print("REPLAY-PRECISION checks=", checks, " failed=", failed)
    quit(1 if failed else 0)
