extends Node3D
const NightState = preload("res://scripts/tactics/night_vision_state.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("[FAIL] ", label)
func sync() -> void:
    await get_tree().physics_frame
    await get_tree().physics_frame
func _ready() -> void:
    Effects.level_root = self
    var state := NightState.new()
    for i in 90: state.update(0.02, 0.0, 1.0/60.0, 1.0)
    check(state.gain > 8.0 and state.gain < 12.0, "dark gain adapts within bounded range")
    var dark_gain: float = state.gain
    for i in 20: state.update(0.8, 0.0, 1.0/60.0, 1.0)
    check(state.gain < 1.5, "bright-light suppression attacks quickly")
    for i in 10: state.update(0.02, 0.72, 1.0/60.0, 1.0)
    check(state.flash_guard >= 0.72, "flash protection holds at flash strength")
    var flashed_gain: float = state.gain
    state.update(0.02, 0.0, 1.0/60.0, 1.0)
    check(state.flash_guard > 0.7 and state.gain < dark_gain, "flash recovers gradually not instant immunity")
    for i in 240: state.update(0.02, 0.0, 1.0/60.0, 1.0)
    check(state.flash_guard == 0.0 and state.gain > flashed_gain, "dark gain returns after flash")
    var last: float = state.gain
    state.update(NAN, 0.0, 1.0, 1.0)
    check(state.gain == last, "invalid meter sample cannot poison gain")
    state.reset()
    check(state.gain == 1.0 and state.flash_guard == 0.0, "reset clears temporal state")
    var player := Player.new()
    add_child(player)
    player.process_mode = Node.PROCESS_MODE_DISABLED
    var point := Vector3(0.22, 1.44, -6)
    await sync()
    check(player.flashlight_exposure_at(point) > 0.5, "actual lamp illuminates in-cone point")
    check(player.flashlight_exposure_at(Vector3(0, 1.5, 6)) == 0.0, "lamp behind has no evidence")
    check(player.flashlight_exposure_at(Vector3(0, 1.5, -28)) == 0.0, "outside real lamp range has no evidence")
    check(player.flashlight_exposure_at(Vector3(6, 1.5, -3)) == 0.0, "outside actual 33 degree cone has no evidence")
    var wall := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(10, 5, 0.3)
    shape.shape = box
    wall.add_child(shape)
    add_child(wall)
    wall.position = Vector3(0, 1.5, -3)
    await sync()
    check(player.flashlight_exposure_at(point) == 0.0, "wall blocks lamp evidence")
    wall.collision_layer = 4
    await sync()
    check(player.flashlight_exposure_at(point) == 0.0, "closed door blocks lamp evidence")
    wall.position.x = 20
    await sync()
    check(player.flashlight_exposure_at(point) > 0.5, "moving door restores evidence")
    player.flashlight_on = false
    player.night_vision_on = true
    check(player.flashlight_exposure_at(point) == 0.0, "passive NVG cannot illuminate AI")
    check(InputMap.has_action("night_vision") and GameState.bound_key_text("night_vision") == "I", "default NVG physical key registered")
    var press := InputEventAction.new()
    press.action = "night_vision"
    press.pressed = true
    player.night_vision_on = false
    player.call("_unhandled_input", press)
    check(player.night_vision_on, "player input toggles NVG")
    player.call("_unhandled_input", press)
    check(not player.night_vision_on, "player input toggles NVG off")
    check(is_equal_approx(GameState.call("_finite_setting", INF, 0.6, 1.4, 1.0), 1.0), "settings reject nonfinite gain")
    check(is_equal_approx(GameState.call("_finite_setting", "bad", 0.6, 1.4, 1.0), 1.0), "settings reject nonnumeric gain")
    check(is_equal_approx(GameState.call("_finite_setting", 8.0, 0.6, 1.4, 1.0), 1.4), "settings clamp gain")
    GameState.nvg_strength = 1.2
    GameState.nvg_noise = 0.15
    GameState.save_settings()
    GameState.nvg_strength = 1.0
    GameState.nvg_noise = 0.35
    GameState.call("_load_settings")
    check(is_equal_approx(GameState.nvg_strength, 1.2) and is_equal_approx(GameState.nvg_noise, 0.15), "NVG settings round trip")
    var pause := PauseMenu.new()
    add_child(pause)
    check(pause.get_node_or_null("NightVisionSettings") != null, "dedicated settings modal exists")
    var layer := PostFX.new()
    var hud := HUD.new()
    hud.player = player
    add_child(hud)
    hud.process_mode = Node.PROCESS_MODE_DISABLED
    layer.hud = hud
    add_child(layer)
    var previous_deband := get_viewport().use_debanding
    player.night_vision_on = true
    layer.call("_process", 0.1)
    var material: ShaderMaterial = layer.get("_mat")
    check(float(material.get_shader_parameter("nvg")) == 1.0 and layer.layer == 7 and hud.layer == 10, "world and weapon shader stays below legible HUD")
    check(get_viewport().use_debanding == (previous_deband or RenderingServer.get_current_rendering_method() != "gl_compatibility"), "NVG enables supported pre-gain debanding only")
    player.is_dead = true
    layer.call("_process", 0.1)
    check(float(material.get_shader_parameter("nvg")) == 0.0, "death disables amplification")
    check(get_viewport().use_debanding == previous_deband, "NVG disable restores original viewport preference")
    player.is_dead = false
    layer.call("_process", 0.1)
    layer.free()
    check(get_viewport().use_debanding == previous_deband, "active FX teardown restores viewport preference")
    print("[TACTICAL-E-VISION-DONE] checks=%d failures=%d" % [checks, failures])
    Effects.level_root = null
    await AudioManager.request_quit(1 if failures else 0)
