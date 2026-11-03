extends Node
## Actual mission observer. Never emits combat signals or writes live actor state.
## Full-session disk chunks plus validated inert prototypes; same installed build.
##
## 【三代关系定版，P4-4 S1】回放共三层：核心层（replay_format/recorder/file/
## player，格式地基）→ 本类（live：整局分片 + 逐骨骼视觉存档，兼容代）→
## tactical_replay.gd（extends 本类，20Hz 语义快照，**生产默认**）。
## 生产装配点在 main.gd：默认装 tactical；Engine meta
## `cqb_replay_legacy_detail` 为真才装本类——该开关**没有任何玩家入口**，
## 只有回归用它钉住兼容代的字节契约，是测试专用、不是隐藏设置。
## 本类自此冻结：新能力一律进 tactical 代或核心层，不再往兼容代加。
const Recorder = preload("res://scripts/replay/replay_recorder.gd")
const Playback = preload("res://scripts/replay/replay_player.gd")
const Track = preload("res://scripts/replay/live_visual_track.gd")
const ViewCamera = preload("res://scripts/replay/replay_camera.gd")
const Session = preload("res://scripts/replay/replay_session.gd")
const SessionPlayback = preload("res://scripts/replay/replay_session_player.gd")
const Archive = preload("res://scripts/replay/replay_visual_archive.gd")
var session = Session.new()
var session_playback = SessionPlayback.new()
var saved_path := ""
## 本局身份账（P4-4 S2）：finish 时写进 session 清单 meta——回放库靠它认出
## 「哪张图、哪种玩法、什么结果」，不再只有时间戳目录名。_finished 先于
## freeze 到达时填结果；阵亡路径由 _on_player_died 填（两条路都赶在定稿前）。
var _end_meta := {}
var static_root: Node3D
var session_ready := false
var playback_is_session := false
const Ui = preload("res://scripts/ui/ui_kit.gd")
var recorder = Recorder.new()
var playback = Playback.new()
var view_camera = ViewCamera.new()
var camera_button: Button
var speed_button: Button
var xray_button: Button
var _actor_xray := false
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _free_look := false
var _orbit_drag := false
var _player_anchor := Vector3.ZERO
var _player_anchor_valid := false
var _playback_error := ""
var tracks: Dictionary = {}
var _actor_tracks := {}
var _revision := 0
var tape: Dictionary = {}
var last_error := ""
var recording := false
var clock_us := 0
var view: CanvasLayer
var viewport: SubViewport
var world: Node3D
var camera: Camera3D
var vm_camera: Camera3D
var vm_overlay: TextureRect
var slider: HSlider
var status: Label
var _updating := false
var _was_paused := false
var _main_3d_disabled := false
var _suspended_viewports := {}
var _time_remainder := 0.0
var capture_count := 0
var capture_total_us := 0
var capture_peak_us := 0

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    # Sampling at end of ordinary actor processing preserves final IK/bone poses.
    process_priority = 1000
    EventBus.run_started.connect(begin)
    EventBus.player_died.connect(_on_player_died)
    EventBus.run_finished.connect(_finished)

func begin() -> void:
    close()
    _clear_tracks()
    tape = {}
    saved_path = ""
    _end_meta = {}
    session_ready = false
    playback_is_session = false
    if is_instance_valid(static_root): static_root.free()
    static_root = Node3D.new()
    static_root.name = "Static"
    clock_us = 0
    capture_count = 0
    capture_total_us = 0
    capture_peak_us = 0
    _time_remainder = 0.0
    last_error = ""
    recorder.begin({"source":"production.mission", "pose":"live.skeleton.v1"})
    if not session.begin():
        _fail(session.last_error)
        return
    recording = true
    _capture()
    var excluded := {}
    for track in tracks.values():
        if is_instance_valid(track.source): excluded[track.source.get_instance_id()] = true
    _static_visuals(get_parent(), static_root, excluded)

func _process(delta: float) -> void:
    if view != null:
        _move_camera(delta)
        _show_sample(playback.advance_us(roundi(delta * 1000000.0)))
    if not recording or get_tree().paused:
        return
    # Simulation clock, including actual death slow motion, never wall-clock jumps.
    _time_remainder += delta * 1000000.0
    var step := floori(_time_remainder)
    _time_remainder -= step
    clock_us += step
    if recorder.should_sample(clock_us):
        _capture()

func _actors() -> Array[Node3D]:
    var result: Array[Node3D] = []
    for group in ["enemies", "buddies", "hostages", "doors", "evidence"]:
        for actor in get_tree().get_nodes_in_group(group):
            if actor is Node3D and get_parent().is_ancestor_of(actor) and not actor.is_queued_for_deletion():
                result.append(actor)
    var live_player: Node3D = get_parent().get("player")
    if is_instance_valid(live_player):
        result.append(live_player)
        if live_player.weapon_mgr != null and live_player.weapon_mgr.vm != null:
            result.append(live_player.weapon_mgr.vm.holder)
    _transient_actors(get_parent(), result)
    return result

func _transient_actors(node: Node, result: Array[Node3D]) -> void:
    for child in node.get_children():
        if child == self: continue
        if child is Throwable or (child is RigidBody3D and child.has_meta("pickup_grip")) or child.is_in_group("charges") or child.is_in_group("blood_pool") or child.is_in_group("blood_spatter"):
            if child is Node3D and not child.is_queued_for_deletion() and not result.has(child): result.append(child)
        else:
            _transient_actors(child, result)

func _capture() -> void:
    var began := Time.get_ticks_usec()
    _collect_frame()
    var elapsed := Time.get_ticks_usec() - began
    capture_count += 1
    capture_total_us += elapsed
    capture_peak_us = maxi(capture_peak_us, elapsed)

func _collect_frame() -> void:
    var rows: Array = []
    for actor in _actors():
        var actor_key := actor.get_instance_id()
        var id: String = _actor_tracks.get(actor_key, "")
        if id.is_empty() or not tracks[id].layout_matches(actor):
            _revision += 1
            var role := "viewmodel" if actor == get_parent().player.weapon_mgr.vm.holder else "live"
            id = "%s_%d_%d" % [role, actor_key, _revision]
            _actor_tracks[actor_key] = id
            if tracks.size() >= 128:
                _fail("session visual prototype budget")
                return
            var track = Track.new()
            track.build(actor)
            tracks[id] = track
        var payload: PackedByteArray = tracks[id].capture()
        if payload.is_empty():
            _fail(tracks[id].last_error)
            return
        rows.append({"id":id,"position":actor.global_position,"rotation":actor.global_basis.get_rotation_quaternion(),"payload":payload})
    var p: Node3D = get_parent().get("player")
    if is_instance_valid(p):
        var cam := p.get_viewport().get_camera_3d()
        if cam != null:
            rows.append({"id":"view.camera", "position":cam.global_position,"rotation":cam.global_basis.get_rotation_quaternion(),"payload":ViewCamera.pack_fov(cam.fov)})
    if not recorder.record_frame(clock_us, rows):
        _fail(recorder.last_error)
    elif session.should_flush(clock_us) and not session.append_chunk(recorder.snapshot()):
        _fail(session.last_error)

func _fail(reason: String) -> void:
    recording = false
    tape = {}
    last_error = reason
    session_ready = false
    # Explicit state, not a fake successful replay or silent partial frame.
    print("[LIVE-REPLAY] unavailable: ", reason)

func _on_player_died() -> void:
    _end_meta["result"] = "失败（阵亡）"
    freeze()


## 清单元数据：三键兼容账（engine/source/visual，旧校验认它们）+ 身份账。
## 值全是短字符串、总键数远低于格式上限 16（replay_session.validate）。
## GameState 走懒解析：隔离契约工程里没有这个 autoload，缺了就只写兼容账，
## 不许因为记账把回放本身弄崩（专项门禁 run_controls_isolated 钉着这条）。
func _session_meta() -> Dictionary:
    var meta := {"engine": Engine.get_version_info().string, "source": "production.mission", "visual": "silent.same-build.v1"}
    var gs: Node = get_node_or_null("/root/GameState")
    if gs != null and gs.has_method("mission_name"):
        meta["mission"] = gs.mission_name()
        meta["op"] = gs.op_name()
        meta["difficulty"] = gs.diff_name()
        meta["variant"] = gs.variant_name()
    for k in _end_meta:
        meta[k] = _end_meta[k]
    return meta


func freeze() -> void:
    if not recording:
        return
    # Final legal sample includes the actual death pose. No transient events are emitted.
    clock_us = maxi(clock_us, int(recorder.snapshot().get("end_us", 0)) + 33333)
    _capture()
    recording = false
    if last_error.is_empty():
        tape = recorder.snapshot()
        if not session.append_chunk(tape, true):
            _fail(session.last_error)
            return
        var composite := Node3D.new()
        composite.name = "ReplayWorld"
        composite.add_child(static_root)
        for id in tracks:
            tracks[id].puppet.name = id
            composite.add_child(tracks[id].puppet)
        var archive := Archive.new()
        var graph := archive.encode(composite)
        composite.remove_child(static_root)
        for track in tracks.values(): composite.remove_child(track.puppet)
        composite.free()
        if graph.is_empty() or not session.finish({"world": graph}, _session_meta()):
            # Preserve the v1 death buffer even when the full archive is unavailable.
            last_error = "full session not saved: " + archive.last_error + session.last_error
            print("[LIVE-REPLAY] ", last_error)
            return
        saved_path = session.directory.path_join("session.cqbs")
        session_ready = session_playback.load_session(session)
        Session.prune_library()

func _finished(result: Dictionary) -> void:
    if not result.is_empty():
        _end_meta["result"] = "胜利" if bool(result.get("won", false)) else "失败"
        _end_meta["rank"] = String(result.get("rank", ""))
    if recording:
        freeze()
    var results: Node = get_parent().get("results")
    if results != null:
        results.set_replay_available(not tape.is_empty())

func open() -> bool:
    if view != null: return false
    if session_ready:
        playback = session_playback
        playback_is_session = true
    else:
        playback = Playback.new()
        playback_is_session = false
        if tape.is_empty() or not playback.load_tape(tape): return false
    _was_paused = get_tree().paused
    _main_3d_disabled = get_viewport().disable_3d
    _pause_scene_viewports(get_parent())
    get_viewport().disable_3d = true # Do not draw the paused mission behind the opaque replay UI.
    _mouse_mode_before = Input.mouse_mode
    _free_look = false
    _orbit_drag = false
    _player_anchor_valid = false
    _playback_error = ""
    view_camera = ViewCamera.new()
    get_tree().paused = true
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
    view = CanvasLayer.new()
    view.layer = 90
    add_child(view)
    var panel := Control.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    view.add_child(panel)
    var background := ColorRect.new()
    background.color = Color(0.015,0.02,0.03)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    panel.add_child(background)
    var container := SubViewportContainer.new()
    container.position = Vector2(24, 70)
    container.size = Vector2(1232, 520)
    container.stretch = true
    if recorder_mode_tactical(): container.stretch_shrink = 2
    container.mouse_filter = Control.MOUSE_FILTER_STOP
    container.gui_input.connect(_camera_input)
    panel.add_child(container)
    viewport = SubViewport.new()
    viewport.size = Vector2i(1232, 520)
    viewport.own_world_3d = true
    viewport.gui_disable_input = true
    container.add_child(viewport)
    world = Node3D.new()
    viewport.add_child(world)
    # Static world was captured at deployment, never copied from the final live state.
    if is_instance_valid(static_root): _static_visuals_root(static_root, world)
    for track in tracks.values():
        world.add_child(track.puppet)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-55,-25,0)
    light.light_energy = 1.5
    light.layers |= 1 << 9
    world.add_child(light)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color(0.06,0.08,0.11)
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color(0.7,0.75,0.85)
    env.environment.ambient_light_energy = 0.7
    world.add_child(env)
    camera = Camera3D.new()
    camera.cull_mask &= ~(1 << 9)
    world.add_child(camera)
    camera.make_current()
    # Match the shipped separate 50-degree first-person layer without live scripts.
    var vm_view := SubViewport.new()
    vm_view.size = Vector2i(1232,520)
    vm_view.transparent_bg = true
    vm_view.world_3d = viewport.world_3d
    vm_view.render_target_update_mode = SubViewport.UPDATE_DISABLED if recorder_mode_tactical() else SubViewport.UPDATE_ALWAYS
    viewport.add_child(vm_view)
    vm_camera = Camera3D.new()
    vm_camera.near = 0.01; vm_camera.far = 6.0; vm_camera.fov = 50.0
    vm_camera.cull_mask = 1 << 9
    vm_view.add_child(vm_camera); vm_camera.make_current()
    vm_overlay = TextureRect.new()
    vm_overlay.position = Vector2(24,70); vm_overlay.size = Vector2(1232,520)
    vm_overlay.texture = vm_view.get_texture()
    vm_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    vm_overlay.stretch_mode = TextureRect.STRETCH_SCALE
    panel.add_child(vm_overlay)
    Ui.label(panel,(("整局回放 · 蓝=自己 绿=队友 红=敌人 黄=人质 · 低画质/无音频" if recorder_mode_tactical() else "整局回放 · 视觉/中性照明/无音频 · 不重放伤害计分") if playback_is_session else "8秒死亡回放 · 整局保存失败：" + last_error),20,Ui.INK,Vector2(24,20),Vector2(1200,36))
    if recorder_mode_tactical():
        xray_button = Ui.button(panel,"角色透视：关",17)
        xray_button.position = Vector2(1060,20); xray_button.size = Vector2(194,36)
        xray_button.pressed.connect(toggle_actor_xray)
    slider = HSlider.new()
    slider.position = Vector2(24,605)
    slider.size = Vector2(1232,24)
    slider.focus_mode = Control.FOCUS_NONE
    slider.min_value = playback.bounds().start_us
    slider.max_value = playback.bounds().end_us
    slider.step = 1
    panel.add_child(slider)
    slider.value_changed.connect(func(value: float) -> void:
        if not _updating:
            playback.pause()
            _show_sample(playback.seek_us(roundi(value))))
    var controls := HBoxContainer.new()
    controls.position = Vector2(24,636)
    controls.add_theme_constant_override("separation",8)
    panel.add_child(controls)
    _button(controls,"播放/暂停",toggle_playback)
    _button(controls,"上一帧",func() -> void: step_playback(-1))
    _button(controls,"下一帧",func() -> void: step_playback(1))
    _button(controls,"从头",restart_playback)
    speed_button = _button(controls,"1× 速度",cycle_speed)
    camera_button = _button(controls,"录制视角",toggle_camera)
    _button(controls,"返回回放库" if tape.is_empty() else "返回结算",close)
    status = Ui.label(panel,"",15,Ui.MUTED,Vector2(24,686),Vector2(1232,26))
    _show_sample(playback.seek_us(playback.bounds().start_us))
    if recorder_mode_tactical():
        _begin_third_person()
        vm_overlay.visible = false
        _show_sample(playback.seek_us(playback.bounds().start_us))
    if _playback_error.is_empty():
        playback.play()
    return true

func open_file(path: String) -> bool:
    if view != null or recording: return false
    var loaded := Session.new()
    if not loaded.load_session(path):
        last_error = loaded.last_error
        return false
    var archive := Archive.new()
    var composite := archive.decode(loaded.visuals.get("world", {}))
    if composite == null:
        last_error = archive.last_error
        return false
    var new_static := composite.get_node_or_null("Static") as Node3D
    if new_static == null:
        composite.free(); last_error = "missing static world"; return false
    var new_tracks := {}
    composite.remove_child(new_static)
    for child in composite.get_children():
        if not child is Node3D: continue
        composite.remove_child(child)
        var track = preload("res://scripts/replay/tactical_track.gd").new() if str(child.name).begins_with("tactical_") else Track.new()
        track.adopt(child)
        new_tracks[str(child.name)] = track
    composite.free()
    _clear_tracks()
    if is_instance_valid(static_root): static_root.free()
    static_root = new_static; tracks = new_tracks; session = loaded
    session_ready = session_playback.load_session(session)
    saved_path = path
    if not session_ready: last_error = session_playback.last_error; return false
    return open()

func _static_visuals_root(root: Node3D, parent: Node3D) -> void:
    var wrapper := Node3D.new()
    wrapper.transform = root.transform
    wrapper.visible = root.visible
    parent.add_child(wrapper)
    _static_visuals(root, wrapper, {})

func _button(parent: Control, text: String, action: Callable) -> Button:
    var button := Ui.button(parent,text,17)
    button.custom_minimum_size = Vector2(158,40)
    button.pressed.connect(action)
    return button

func _static_visuals(n: Node, parent: Node3D, excluded: Dictionary) -> void:
    for child in n.get_children():
        if excluded.has(child.get_instance_id()) or child == self or not child is Node3D:
            continue
        if child is Camera3D or child is Light3D or child is AudioStreamPlayer3D or child is GPUParticles3D or child is CPUParticles3D:
            continue
        var copy: Node3D
        if child is MeshInstance3D:
            var mesh := MeshInstance3D.new()
            mesh.mesh = child.mesh
            mesh.material_override = child.material_override
            for i in child.get_surface_override_material_count():
                mesh.set_surface_override_material(i, child.get_surface_override_material(i))
            copy = mesh
        elif child is MultiMeshInstance3D:
            var multimesh := MultiMeshInstance3D.new()
            multimesh.multimesh = child.multimesh
            multimesh.material_override = child.material_override
            copy = multimesh
        else:
            copy = Node3D.new()
        if child is GeometryInstance3D and copy is GeometryInstance3D:
            copy.layers = child.layers
            copy.cast_shadow = child.cast_shadow
        copy.name = child.name
        copy.transform = child.transform
        copy.visible = child.visible
        parent.add_child(copy)
        _static_visuals(child,copy,excluded)

func _show_sample(sample: Dictionary) -> void:
    if sample.is_empty() or world == null or not _playback_error.is_empty():
        return
    for track in tracks.values():
        track.puppet.visible = false
    for actor in sample.actors:
        if str(actor.id).begins_with("tactical_player_"):
            _player_anchor = actor.position + Vector3.UP * 1.5
            _player_anchor_valid = true
        if actor.id == "view.camera":
            if not view_camera.observe(actor.position, actor.rotation, actor.payload):
                _playback_failed(view_camera.last_error)
                return
        elif tracks.has(actor.id):
            var track = tracks[actor.id]
            if track.apply(actor.payload):
                track.puppet.position = actor.position
                track.puppet.quaternion = actor.rotation
            else:
                _playback_failed(track.last_error)
                return
        else:
            _playback_failed("missing visual prototype: " + actor.id)
            return
    if view_camera.follow_mode and _player_anchor_valid:
        view_camera.update_follow(_player_anchor)
    camera.transform = view_camera.pose
    camera.fov = view_camera.fov
    vm_camera.transform = view_camera.pose
    vm_overlay.visible = not view_camera.free_mode and not recorder_mode_tactical()
    _updating = true
    slider.value = sample.time_us
    _updating = false
    var entities := 0
    for actor in sample.actors:
        if actor.id != "view.camera": entities += 1
    var hint := "Tab 切换视角"
    if view_camera.follow_mode:
        hint = "第三人称:左键拖动旋转 滚轮缩放 WASD切自由飞行"
    elif view_camera.free_mode:
        hint = "自由飞行:右键拖动转向 WASD/QE移动 Shift加速 滚轮调速%.1f米/秒" % view_camera.fly_speed
    status.text = "%.2f / %.2f 秒 · %d 实体 · %.2f× · 空格播放 / ←→逐帧 · %s" % [float(sample.time_us - playback.bounds().start_us)/1000000.0,float(playback.bounds().end_us - playback.bounds().start_us)/1000000.0, entities, playback.speed, hint]

func _playback_failed(reason: String) -> void:
    playback.pause()
    _playback_error = reason
    _free_look = false
    for track in tracks.values():
        if is_instance_valid(track.puppet): track.puppet.visible = false
    status.text = "回放不可用：" + reason + " · 返回结算后可重开"

func toggle_playback() -> void:
    if view == null or not _playback_error.is_empty(): return
    if playback.playing: playback.pause()
    else: playback.play()

func step_playback(direction: int) -> void:
    if view != null and _playback_error.is_empty():
        _show_sample(playback.step_frame(direction))

func restart_playback() -> void:
    if view == null or not _playback_error.is_empty(): return
    _show_sample(playback.seek_us(playback.bounds().start_us))
    if _playback_error.is_empty():
        playback.play()

func cycle_speed() -> void:
    if view == null or not _playback_error.is_empty(): return
    var rates := [0.25,0.5,1.0,2.0,4.0]
    var index := rates.find(playback.speed)
    playback.set_speed(rates[(index + 1) % rates.size()])
    speed_button.text = "%.2f× 速度" % playback.speed

func _begin_third_person() -> void:
    # Third-person default: orbit around the recorded player, facing where they face.
    var target: Vector3 = _player_anchor if _player_anchor_valid else view_camera.recorded_pose.origin
    if not view_camera.start_follow(target):
        view_camera.set_free(true)
    camera_button.text = _camera_mode_label()

func _camera_mode_label() -> String:
    if view_camera.follow_mode:
        return "第三人称跟随"
    if view_camera.free_mode:
        return "自由飞行"
    return "录制视角"

func toggle_camera() -> void:
    if view == null or not _playback_error.is_empty(): return
    if recorder_mode_tactical():
        if view_camera.follow_mode:
            view_camera.set_free(true)
        elif view_camera.free_mode:
            view_camera.set_free(false)
        else:
            _begin_third_person()
    else:
        view_camera.set_free(not view_camera.free_mode)
    _free_look = false
    _orbit_drag = false
    camera_button.text = _camera_mode_label()
    camera.transform = view_camera.pose
    camera.fov = view_camera.fov
    vm_overlay.visible = not view_camera.free_mode and not recorder_mode_tactical()

func _camera_input(event: InputEvent) -> void:
    if view == null or not _playback_error.is_empty(): return
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_RIGHT:
            _free_look = event.pressed and view_camera.free_mode
        elif event.button_index == MOUSE_BUTTON_LEFT:
            _orbit_drag = event.pressed and view_camera.follow_mode
        elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
            var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
            if view_camera.follow_mode:
                view_camera.zoom(step)
            elif view_camera.free_mode:
                view_camera.adjust_fly_speed(step)
    elif event is InputEventMouseMotion:
        if _free_look:
            if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
                view_camera.turn(event.relative)
            else:
                _free_look = false
        elif _orbit_drag:
            if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
                view_camera.orbit(event.relative)
            else:
                _orbit_drag = false

func _move_camera(delta: float) -> void:
    if view == null or not _playback_error.is_empty(): return
    var direction := Vector3(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
    if direction == Vector3.ZERO:
        return
    # WASD works without holding a mouse button; any movement detaches third-person follow.
    if view_camera.follow_mode:
        view_camera.set_free(true)
        camera_button.text = _camera_mode_label()
    if not view_camera.free_mode:
        return
    view_camera.move_local(direction, minf(delta, 1.0), Input.is_physical_key_pressed(KEY_SHIFT))

func handle_shortcut(keycode: int) -> bool:
    if view == null: return false
    match keycode:
        KEY_ESCAPE: close()
        KEY_SPACE: toggle_playback()
        KEY_LEFT: step_playback(-1)
        KEY_RIGHT: step_playback(1)
        KEY_HOME: restart_playback()
        KEY_TAB: toggle_camera()
        KEY_MINUS: cycle_speed()
        _: return false
    return true

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
        _free_look = false
    if event is InputEventKey and event.pressed and not event.echo:
        var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
        if handle_shortcut(key):
            get_viewport().set_input_as_handled()

func close() -> void:
    if view == null:
        return
    if _actor_xray:
        for track in tracks.values(): _proxy_depth(track.puppet,false)
    for track in tracks.values():
        if track.puppet.get_parent() != null:
            track.puppet.get_parent().remove_child(track.puppet)
    playback.pause()
    _free_look = false
    _orbit_drag = false
    camera_button = null
    speed_button = null
    xray_button = null
    _actor_xray = false
    camera = null
    vm_camera = null
    vm_overlay = null
    slider = null
    status = null
    view.queue_free()
    view = null
    viewport = null
    world = null
    get_tree().paused = _was_paused
    get_viewport().disable_3d = _main_3d_disabled
    for source_view in _suspended_viewports:
        if is_instance_valid(source_view): source_view.render_target_update_mode = _suspended_viewports[source_view]
    _suspended_viewports.clear()
    Input.set_mouse_mode(_mouse_mode_before)

func _clear_tracks() -> void:
    for track in tracks.values():
        track.dispose()
    tracks.clear()
    _actor_tracks.clear()
    _revision = 0

func _exit_tree() -> void:
    close()
    _clear_tracks()
    if is_instance_valid(static_root): static_root.free()

func recorder_mode_tactical() -> bool:
    for id in tracks:
        if str(id).begins_with("tactical_"): return true
    return false

func toggle_actor_xray() -> void:
    if view == null or not recorder_mode_tactical(): return
    _actor_xray = not _actor_xray
    for id in tracks:
        var track = tracks[id]
        if str(id).begins_with("tactical_") and track.category in ["player","buddy","enemy","hostage"]: _proxy_depth(track.puppet,_actor_xray)
    xray_button.text = "角色透视：开" if _actor_xray else "角色透视：关"

func _proxy_depth(node: Node, enabled: bool) -> void:
    if node is MeshInstance3D and node.material_override is StandardMaterial3D:
        node.material_override.no_depth_test = enabled
    for child in node.get_children(): _proxy_depth(child,enabled)

func _pause_scene_viewports(node: Node) -> void:
    if node == self: return
    if node is SubViewport:
        _suspended_viewports[node] = node.render_target_update_mode
        node.render_target_update_mode = SubViewport.UPDATE_DISABLED
    for child in node.get_children(): _pause_scene_viewports(child)
