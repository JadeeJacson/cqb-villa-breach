extends Node3D
## Actual rendered fixture. Run under Xvfb + real software GL, NOT --headless.
var checks := 0
var failures := 0
var output := ""
var fx: PostFX
var hud: HUD
var player: Player
var meter_rows: Array[Dictionary] = []
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("[FAIL] ", label)
func sample(label: String) -> Image:
    await RenderingServer.frame_post_draw
    var image := get_viewport().get_texture().get_image()
    check(image != null and not image.is_empty(), label + " has actual rendered pixels")
    if image != null:
        check(image.save_png(output.path_join(label + ".png")) == OK, label + " capture saved")
    meter_rows.append({"case": label, "luminance": fx.get("_luminance"), "gain": fx.get("_night").gain})
    return image
func average(image: Image) -> Color:
    var result := Color(0,0,0,0)
    var count := 0
    # Central world area, excluding HUD and weapon.
    for y in range(270, 390, 8):
        for x in range(540, 740, 8):
            result += image.get_pixel(x, y)
            count += 1
    return result / float(count)
func _ready() -> void:
    output = OS.get_environment("CQB_CAPTURE_DIR")
    if output.is_empty() or DisplayServer.get_name() == "headless":
        push_error("Requires CQB_CAPTURE_DIR and an actual graphical renderer")
        get_tree().quit(1)
        return
    DirAccess.make_dir_recursive_absolute(output)
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    Effects.level_root = self
    var environment := WorldEnvironment.new()
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color(0.008, 0.01, 0.012)
    environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color = Color(0.15,0.18,0.21)
    environment.environment.ambient_light_energy = 0.03
    add_child(environment)
    var wall := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(8, 5, 0.2)
    wall.mesh = box
    wall.material_override = Effects.mat(Color(0.42,0.43,0.45))
    add_child(wall)
    wall.position = Vector3(0, 1.5, -5)
    var lamp := OmniLight3D.new()
    lamp.light_energy = 0.03
    lamp.omni_range = 12
    add_child(lamp)
    lamp.position = Vector3(0, 2, -2)
    player = Player.new()
    add_child(player)
    player.flashlight_on = false
    player.flashlight.visible = false
    player.set_physics_process(false)
    player.set_process_unhandled_input(false)
    var enemy := Enemy.new()
    add_child(enemy)
    enemy.position = Vector3(-1, 0, -3.5)
    enemy.rotation.y = PI
    enemy.process_mode = Node.PROCESS_MODE_DISABLED
    hud = HUD.new()
    hud.player = player
    add_child(hud)
    hud.visible = true
    hud.set("_briefing_time", 0.0)
    fx = PostFX.new()
    fx.hud = hud
    add_child(fx)
    await get_tree().create_timer(1.0).timeout
    var normal := await sample("01-dark-normal")
    player.night_vision_on = true
    await get_tree().create_timer(2.5).timeout
    var night := await sample("02-dark-nvg")
    check(get_viewport().use_debanding or RenderingServer.get_current_rendering_method() == "gl_compatibility", "actual supported renderer dithers before night gain")
    var green := average(night)
    var plain := average(normal)
    check(green.g > plain.g * 1.4 and green.g > green.r * 1.5, "NVG raises actual dark-world luminance with green response")
    var dark_gain: float = fx.get("_night").gain
    var dark_meter: float = fx.get("_luminance")
    lamp.light_energy = 12.0
    await get_tree().create_timer(1.5).timeout
    await sample("03-bright-nvg")
    check(float(fx.get("_luminance")) > dark_meter + 0.1, "actual world meter detects bright light")
    check(float(fx.get("_night").gain) < dark_gain * 0.5, "actual metering reduces gain after bright light")
    hud.set_flash(0.72)
    await get_tree().process_frame
    await sample("04-flash-nvg")
    check(hud.flash_amount() > 0.5, "flash still affects NVG user")
    lamp.light_energy = 0.03
    await get_tree().create_timer(4.0).timeout
    await sample("05-recovered-nvg")
    check(hud.flash_amount() < 0.05 and float(fx.get("_night").gain) > 4.0, "flash clears and real dark-world gain recovers")
    var pause := PauseMenu.new()
    add_child(pause)
    pause.visible = true
    pause.get_node("NightVisionSettings").visible = true
    await sample("06-settings")
    pause.visible = false
    player.night_vision_on = false
    player.flashlight_on = true
    player.flashlight.visible = true
    # Deterministic visual samples of the actual action state; not a realtime benchmark.
    player.weapon_mgr.set_process(false)
    player.weapon_mgr.call("_throw", "flash")
    player.weapon_mgr.call("_tick_throw", 0.21)
    await sample("07-throw-pin")
    player.weapon_mgr.call("_tick_throw", 0.24)
    await sample("08-throw-release")
    player.weapon_mgr.call("_tick_throw", 0.5)
    await sample("09-throw-recovered")
    check(not get_viewport().use_debanding, "actual NVG off restores original non-debanded viewport")
    check(player.weapon_mgr.throw_phase == "completed" and player.weapon_mgr.current().visible,
        "rendered throw recovers visible weapon")
    var report := {"renderer": RenderingServer.get_video_adapter_name(), "meter": meter_rows,
        "checks": checks, "failures": failures, "scope": "software GL fixture, not Windows or target GPU"}
    var file := FileAccess.open(output.path_join("render-summary.json"), FileAccess.WRITE)
    file.store_string(JSON.stringify(report,"  "))
    file.close()
    print("[TACTICAL-E-RENDER-DONE] checks=%d failures=%d" % [checks, failures])
    Effects.level_root = null
    await AudioManager.request_quit(1 if failures else 0)
