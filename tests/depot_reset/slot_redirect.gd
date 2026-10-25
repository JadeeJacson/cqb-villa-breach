extends Node
## 北仓槽位转正冒烟（2026-10-25 三新图转正）：
## 主菜单选「北仓 · 重置 · 封存行动」→ main.tscn 带 mission=1 起局 →
## main.gd 重定向到 depot_reset_mission.tscn，场景自动开局且无失败。
## 与 tests/mall_reset/menu_entry.tscn 同一套口径。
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
    GameState.auto_start = false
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
    GameState.mission = mission_backup
    print("DEPOT_SLOT_REDIRECT passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
