extends "res://scripts/world/villa_basement_encounter.gd"
## Round2 first playable integration slice: the existing B1 objective on the
## complete current furnished villa. Does NOT replace the formal mission table.
## No extra encounter furniture; current LevelDefinition anchors own spawns.
const Ui = preload("res://scripts/ui/ui_kit.gd")
const WorldBuilder = preload("res://scripts/world/villa_exterior_builder.gd")
@export var auto_build := true
var status: Label
var controls: HBoxContainer

func _ready() -> void:
    if auto_build:
        _start.call_deferred()

func _start() -> void:
    var canvas := CanvasLayer.new()
    canvas.process_mode=Node.PROCESS_MODE_ALWAYS
    add_child(canvas)
    var box := VBoxContainer.new()
    box.position=Vector2(20,20)
    box.size.x=maxf(280.0,get_viewport().get_visible_rect().size.x-40.0)
    canvas.add_child(box)
    status=Label.new()
    status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    Ui.ink(status,16,Color(.95,.95,.9))
    status.text="别墅第二轮 · 正在载入任务接入样板"
    box.add_child(status)
    controls=HBoxContainer.new()
    box.add_child(controls)
    for item in [["继续",_resume],["重试",_restart],["返回主菜单",_menu]]:
        var button := Button.new()
        button.text=item[0]
        Ui.ink(button,16,Color(.95,.95,.9))
        button.pressed.connect(item[1])
        controls.add_child(button)
    controls.hide()
    var result := await build()
    if not result.ok:
        status.text="任务样板载入失败："+str(result.error)
        printerr("[VILLA-R2-START-FAILED] ",JSON.stringify(result))
        controls.show()
        Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
        return
    status.text="整栋别墅任务接入样板（非整图验收）\n"+str(spec.brief)+"\nEsc 暂停；WASD / F 交互 / T 手电"
    AudioManager.start_ambient()
    Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _exit_tree() -> void:
    AudioManager.stop_all()
    super._exit_tree()

func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("ui_cancel") and ready_for_play and not finished:
        get_tree().paused=true
        controls.show()
        Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
        get_viewport().set_input_as_handled()

func _resume() -> void:
    if not ready_for_play or finished:return
    get_tree().paused=false
    controls.hide()
    Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _restart() -> void:
    get_tree().paused=false
    var error := get_tree().reload_current_scene()
    if error!=OK:push_error("Round2 restart failed: "+str(error))

func _menu() -> void:
    get_tree().paused=false
    GameState.auto_start=false
    var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
    if error!=OK:push_error("Round2 return failed: "+str(error))

func _on_finished(value: bool) -> void:
    super._on_finished(value)
    if status!=null:
        status.text="样板目标完成（不写战役评级）" if value else "任务失败"
        controls.show()

func build(entry: String = "inside") -> Dictionary:
    spec=read()
    if not spec.get("entries",{}).has(entry):
        return {"ok":false,"error":"unknown_slice_entry"}
    sample=WorldBuilder.create(self)
    if not sample.ok:
        return sample
    var error := specification_error(spec,sample.definition)
    if not error.is_empty() or not spec.entries.has(entry):
        return {"ok":false,"error":error if not error.is_empty() else "unknown_slice_entry"}
    var nav: Dictionary = await WorldBuilder.bake(sample.root)
    if not nav.ready:
        return {"ok":false,"error":nav}
    var anchor_ids := {"b1.guard.wine":"b1.a.wine", "b1.guard.utility":"b1.a.utility", "b1.guard.target":"b1.a.target"}
    for row in spec.enemies:
        row.position=sample.definition.anchors[anchor_ids[row.id]].position.duplicate()
    var positions: Array = [{"id":"player", "position":sample.definition.anchors[spec.entries[entry]].position, "height":1.8, "radius":.34}]
    for row in spec.enemies:
        positions.append({"id":row.id, "position":row.position, "height":1.75, "radius":.32})
    for row in positions:
        var at: Vector3 = sample.root.to_global(WorldBuilder.D.vec3(row.position))+Vector3.UP*.03
        var shape := CapsuleShape3D.new()
        shape.height=row.height
        shape.radius=row.radius
        var query := PhysicsShapeQueryParameters3D.new()
        query.shape=shape
        query.collision_mask=1|4
        query.transform=Transform3D(Basis.IDENTITY, at+Vector3.UP*float(row.height)*.5)
        if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
            return {"ok":false,"error":"occupied_runtime_spawn: "+String(row.id)}
        var snapped := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map,at)
        # Authored feet lie on collision floors; Recast mesh is voxel-elevated.
        # Keep the existing bake/server 5cm 3D gate unchanged. Spawn fit uses
        # 5cm horizontal error plus the authored navigation step-height contract.
        var horizontal := Vector2(snapped.x-at.x,snapped.z-at.z).length()
        var max_climb := float(sample.definition.data.profile.max_climb)
        if NavigationServer3D.map_get_closest_point_owner(get_world_3d().navigation_map,at)!=sample.nav_region.get_rid() or horizontal>.05 or absf(snapped.y-at.y)>max_climb:
            return {"ok":false,"error":"runtime_spawn_off_nav: "+String(row.id)+" at="+str(at)+" snapped="+str(snapped)}
    _old_mission=GameState.mission
    _old_op=GameState.op
    GameState.mission=0  # Current villa floor bands include actual B1/1F/2F feet.
    GameState.op=Objectives.SWEEP
    actor=Player.new()
    actor.position=Definition.vec3(sample.definition.anchors[spec.entries[entry]].position)+Vector3.UP*.03
    add_child(actor)
    actor._yaw=PI*.5 if entry=="inside" else 0.0
    actor.rotation.y=actor._yaw
    manager=SliceManager.new()
    manager.director=self
    add_child(manager)
    manager.slice_finished.connect(_on_finished)
    # Fixed placements; explicit seed only for existing production actor variations.
    seed(int(spec.seed))
    for row in spec.enemies:
        var enemy := Enemy.new()
        enemy.name=String(row.id).replace(".","_")
        enemy.kind=Enemy.Kind.RIFLE
        enemy.behavior=row.behavior
        enemy.position=Definition.vec3(row.position)
        enemy.patrol_points=[enemy.position]
        enemy.squad_id=10+enemies.size()
        var portal: Dictionary = sample.definition.portals[row.watch]
        var watch := (Definition.vec3(portal.start)+Definition.vec3(portal.end))*.5
        var direction := watch-enemy.position
        enemy.home_yaw=atan2(direction.x,direction.z)+PI
        enemy.rotation.y=enemy.home_yaw
        enemy.stance="alert"
        enemy._post_set=true  # Authored watch replaces random nearest-door/back-facing setup.
        add_child(enemy)
        enemy._player=actor
        enemies.append(enemy)
    ledger=Evidence.new()
    ledger.setup(spec.evidence.label,Definition.vec3(spec.evidence.position))
    add_child(ledger)
    manager.begin(enemies.size(),0,1)
    _exit_markers()
    ready_for_play=true
    return {"ok":true}
