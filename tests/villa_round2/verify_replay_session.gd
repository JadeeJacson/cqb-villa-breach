extends Node
const Session = preload("res://scripts/replay/replay_session.gd")
const PlayerCore = preload("res://scripts/replay/replay_session_player.gd")
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
const Visual = preload("res://scripts/replay/replay_visual_archive.gd")
var checks := 0
var failures := 0
func check(value: bool, label: String) -> void:
    checks += 1
    if not value: failures += 1; print("[FAIL] ", label)
func _ready() -> void:
    call_deferred("_run")
func _run() -> void:
    var root := Node3D.new(); root.name = "World"
    var mesh := MeshInstance3D.new(); mesh.name = "Box"; mesh.mesh = BoxMesh.new(); root.add_child(mesh)
    var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.2, 0.5, 0.7); mesh.material_override = mat
    var sk := Skeleton3D.new(); sk.name = "Skeleton"; root.add_child(sk)
    sk.add_bone("Root"); sk.add_bone("Child"); sk.set_bone_parent(1, 0)
    var arch := Visual.new()
    var data := arch.encode(root)
    check(not data.is_empty(), "object-free real box/skeleton encode: " + arch.last_error)
    check(arch.validate(data).is_empty(), "schema accepts valid geometry: " + arch.validate(data))
    var inert := arch.decode(data)
    check(inert != null, "independent visual graph decode: " + arch.last_error)
    if inert != null:
        check(inert.get_child(0) is MeshInstance3D and inert.get_child(0).mesh is ArrayMesh, "embedded geometry, no placeholder capsule")
        check(inert.get_child(1).get_bone_count() == 2 and inert.get_child(1).get_bone_parent(1) == 0, "actual bone topology reconstructed")
        check(inert.get_script() == null and inert.get_child(0).get_script() == null, "no script loaded")
    var invalid := data.duplicate(true); invalid.nodes[1].parent = 1
    check(not arch.validate(invalid).is_empty(), "self-parent graph rejected")
    invalid = data.duplicate(true); invalid.nodes[0].kind = "CharacterBody3D"
    check(not arch.validate(invalid).is_empty(), "physics type rejected")
    invalid = data.duplicate(true); invalid.resources.append({"kind": "script", "path": "res://scripts/main.gd"})
    check(not arch.validate(invalid).is_empty(), "script resource rejected")
    var session := Session.new()
    check(session.begin(), "new unique session directory")
    var recorder := Recorder.new(); recorder.begin({"source": "test"})
    for i in 1001:
        var at := i * 33333
        var ok: bool = recorder.record_frame(at, [{"id": "actor", "position": Vector3(float(i), 1, 2), "rotation": Quaternion.IDENTITY}])
        check(ok, "frame " + str(i))
        check(session.append_chunk(recorder.snapshot()), "incremental flush " + str(i) + ": " + session.last_error)
    check(session.append_chunk(recorder.snapshot(), true), "final partial chunk")
    check(session.index.size() >= 6, "whole 33 seconds is stored, not final 8 seconds")
    check(session.finish({"world": data}, {"build": "test"}), "atomic manifest: " + session.last_error)
    var saved := session.directory.path_join("session.cqbs")
    var loaded := Session.new()
    check(loaded.load_session(saved), "fresh session load validates every file: " + loaded.last_error)
    var player := PlayerCore.new()
    var admitted: bool = player.load_session(loaded)
    check(admitted, "continuous player starts at deployment")
    if not admitted:
        if inert != null: inert.free()
        root.free()
        print("[REPLAY-SESSION-DONE] checks=%d failures=%d" % [checks, failures])
        AudioManager.request_quit(1); return
    check(player.bounds().start_us == 0 and player.bounds().end_us == 33333000, "64-bit whole-match bounds")
    for i in [0, 1, 150, 151, 300, 500, 999, 1000, 1, 0]:
        var sample: Dictionary = player.seek_us(i * 33333)
        check(not sample.is_empty() and sample.actors[0].position.is_equal_approx(Vector3(i,1,2)), "random/reverse seek actual sample " + str(i))
    player.seek_us(151 * 33333)
    check(player.step_frame(-1).time_us == 150 * 33333, "reverse chunk-boundary step")
    check(player.step_frame(1).time_us == 151 * 33333, "forward chunk-boundary step")
    player.seek_us(0); player.set_speed(0.25); player.play()
    for i in 100: player.advance_us(10001)
    check(player.advance_us(0).time_us == 250025, "fractional playback partition invariance")
    player.pause(); var fixed: int = player.advance_us(0).time_us
    check(player.advance_us(1000000).time_us == fixed, "pause freezes cursor")
    var before := player.bounds()
    invalid = {"format": "cqb.session", "version": 1, "chunks": loaded.index.duplicate(true), "visuals": {"world": data}, "meta": {}}
    invalid.chunks[0].start = 1
    check(not loaded.validate(invalid).is_empty(), "missing deployment rejected")
    # A file with a valid manifest but missing a middle chunk is NOT a shorter successful replay.
    var path := session.directory.path_join("0002.cqbr")
    DirAccess.rename_absolute(path, path + ".held")
    check(not loaded.load_session(saved) and loaded.last_error.contains("chunk"), "missing chunk fails before viewer")
    check(player.bounds() == before, "failed load does not replace prior metadata")
    DirAccess.rename_absolute(path + ".held", path)
    var original := FileAccess.get_file_as_bytes(saved)
    var bad := original.duplicate(); bad[bad.size()-1] ^= 1
    var file := FileAccess.open(saved + ".bad", FileAccess.WRITE); file.store_buffer(bad); file.close()
    check(not loaded.load_session(saved + ".bad") and loaded.last_error.contains("checksum"), "tampered manifest rejected before decoder")
    if inert != null: inert.free()
    root.free()
    print("[REPLAY-SESSION-DONE] checks=%d failures=%d" % [checks, failures])
    AudioManager.request_quit(0 if failures == 0 else 1)
