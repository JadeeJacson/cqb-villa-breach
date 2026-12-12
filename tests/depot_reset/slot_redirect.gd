extends Node
## 北仓槽位转正冒烟（2026-10-25 三新图转正）：
## 主菜单选「北仓 · 重置 · 封存行动」→ main.tscn 带 mission=1 起局 →
## main.gd 重定向到 depot_reset_mission.tscn，场景自动开局且无失败。
## 与 tests/mall_reset/menu_entry.tscn 同一套口径。
## 2026-10-29 回主菜单修复后两条腿：出击腿 auto_start=true（与 _reload_for_launch
## 同款）；回菜单腿 auto_start=false 必须留在主菜单，不许被重定向弹回北仓。
const Runtime = preload("res://scripts/world/depot_reset/mission.gd")
var passed := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    call_deferred("run",get_tree())
func run(tree: SceneTree) -> void:
    reparent(tree.root)
    # 与 motel mission_release 同款：把自己从 current_scene 摘掉，
    # 否则 change_scene_to_file 会连着把本驱动一起释放（实测冒烟挂死到超时）。
    tree.current_scene = null
    var mission_backup: int = GameState.mission
    GameState.mission = 1
    GameState.bot_profile_id = "baseline_v0"
    GameState.difficulty = GameState.DIFF_EVOLVED
    GameState.auto_start = true
    if tree.change_scene_to_file("res://scenes/main.tscn") != OK:
        check(false,"cannot open main scene")
        AudioManager.request_quit(1)
        return
    var waited := 0
    while not (tree.current_scene is Runtime) and waited < 36000:
        await tree.process_frame
        waited += 1
    check(tree.current_scene is Runtime,"depot slot redirects to depot_reset_mission")
    if not (tree.current_scene is Runtime):
        GameState.mission = mission_backup
        print("DEPOT_SLOT_REDIRECT passed=%d failed=%d" % [passed,failed])
        AudioManager.request_quit(1)
        return
    var runtime: Node = tree.current_scene
    var t0 := Time.get_ticks_msec()
    while not bool(runtime.get("started")) and Time.get_ticks_msec() - t0 < 60000:
        await tree.process_frame
    check(bool(runtime.get("started")), "redirected mission auto-starts")
    check(not Engine.has_meta("depot_reset_launch"), "depot consumes one-shot launch flag")
    _check_profile(runtime, "evolved_g9i9")
    # 回菜单腿：北仓内「回主菜单」= auto_start=false 的 main.tscn 加载，
    # 必须真的落在主菜单（修复前被重定向弹回北仓 = 玩家无法退出）。
    GameState.mission = 1
    GameState.auto_start = false
    if tree.change_scene_to_file("res://scenes/main.tscn") != OK:
        check(false,"cannot reopen main scene for menu leg")
    else:
        t0 = Time.get_ticks_msec()
        while Time.get_ticks_msec() - t0 < 8000:
            await tree.process_frame
            if tree.current_scene != null and tree.current_scene.get("menu") != null:
                break
        var cur: Node = tree.current_scene
        check(cur != null and not (cur is Runtime), "menu return stays out of depot mission")
        check(cur != null and int(cur.get("mode")) == 0, "menu return lands in main menu mode")
        if cur != null and cur.get("menu") != null:
            check(cur.map == null and not cur.level_ready, "no legacy world behind the menu")
            # 保持设置不变，再点一次。旧路由会在这里直接进入旧北仓。
            cur.menu.start_requested.emit(false)
            t0 = Time.get_ticks_msec()
            while Time.get_ticks_msec() - t0 < 30000:
                await tree.process_frame
                if tree.current_scene is Runtime and tree.current_scene.started:
                    break
            var reentered := tree.current_scene is Runtime and bool(tree.current_scene.get("started"))
            check(reentered, "same-selection reentry starts the production depot")
            if reentered:
                _check_profile(tree.current_scene, "evolved_g9i9")
        else:
            check(false, "front menu not available")
    GameState.mission = mission_backup
    print("DEPOT_SLOT_REDIRECT passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)

func _check_profile(runtime: Node, expected: String) -> void:
    var profile := preload("res://scripts/ai/bot_profile.gd").load_profile(expected)
    var checked := 0
    for actor in get_tree().get_nodes_in_group("enemies"):
        if runtime.is_ancestor_of(actor):
            checked += 1
            check(actor._prof == profile.classes[actor._prof_key()], "spawned actor profile matches selection")
    check(checked > 0, "real actors available")
