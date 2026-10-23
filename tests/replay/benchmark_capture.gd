extends SceneTree
## Native synthetic capture microbenchmark; NOT an acceptance/performance pass.
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
var failed := 0
func _initialize() -> void:
    var directory := OS.get_environment("CQB_BENCH_OUTPUT")
    if directory.is_empty():
        quit(2)
        return
    var file := FileAccess.open(directory.path_join("samples.csv"), FileAccess.WRITE)
    file.store_line("variant,repeat,case,sample,timestamp_us,duration_us")
    var manifest := {"scope": "synthetic_native_capture_only", "cases": [], "warmup_per_case": 600, "measured_per_case": 1800}
    for payload_bytes in [0, 2048]:
        var label := "compact" if payload_bytes == 0 else "pose_2k"
        var recorder := Recorder.new()
        recorder.begin({"commit": "capture-bench-v1", "map": label})
        var actors: Array = []
        var payload := PackedByteArray()
        payload.resize(payload_bytes)
        for id in range(30):
            actors.append({"id": "actor:" + str(id), "position": Vector3.ZERO, "rotation": Quaternion.IDENTITY, "payload": payload})
        for tick in range(2400):
            for id in range(30):
                actors[id]["position"] = Vector3(id * 0.5 + sin(tick * 0.01), 0, -tick * 0.01)
                actors[id]["rotation"] = Quaternion(Vector3.UP, tick * 0.02)
            var time_us := roundi(tick * 1000000.0 / 30)
            var start := Time.get_ticks_usec()
            var accepted := recorder.record_frame(time_us, actors)
            var elapsed := Time.get_ticks_usec() - start
            if not accepted:
                failed += 1
                print("[FAIL] capture benchmark: ", recorder.last_error)
                break
            if tick >= 600:
                file.store_csv_line(PackedStringArray([OS.get_environment("CQB_BENCH_VARIANT"), OS.get_environment("CQB_BENCH_REPEAT"), label, str(tick - 600), str(time_us), str(elapsed)]))
        var snapshot := recorder.snapshot()
        var digest := HashingContext.new()
        digest.start(HashingContext.HASH_SHA256)
        digest.update(var_to_bytes(snapshot))
        manifest["cases"].append({"case": label, "snapshot_sha256": digest.finish().hex_encode(), "retained_frames": snapshot.get("frames", []).size()})
    file.close()
    var report := FileAccess.open(directory.path_join("capture.json"), FileAccess.WRITE)
    report.store_string(JSON.stringify(manifest))
    report.close()
    print("REPLAY-CAPTURE-BENCH measured=3600 failed=", failed)
    quit(1 if failed else 0)
