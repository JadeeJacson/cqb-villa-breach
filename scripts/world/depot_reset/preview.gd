extends Node3D
## Spatial viewer: proxy capsule, NOT the production Player/weapon/AI.
const Geometry = preload("res://scripts/world/depot_reset/geometry.gd")
var actor: CharacterBody3D
var camera: Camera3D
var ui: Label
var ready_nav := false
var data: Dictionary
var mouse_pitch := 0.0
func _ready() -> void:
    data = Geometry.build(self)
    if data.is_empty():
        get_tree().quit(1)
        return
    actor = CharacterBody3D.new()
    actor.collision_layer = 2
    actor.collision_mask = 5
    var shape := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = .34
    cap.height = 1.8
    shape.shape = cap
    shape.position.y = .9
    actor.add_child(shape)
    add_child(actor)
    actor.position = Vector3(-13,.05,21)
    camera = Camera3D.new()
    camera.position.y = 1.62
    camera.fov = 78
    actor.add_child(camera)
    camera.current = true
    var canvas := CanvasLayer.new()
    add_child(canvas)
    ui = Label.new()
    ui.position = Vector2(18,16)
    ui.add_theme_font_size_override("font_size",20)
    canvas.add_child(ui)
    ui.text = "NORTH DEPOT — SPATIAL PROTOTYPE\nWASD / Mouse · E door · Shift walk faster · Esc release\nProxy capsule, not production CQB player / AI. Navigation baking…"
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    await get_tree().physics_frame
    Geometry.bake(self)
    ready_nav = await Geometry.wait_ready(self)
    if not ready_nav:
        ui.text += "\nNAVIGATION FAILED"
        return
    ui.text = ui.text.replace("Navigation baking…","Navigation ready.")
    if "--depot-shot" in OS.get_cmdline_user_args():
        await _shots()
func _unhandled_input(e: InputEvent) -> void:
    if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        actor.rotation.y -= e.relative.x*.0025
        mouse_pitch = clampf(mouse_pitch-e.relative.y*.0025,-1.4,1.4)
        camera.rotation.x = mouse_pitch
    if e is InputEventKey and e.pressed and not e.echo:
        if e.keycode == KEY_ESCAPE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
        if e.keycode == KEY_E:
            var nearest: Node3D = null
            var distance := 2.8
            for door in get_tree().get_nodes_in_group("depot_preview_doors"):
                var d: float = actor.position.distance_to(Geometry.v(door.portal.center))
                if d < distance:
                    nearest = door
                    distance = d
            if nearest != null:
                nearest.toggle()
func _physics_process(delta: float) -> void:
    if actor == null:
        return
    var input := Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))).normalized()
    var direction := actor.basis*Vector3(input.x,0,input.y)
    var speed := 4.2 if Input.is_physical_key_pressed(KEY_SHIFT) else 2.5
    actor.velocity.x = direction.x*speed
    actor.velocity.z = direction.z*speed
    actor.velocity.y -= 18*delta
    actor.move_and_slide()
func _shots() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    set_physics_process(false)
    var shots := [["dock",Vector3(-15,1.65,19),Vector3(-11,2,6)],["receiving",Vector3(-15,1.65,8),Vector3(-7,2,4)],["storage",Vector3(-16,1.65,-8),Vector3(2,1.8,-9)],["packing",Vector3(-12,1.65,1.5),Vector3(-4,1.5,-2)],["corridor",Vector3(11.6,1.65,8),Vector3(11.6,1.65,-12)],["office",Vector3(13.5,1.65,-9.5),Vector3(16,1.4,-12.5)]]
    var counters: Array = []
    for s in shots:
        actor.rotation = Vector3.ZERO
        actor.position = Vector3.ZERO
        camera.global_position = s[1]
        camera.look_at(s[2])
        for i in 4:
            await get_tree().process_frame
        await RenderingServer.frame_post_draw
        var img := get_viewport().get_texture().get_image()
        var path := OS.get_environment("DEPOT_SHOT_DIR").path_join(s[0]+".png")
        var err := img.save_png(path)
        print("DEPOT_SHOT ",s[0]," ",err)
        counters.append({"view":s[0],"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"objects":Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)})
    var report := {"scope":"proxy_fixture_linux_llvmpipe_compatibility_not_target_gpu", "cameras":counters,"static_bodies_including_nav_only":find_children("*","StaticBody3D",true,false).size(),"mesh_instances":find_children("*","MeshInstance3D",true,false).size()}
    var file := FileAccess.open(OS.get_environment("DEPOT_SHOT_DIR").path_join("render-counters.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(report,"  "))
    get_tree().quit()
