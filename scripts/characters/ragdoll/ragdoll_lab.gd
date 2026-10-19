extends Node3D
## Isolated lab: keys 1-5 select pose/geometry, Space applies impact, R resets.
const Character = preload("res://scripts/characters/v2/character_v2.gd")
const Ragdoll = preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
const DeathWeapon = preload("res://scripts/characters/ragdoll/death_weapon.gd")
const Budget = preload("res://scripts/characters/ragdoll/ragdoll_budget.gd")
var actor
var rag
var camera: Camera3D
var label: Label
var fixtures: Node3D
var sample_id := 0
var budget := Budget.new()
var _busy := false
var damping_enabled := true
var samples := [
    {"id":"standing_front", "clip":"ready_idle","height":0.015,"part":"chest","impulse":Vector3(0,0,-18),"velocity":Vector3.ZERO},
    {"id":"crouched_side", "clip":"crouch_ready","height":0.015,"part":"head","impulse":Vector3(-9,0,0),"velocity":Vector3.ZERO},
    {"id":"walking", "clip":"walk_ready","height":0.015,"part":"pelvis","impulse":Vector3(0,0,-8),"velocity":Vector3(1.4,0,0)},
    {"id":"wall", "clip":"ready_idle","height":0.015,"part":"chest","impulse":Vector3(0,0,-18),"velocity":Vector3.ZERO},
    {"id":"stairs", "clip":"ready_idle","height":0.765,"part":"chest","impulse":Vector3(0,0,-18),"velocity":Vector3.ZERO}
]
func _ready() -> void:
    var env := WorldEnvironment.new()
    var resource := Environment.new()
    resource.background_mode = Environment.BG_COLOR
    resource.background_color = Color(.075,.095,.13)
    resource.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    resource.ambient_light_color = Color(.72,.8,1)
    resource.ambient_light_energy = .65
    resource.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.environment = resource
    add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-55,-25,0)
    sun.light_color = Color(1,.9,.77)
    sun.light_energy = 1.8
    sun.shadow_enabled = true
    add_child(sun)
    camera = Camera3D.new()
    camera.position = Vector3(3.0,2.5,-3.6)
    camera.fov = 48
    add_child(camera)
    camera.look_at(Vector3(0,.9,-.3))
    var canvas := CanvasLayer.new()
    add_child(canvas)
    label = Label.new()
    label.position = Vector2(24,18)
    label.add_theme_font_size_override("font_size",20)
    canvas.add_child(label)
    await reset_sample(0)
    if not OS.get_environment("RAGDOLL_CAPTURE_DIR").is_empty():
        await capture_suite()
func make_box(at: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.position = at
    var shape := BoxShape3D.new()
    shape.size = size
    var collision := CollisionShape3D.new()
    collision.shape = shape
    body.add_child(collision)
    var mesh := MeshInstance3D.new()
    var cube := BoxMesh.new()
    cube.size = size
    mesh.mesh = cube
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = .9
    mesh.material_override = mat
    body.add_child(mesh)
    fixtures.add_child(body)
func reset_sample(index: int) -> void:
    if _busy: return
    _busy=true
    if is_instance_valid(actor): actor.free()
    if is_instance_valid(fixtures): fixtures.free()
    fixtures=Node3D.new()
    add_child(fixtures)
    sample_id=index
    make_box(Vector3(0,-.15,0),Vector3(16,.3,16),Color(.26,.3,.34))
    if index==3: make_box(Vector3(0,1,-.65),Vector3(3,2,.2),Color(.36,.41,.46))
    if index==4:
        for step in 5:
            make_box(Vector3(0,.075*(step+1),-.3*float(4-step)),Vector3(3,.15*(step+1),.3),Color(.35+.025*step,.39+.025*step,.43+.025*step))
    actor=Character.new()
    actor.initial_clip=samples[index].clip
    actor.position=Vector3(0,samples[index].height,0)
    add_child(actor)
    await get_tree().process_frame
    actor.animation_player.pause()
    actor.animation_player.seek(.37,true)
    actor.skeleton.force_update_all_bone_transforms()
    rag=Ragdoll.new()
    actor.add_child(rag)
    var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Ragdoll.PROFILE_PATH))
    if not damping_enabled:
        for entry:Dictionary in config.segments:entry["joint_damping"]=0.0
    var failure: String=rag.configure(actor.skeleton,actor.animation_player,config)
    if not failure.is_empty():push_error("RAGDOLL_LAB "+failure)
    camera.position = Vector3(3.0,2.5,-3.6) + Vector3(0,.4,0) if index==4 else Vector3(3.0,2.5,-3.6)
    camera.look_at(Vector3(0,1.1 if index==4 else .85,-.35))
    _busy=false
func hit() -> void:
    if _busy or rag.state!="animated":return
    var sample: Dictionary=samples[sample_id]
    var part: String=sample.part
    var target: PhysicalBone3D=rag.bodies[part]
    var failure: String=rag.begin_death(sample.velocity,part,sample.impulse,target.global_position+Vector3(.03,.02,0))
    if failure.is_empty():
        budget.admit(rag)
        var dropped = DeathWeapon.release(actor,fixtures,sample.velocity,20261019+sample_id)
        if dropped==null:push_error("RAGDOLL_LAB weapon release failed")
    else:push_error("RAGDOLL_LAB "+failure)
func _process(_delta: float) -> void:
    if is_instance_valid(rag):
        label.text="V2 DEATH RAGDOLL | ISOLATED LAB\n1 Stand  2 Crouch  3 Walk  4 Wall  5 Stairs\nSpace: impact   R: reset   D: damping A/B\nDamping: %s (waist > limbs) | WIP\n%s | %s | stop=%s | %.2fs | 16 bodies / 80kg" % ["ON" if damping_enabled else "OFF",samples[sample_id].id,rag.state,rag.stop_reason,rag.elapsed]
func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:return
    if event.keycode>=KEY_1 and event.keycode<=KEY_5:reset_sample(event.keycode-KEY_1)
    elif event.keycode==KEY_R:reset_sample(sample_id)
    elif event.keycode==KEY_SPACE:hit()
    elif event.keycode==KEY_D:
        damping_enabled=not damping_enabled
        reset_sample(sample_id)
func capture_suite() -> void:
    var out:=OS.get_environment("RAGDOLL_CAPTURE_DIR")
    DirAccess.make_dir_recursive_absolute(out)
    var names:=[]
    for index in samples.size():
        await reset_sample(index)
        for frame in 251:
            await get_tree().physics_frame
            if frame==1:hit()
            if frame in [0,61,249]:
                RenderingServer.force_draw(false)
                var path:=out+"/"+String(samples[index].id)+"-%03d.png"%frame
                var image:=get_viewport().get_texture().get_image()
                var result:=image.save_png(path)
                print("RAGDOLL_CAPTURE ",path.get_file()," save=",result," state=",rag.state," stop=",rag.stop_reason)
                names.append(path.get_file())
    var file:=FileAccess.open(out+"/capture-index.json",FileAccess.WRITE)
    file.store_string(JSON.stringify({"files":names,"engine":Engine.get_version_info().string},"  "))
    file.close()
    print("RAGDOLL_CAPTURE_DONE images=",names.size())
    get_tree().quit()
