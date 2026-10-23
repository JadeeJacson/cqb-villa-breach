extends SceneTree
const Format = preload("res://scripts/replay/replay_format.gd")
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
    # Independent ASCII-code definition; not a duplicate of the production regex.
    for code in range(1, 256):
        var expected := code >= 48 and code <= 57 or code >= 65 and code <= 90 or code >= 97 and code <= 122 or code in [45, 46, 58, 95]
        check(Format.identifier(String.chr(code)) == expected, "identifier character " + str(code))
    for invalid in ["", "x\n", "x\r\n", "\nx", "é", "中文", "a".repeat(65), null, 42, true, {}, PackedByteArray()]:
        check(not Format.identifier(invalid), "invalid identity type/length/anchor")
    check(Format.identifier("a".repeat(64)), "64 ASCII characters accepted")
    var recorder := Recorder.new()
    for epoch in [0, 3600000000, 7200000000]:
        check(recorder.begin({"epoch": str(epoch)}), "begin resets retention schedule")
        var all_ok := true
        var effects := {}
        for tick in range(600):
            var time_us: int = epoch + roundi(tick * 1000000.0 / 30)
            if tick > 0 and tick % 30 == 0:
                var key := "effect:" + str(tick % 4)
                var payload := PackedByteArray([tick % 256])
                all_ok = recorder.record_event(time_us, "mark", "world", payload, key) and all_ok
                effects[key] = payload
            all_ok = recorder.record_frame(time_us, []) and all_ok
        check(all_ok, "all samples accepted across repeated recording lifetimes")
        var tape := recorder.snapshot()
        check(Format.validate(tape).is_empty(), "retention format/keyframes remain valid")
        check(tape["end_us"] - tape["start_us"] == 8000000, "visible window remains exactly 8 seconds")
        check(tape["frames"].size() <= Format.MAX_FRAMES, "retained frames still bounded")
        var player := Player.new()
        check(player.load_tape(tape), "optimized recording loads")
        check(player.seek_us(tape["end_us"])["effects"] == effects, "trimmed effects match independent full-session state")
    print("REPLAY-CAPTURE-CONTRACT checks=", checks, " failed=", failed)
    quit(1 if failed else 0)
