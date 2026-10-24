extends "res://scripts/replay/live_replay.gd"
## Default low-detail tactical mode: 20 Hz semantic snapshots, not visual rigs.
const Proxy = preload("res://scripts/replay/tactical_track.gd")
const FlatWorld = preload("res://scripts/replay/tactical_world.gd")
var _last_sample := -50000
var _cached: Array[Node3D] = []
var _discovery_us := -1000000
var _pending_shots := 0
var setup_us := 0
const MAX_DIAGNOSTIC_SAMPLES := 1024
# Production keeps aggregate counters only; detailed timings are bounded QA opt-in.
var capture_diagnostics := false
var capture_samples := PackedInt64Array()
var _sample_cursor := 0
func _record_diagnostic(elapsed_us: int) -> void:
    if not capture_diagnostics: return
    if capture_samples.size() < MAX_DIAGNOSTIC_SAMPLES:
        capture_samples.append(elapsed_us)
    else:
        capture_samples[_sample_cursor] = elapsed_us
    _sample_cursor = (_sample_cursor + 1) % MAX_DIAGNOSTIC_SAMPLES
# Single bounded worker owns a detached session state; no SceneTree or live actor access.
var _writer: Thread
var _flush_scheduled := 0
var _finalizing := false
var writer_peak_us := 0
func _write_chunk(state: Dictionary, snapshot: Dictionary) -> Dictionary:
    var start := Time.get_ticks_usec()
    var output := Session.new()
    output.directory = state.directory; output.index = state.index
    output.bytes_written = state.bytes; output._last_flush = state.last_flush
    var ok := output.append_chunk(snapshot)
    return {"session":output,"ok":ok,"elapsed":Time.get_ticks_usec()-start}
func _join_writer(wait := false) -> bool:
    if _writer == null: return true
    if _writer.is_alive() and not wait: return true
    var result: Dictionary = _writer.wait_to_finish(); _writer = null
    writer_peak_us = maxi(writer_peak_us,result.elapsed)
    session = result.session
    if not result.ok: _fail(session.last_error); return false
    return true
func _flush_async() -> void:
    if _writer != null:
        _fail("replay disk worker exceeded five-second bounded queue")
        return
    var state := {"directory":session.directory,"index":session.index.duplicate(true),"bytes":session.bytes_written,"last_flush":session._last_flush}
    var snapshot: Dictionary = recorder.snapshot()
    _writer = Thread.new()
    var error := _writer.start(_write_chunk.bind(state,snapshot))
    if error != OK:
        _writer = null; _fail("replay disk worker start: " + str(error)); return
    _flush_scheduled = clock_us
func _exit_tree() -> void:
    _join_writer(true)
    super._exit_tree()
func _ready() -> void:
    super._ready()
    EventBus.stats_shot_fired.connect(_player_shot)
    get_tree().node_added.connect(_node_added)
func _player_shot() -> void:
    if recording: _pending_shots += 1
func _node_added(node: Node) -> void:
    if recording and (node is Player or node is Enemy or node is Buddy or node is Hostage or node is Door or node is Throwable): _add_transient.call_deferred(node)
func _add_transient(node: Node3D) -> void:
    if is_instance_valid(node) and get_parent().is_ancestor_of(node) and not _cached.has(node): _cached.append(node)
func begin() -> void:
    _join_writer(true)
    var start := Time.get_ticks_usec()
    close(); _clear_tracks(); tape = {}; saved_path = ""; session_ready = false; playback_is_session = false
    if is_instance_valid(static_root): static_root.free()
    clock_us = 0; capture_count = 0; capture_total_us = 0; capture_peak_us = 0; _time_remainder = 0.0
    _cached.clear(); _discovery_us = -1000000; _last_sample = -50000; _pending_shots = 0; capture_samples.clear(); _sample_cursor = 0; last_error = ""
    _flush_scheduled = 0; _finalizing = false; writer_peak_us = 0
    recorder.begin({"source":"production.mission","pose":"tactical.v1"})
    if not session.begin(): _fail(session.last_error); return
    recording = true; _capture()
    var excluded := {get_instance_id(): true}
    for actor in _cached:
        if is_instance_valid(actor): excluded[actor.get_instance_id()] = true
    var builder := FlatWorld.new(); static_root = builder.build(get_parent(),excluded)
    if static_root == null: _fail(builder.last_error)
    setup_us = Time.get_ticks_usec()-start
func _actors() -> Array[Node3D]:
    if clock_us - _discovery_us >= 1000000:
        for group in ["enemies","buddies","hostages","doors","evidence","charges"]:
            for actor in get_tree().get_nodes_in_group(group):
                if actor is Node3D and get_parent().is_ancestor_of(actor) and not _cached.has(actor): _cached.append(actor)
        var p: Node3D = get_parent().get("player")
        if is_instance_valid(p) and not _cached.has(p): _cached.append(p)
        _discovery_us = clock_us
    var live: Array[Node3D] = []
    for actor in _cached:
        if is_instance_valid(actor) and not actor.is_queued_for_deletion(): live.append(actor)
    _cached = live
    return _cached
func _capture() -> void:
    if clock_us-_last_sample < 50000: return
    if not _join_writer(): return
    _last_sample = clock_us
    var start := Time.get_ticks_usec() if capture_diagnostics else 0
    super._capture()
    if capture_diagnostics: _record_diagnostic(Time.get_ticks_usec()-start)
func _collect_frame() -> void:
    var rows: Array = []
    for actor in _actors():
        var key := actor.get_instance_id()
        var id: String = _actor_tracks.get(key,"")
        if id.is_empty():
            if tracks.size() >= 128: _fail("tactical historical actor prototype budget"); return
            var track := Proxy.new(); track.build(actor)
            id = "tactical_%s_%d" % [track.category,key]
            _actor_tracks[key] = id; tracks[id] = track
        if actor is Player and _pending_shots > 0:
            tracks[id].shot_pending = true; _pending_shots = 0
        var payload: PackedByteArray = tracks[id].capture()
        if payload.is_empty(): _fail(tracks[id].last_error); return
        var basis := actor.global_basis.orthonormalized()
        if actor is Player: basis = Basis(Vector3.UP,actor._yaw)
        rows.append({"id":id,"position":actor.global_position,"rotation":basis.get_rotation_quaternion(),"payload":payload})
    var p: Node3D = get_parent().get("player")
    if is_instance_valid(p):
        var cam := p.get_viewport().get_camera_3d()
        if cam != null: rows.append({"id":"view.camera","position":cam.global_position,"rotation":cam.global_basis.get_rotation_quaternion(),"payload":ViewCamera.pack_fov(cam.fov)})
    if not recorder.record_frame(clock_us,rows): _fail(recorder.last_error)
    elif not _finalizing and clock_us-_flush_scheduled >= 5000000: _flush_async()
func freeze() -> void:
    # Parent's final capture must advance by our 20 Hz interval, not the old 30 Hz.
    if not _join_writer(true): return
    _finalizing = true
    if recording: clock_us = maxi(clock_us,_last_sample+50000)
    super.freeze()
