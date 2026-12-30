extends Node
## Real menu -> selection -> four mission scenes -> selection. No progress writes.
## 2026-10-25 转正后：双环旅馆在主菜单「地图」行正位（不再是侧边独立入口）；
## 四种玩法走「玩法」行（Scenarios.menu_ops），下面仍用选关页实跑四局全流程。
const Selection=preload("res://scenes/dev/motel_ring_select.tscn")
const Missions=preload("res://scripts/world/missions.gd")
const Scenarios=preload("res://scripts/world/scenarios.gd")
var checks:Array=[]
func check(label:String,ok:bool,detail:Variant=null)->void:
    checks.append({"name":label,"ok":ok,"details":detail});print("[MOTEL-RELEASE] ",label,": ",ok," ",detail)
func _ready()->void:
    # Keep this driver as a root sibling while real current_scene transitions occur.
    get_tree().current_scene=null
    GameState.fullscreen=false;GameState.with_buddy=false
    var bytes:=FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH)
    var mission_backup:int=GameState.mission
    var menu:=MainMenu.new();add_child(menu)
    for i in 3:await get_tree().process_frame
    GameState.mission=2
    menu._refresh_loadout()
    check("motel_in_map_row",String(menu._sel_values[0].text)=="双环旅馆",menu._sel_values[0].text)
    var ops:Array[int]=Scenarios.menu_ops(2)
    check("motel_has_four_ops",ops.size()==4,ops)
    menu.queue_free();await get_tree().process_frame
    GameState.mission=mission_backup
    for operation in 4:
        var selection:=Selection.instantiate();get_tree().root.add_child(selection);get_tree().current_scene=selection
        for i in 3:await get_tree().process_frame
        check("op%d_four_selectable_actions"%operation,selection.actions.size()==4 and selection.actions.all(func(x):return x.size.y>=44))
        selection.actions[operation].pressed.emit()
        for i in 2:await get_tree().process_frame
        var mission:Node=get_tree().current_scene
        var start:=Time.get_ticks_msec()
        while is_instance_valid(mission) and not mission.level_ready and Time.get_ticks_msec()-start<60000:await get_tree().process_frame
        var ready:bool=is_instance_valid(mission) and mission.level_ready
        check("op%d_real_scene_ready"%operation,ready)
        if not ready:break
        for group in ["player","enemies","hostages","buddies"]:
            for actor in get_tree().get_nodes_in_group(group):actor.set_physics_process(false)
        mission.director.set_process(false)
        check("op%d_selection_not_clamped"%operation,mission.director.op==operation)
        var world:Node=mission.get_meta("motel_mission").root
        check("op%d_finish_and_wayfinding"%operation,world.build_counts.finish.planters_refinished==4 and world.build_counts.finish.wayfinding_signs==10,world.build_counts.finish)
        var bad:Array=[]
        for node in world.get_children():
            if node.has_meta("motel_finish") and (node is CollisionObject3D or node is CollisionShape3D):bad.append(node.name)
        check("op%d_cosmetic_pass_no_new_collision"%operation,bad.is_empty(),bad)
        var brand_overlap:Array=[]
        for brand in world.get_children():
            if not brand.has_meta("motel_branding"):continue
            var bounds:AABB=brand.global_transform*brand.get_aabb()
            for lamp in world.get_children():
                if lamp.has_meta("motel_sconce") and bounds.intersects(lamp.global_transform*lamp.get_aabb()):brand_overlap.append(lamp.position)
        check("op%d_branding_not_blocked_by_lights"%operation,brand_overlap.is_empty(),brand_overlap)
        check("op%d_settings_not_written"%operation,bytes==FileAccess.get_file_as_bytes(GameState.SETTINGS_PATH))
        mission._back_to_menu()
        for i in 4:await get_tree().process_frame
        check("op%d_return_to_selection"%operation,get_tree().current_scene!=null and get_tree().current_scene.scene_file_path=="res://scenes/dev/motel_ring_select.tscn")
        get_tree().current_scene.queue_free();get_tree().current_scene=null
        for i in 4:await get_tree().process_frame
    # Explicitly wait for audio-thread retirement, not an arbitrary frame count.
    var drained:bool=await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained,{"pending":AudioManager.pending_playback_count()})
    var failures:=checks.filter(func(x):return not x.ok).size()
    FileAccess.open("user://motel-mission-release.json",FileAccess.WRITE).store_string(JSON.stringify({"scope":"actual button handlers and SceneTree transitions, not native mouse input; render shader tested separately","checks":checks,"failures":failures},"  "))
    print("[MOTEL-RELEASE-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all();Effects.level_root=null
    for i in 4:await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
