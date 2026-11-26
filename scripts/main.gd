extends Node3D
## 游戏入口：构建关卡 → 烘焙导航 → 生成敌人 → 菜单/开局/暂停/结算 状态机。

const Missions = preload("res://scripts/world/missions.gd")
const Scenarios = preload("res://scripts/world/scenarios.gd")
const Director = preload("res://scripts/world/objective_director.gd")
const PerfProbe = preload("res://scripts/ui/perf_probe.gd")
## 画质与性能设置层：启动落地 + 建关之后再落一次（环境效果要等 WorldEnvironment 存在）
const Gfx = preload("res://scripts/core/graphics_settings.gd")
## 潜行规则的听觉介质（P 热键拨它的 enabled；消费侧在 enemy.gd）
const Hears = preload("res://scripts/core/hears.gd")
## 图外兜底：掉出地图的人（含 AI）捞回最后一次踩实的位置，见该文件头注明所以
const LegacyNavigationReady = preload("res://scripts/world/legacy_navigation_ready.gd")
const WorldNet = preload("res://scripts/world/world_net.gd")
const MissionLaunch = preload("res://scripts/flow/mission_launch.gd")
## Bot 学习 P0 遥测记录（设计第 3 节）：默认开，CQB_TELEMETRY=0 关。
const TelemetryRecorder = preload("res://scripts/telemetry/telemetry_recorder.gd")
## Bot 学习 P1 布防计划运行时（局元数据记账用；刷怪侧接线在各 builder）。
const DefenseRuntime = preload("res://scripts/telemetry/defense_plan_runtime.gd")
const BotProf = preload("res://scripts/ai/bot_profile.gd")

enum Mode { MENU, RUNNING, PAUSED, OVER }

var mode := Mode.MENU
## 本局的地图构建器：由 GameState.mission 在任务表里查出来。
## 关卡几何、布点、入口点都问它，main 自己不认识任何一张具体的图。
var map: GDScript = null
## 本局的行动行（哪张图 × 哪种玩法）：目标参数、剧情文案、波次与锚点都问它
var scenario: Dictionary = {}
var player: Player
var gm: GameManager
var director = null
var hud: HUD
var post: PostFX
var menu: MainMenu
var results: ResultsScreen
var pause_menu: PauseMenu
var plan_panel: PlanPanel
var menu_cam: Camera3D
var enemy_count := 0
var hostage_count := 0
var evidence_count := 0
var level_ready := false         # bake+spawn 全部走完（verify 等它，别数半建成场景）
var _menu_time := 0.0
var _prepared_config: Dictionary = {}
var _launch_pending := false
var live_replay: Node
var telemetry: Node


func _ready() -> void:
    # 独立模式只消费自己的参数一次，回主菜单不再次跳入，也不改出击配置/存档。
    if "--tdm" in OS.get_cmdline_user_args() and not Engine.has_meta("tdm_cli_consumed"):
        Engine.set_meta("tdm_cli_consumed", true)
        _open_tdm.call_deferred()
        return
    level_ready = false
    # Opt-in native mall launcher; default villa selection and saved settings stay untouched.
    if "--mall" in OS.get_cmdline_user_args() and not Engine.has_meta("mall_cli_consumed"):
        Engine.set_meta("mall_cli_consumed",true)
        GameState.mission = 3
    # 2026-10-25 三新图转正（制作人指令）：北仓槽位 = 北仓重置（封存行动），与商场重制同款
    # 重定向机制。老北仓几何（depot_builder）留给「经典地图」入口（legacy_depot_launch meta）
    # 与回归（--legacy-depot）。
    # auto_start=false 的 main.tscn 加载（北仓内「回主菜单」/ 冷启动读档）必须落在
    # 主菜单：重定向无条件命中时，回菜单会立刻被弹回北仓，玩家永远出不去。
    # 真实出击（菜单 → REBUILD 重载）恒带 auto_start=true，重定向照旧。
    if Missions.map_key(GameState.mission)=="depot" \
            and GameState.auto_start \
            and not "--legacy-depot" in OS.get_cmdline_user_args() \
            and not Engine.get_meta("legacy_depot_launch",false):
        Engine.set_meta("depot_reset_launch",true)
        LoadingGate.begin("北仓 · 重置 · 封存行动", "构建关卡 …")
        GameState.auto_start = false
        get_tree().change_scene_to_file.call_deferred("res://scenes/dev/depot_reset_mission.tscn")
        return
    if Missions.map_key(GameState.mission)=="mall" and not "--legacy-mall" in OS.get_cmdline_user_args() \
            and not Engine.get_meta("legacy_mall_launch",false):
        Engine.set_meta("mall_reset_launch",true)
        Engine.set_meta("mall_reset_show_menu",not GameState.auto_start and not "--auto" in OS.get_cmdline_user_args())
        LoadingGate.begin("商场 · 重制 · 证物撤离", "构建关卡 …")
        GameState.auto_start = false
        get_tree().change_scene_to_file.call_deferred("res://scenes/dev/mall_reset.tscn")
        return
    _prepared_config = _mission_config()
    # 加载门：建图要好几秒（几何 + 异步导航网 + 生怪），冷启动也不能黑屏干等。
    # 门只在有人 begin 过才显示；hold() 挡住"换景即收"，构建完（level_ready）自己 finish。
    LoadingGate.begin(GameState.scenario_name(), "构建关卡几何")
    LoadingGate.hold()
    # 不设置 PROCESS_MODE_ALWAYS：暂停必须真的冻住敌人、玩家与计时
    if GameState.fullscreen:
        get_window().mode = Window.MODE_FULLSCREEN
    # 引擎遮挡剔除（与 art slice 同款）：墙的 BoxOccluder3D 在 builder 里早已生成
    # （villa_living_builder / villa_full_builder），但主场景从没打开过这个开关 ——
    # 2026-10-24 实测（RTX4060，--seed 固定 A/B）：不开时 GPU 只挂 6%，主线程被
    # ~2100 draw 的剔除+提交占满，进图 8-14fps；打开后主线程让出 ~25-30ms/帧。
    # 这与 occlusion.gd 那套「房间 visible=false」自研剔除是两回事（那套因闪烁
    # 被制作人判关），引擎这套是保守的深度剔除，没有可见性伪影。
    # 2026-10-27：开关交给玩家的画质设置层（默认开），这里不再写死。
    # 场景显式传 self：新场景的 _ready 期间 current_scene 还是上一张图，
    # 不传的话这一下会落到刚被换掉的图上。
    Gfx.apply_budgets(self)

    # 1. 世界
    map = get_meta("mission_builder", Missions.runtime_builder(GameState.mission))
    if map.has_method("initialize"):
        var built: Dictionary = await map.initialize(self)
        if not built.ok:
            _show_build_failure(str(built.get("error", "unknown")))
            return
    else:
        map.build(self)
        await get_tree().physics_frame
        await get_tree().physics_frame
        LoadingGate.step("烘焙导航网")
        map.bake_nav(self)
        # 等异步烘焙完成再继续（解析线程与下面的生怪并发会把烤网变成非确定性的二态——
        # 2026-10-14：同一份种子，商场 B1/1F 北带刷怪点时在网时不在，失败坐标集逐跑逐字
        # 复现；同步烤在 _ready 语境下实测确定性炸出 0 人，不可用，见账本）。
        # **三个信号陷阱，全踩过**：① `while not region.bake_finished` 是永假循环
        # （bake_finished 是信号对象，取反恒 false，循环体一次不跑）；
        # ② await 只保证线程完成，不保证网已并入地图——随后立刻 map_force_update；
        # ③ 极端形态是空网（0 多边形），要兜底重烤。
        var nav_region := get_node_or_null("NavRegion") as NavigationRegion3D
        if nav_region != null:
            await nav_region.bake_finished
            if nav_region.navigation_mesh.get_polygon_count() == 0:
                push_warning("navmesh 异步烘焙产出空网，同步重烤一次")
                nav_region.bake_navigation_mesh(false)
            var ready: Dictionary = await LegacyNavigationReady.wait_queryable(nav_region)
            if not ready.ready:
                _show_build_failure("legacy_navigation: " + str(ready.reason))
                return
    # 布点只问行动表要一张「这一局开局留几个人」的排布：守点局只留一半（另一半靠增援送进来），
    # 突袭局留四分之三（对手是时间不是人数），清剿行返回的就是 GameState.diff_cfg() 本身
    var initial_plan:Dictionary=GameState.diff_cfg() if map.has_method("initial_plan_for") else Scenarios.initial_plan(GameState.diff_cfg(), GameState.mission, GameState.op)
    LoadingGate.step("布置嫌犯 · 人质 · 物证")
    enemy_count = map.spawn_enemies(self, GameState.pending_seed,initial_plan)
    # 收工账按「场上实际有几名嫌犯」记，而不是 builder 的返回值：商场的卡车司机是 build() 时
    # 另挂的第 19 个 Enemy，不在 spawn_enemies 的返回数里 —— 于是打死司机也计入"已处理"，
    # 18 个名额满了就提前判胜，场上还站着一个活人（清剿局实测可复现）。
    var on_field := 0
    for e in get_tree().get_nodes_in_group("enemies"):
        if is_ancestor_of(e) and not e.is_queued_for_deletion():
            on_field += 1
    enemy_count = maxi(enemy_count, on_field)
    hostage_count = map.spawn_hostages(self, GameState.pending_seed)
    evidence_count = map.spawn_evidence(self, GameState.pending_seed)
    level_ready = true
    LoadingGate.finish()
    # 建关之后再落一次场景相关的设置：WorldEnvironment 是 builder 刚建的，
    # SSAO / 辉光 / 雾 / 色调映射与房间灯限流要落到这一关自己的环境上。
    Gfx.apply_scene(self)

    # 图外兜底（掉出地图的人捞回最后踩实点）：只搬坐标、不进任何结算账
    var net := WorldNet.new()
    net.name = "WorldNet"
    add_child(net)

    # 2. 流程与 UI
    gm = GameManager.new()
    add_child(gm)
    # 目标导演：这一局「干什么」由它算（读圈、数送到的人、放装置、看波次）。
    # 清剿局它也挂着，但不接管收工判据 —— 那一局走的还是 GameManager 原来那条 if。
    director = Director.new()
    director.name = "ObjectiveDirector"
    add_child(director)
    director.setup(self, gm, map, GameState.mission, GameState.op)
    gm.director = director
    # 导演会把"这张图没排上的玩法"回落成该图的清剿，后面简报/结算都按回落后的这行说话
    scenario = director.row

    hud = HUD.new()
    add_child(hud)
    post = PostFX.new()
    post.hud = hud
    add_child(post)
    # 帧时间读数表（F3）：性能项的取舍要靠它给数，headless 只验它的分桶语义
    var perf := PerfProbe.new()
    perf.name = "PerfProbe"
    add_child(perf)
    results = ResultsScreen.new()
    add_child(results)
    pause_menu = PauseMenu.new()
    add_child(pause_menu)
    menu = MainMenu.new()
    add_child(menu)

    menu.replay_library_requested.connect(func() -> void:
        get_tree().paused = false
        if LoadingGate.transition("res://scenes/replay/replay_library.tscn", "回放档案") != OK:
            push_error("Cannot open replay library"))
    menu.start_requested.connect(_on_menu_start)
    menu.tdm_requested.connect(func() -> void: _open_tdm.call_deferred())
    menu.channel_zero_requested.connect(func() -> void:
        get_tree().paused = false
        if LoadingGate.transition("res://scenes/horror/channel_zero.tscn", "零号频道 · 深夜电视台") != OK:
            push_error("Cannot open channel zero"))
    menu.training_requested.connect(func() -> void:
        get_tree().paused = false
        if LoadingGate.transition("res://scenes/flow/training.tscn", "行动前训练") != OK:
            push_error("Cannot open production training"))
    menu.quit_requested.connect(AudioManager.request_quit)
    menu.environment_requested.connect(func() -> void:
        get_tree().paused = false
        var error: Error = LoadingGate.transition("res://scenes/dev/villa_art_slice.tscn", "别墅 · 旧切片预览")
        if error != OK:
            push_error("Cannot open furnished villa preview"))
    menu.motel_requested.connect(func() -> void:
        get_tree().paused = false
        var error: Error = LoadingGate.transition("res://scenes/dev/motel_ring_select.tscn", "夜栖旅馆 · 双环行动")
        if error != OK:
            push_error("Cannot open rebuilt motel selection"))
    menu.legacy_maps_requested.connect(func() -> void:
        get_tree().paused = false
        var error: Error = LoadingGate.transition("res://scenes/dev/legacy_maps.tscn", "经典地图")
        if error != OK:
            push_error("Cannot open legacy maps page"))
    menu.labs_requested.connect(func() -> void:
        get_tree().paused = false
        Engine.set_meta("lab_hub_from_game", true)
        var error: Error = LoadingGate.transition("res://scenes/labs/lab_hub.tscn", "内容与实验室")
        if error != OK:
            push_error("Cannot open lab hub"))

    results.restart_requested.connect(_restart_run)
    results.menu_requested.connect(_back_to_menu)

    pause_menu.resume_requested.connect(_resume)
    pause_menu.restart_requested.connect(_restart_run)
    pause_menu.menu_requested.connect(_back_to_menu)
    pause_menu.fullscreen_requested.connect(toggle_fullscreen)
    # P3 计划-突袭：行动计划面板（平面图 + 入口选择）。
    plan_panel = PlanPanel.new()
    plan_panel.visible = false
    plan_panel.z_index = 100
    add_child(plan_panel)
    pause_menu.plan_requested.connect(_open_plan)
    plan_panel.close_requested.connect(_close_plan)
    plan_panel.entry_chosen.connect(_apply_plan_entry)

    EventBus.run_finished.connect(_on_run_finished)
    EventBus.player_died.connect(_on_player_died)

    AudioManager.start_ambient()

    # 开发用开关：`godot --path . -- --auto` 直接开局，停在主菜单那一步跳过。
    # 它存在的理由不是省两次点击：headless 与离线渲染（--write-movie）都摸不到鼠标，
    # 而"撤离圈画没画出来、HUD 那几行排不排得下"这类问题只有渲染出来的帧能回答。
    if "--auto" in OS.get_cmdline_user_args():
        GameState.auto_start = true

    if GameState.auto_start:
        GameState.auto_start = false
        _start_run()
    else:
        _enter_menu()


func _open_tdm() -> void:
    get_tree().paused = false
    var error := LoadingGate.transition("res://scenes/tdm/match.tscn", "团队死斗 · 5v5 · 运输船")
    if error != OK:
        preload("res://scripts/tdm/tdm_settings.gd").cancel_training_request()
        LoadingGate.finish()
        push_error("Cannot open team deathmatch: " + str(error))
        # CLI 提前返回时还没有菜单；转场失败也须回到原入口，不能留在空场景。
        if menu == null:
            _ready.call_deferred()


func _process(delta: float) -> void:
    if mode == Mode.MENU and menu_cam != null:
        _menu_time += delta * 0.06
        var r := 21.0
        menu_cam.position = Vector3(cos(_menu_time) * r, 7.5 + sin(_menu_time * 0.7) * 1.5, sin(_menu_time) * r + 3.0)
        menu_cam.look_at(Vector3(0, 2.0, 0))


func _enter_menu() -> void:
    mode = Mode.MENU
    GameState.daily_mode = false
    # Keep the seed that actually built/spawned this world. Retry/menu entry
    # already choose a new seed before reloading; rerolling here breaks identity.
    menu_cam = Camera3D.new()
    menu_cam.fov = 62.0
    add_child(menu_cam)
    menu_cam.make_current()
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _mission_config() -> Dictionary:
    return MissionLaunch.capture(GameState.mission, GameState.op, GameState.difficulty,
        GameState.level_variant, GameState.pending_seed)


func _reload_for_launch() -> void:
    GameState.auto_start = true
    var error: Error = get_tree().reload_current_scene()
    if error != OK:
        GameState.auto_start = false
        _launch_pending = false
        menu.visible = false
        _show_build_failure("launch_reload: " + str(error))


func _on_menu_start(daily: bool) -> void:
    var route: String = MissionLaunch.decide(_prepared_config, _mission_config(),
        level_ready, mode == Mode.MENU, _launch_pending, daily)
    if route == MissionLaunch.REJECT:
        return
    _launch_pending = true
    AudioManager.play_2d("ui_click")
    if Missions.map_key(GameState.mission)=="mall" and not "--legacy-mall" in OS.get_cmdline_user_args():
        GameState.daily_mode = daily
        GameState.daily_seed = int(Time.get_date_string_from_system().replace("-","")) if daily else 0
        GameState.pending_seed = GameState.daily_seed if daily else randi()
        if not Engine.has_meta("cqb_bot_profile_lock"):
            GameState.bot_profile_id = GameState.profile_for_difficulty()
        Engine.set_meta("mall_reset_launch",true)
        Engine.set_meta("mall_reset_daily",Time.get_date_string_from_system() if daily else "")
        get_tree().change_scene_to_file("res://scenes/dev/mall_reset.tscn")
        return
    GameState.daily_mode = daily
    if daily:
        GameState.daily_seed = int(Time.get_date_string_from_system().replace("-", ""))
        GameState.pending_seed = GameState.daily_seed
    if route == MissionLaunch.REBUILD:
        _reload_for_launch()
    else:
        _start_run()


func _start_run() -> void:
    if not level_ready or mode != Mode.MENU:
        return
    # Bot 学习 P2：本局 BotProfile 按难度定（映射表在 GameState）；
    # 锦标赛/测试锁定（cqb_bot_profile_lock）时不覆盖外部指定的档案。
    if not Engine.has_meta("cqb_bot_profile_lock"):
        GameState.bot_profile_id = GameState.profile_for_difficulty()
    # Also protect direct/automation callers; a menu selection is not a rebuild.
    if MissionLaunch.requires_rebuild(_prepared_config, _mission_config()):
        _launch_pending = true
        _reload_for_launch()
        return
    mode = Mode.RUNNING
    # Actual pose collection currently costs milliseconds on CPU. Explicit
    # opt-in until the production budget is met; never tax every normal mission.
    if Engine.get_meta("cqb_live_replay_enabled", false):
        # 生产默认 tactical 代；legacy_detail 只供回归钉兼容代契约，无玩家入口（P4-4 S1 定版，详见 live_replay.gd 头注）
        live_replay = (preload("res://scripts/replay/live_replay.gd").new() if Engine.get_meta("cqb_replay_legacy_detail", false) else preload("res://scripts/replay/tactical_replay.gd").new())
        live_replay.name = "LiveReplay"
        add_child(live_replay)
        results.replay_requested.connect(live_replay.open)
    if menu_cam != null:
        menu_cam.queue_free()
        menu_cam = null
    menu.visible = false

    player = Player.new()
    add_child(player)
    # Map-owned camera settings: legacy maps retain Player defaults.
    if map.has_method("configure_player"):
        map.configure_player(player)
    # 入口点：别墅 / 北仓直接读 const 字段；商场图走 get_player_entry()
    # 暴露两入口随机（plan §2.2.1）—— 其他两张图没有这两个方法也不会出问题，
    # 因为 Object 资源查 get_player_entry() 不存在时返回 null，map.get() 兜底。
    if map.has_method("get_player_entry_for"):
        player.position = map.get_player_entry_for(self)
    elif map.has_method("get_player_entry"):
        player.position = map.get_player_entry()
    else:
        player.position = map.PLAYER_ENTRY

    # AI 队友
    if GameState.with_buddy:
        var buddy: Buddy = map.make_buddy() if map.has_method("make_buddy") else Buddy.new()
        add_child(buddy)
        if map.has_method("get_buddy_entry_for"):
            buddy.position = map.get_buddy_entry_for(self)
        elif map.has_method("get_buddy_entry"):
            buddy.position = map.get_buddy_entry()
        else:
            buddy.position = map.BUDDY_ENTRY
        buddy.rotation.y = PI
        # P3 计划-突袭：规划阶段预置的搭档站位（Engine meta 跨重载），开局走到该点占区。
        if Engine.has_meta("plan_buddy_hold"):
            var hp: Array = Engine.get_meta("plan_buddy_hold")
            if hp.size() == 3:
                buddy.command_hold_at(Vector3(float(hp[0]), float(hp[1]), float(hp[2])))
            Engine.remove_meta("plan_buddy_hold")

    hud.bind_player(player)
    hud.appear()
    # 简报要把「这一局有多吵」写在脸上，装备选择才有后果。
    # 口径与实战统一走 per-gun（主武器槽）：原先读旧全局字段，玩家给主武器
    # 单独装了抑制器时简报仍写「无抑制器」（P4-2 S3）。
    var m: Dictionary = Missions.at(GameState.mission)
    var att0: Dictionary = GameState.attachments_for(GameState.gun_id(0))
    var gun_r := SoundBus.radius_of(SoundBus.GUNSHOT_SUPPRESSED) \
        if bool(att0["suppressor"]) else SoundBus.radius_of(SoundBus.GUNSHOT)
    # 抬头与纵深说明都取**行动行**：清剿行这两栏是现场从任务表合成的（逐字相同），
    # 新玩法各行有自己的目标句。原来这里直接用任务的 brief_head，
    # 于是守点局第一行写着「清除别墅内全部敌人」—— 屏幕上教的是另一种打法。
    var head := String(scenario.get("brief_head", m["brief_head"]))
    var span := String(scenario.get("span_note", m["span_note"]))
    if int(scenario.get("op", 0)) != 0:
        head = "%s\n%s" % [String(scenario.get("name", "")), head]
    var story := ""
    for s in scenario.get("story", []):
        story += "\n%s" % String(s)
    hud.show_briefing("%s\n屋内绑着 %d 名人质 · 误伤即任务失败\n桌上 %d 处物证记得收走 · 门可以踹 · 敌人会听声 · 可以投降%s\n出发装备：%s + %s · 步枪枪声半径 %dm（%s）" % [
        head, hostage_count, evidence_count, story,
        "抑制器" if bool(att0["suppressor"]) else "无抑制器",
        "三倍镜" if int(att0["optic"]) == WeaponData.OPTIC_SCOPE else "红点", gun_r, span])

    gm.begin(enemy_count, hostage_count, evidence_count)
    EventBus.run_started.emit()
    if TelemetryRecorder.enabled():
        telemetry = TelemetryRecorder.new()
        telemetry.name = "Telemetry"
        add_child(telemetry)
        var tmeta := _telemetry_meta()
        tmeta["map_id"] = Missions.map_key(GameState.mission)
        tmeta["map_index"] = GameState.mission
        tmeta["mode"] = String(scenario.get("name", ""))
        tmeta["op"] = GameState.op
        tmeta["seed"] = GameState.pending_seed
        tmeta["difficulty"] = GameState.difficulty
        tmeta["bot_profile"] = BotProf.describe()
        # 布防计划身份入元数据（回放/复盘可复现）；分配明细在 begin 之后补记
        # 一条 station_assignment 事件——刷怪发生在遥测建账之前，结果由
        # builder 暂存在场景 meta 上（见各 builder 的 defense_assignment）。
        var dp_rt := DefenseRuntime.new()
        dp_rt.setup(Missions.map_key(GameState.mission), GameState.defense_adaptation)
        tmeta["defense_plan"] = dp_rt.describe()
        tmeta["defense_adaptation"] = GameState.defense_adaptation
        telemetry.begin_round(tmeta)
        telemetry.bind_player(player)
        if has_meta("defense_assignment"):
            TelemetryRecorder.evt("station_assignment", get_meta("defense_assignment"))
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _restart_run() -> void:
    GameState.pending_seed = GameState.daily_seed if GameState.daily_mode else randi()
    GameState.auto_start = true
    get_tree().paused = false
    get_tree().reload_current_scene()


func _back_to_menu() -> void:
    GameState.daily_mode = false
    GameState.pending_seed = randi()
    GameState.auto_start = false
    get_tree().paused = false
    get_tree().reload_current_scene()


func _resume() -> void:
    get_tree().paused = false
    pause_menu.visible = false
    mode = Mode.RUNNING
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


# ============================================================
#  P3 计划-突袭：行动计划面板（平面图 + 入口选择 + 简报折叠）
# ============================================================

func _open_plan() -> void:
    if not has_meta("villa_mission"):
        return  # 目前仅别墅有 definition 平面图数据
    var s: Dictionary = get_meta("villa_mission")
    var def = s.get("definition")
    if def == null:
        return
    var spec: Dictionary = get_meta("villa_mission_spec") if has_meta("villa_mission_spec") else {}
    var m: Dictionary = Missions.at(GameState.mission)
    var head := String(scenario.get("brief_head", m.get("brief_head", "")))
    var span := String(scenario.get("span_note", m.get("span_note", "")))
    var brief := "%s\n%s" % [head, span]
    var detail := ""
    for st in scenario.get("story", []):
        detail += "%s\n" % String(st)
    detail += "\n屋内 %d 名人质 · %d 处物证\n敌人会听声 · 可以投降 · 门可以踹" % [hostage_count, evidence_count]
    # 每次打开重建面板（入口选择/楼层态重置）；CanvasLayer 压在暂停菜单(40)之上。
    var old_layer := get_node_or_null("PlanLayer")
    if old_layer != null:
        old_layer.queue_free()
    var layer := CanvasLayer.new()
    layer.layer = 60
    layer.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
    layer.name = "PlanLayer"
    plan_panel = PlanPanel.new()
    # 别墅软墙（墙体破坏丰富化 H）：若有可炸隔断，传给计划面板在平面图标注。
    var softwall: Dictionary = get_meta("villa_soft_wall") if has_meta("villa_soft_wall") else {}
    plan_panel.setup(def, spec, brief, detail, softwall)
    plan_panel.close_requested.connect(_close_plan)
    plan_panel.entry_chosen.connect(_apply_plan_entry)
    plan_panel.buddy_hold_chosen.connect(_apply_plan_buddy)
    layer.add_child(plan_panel)
    add_child(layer)
    Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _close_plan() -> void:
    var layer := get_node_or_null("PlanLayer")
    if layer != null:
        layer.queue_free()
    plan_panel = null
    Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _apply_plan_entry(entry_id: String) -> void:
    # 入口选择经 Engine meta 跨场景重载传递（同进程）；villa_mission_builder.initialize
    # 读取覆盖 spec.entry，不改 JSON/存档格式。重开本局生效。
    Engine.set_meta("plan_entry_override", entry_id)
    _close_plan()
    _restart_run()


func _apply_plan_buddy(pos: Vector3) -> void:
    # 搭档预置站位经 Engine meta 跨重载；_start_run 创建 buddy 后 command_hold_at。
    Engine.set_meta("plan_buddy_hold", [pos.x, pos.y, pos.z])


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
        toggle_fullscreen()
        return
    # F5：敌人战术档运行时切换（关 → 掩体/蹲/探头 → 再加小队协同）。
    # 为什么不是 F4：F4 已经被队友"就地占区"占了（V5.8），F1/F2 是队友跟随与戒备、F3 是帧时间读数表。
    # 为什么不放暂停菜单：他要判的是"这一枪打出去他缩不缩回掩体"，那得手上正打着的时候改；
    # 菜单要点开、要恢复、还要重开一局才能对比。热键按一次就是同一局的前后两截。
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
        if mode == Mode.RUNNING:
            GameState.cycle_tactics()
            var lvl := GameState.tactics_level(GameState.enemy_tactics)
            hud.notify("敌人战术　%s  [F5 切换]" % GameState.tactics_name(), lvl > 0)
            print("[TACTICS] 切到「%s」" % GameState.tactics_name())
        return
    # O：S4 自适应导演开关（决定性/公平/±30%，见 adaptive_director.gd）。
    # 与 P 同一条纪律：局内热键、不持久化、默认关。
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_O:
        if mode == Mode.RUNNING:
            GameState.adaptive = not GameState.adaptive
            hud.notify("自适应导演　%s  [O 切换]" % ("开 · 压力曲线随档案微调 ±30%" if GameState.adaptive else "关"), GameState.adaptive)
            print("[ADAPTIVE] ", "on" if GameState.adaptive else "off")
        return
    # P：潜行规则开关（PLAN_stealth §1.5 载体，制作人拍板「不要污染正常模式」）。
    # 只圈别墅（消费侧各自判 mission==0）；热键同一局前后两截，与 F5 同一条纪律。
    # Hears.enabled 是听觉那一路的实际开关，随本位一起拨；默认关＝全部老手感逐字不变。
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P:
        if mode == Mode.RUNNING:
            GameState.stealth = not GameState.stealth
            Hears.enabled = GameState.stealth
            hud.notify("潜行规则　%s  [P 切换]" % ("开 · 听觉有遮挡 · 情报只到「那一片」" if GameState.stealth else "关 · 默认手感"), GameState.stealth)
            print("[STEALTH] ", "on" if GameState.stealth else "off")
        return
    if event.is_action_pressed("ui_cancel") and mode == Mode.RUNNING:
        GameState.save_settings()
        get_tree().paused = true
        pause_menu.visible = true
        mode = Mode.PAUSED
        Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


## F11 / 暂停菜单共用：切全屏或窗口，并保持当前鼠标状态
func toggle_fullscreen() -> void:
    var win := get_window()
    GameState.fullscreen = win.mode != Window.MODE_FULLSCREEN
    win.mode = Window.MODE_FULLSCREEN if GameState.fullscreen else Window.MODE_WINDOWED
    GameState.save_settings()
    pause_menu.refresh_fullscreen_label()
    if mode == Mode.RUNNING:
        Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
    AudioManager.play_2d("ui_click", -14.0)


func _notification(what: int) -> void:
    # Alt+Tab 回到窗口后重新抓回鼠标，否则视角不动
    if what == NOTIFICATION_APPLICATION_FOCUS_IN and mode == Mode.RUNNING:
        Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


## 遥测局元数据：房间表/掩体点只从关卡现成数据组装（关卡定义 anchors 里
## role=cover 的点 + cover_points 组的点）；没有这些数据的图两项为空，
## 遥测照记坐标、房间层留给离线补算，不在此硬凑。
func _telemetry_meta() -> Dictionary:
    var rooms: Array = []
    var covers: Array = []
    if has_meta("villa_mission"):
        var s: Dictionary = get_meta("villa_mission")
        var def = s.get("definition")
        if def != null:
            for rid in def.rooms:
                var r: Dictionary = def.rooms[rid]
                var fe := 0.0
                if def.floors.has(r.get("floor")):
                    fe = float(def.floors[r.get("floor")].get("elevation", 0.0))
                rooms.append({"id": String(rid), "floor_elev": fe, "bounds": r.get("bounds", [])})
            for aid in def.anchors:
                var a: Dictionary = def.anchors[aid]
                if String(a.get("role", "")) == "cover":
                    covers.append({"id": String(aid), "pos": a.get("position", [])})
    for cp in get_tree().get_nodes_in_group("cover_points"):
        var n := cp as Node3D
        if n != null:
            covers.append({"id": "cp_%d" % n.get_instance_id(),
                "pos": [n.global_position.x, n.global_position.y, n.global_position.z]})
    return {"rooms": rooms, "cover_points": covers}


func _on_run_finished(result: Dictionary) -> void:
    if telemetry != null:
        telemetry.finish_round(result)
        telemetry.queue_free()
        telemetry = null
    mode = Mode.OVER
    hud.visible = false
    results.show_result(result)
    AudioManager.play_2d("victory" if result["won"] else "defeat", -4.0)


## 关卡这一场走掉时把还在放的声音收干净。--verbose 实测：只在 autoload 的 _exit_tree 里收，
## 退出时仍漏 2 条 AudioStreamWAV + 2 条 AudioStreamPlaybackWAV（引用计数各 1）——
## 那时音频驱动已经把它们抓着了，所以要在场景还在的时候停。
func _exit_tree() -> void:
    AudioManager.stop_all()
    # Runtime adapter reuses this process on retry/menu. Never leave a freed
    # furnished world in the shared Effects owner slot (contract-second red).
    if not is_instance_valid(Effects.level_root) or is_ancestor_of(Effects.level_root):
        Effects.level_root = null


func _on_player_died() -> void:
    # 死亡后稍等倒地动画再结算
    await get_tree().create_timer(2.0, true).timeout
    if mode != Mode.OVER:
        mode = Mode.OVER
        hud.visible = false
        # GameManager 通过 player_died 分支出结果


## Failed geometry/nav never falls back to an unrelated map or claims level_ready.
func _show_build_failure(reason: String) -> void:
    push_error("Mission build failed: "+reason)
    LoadingGate.finish()
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
    var layer:=CanvasLayer.new()
    add_child(layer)
    var box:=VBoxContainer.new()
    box.position=Vector2(40,100)
    box.size.x=1100
    layer.add_child(box)
    var label:=Label.new()
    label.text="关卡载入失败，未开始任务："+reason
    label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    preload("res://scripts/ui/ui_kit.gd").ink(label,20,Color.WHITE)
    box.add_child(label)
    for text in ["重试","退出"]:
        var button:=Button.new()
        button.text=text
        box.add_child(button)
        if text=="重试":button.pressed.connect(func():get_tree().reload_current_scene())
        else:button.pressed.connect(AudioManager.request_quit)
