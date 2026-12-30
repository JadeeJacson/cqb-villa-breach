extends Node

const Data = preload("res://scripts/weapons/weapon_data.gd")
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const M870Model = preload("res://scripts/weapons/m870_model.gd")
const RealismM870 = preload("res://scripts/weapons/realism_m870_model.gd")
const M870View = preload("res://scripts/fps/shotgun/m870_fps_view.gd")

var output := "F:/Dev/Projects/game-lab/_scratch/weapon-unified-visual-20261101"
var cam: Camera3D
var label: Label

func _ready() -> void:
    call_deferred("run")

func run() -> void:
    get_window().size = Vector2i(1280, 720)
    DirAccess.make_dir_recursive_absolute(output)
    _environment()
    cam = Camera3D.new()
    cam.near = 0.005
    cam.cull_mask = 1 << 9
    add_child(cam)
    cam.make_current()
    var canvas := CanvasLayer.new()
    add_child(canvas)
    label = Label.new()
    label.position = Vector2(22, 18)
    label.add_theme_font_size_override("font_size", 22)
    canvas.add_child(label)
    for id in ["ak", "ar15", "vk9", "br01", "qbz", "scar_l", "cs01", "m490", "ir40", "p17"]:
        await _render_director(id)
    await _render_shotgun("m870")
    await _render_shotgun("m870_realism")
    print("UNIFIED_ARSENAL_RENDER_DONE")
    get_tree().quit()

func _environment() -> void:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.15, 0.18, 0.22)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.72, 0.78, 0.86)
    env.ambient_light_energy = 0.8
    world.environment = env
    add_child(world)
    for cfg in [[Vector3(-35, -30, 0), 1.6], [Vector3(-15, 145, 0), 0.9]]:
        var light := DirectionalLight3D.new()
        light.rotation_degrees = cfg[0]
        light.light_energy = cfg[1]
        light.layers = 1 << 9
        light.light_cull_mask = 1 << 9
        add_child(light)

func _render_director(id: String) -> void:
    var wm = Fixtures.FakeWm.new()
    var player = Fixtures.FakePlayer.new()
    var rig = Fixtures.FakeRig.new()
    add_child(wm)
    add_child(player)
    add_child(rig)
    rig.vm_cam.queue_free()
    rig.vm_cam = cam
    var weapon = Fixtures.FakeWeapon.new()
    var data = Data.make(id)
    weapon.data.id = data.id
    weapon.data.model_kind = data.model_kind
    weapon.data.mag_size = data.mag_size
    weapon.data.rpm = data.rpm
    weapon.data.auto_fire = data.auto_fire
    weapon.data.reload_time = data.reload_time
    wm.add_child(weapon)
    wm.weapons.append(weapon)
    var director = Director.new()
    wm.add_child(director)
    if not director.setup(wm, player, rig):
        push_error("render setup failed " + id)
        return
    wm.director = director
    director.on_weapon_changed()
    var view = director.view
    view.transform = Transform3D.IDENTITY
    cam.fov = 68.0 if id == "p17" else (72.0 if id in ["vk9", "m490", "ir40"] else 75.0)
    for pose in [["hip", 0.0], ["ads", 1.0], ["action", 0.0]]:
        view.transform = Transform3D.IDENTITY
        if pose[0] == "action":
            if id in ["ar15", "br01", "qbz", "cs01", "vk9", "m490", "ir40"]:
                view.sync_fps_snapshot({"ads": 0.0, "action": 4, "action_p": 0.5, "action_t": 0.5}, 0.0)
            else:
                view.sample(0.0)
        else:
            view.sample(pose[1])
        label.text = id + " / " + pose[0]
        await _shot(id + "-" + pose[0])
        print("FRAME ", id, " ", pose[0], " ", _frame(view.weapon))
    wm.free()
    player.free()
    rig.free()
    await get_tree().process_frame

func _render_shotgun(id: String) -> void:
    var model := Node3D.new()
    add_child(model)
    var adapter = RealismM870.new() if id == "m870_realism" else M870Model.new()
    model.add_child(adapter)
    if not adapter.build() or not adapter.install_dot():
        push_error(adapter.failure)
        return
    adapter.optic.camera = cam
    var sight := Node3D.new()
    sight.name = "M870_AimReference"
    model.add_child(sight)
    var aperture: Node3D = adapter.optic.find_child("OPTIC_Aperture", true, false)
    sight.position = model.to_local(aperture.global_position)
    var view := M870View.new()
    add_child(view)
    if not view.setup(model, adapter, cam):
        push_error(view.failure)
        return
    cam.fov = 72.0
    for pose in [["hip", 0.0], ["ads", 1.0], ["action", 0.0]]:
        var snap := {"ads": pose[1], "phase": "shell" if pose[0] == "action" else "idle", "action": 4 if pose[0] == "action" else 0, "action_t": 0.5, "action_p": 0.5, "speed": 0.0}
        view.sample(0.0, snap)
        label.text = id + " / " + pose[0]
        await _shot(id + "-" + pose[0])
        print("FRAME ", id, " ", pose[0], " ", _frame(adapter))
    view.free()
    await get_tree().process_frame

func _shot(name: String) -> void:
    for i in 4:
        await get_tree().process_frame
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png(output + "/" + name + ".png")

func _frame(root: Node) -> String:
    var lo := Vector2(100000, 100000)
    var hi := Vector2(-100000, -100000)
    var stack: Array[Node] = [root]
    while not stack.is_empty():
        var node: Node = stack.pop_back()
        if node is MeshInstance3D and node.visible:
            var mesh := node as MeshInstance3D
            var box := mesh.get_aabb()
            for x in [box.position.x, box.end.x]:
                for y in [box.position.y, box.end.y]:
                    for z in [box.position.z, box.end.z]:
                        var point := cam.unproject_position(mesh.to_global(Vector3(x, y, z)))
                        lo = lo.min(point)
                        hi = hi.max(point)
        for child in node.get_children():
            stack.push_back(child)
    return "x=%.0f..%.0f y=%.0f..%.0f" % [lo.x, hi.x, lo.y, hi.y]
