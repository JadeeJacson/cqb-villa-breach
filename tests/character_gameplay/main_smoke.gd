extends Node3D
var main:Node3D
var time:=0.0
var active:=false
var camera:Camera3D
var buddy:Buddy
var label:Label
var buddy_start:=Vector3.ZERO
var player_start:=Vector3.ZERO
func _ready() -> void:
    start.call_deferred()
func start() -> void:
    if OS.get_environment("M3_MAIN_RECORD")=="1":
        # Capture-only reduction: don't rasterize the entire villa during loading.
        get_tree().root.size=Vector2i(640,360)
        get_tree().root.content_scale_size=Vector2i(640,360)
        get_viewport().msaa_3d=Viewport.MSAA_DISABLED
        get_viewport().disable_3d=true
    GameState.fullscreen=false;GameState.with_buddy=true;GameState.mission=0;GameState.pending_seed=20261020
    main=load("res://scenes/main.tscn").instantiate();add_child(main)
    var deadline:=Time.get_ticks_msec()+45000
    while not main.level_ready and Time.get_ticks_msec()<deadline:await get_tree().process_frame
    if not main.level_ready:push_error("Main mission timed out");get_tree().quit(1);return
    main._start_run();await get_tree().physics_frame
    buddy=get_tree().get_first_node_in_group("buddy") as Buddy
    if buddy==null:buddy=get_tree().get_first_node_in_group("buddies") as Buddy
    if buddy==null:
        for child in main.get_children():
            if child is Buddy:buddy=child
    if buddy==null:push_error("Missing main Buddy");get_tree().quit(1);return
    if buddy._rig.actor==null:push_error("Main Buddy is not skinned");get_tree().quit(1);return
    buddy_start=buddy.global_position;player_start=main.player.global_position
    var enemies:=get_tree().get_nodes_in_group("enemies")
    if enemies.is_empty():push_error("Main has no active enemies");get_tree().quit(1);return
    for enemy:Node in enemies:
        if enemy is Enemy and (enemy._rig.actor==null or not enemy._rig.actor.movement_ready):
            push_error("Non-native production enemy");get_tree().quit(1);return
    print("[M3-MAIN] native_enemy_count=",enemies.size())
    print("[M3-MAIN] ready enemies=",main.enemy_count," player=",main.player.position," buddy=",buddy.position)
    if OS.get_environment("M3_MAIN_RECORD")=="1":
        get_viewport().disable_3d=false
        camera=Camera3D.new();camera.fov=60;add_child(camera);camera.make_current()
        var canvas:=CanvasLayer.new();add_child(canvas);label=Label.new();label.position=Vector2(22,18);label.add_theme_font_size_override("font_size",18);canvas.add_child(label)
    active=true
func _physics_process(delta:float) -> void:
    if not active:return
    time+=delta
    if time<2.0:Input.action_press("move_forward")
    elif time<3.0:Input.action_release("move_forward")
    elif time<4.5:Input.action_press("move_right")
    else:Input.action_release("move_right")
    if camera!=null:
        var center:=buddy.global_position+Vector3.UP*.95
        camera.position=center+Vector3(2,1,-3.8);camera.look_at(center)
        label.text="M3 / LIVE MAIN MISSION\nFurnished villa + real Player + autonomous Buddy\nBuddy movement: "+buddy._rig.movement
    if time>6.0:
        Input.action_release("move_forward");Input.action_release("move_right")
        if buddy.global_position.distance_to(buddy_start)<.25 or main.player.global_position.distance_to(player_start)<.25:
            push_error("Live Player/Buddy did not move");get_tree().quit(1);return
        print("[M3-MAIN] complete buddy_pos=",buddy.position," native=",buddy._rig.actor.movement_ready)
        get_tree().quit()
