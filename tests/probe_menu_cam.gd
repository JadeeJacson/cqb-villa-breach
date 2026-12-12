extends Node3D
## 菜单背景机位体检：把 menu_cam_path 的每一条镜头真的放进关卡里量一遍。
##
## 用法：
##   数值：Godot_console.exe --path . res://tests/probe_menu_cam.tscn            （不能 --headless）
##   只看别墅人工镜头：加 `-- --only=villa`
##
## 为什么要有它：镜头表是手摆的坐标，「不穿墙」这句话只有把镜头身体真的塞进关卡、
## 沿途每个采样点都问一遍物理引擎才算数 —— 读表读不出来。
## 每一帧截图存到 _scratch/menu_cam/，肉眼复核「拍到的是室内」。

const Missions := preload("res://scripts/world/missions.gd")
const Path := preload("res://scripts/ui/menu_cam_path.gd")

const OUT := "F:/Dev/Projects/game-lab/_scratch/menu_cam/"
const MISSION := 0            # 别墅

var _only := ""


func _ready() -> void:
    for a in OS.get_cmdline_user_args():
        var s := String(a)
        if s.begins_with("--only="):
            _only = s.trim_prefix("--only=")
    _run.call_deferred()


func _run() -> void:
    GameState.mission = MISSION
    GameState.difficulty = 1
    GameState.level_variant = 0
    GameState.op = 0
    GameState.pending_seed = 20261005
    var map: GDScript = Missions.runtime_builder(MISSION)
    var built: Dictionary = await map.initialize(self)
    if not bool(built.get("ok", false)):
        push_error("建图失败：" + String(built.get("error", "")))
        get_tree().quit(1)
        return
    map.spawn_enemies(self, 20261005, GameState.diff_cfg())
    map.spawn_hostages(self, 20261005)
    map.spawn_evidence(self, 20261005)
    for i in 3:
        await get_tree().physics_frame

    print("")
    print("################ 菜单机位体检 · 图 %d「%s」################" % [MISSION, Missions.name_of(MISSION)])
    var total := 0
    var bad := 0
    var pool: Array = Path.VILLA if _only == "" or _only == "villa" else []
    for shot in pool:
        total += 1
        var why := Path.problem(self, shot)
        var rooms := ""
        for t in [0.0, 0.5, 1.0]:
            rooms += Path.room_of(self, (shot["from"] as Vector3).lerp(shot["to"], t)) + " "
        if why == "":
            print("  OK   %-8s 推 %.1f m · 房间 %s" % [String(shot["name"]),
                (shot["from"] as Vector3).distance_to(shot["to"]), rooms])
        else:
            bad += 1
            print("  废   %-8s %s（房间 %s）" % [String(shot["name"]), why, rooms])
    print("  人工镜头：%d 条，废 %d 条" % [total, bad])

    # 自动生成那条路（其它图走的就是它）也在同一张图上验一遍，证明这条路本身能出镜头
    var auto := Path.generated(self)
    var auto_ok := 0
    for shot in auto:
        if Path.problem(self, shot) == "":
            auto_ok += 1
    print("  自动镜头：生成 %d 条，体检通过 %d 条" % [auto.size(), auto_ok])

    var usable := Path.shots(self, Missions.map_key(MISSION))
    print("  别墅实际可用：%d 条" % usable.size())

    if not DisplayServer.get_name().contains("headless"):
        await _shoot(usable)

    # 运行时那份（MenuCam）也要量：镜头串真的挂上了、压黑层真的铺满一屏。
    # 压黑层直接挂在 CanvasLayer 下面（那不是 Control），铺不铺得满只有量了才知道。
    var mc := preload("res://scripts/ui/menu_cam.gd").new()
    add_child(mc)
    mc.setup(self, Missions.map_key(MISSION))
    await get_tree().process_frame
    var fade_size: Vector2 = mc._fade.size
    var fade_ok := absf(fade_size.x - 1280.0) <= 1.0 and absf(fade_size.y - 720.0) <= 1.0
    if not fade_ok:
        bad += 1
    print("  运行时：挂上 %d 条镜头，当前「%s」，压黑层 %s" % [
        mc.shot_count(), mc.current_name(), "铺满" if fade_ok else "没铺满 %s" % str(fade_size)])
    mc.queue_free()

    print("[MENU-CAM] checks=%d failed=%d" % [total + auto.size() + 2, bad])
    get_tree().quit(0)


func _shoot(usable: Array) -> void:
    DirAccess.make_dir_recursive_absolute(OUT)
    var cam := Camera3D.new()
    cam.fov = 66.0
    add_child(cam)
    cam.make_current()
    var layer := CanvasLayer.new()
    layer.layer = 19
    add_child(layer)
    # 叠上主菜单那块左侧压暗：截图要跟玩家真看到的构图一样，否则"主体偏右"无从复核。
    # 参数与 main_menu.gd::_ready() 里那次 scrim 保持一致（0.94 / 0.80）。
    # scrim 靠 FULL_RECT 锚点铺满，所以得先垫一层铺满的 Control —— CanvasLayer 不是 Control。
    var host := Control.new()
    host.set_anchors_preset(Control.PRESET_FULL_RECT)
    host.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(host)
    preload("res://scripts/ui/ui_kit.gd").scrim(host, true, 0.94, 0.80)
    for shot in usable:
        for t in [0.0, 1.0]:
            var p: Array = Path.pose(shot, t)
            cam.position = p[0]
            cam.look_at(p[1])
            for i in 4:
                await get_tree().process_frame
            await RenderingServer.frame_post_draw
            var name := "menu_cam_%s_%s.png" % [String(shot["name"]), "a" if t < 0.5 else "b"]
            get_viewport().get_texture().get_image().save_png(OUT + name)
            print("  已存 %s" % (OUT + name))
