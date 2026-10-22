extends SceneTree
const Format = preload("res://scripts/replay/replay_format.gd")
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
const Player = preload("res://scripts/replay/replay_player.gd")
const Store = preload("res://scripts/replay/replay_file.gd")
const Puppet = preload("res://scripts/replay/replay_puppet.gd")
var checks := 0
var failed := 0
var output := ""
var reference_events: Array = []
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] ", label)
func actor(id: String, at: Vector3 = Vector3.ZERO, rotation: Quaternion = Quaternion.IDENTITY) -> Dictionary:
    return {"id": id, "position": at, "rotation": rotation, "payload": PackedByteArray([1, 2, 3])}
func _initialize() -> void:
    output = OS.get_environment("CQB_REPLAY_QA")
    if output.is_empty():
        print("[FAIL] CQB_REPLAY_QA must point outside source")
        quit(2)
        return
    call_deferred("run")
func run() -> void:
    quantization()
    negative_inputs()
    playback_edges()
    var tape := record_session()
    if not tape.is_empty():
        seek_checks(tape)
        storage_checks(tape)
    puppet_checks()
    print("REPLAY-CORE checks=", checks, " failed=", failed)
    quit(1 if failed else 0)
func quantization() -> void:
    for i in range(120):
        var position := Vector3(sin(i * 0.3) * 100, cos(i * 0.2) * 5, -i * 0.123456)
        var q := Quaternion.from_euler(Vector3(i * 0.1, i * 0.07, -i * 0.04))
        var packed := Format.pack_actor(actor("enemy:1", position, q))
        check(Format.valid_actor(packed), "quantized row valid")
        var decoded := Format.unpack_actor(packed)
        check(position.distance_to(decoded["position"]) < 0.002, "position error under 2 mm")
        check(rad_to_deg(q.angle_to(decoded["rotation"])) < 0.1, "orientation error under 0.1 deg")
func negative_inputs() -> void:
    var recorder := Recorder.new()
    check(not recorder.record_event(0, "shot", "player", PackedByteArray()), "events need initial frame")
    check(not recorder.begin({"nested": {}}), "nested metadata rejected")
    check(not recorder.begin({"bad key": "value"}), "unsafe identity rejected")
    check(recorder.begin({"commit": "test", "map": "villa", "seed": "12"}), "begin valid metadata")
    check(recorder.snapshot().is_empty(), "empty recording cannot become tape")
    check(recorder.record_frame(0, [actor("player")]), "initial frame")
    var before := var_to_bytes(recorder.snapshot())
    for bad in [actor("bad key"), actor("p", Vector3(INF, 0, 0)), actor("p", Vector3(2000001, 0, 0)), actor("p", Vector3.ZERO, Quaternion(0, 0, 0, 0))]:
        check(not recorder.record_frame(33333, [bad]), "invalid actor rejected")
        check(var_to_bytes(recorder.snapshot()) == before, "rejected actor leaves tape unchanged")
    check(not recorder.record_frame(33333, [actor("p"), actor("p")]), "duplicate identity rejected")
    check(not recorder.record_frame(-1, []), "negative time rejected")
    check(not recorder.record_frame(1, []), "oversampling rejected")
    check(not recorder.record_frame(1000001, []), "unrepresentable recording gap rejected")
    check(not recorder.record_event(-1, "shot", "p", PackedByteArray()), "past event rejected")
    check(not recorder.record_event(1, "bad kind", "p", PackedByteArray()), "bad event kind rejected")
    check(not recorder.record_event(1, "erase", "p", PackedByteArray(), "", true), "remove needs identity")
    var large := PackedByteArray()
    large.resize(Format.MAX_EVENT_PAYLOAD + 1)
    check(not recorder.record_event(1, "shot", "p", large), "oversized event rejected")
    check(recorder.record_event(100, "shot", "p", PackedByteArray([4])), "future event accepted")
    check(recorder.snapshot().is_empty(), "unframed events cannot silently disappear")
    check(recorder.record_frame(33333, [actor("player")]), "flush sampled state")
    check(Format.validate(recorder.snapshot()).is_empty(), "flushed recording valid")
    var tape := recorder.snapshot()
    var player := Player.new()
    check(player.load_tape(tape), "load valid tape")
    var stable := var_to_bytes(player.seek_us(0))
    var bad: Dictionary = tape.duplicate(true)
    bad["version"] = 999
    check(not player.load_tape(bad), "wrong version rejected")
    check(var_to_bytes(player.seek_us(0)) == stable, "rejected load preserves existing playback")
    bad = tape.duplicate(true)
    bad["injected"] = Node3D.new()
    check(not player.load_tape(bad), "extra fields cannot carry object references")
    bad["injected"].free()
    bad = tape.duplicate(true)
    bad["frames"][0][1][0][1] = 1.5
    check(not player.load_tape(bad), "float masquerading as quantized int rejected")
    bad = tape.duplicate(true)
    bad["frames"][0][2] = null
    check(not player.load_tape(bad), "missing anchor rejected")
    bad = tape.duplicate(true)
    bad["events"].append(bad["events"][0].duplicate(true))
    check(not player.load_tape(bad), "duplicate sequence rejected")
    bad = tape.duplicate(true)
    bad["end_us"] = 10
    check(not player.load_tape(bad), "wrong bounds rejected")
    for speed in [0.0, -1.0, 4.01, INF, NAN]:
        check(not player.set_speed(speed), "bad speed rejected")
    check(player.advance_us(-1).is_empty(), "negative playback delta rejected")
    check(player.advance_us(10000001).is_empty(), "giant playback delta rejected")
    var payload := PackedByteArray([12])
    var copy := Recorder.new()
    copy.begin()
    copy.record_frame(0, [actor("p")])
    copy.record_event(0, "blood", "p", payload, "blood:1")
    payload[0] = 99
    check(copy.snapshot()["events"][0][4][0] == 12, "caller mutation cannot change recorded event")
    var effects := Recorder.new()
    effects.begin()
    effects.record_frame(0, [])
    for i in range(Format.MAX_EFFECTS):
        check(effects.record_event(0, "blood", "world", PackedByteArray(), "blood:" + str(i)), "bounded effect accepted")
    check(not effects.record_event(0, "blood", "world", PackedByteArray(), "overflow"), "effect cap fails closed")
    check(effects.record_event(0, "remove", "world", PackedByteArray(), "blood:0", true), "remove frees effect slot")
    check(effects.record_event(0, "blood", "world", PackedByteArray(), "new"), "slot reusable")
    var byte_budget := Recorder.new()
    byte_budget.begin()
    byte_budget.record_frame(0, [])
    var big := PackedByteArray()
    big.resize(Format.MAX_EVENT_PAYLOAD)
    var accepted_effects := 0
    for i in range(Format.MAX_EFFECTS):
        if byte_budget.record_event(0, "blood", "world", big, "large:" + str(i)):
            accepted_effects += 1
        else:
            break
    check(accepted_effects > 0 and accepted_effects < Format.MAX_EFFECTS, "effect byte budget below object-count cap")
    check(byte_budget.record_frame(33333, []), "effect overflow cannot poison next frame")
    var too_large := PackedByteArray()
    too_large.resize(Format.MAX_PAYLOAD + 1)
    var bad_actor := actor("oversized")
    bad_actor["payload"] = too_large
    check(not byte_budget.record_frame(66666, [bad_actor]), "opaque actor payload limit")
    too_large.resize(Format.MAX_PAYLOAD)
    var actors: Array = []
    for i in range(9):
        var item := actor("large:" + str(i))
        item["payload"] = too_large
        actors.append(item)
    check(not byte_budget.record_frame(66666, actors), "actor byte budget reserves keyframe effects headroom")
    check(Format.validate(byte_budget.snapshot()).is_empty(), "budget rejection leaves a usable recording")
func playback_edges() -> void:
    var recorder := Recorder.new()
    recorder.begin()
    recorder.record_frame(0, [actor("p", Vector3.ZERO, Quaternion(Vector3.UP, deg_to_rad(179)))])
    recorder.record_event(10000, "shot", "p", PackedByteArray([9]))
    recorder.record_frame(100000, [actor("p", Vector3(1, 0, 0), Quaternion(Vector3.UP, deg_to_rad(-179))), actor("spawn")])
    recorder.record_frame(200000, [actor("spawn")])
    var player := Player.new()
    check(player.load_tape(recorder.snapshot()), "edge tape load")
    var halfway := player.seek_us(50000)
    check(halfway["actors"].size() == 1, "no future-spawn ghost")
    check(halfway["actors"][0]["position"].distance_to(Vector3(0.5, 0, 0)) < 0.001, "transform interpolation")
    check(rad_to_deg(halfway["actors"][0]["rotation"].angle_to(Quaternion(Vector3.UP, PI))) < 0.1, "shortest-arc quaternion interpolation")
    check(halfway["events"].is_empty(), "seek suppresses transient events")
    check(player.seek_us(100000)["actors"].size() == 2, "spawn appears at sample boundary")
    check(player.seek_us(199999)["actors"].size() == 2, "despawn not predicted")
    check(player.seek_us(200000)["actors"].size() == 1, "despawn at exact boundary")
    check(player.seek_us(-123)["time_us"] == 0, "clamp before start")
    check(player.seek_us(999999)["time_us"] == 200000, "clamp beyond end")
    player.seek_us(0)
    check(player.set_speed(0.25), "slow motion accepted")
    player.play()
    var step := player.advance_us(40000)
    check(step["time_us"] == 10000 and step["events"].size() == 1, "slow motion emits crossed event once")
    check(player.advance_us(0)["events"].is_empty(), "zero delta no duplicate event")
    player.pause()
    check(player.advance_us(100000)["time_us"] == 10000, "paused time frozen")
    player.set_speed(4)
    player.play()
    check(player.advance_us(100000)["time_us"] == 200000 and not player.playing, "fast play clamps and stops at end")
    player.seek_us(0)
    player.play()
    check(player.advance_us(2500)["events"].size() == 1, "seek resets event cursor")
    var tape := recorder.snapshot()
    player.load_tape(tape)
    tape["frames"][0][1][0][1] = 99999
    check(player.seek_us(0)["actors"][0]["position"].x == 0.0, "loaded tape isolated from caller mutation")
func record_session() -> Dictionary:
    var recorder := Recorder.new()
    recorder.begin({"commit": "synthetic-native-fixture", "map": "lab", "seed": "20261023"})
    var max_time := 0
    var total_time := 0
    var initial: Array = []
    for i in range(30):
        initial.append(actor("actor:" + str(i), Vector3(i * 0.5, 0, 0)))
    check(recorder.record_frame(0, initial), "30 actors initial capture")
    for tick in range(1, 1801):
        var time_us := roundi(tick * 1000000.0 / 30)
        if tick % 15 == 0:
            var key := "effect:" + str((tick / 15) as int % 7)
            var remove := tick % 45 == 0
            var data := PackedByteArray([tick % 256])
            check(recorder.record_event(time_us, "remove" if remove else "blood", "world", data, key, remove), "session persistent event")
            reference_events.append([time_us, key, data.duplicate(), remove])
        var actors: Array = []
        for i in range(30):
            actors.append(actor("actor:" + str(i), Vector3(i * 0.5 + sin(tick * 0.01), 0, -tick * 0.01), Quaternion(Vector3.UP, tick * 0.02)))
        var start := Time.get_ticks_usec()
        var accepted := recorder.record_frame(time_us, actors)
        var elapsed := Time.get_ticks_usec() - start
        max_time = maxi(max_time, elapsed)
        total_time += elapsed
        check(accepted, "60 s recording every sample")
    var tape := recorder.snapshot()
    check(Format.validate(tape).is_empty(), "retained tape validates: " + Format.validate(tape))
    check(tape["start_us"] == 52000000 and tape["end_us"] == 60000000, "8 s visible death buffer")
    check(tape["frames"][0][0] <= tape["start_us"] and tape["frames"][0][2] != null, "preceding keyframe retained")
    check(tape["frames"].size() <= 420, "ring frame bound")
    print("REPLAY-METRICS samples=1800 actors=30 mean_capture_us=", float(total_time) / 1800, " max_capture_us=", max_time, " retained_frames=", tape["frames"].size(), " encoded_bytes=", var_to_bytes(tape).size())
    return tape
func seek_checks(tape: Dictionary) -> void:
    var player := Player.new()
    check(player.load_tape(tape), "session tape loaded")
    var random := RandomNumberGenerator.new()
    random.seed = 20261023
    for i in range(50):
        var target := random.randi_range(tape["start_us"], tape["end_us"])
        var expected := {}
        for event in reference_events:
            if event[0] <= target:
                if event[3]:
                    expected.erase(event[1])
                else:
                    expected[event[1]] = event[2]
        var sample := player.seek_us(target)
        check(sample["effects"] == expected, "50 random seeks match independent full-session effect reduction")
        check(sample["events"].is_empty(), "random seek has no transient replay")
    for frame in tape["frames"]:
        if frame[0] < tape["start_us"]:
            continue
        var sample := player.seek_us(frame[0])
        check(sample["actors"].size() == 30, "all sampled actor identities retained")
        for i in range(30):
            check(sample["actors"][i] == Format.unpack_actor(frame[1][i]), "exact sampled decoded state")
    # Playback effects at sample boundaries versus direct seeks must agree.
    var sequential := Player.new()
    sequential.load_tape(tape)
    sequential.play()
    for i in range(80):
        var sample := sequential.advance_us(100000)
        check(sample["effects"] == player.seek_us(sample["time_us"])["effects"], "sequential and seek persistent effects agree")
func write_bytes(path: String, bytes: PackedByteArray) -> void:
    var file := FileAccess.open(path, FileAccess.WRITE)
    file.store_buffer(bytes)
    file.close()
func storage_checks(tape: Dictionary) -> void:
    var store := Store.new()
    var path := output.path_join("roundtrip.vbreplay")
    check(store.save_tape(path, tape), "compressed storage write: " + store.last_error)
    var loaded := store.load_tape(path)
    check(not loaded.is_empty() and var_to_bytes(loaded) == var_to_bytes(tape), "binary file roundtrip exact frames/events/timestamps")
    var size := FileAccess.get_file_as_bytes(path).size()
    print("REPLAY-FILE ring_seconds=8 bytes=", size)
    var original := FileAccess.get_file_as_bytes(path)
    write_bytes(path + ".tmp", PackedByteArray([7]))
    check(not store.save_tape(path, tape), "existing recovery staging not overwritten")
    check(FileAccess.get_file_as_bytes(path) == original, "failed save preserves prior recording")
    DirAccess.remove_absolute(path + ".tmp")
    check(store.save_tape(path, tape), "atomic replace of previous recording")
    var bad := original.duplicate()
    bad[0] = 0
    write_bytes(output.path_join("bad-magic.vbreplay"), bad)
    check(store.load_tape(output.path_join("bad-magic.vbreplay")).is_empty(), "bad magic rejected")
    bad = original.duplicate()
    bad[16] = (int(bad[16]) + 1) % 256
    write_bytes(output.path_join("bad-checksum.vbreplay"), bad)
    check(store.load_tape(output.path_join("bad-checksum.vbreplay")).is_empty(), "checksum mismatch rejected")
    bad = original.duplicate()
    bad[-1] = (int(bad[-1]) + 1) % 256
    write_bytes(output.path_join("corrupt-payload.vbreplay"), bad)
    check(store.load_tape(output.path_join("corrupt-payload.vbreplay")).is_empty(), "corrupt compressed payload rejected before native decoder")
    bad = original.slice(0, 47)
    write_bytes(output.path_join("truncated.vbreplay"), bad)
    check(store.load_tape(output.path_join("truncated.vbreplay")).is_empty(), "truncation rejected")
    bad = original.duplicate()
    bad.encode_u32(8, 67108865)
    write_bytes(output.path_join("over-budget.vbreplay"), bad)
    check(store.load_tape(output.path_join("over-budget.vbreplay")).is_empty(), "decompression budget rejected before allocation")
    var broken: Dictionary = tape.duplicate(true)
    broken["version"] = 900
    check(not store.save_tape(path, broken), "bad schema cannot overwrite valid replay")
    check(FileAccess.get_file_as_bytes(path) == original, "schema refusal preserves file")
func puppet_checks() -> void:
    var world := Node3D.new()
    root.add_child(world)
    var live := Node3D.new()
    world.add_child(live)
    live.position = Vector3(7, 8, 9)
    live.set_meta("ai_state", "untouched")
    var puppet := Puppet.new()
    world.add_child(puppet)
    check(puppet.configure("actor:1", Color.CYAN), "puppet configure")
    check(puppet.configure("actor:1", Color.CYAN) and puppet.get_child_count() == 1, "reconfigure cannot duplicate visual")
    check(not puppet.configure("bad id", Color.WHITE), "invalid puppet identity rejected")
    puppet.apply_sample(actor("actor:1", Vector3(1, 2, 3)))
    check(not puppet.apply_sample(actor("other", Vector3(99, 0, 0))), "wrong actor cannot move puppet")
    check(not puppet.apply_sample({"id": "actor:1"}), "invalid puppet sample rejected")
    check(puppet.position == Vector3(1, 2, 3), "visual puppet applies recorded transform")
    check(live.position == Vector3(7, 8, 9) and live.get_meta("ai_state") == "untouched", "separate live object unchanged")
    check(puppet.get_child_count() == 1 and puppet.get_child(0) is MeshInstance3D and puppet.get_child(0).get_script() == null, "puppet owns visual-only mesh child")
    check(not puppet.is_class("CollisionObject3D") and puppet.get_process_mode() == Node.PROCESS_MODE_INHERIT, "puppet is not gameplay collision body")
    world.free()
