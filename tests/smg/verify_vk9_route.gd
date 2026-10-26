extends SceneTree
## 生产路由冒烟：无 factory 时导演按 model_kind=="smg" 找到 vk9 并加载 SMG 视图脚本。
func _initialize() -> void: call_deferred("run")
func run() -> void:
    const Fixtures = preload("res://tests/verify_fps_director.gd")
    const Director = preload("res://scripts/fps/fps_director.gd")
    var wm = Fixtures.FakeWm.new()
    var player = Fixtures.FakePlayer.new()
    var rig = Fixtures.FakeRig.new()
    root.add_child(wm); root.add_child(player); root.add_child(rig)
    for i in 3:
        var w = Fixtures.FakeWeapon.new()
        w.data.id = "vk9" if i == 0 else "p17"
        w.data.model_kind = "smg" if i == 0 else "pistol"
        w.data.rpm = 1050.0; w.data.reload_time = 1.72
        wm.add_child(w); wm.weapons.append(w)
    var d = Director.new(); wm.add_child(d)
    var ok: bool = d.setup(wm, player, rig)
    wm.director = d
    d.on_weapon_changed()
    var managed: bool = ok and d.is_managed()
    var script_path: String = str(d.view.get_script().resource_path) if ok and d.view != null else "?"
    print("VK9_ROUTE managed=", managed, " view=", script_path)
    var route_ok := managed and script_path == "res://scripts/fps/smg/fps_smg_view.gd"
    print("VK9_ROUTE_RESULT ", "PASS" if route_ok else "FAIL")
    quit(0 if route_ok else 1)
