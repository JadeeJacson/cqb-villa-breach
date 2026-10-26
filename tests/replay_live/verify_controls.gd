extends Node
## Real production controller/player/camera/visual serializer with native nodes.
## Only EventBus and UI factories are explicit fixtures; NOT whole-game acceptance.
const Live = preload("res://scripts/replay/live_replay.gd")
const Player = preload("res://scripts/replay/replay_player.gd")
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
const ViewCamera = preload("res://scripts/replay/replay_camera.gd")
const Store = preload("res://scripts/replay/replay_file.gd")
var checks := 0
var failed := 0
class Mission:
    extends Node3D
    var player: Node3D
    var results: Node
class FixturePlayer:
    # Production players always expose a weapon manager with a viewmodel holder;
    # the recorder captures that holder as a dedicated viewmodel actor.
    extends Node3D
    var weapon_mgr: Node
class FixtureWeaponManager:
    extends Node
    var vm: Node
class FixtureViewModel:
    extends Node
    var holder: Node3D
func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()
func run() -> void:
    steps()
    camera_contract()
    await controller()
    print("REPLAY-CONTROLS checks=",checks," failed=",failed)
    get_tree().quit(1 if failed else 0)
func steps() -> void:
    var player := Player.new()
    check(player.step_frame(1).is_empty(),"empty step rejected")
    var recorder := Recorder.new()
    recorder.begin()
    recorder.record_frame(0,[])
    recorder.record_event(50000,"shot","view.camera",PackedByteArray([1]))
    recorder.record_frame(100000,[])
    recorder.record_frame(300000,[])
    check(player.load_tape(recorder.snapshot()),"gapped valid tape loads")
    player.play()
    check(player.step_frame(1).time_us == 100000,"step uses recorded time, not 33333")
    check(not player.playing,"stepping pauses")
    check(player.step_frame(1).time_us == 300000,"next gap exact")
    check(player.step_frame(1).time_us == 300000,"last frame clamps")
    check(player.step_frame(-1).time_us == 100000,"reverse recorded time exact")
    check(player.step_frame(-1).time_us == 0,"reverse first frame")
    check(player.step_frame(-1).time_us == 0,"first frame clamps")
    player.seek_us(50000)
    check(player.step_frame(1).time_us == 100000,"forward from interpolated cursor")
    player.seek_us(50000)
    check(player.step_frame(-1).time_us == 0,"back from interpolated cursor")
    player.play()
    check(player.step_frame(0).is_empty() and player.playing,"invalid direction preserves transport")
    check(player.advance_us(0).time_us == 0,"invalid direction preserves cursor")
    var sample := player.step_frame(1)
    check(sample.events.is_empty(),"stepping does not emit crossed transient shot")
    check(player.set_speed(0.5),"speed accepted")
    player.step_frame(1)
    check(player.speed == 0.5,"stepping preserves selected speed")
    recorder.begin()
    for tick in range(601):
        recorder.record_frame(tick*33333,[])
    var tape := recorder.snapshot()
    check(tape.start_us > tape.frames[0][0],"fixture has hidden anchor")
    player.load_tape(tape)
    check(player.step_frame(-1).time_us == tape.start_us,"reverse cannot expose hidden anchor")
    var next := player.step_frame(1)
    check(next.time_us > tape.start_us,"forward from non-sampled visible start")
    check(player.step_frame(-1).time_us == tape.start_us,"reverse returns visible start")
    var offset := 7200000000
    for frame in tape.frames: frame[0] += offset
    tape.start_us += offset
    tape.end_us += offset
    check(player.load_tape(tape),"int64 timeline loads")
    check(player.step_frame(1).time_us > offset,"step retains int64 session timestamp")
    recorder.begin()
    recorder.record_frame(0,[])
    player.load_tape(recorder.snapshot())
    check(player.step_frame(1).time_us == 0 and player.step_frame(-1).time_us == 0,"single-frame steps safe")
func camera_contract() -> void:
    var camera := ViewCamera.new()
    check(camera.observe(Vector3(1,2,3),Quaternion.IDENTITY,PackedByteArray()),"legacy empty camera payload accepted")
    check(camera.fov == 75.0,"legacy FOV explicit")
    var payload := ViewCamera.pack_fov(47.5)
    check(payload.size() == 4,"FOV payload bounded four bytes")
    check(camera.observe(Vector3(4,5,6),Quaternion.IDENTITY,payload),"recorded FOV accepted")
    check(camera.fov == 47.5 and camera.pose.origin == Vector3(4,5,6),"recorded pose and ADS FOV reproduced")
    for bad in [NAN,INF,0.0,180.0]:
        check(ViewCamera.pack_fov(bad).is_empty(),"invalid FOV encoder rejects")
    var before := camera.pose
    for bad in [PackedByteArray([1]),PackedByteArray([0,0,192,127]),PackedByteArray([0,0,0,0])]:
        check(not camera.observe(Vector3(99,99,99),Quaternion.IDENTITY,bad),"invalid FOV rejects")
        check(camera.pose == before and camera.recorded_pose == before,"invalid camera atomic")
    check(not camera.observe(Vector3(INF,0,0),Quaternion.IDENTITY,payload),"nonfinite pose rejected")
    check(not camera.observe(Vector3.ZERO,Quaternion(0,0,0,0),payload),"zero rotation rejected")
    check(not camera.move_local(Vector3.FORWARD,1.0),"recorded mode cannot free-fly")
    check(not camera.turn(Vector2.ONE),"recorded mode cannot rotate")
    camera.set_free(true)
    check(camera.move_local(Vector3.FORWARD,0.5),"free translation allowed")
    check(is_equal_approx(camera.pose.origin.distance_to(before.origin),2.0),"free speed four m/s")
    var free_pose := camera.pose
    camera.observe(Vector3(10,20,30),Quaternion.IDENTITY,ViewCamera.pack_fov(90))
    check(camera.pose == free_pose,"recorded progression does not reset free view")
    check(camera.recorded_pose.origin == Vector3(10,20,30),"follow target still updates while free")
    check(camera.turn(Vector2(100,10000)),"free rotation allowed")
    check(camera.pose.basis.is_finite(),"pitch clamped away from singularity")
    var stable := camera.pose
    check(not camera.turn(Vector2(NAN,0)) and camera.pose == stable,"bad mouse delta atomic")
    check(not camera.move_local(Vector3(NAN,0,0),0.1) and camera.pose == stable,"bad movement atomic")
    check(not camera.move_local(Vector3.ONE,INF) and camera.pose == stable,"bad time atomic")
    check(not camera.move_local(Vector3.ONE,-1) and camera.pose == stable,"negative time rejected")
    camera.set_free(false)
    check(camera.pose.origin == Vector3(10,20,30) and camera.fov == 90,"follow reattaches latest pose and lens")
    camera.set_free(true)
    camera.move_local(Vector3(1,0,-1),1.0)
    check(is_equal_approx(camera.pose.origin.distance_to(Vector3(10,20,30)),4.0),"diagonals normalized")
    check(camera.start_follow(Vector3(10,20,30)),"third-person follow starts from free view")
    check(camera.free_mode and camera.follow_mode,"follow is a free-camera variant, never the recorded lens")
    check(is_equal_approx(camera.pose.origin.distance_to(Vector3(10,20,30)),camera.follow_distance),"follow starts at orbit distance")
    check((camera.pose.basis * Vector3.FORWARD).dot((Vector3(10,20,30)-camera.pose.origin).normalized()) > 0.99,"follow camera aims at the player")
    camera.update_follow(Vector3(12,20,28))
    check(is_equal_approx(camera.pose.origin.distance_to(Vector3(12,20,28)),camera.follow_distance),"follow tracks a moving player")
    var orbited := camera.pose
    check(camera.orbit(Vector2(400.0,700.0)) and camera.pose != orbited,"drag orbits the camera")
    check(camera.follow_mode and camera.pose.basis.is_finite(),"orbit stays third person and clamped away from singularity")
    var stable_follow := camera.pose
    check(not camera.orbit(Vector2(NAN,0)) and camera.pose == stable_follow,"bad orbit delta atomic")
    var zoomed_out := camera.follow_distance
    check(camera.zoom(1) and camera.follow_distance < zoomed_out,"wheel zoom pulls closer")
    var zoomed_in := camera.follow_distance
    check(camera.zoom(-2) and camera.follow_distance > zoomed_in,"zoom out reverses")
    check(not camera.zoom(0),"zero zoom step rejected")
    check(not camera.start_follow(Vector3(INF,0,0)) and camera.follow_mode,"invalid follow target atomic")
    check(camera.turn(Vector2(120.0,0.0)) and not camera.follow_mode,"mouse turn detaches follow in place")
    check(camera.move_local(Vector3.FORWARD,0.25) and not camera.follow_mode,"WASD free-fly after detaching third person")
    check(camera.adjust_fly_speed(1) and is_equal_approx(camera.fly_speed,5.0),"wheel steps fly speed 25 percent")
    check(not camera.adjust_fly_speed(0),"zero speed step rejected")
    camera.adjust_fly_speed(-1)
    camera.start_follow(Vector3.ZERO)
    camera.set_free(false)
    check(not camera.follow_mode and not camera.free_mode and camera.pose.origin == Vector3(10,20,30),"leaving follow restores the recorded view")
func controller() -> void:
    var mission := Mission.new()
    get_tree().root.add_child(mission)
    var actor := Node3D.new()
    mission.add_child(actor)
    actor.add_to_group("enemies")
    actor.position = Vector3(2,0,-4)
    var mesh := MeshInstance3D.new()
    mesh.mesh = BoxMesh.new()
    actor.add_child(mesh)
    var static_instances := MultiMeshInstance3D.new()
    static_instances.name = "RecordedStaticMultiMesh"
    static_instances.multimesh = MultiMesh.new()
    static_instances.multimesh.transform_format = MultiMesh.TRANSFORM_3D
    static_instances.multimesh.mesh = BoxMesh.new()
    static_instances.multimesh.instance_count = 2
    static_instances.multimesh.set_instance_transform(0,Transform3D.IDENTITY)
    static_instances.multimesh.set_instance_transform(1,Transform3D(Basis.IDENTITY,Vector3(3,0,0)))
    mission.add_child(static_instances)
    mission.player = FixturePlayer.new()
    mission.add_child(mission.player)
    var manager := FixtureWeaponManager.new()
    var view_model := FixtureViewModel.new()
    view_model.holder = Node3D.new()
    view_model.add_child(view_model.holder)
    manager.vm = view_model
    manager.add_child(view_model)
    mission.player.weapon_mgr = manager
    mission.player.add_child(manager)
    var live_camera := Camera3D.new()
    mission.player.add_child(live_camera)
    live_camera.fov = 52
    live_camera.make_current()
    var live := Live.new()
    mission.add_child(live)
    live.set_process(false)
    check(not live.handle_shortcut(KEY_SPACE),"closed replay does not swallow gameplay input")
    live.begin()
    check(live.recording and live.tracks.size() == 3,"real controller captures actor, player rig, and viewmodel holder")
    live.clock_us = 33333
    actor.position.x += 1
    live_camera.fov = 44
    live._capture()
    live.freeze()
    check(not live.tape.is_empty() and live.last_error.is_empty(),"real controller freezes valid tape")
    var actor_state := actor.transform
    var stored := Store.new()
    var file := OS.get_environment("CQB_REPLAY_QA").path_join("live-controls.vbreplay")
    check(stored.save_tape(file,live.tape),"camera payload stores in existing object-free format")
    check(stored.load_tape(file) == live.tape,"camera data roundtrip exact; session prototypes still required")
    get_tree().paused = false
    Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
    var initial_mouse_mode := Input.mouse_mode
    check(live.open(),"production overlay opens")
    check(get_tree().paused,"live game paused")
    check(live.camera.fov == 52,"first camera lens reproduced")
    check(live.camera.transform != live_camera.transform or live.camera.fov != live_camera.fov,"replay not reading current live camera")
    check(live.world.find_child("RecordedStaticMultiMesh",true,false) is MultiMeshInstance3D,"static MultiMesh preserved")
    check(not live.open(),"double-open refused")
    check(live.handle_shortcut(KEY_RIGHT),"right shortcut handled")
    check(not live.playback.playing and live.camera.fov == 44,"step pauses and updates recorded FOV")
    check(live.handle_shortcut(KEY_LEFT) and live.camera.fov == 52,"left shortcut seeks earlier lens")
    live.cycle_speed()
    check(live.playback.speed == 2.0,"speed cycle 1 to 2")
    live.cycle_speed()
    live.cycle_speed()
    check(live.playback.speed == 0.25,"speed cycle wraps 4 to quarter")
    live.toggle_camera()
    check(live.view_camera.free_mode,"production switches free view")
    live.view_camera.move_local(Vector3.FORWARD,0.5)
    var free_pose: Transform3D = live.view_camera.pose
    live.step_playback(1)
    check(live.camera.transform == free_pose,"scrubbing preserves free camera")
    live.toggle_camera()
    check(not live.view_camera.free_mode and live.camera.fov == 44,"follow mode restores latest recorded lens")
    check(actor.transform == actor_state and live_camera.fov == 44,"playback controls leave live world unchanged")
    check(not live.handle_shortcut(KEY_F),"unrelated shortcut unconsumed")
    live.handle_shortcut(KEY_HOME)
    check(live.playback.playing and live.camera.fov == 52,"home restarts from visible beginning")
    var key := InputEventKey.new()
    key.physical_keycode = KEY_RIGHT
    key.pressed = true
    Input.parse_input_event(key)
    Input.flush_buffered_events()
    await get_tree().process_frame
    await get_tree().process_frame
    check(not live.playback.playing and live.camera.fov == 44,"actual input dispatch reaches production step: playing=%s fov=%s" % [live.playback.playing,live.camera.fov])
    key = InputEventKey.new()
    key.physical_keycode = KEY_ESCAPE
    key.pressed = true
    Input.parse_input_event(key)
    Input.flush_buffered_events()
    await get_tree().process_frame
    await get_tree().process_frame
    check(live.view == null and not get_tree().paused,"escape closes and restores running state")
    check(Input.mouse_mode == initial_mouse_mode,"prior mouse mode restored exactly")
    check(live.camera == null and live.status == null and not live.playback.playing,"closed pointers and transport cleaned")
    live.close()
    check(not get_tree().paused,"double-close harmless")
    get_tree().paused = true
    check(live.open(),"reopen while already paused")
    live._playback_failed("test invalid layout")
    check(not live.playback.playing and live.status.text.contains("test invalid layout"),"explicit playback failure, not fake success")
    live.restart_playback()
    check(not live.playback.playing,"error cannot be bypassed by restart")
    live.close()
    check(get_tree().paused,"original paused state preserved")
    get_tree().paused = false
    live_camera.free()
    actor.free()
    check(live.open(),"session puppet playback independent of removed live actor/camera")
    live.step_playback(1)
    check(live.camera.fov == 44,"removed source lens still reproduced")
    live.close()
    mission.free()
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    await get_tree().process_frame