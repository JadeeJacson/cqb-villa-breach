extends Node
## UI 排版体检：把各个界面按**真实文案**各渲一帧存 PNG，肉眼查排版（裁切 / 重叠 / 居中 / 字体缺字）。
##
## 用法：godot --path . res://tests/shot_ui.tscn   （不能 --headless，headless 不渲染）
##
## 为什么要有它：hud.gd 那个「640 是左上角不是中心」的简报 bug 是在离线渲染帧里才看见的，
## 排版问题读代码读不出来 —— 只能量出来 / 拍出来。
##
## 注意：结算屏那条路径会**写** user://settings.cfg（apply_career / add_record 都会 save），
## 跑之前在 shell 里把存档拷走、跑完拷回来。

const OUT := "F:/Dev/Projects/game-lab/_scratch/"
const Objectives := preload("res://scripts/world/objectives.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")

var _bg: Control
var _save_backup: Dictionary = {}


func _ready() -> void:
    # 出对照图用：CQB_UI_FONT=noto 时关掉窄体拉丁（ui_kit.latin_enabled），其余一字不变。
    if OS.get_environment("CQB_UI_FONT") == "noto":
        Ui.latin_enabled = false
    # 结算那一屏会走 apply_career() / add_record() → 写 user://settings.cfg。
    # 出图工具不该改制作人的生涯档案（实测：污染过的存档让下一轮回归里
    # 「三倍镜只在 A 级以上解锁」那条假红），所以进门前抄一份，出门原样还回去。
    _save_backup = {
        "career": GameState.career.duplicate(true),
        "records": GameState.records.duplicate(true),
        "best": GameState.best_scores.duplicate(true),
        "mission": GameState.mission, "op": GameState.op,
    }
    _build_backdrop()
    await _shot_menu()
    await _shot_loading()
    await _shot_hud()
    await _shot_pause()
    await _shot_results()
    _restore_save()
    print("[UI] 全部截图完成")
    get_tree().quit()


func _restore_save() -> void:
    GameState.career = _save_backup["career"]
    GameState.records = _save_backup["records"]
    GameState.best_scores = _save_backup["best"]
    GameState.mission = int(_save_backup["mission"])
    GameState.op = int(_save_backup["op"])
    GameState.save_settings()


# ============================================================
#  背景：一块有明有暗的"室内"，用来查对比度（纯黑底看什么都看得清，是假象）
# ============================================================

func _build_backdrop() -> void:
    _bg = Control.new()
    _bg.set_anchors_preset(Control.PRESET_FULL_RECT)
    _bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_bg)

    var base := _rect(Rect2(0, 0, 1280, 720), Color(0.055, 0.065, 0.085))
    base.set_anchors_preset(Control.PRESET_FULL_RECT)
    # 天花板/墙面上半
    _rect(Rect2(0, 0, 1280, 300), Color(0.075, 0.085, 0.11))
    # 地面
    _rect(Rect2(0, 470, 1280, 250), Color(0.10, 0.10, 0.115))
    # 一块亮处（门洞/灯光）与一块中灰（家具）
    _rect(Rect2(720, 150, 210, 320), Color(0.30, 0.31, 0.33))
    _rect(Rect2(120, 330, 380, 150), Color(0.17, 0.18, 0.20))
    _rect(Rect2(980, 380, 220, 110), Color(0.22, 0.22, 0.24))


func _rect(r: Rect2, c: Color) -> ColorRect:
    var cr := ColorRect.new()
    cr.color = c
    cr.position = r.position
    cr.size = r.size
    cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _bg.add_child(cr)
    return cr


# ============================================================
#  1) 主菜单 / 帮助 / 装备 / 成就
# ============================================================

func _shot_menu() -> void:
    # 档案里塞一份"打过不少局"的生涯，成就画廊才显得出真实行宽
    GameState.career["runs"] = 37
    GameState.career["wins"] = 21
    GameState.career["best"] = "S"
    GameState.career["ach_of"] = 29
    var done := {}
    for id in ["clean_sweep", "s_rank", "blitz", "iron_evidence", "all_rescued",
            "deadeye", "headhunter", "no_kill", "solo_run", "untouched"]:
        done[id] = "2026-10-0%d" % (1 + done.size() % 9)
    GameState.career["ach"] = done

    var mm := MainMenu.new()
    add_child(mm)
    await _snap("ui_01_menu.png", 1.0)
    _audit("主菜单", mm)

    mm._help_panel.visible = true
    await _snap("ui_02_help.png")
    _audit("操作说明面板", mm._help_panel)
    mm._help_panel.visible = false

    mm._refresh_loadout()
    mm._loadout_panel.visible = true
    await _snap("ui_03_loadout.png")
    _audit("装备与配件面板", mm._loadout_panel)
    mm._loadout_panel.visible = false

    mm._refresh_achievements()
    mm._ach_panel.visible = true
    await _snap("ui_04_ach.png")
    _audit("战功与称号面板", mm._ach_panel)
    mm._ach_panel.visible = false

    mm.queue_free()
    await get_tree().process_frame


# ============================================================
#  1b) 加载门（第二份实例；autoload 那份不经 begin 不点亮）
# ============================================================

func _shot_loading() -> void:
    var gate = load("res://scripts/ui/loading_gate.gd").new()
    add_child(gate)
    gate.begin("别墅 · 带人出来", "烘焙导航网")
    await _snap("ui_04b_loading.png", 0.4)
    _audit("加载门", gate)
    gate.finish()
    await get_tree().create_timer(0.6).timeout
    gate.queue_free()
    await get_tree().process_frame


# ============================================================
#  2) HUD：战斗中两帧（带简报 / 不带简报）＋成就提示条
# ============================================================

func _shot_hud() -> void:
    var hud := HUD.new()
    hud.add_to_group("ui_shot_hud")
    add_child(hud)
    hud.visible = true
    _hud_static(hud)

    # --- A. 开局那 5.5 秒：简报卡（此时任务区与消息栈让位）---
    hud.show_briefing(_briefing_text())
    hud._briefing_time = 99.0
    hud._show_briefing(true)      # _process 不跑（没有真 Player），让位这件事得手动生效
    _hud_feed(hud, 3)
    await _snap("ui_05_hud_briefing.png")
    _audit("HUD 简报屏（简报＋消息栈同框）", hud)

    # --- B. 打到一半：目标行最满的清剿局 ---
    hud._briefing_time = 0.0
    hud._show_briefing(false)
    _hud_objective(hud, "需制服 4 / 12", "3 人待上铐 · 人质 1 / 2 待解缚 · 证据 3 处待收")
    hud.show_prompt("按住", "F", "上铐", ["打死他就是处决，S/A 别想拿"])
    _hud_feed(hud, 6)
    await _snap("ui_06_hud_sweep.png")
    _audit("HUD 战斗中", hud)

    # --- B2. 交互提示最满的一档：关着的门（主行一个键帽 + 五种其余按法）---
    hud.show_prompt("点按", "F", "开一条缝",
        ["Ctrl+F 拉向自己", "贴门按住 F 前后走推拉", "点按 F 关门", "V 踹门", "C+F 低姿观察"])
    await _snap("ui_06b_hud_door.png")
    _audit("HUD 门提示（最满）", hud)

    # --- B3. 长按类：主行动没有键帽，靠下面那条 2px 进度条 ---
    hud.show_prompt("", "", "上铐中 45%", ["按住别松手"], 0.45)
    await _snap("ui_06c_hud_hold.png")
    _audit("HUD 长按进度", hud)
    hud.show_prompt("按住", "F", "上铐", ["打死他就是处决，S/A 别想拿"])

    # --- C. 守点局：时间区那行读秒 ＋ 成就提示条 ---
    _hud_objective(hud, "守住 一层客厅", "32 / 90 s · 圈内 · 增援 2 人已到")
    hud._truck_timer.visible = true
    hud._truck_timer.text = "收工还有 58 s"
    _hud_feed(hud, 5)
    var ach = get_node_or_null("/root/Achievements")
    if ach != null and ach._toast_panel != null:
        ach._toast_label.text = "★ 新成就 · 铁证如山"
        ach._toast_panel.visible = true
        ach._toast_t = 99.0       # 不拨这颗钟，_process 下一帧就把条收了
    await _snap("ui_07_hud_hold_toast.png")

    hud.queue_free()
    await get_tree().process_frame


## 只摆"静态"那批（计时/血/弹药/武器/投掷/手电/队友/准星）——
## HUD 的 _process 需要真 Player 才走，这里照它的摆放逐条摆一遍，不然装饰件全堆在 (0,0)。
func _hud_static(hud: HUD) -> void:
    hud._timer.text = "04:12"
    hud._hp_text.text = "63"
    hud._hp_fill.size.x = (hud.HP_W - 2.0) * 0.63
    hud._ammo_big.text = "17"
    hud._ammo_reserve.text = "/ 62"
    hud._weapon_name.text = "AR-15 CARBINE · 抑制器 · 3 倍镜"
    hud._throwables.text = "闪光 ×3　破片 ×2"
    hud._flashlight_hint.text = "手电 开（T）"
    hud._buddy_lbl.visible = true
    hud._buddy_lbl.text = "VIPER-2 ●●●●○ 交战中 · 闪 2 · 雷 1"
    # 准星四臂 + 红点（hud._process 里的原样）
    var gap := 12.0
    hud._ch[0].position = Vector2(640 - 1, 360 - 9 - gap)
    hud._ch[1].position = Vector2(640 - 1, 360 + gap)
    hud._ch[2].position = Vector2(640 - 9 - gap, 360 - 1)
    hud._ch[3].position = Vector2(640 + gap, 360 - 1)
    hud._ch_dot.visible = true
    hud._ch_glow.visible = true
    hud.show_prompt("", "", "", [])
    _hud_objective(hud, "需制服 8 / 12", "")


func _hud_objective(hud: HUD, main: String, sub: String) -> void:
    hud._objective.text = main
    hud._objective_sub.text = sub


## tier：0 战果 / 1 要动手 / 2 电台 / 3 坏事（与 HUD.TIER_* 同序）
func _hud_feed(hud: HUD, n: int) -> void:
    hud._feed_lines.clear()
    var all := [
        ["只跟着听得见的人走 —— 别离开他半步", 2],
        ["目标已清除 · 爆头", 0],
        ["证据已封存：笔记本电脑", 0],
        ["有人举手 · 按住 F 上铐", 1],
        ["VIPER-2 倒地 · 按住 F 救起", 1],
        ["敌人战术档已切到：协同", 0],
    ]
    for i in mini(n, all.size()):
        hud._feed_lines.append({"text": all[i][0], "t": 4.0, "tier": all[i][1]})
    hud._render_feed()


func _briefing_text() -> String:
    return "别墅 · 带人出来\n夜间行动 · 把别墅里的两组人质带到前院撤离点\n屋内绑着 2 名人质 · 误伤即任务失败\n桌上 3 处物证记得收走 · 门可以踹 · 敌人会听声 · 可以投降\n失踪第三天，钱进了这栋楼。人在里面，枪也在里面。\n两组人质都蒙着眼 —— 他们看不见你，只能跟着你的脚步走。\n房子不用清空，人必须送完。前院东侧那台车是撤离点。\n出发装备：无抑制器 + 红点　·　步枪枪声半径 12 m（别墅纵深约 34 m，人质在西翼储藏室与地下室酒窖）"


# ============================================================
#  3) 暂停菜单 / 键位面板
# ============================================================

func _shot_pause() -> void:
    var pm := PauseMenu.new()
    add_child(pm)
    pm.visible = true
    await _snap("ui_08_pause.png", 0.35)
    _audit("暂停菜单", pm)
    pm._bind_panel.visible = true
    await _snap("ui_09_bind.png")
    _audit("键位设置面板", pm._bind_panel)
    pm.queue_free()
    await get_tree().process_frame


# ============================================================
#  4) 结算屏：赢的一局（信息最满）＋ 砸了的一局（黑牌）
# ============================================================

func _shot_results() -> void:
    GameState.mission = 0
    GameState.op = Objectives.RESCUE

    var r := ResultsScreen.new()
    add_child(r)
    r.show_result({
        "won": true, "rank": "S", "reason": "",
        "time": 149.4, "kills": 7, "headshots": 4, "surrenders": 3, "executed": 0,
        "arrests": 5, "accuracy": 0.62, "shots_hit": 33, "shots_fired": 53,
        "damage_taken": 2.0,
        "hostage_total": 2, "hostage_rescued": 2, "hostage_killed": 0,
        "evidence_total": 3, "evidence_taken": 3,
        "badges": ["干净行动", "教科书", "铁证如山", "爆头大师"],
        "badges_dark": [],
        "ach_new": ["民不为敌", "省弹药"],
        "daily": false,
    })
    await _snap("ui_10_result_win.png", 1.2)
    _audit("结算屏(胜·信息最满)", r)

    r.show_result({
        "won": false, "rank": "F", "reason": "hostage_died",
        "time": 233.0, "kills": 11, "headshots": 2, "surrenders": 1, "executed": 1,
        "arrests": 0, "accuracy": 0.31, "shots_hit": 12, "shots_fired": 39,
        "damage_taken": 6.0,
        "hostage_total": 2, "hostage_rescued": 1, "hostage_killed": 1,
        "evidence_total": 3, "evidence_taken": 1,
        "badges": [], "badges_dark": ["鲁莽", "人质杀手"],
        "ach_new": [], "daily": false,
    })
    await _snap("ui_11_result_lose.png", 1.2)
    _audit("结算屏(败·带耻辱柱)", r)
    r.queue_free()
    await get_tree().process_frame


# ============================================================
#  截图
# ============================================================

# ============================================================
#  量：尺子在本脚本里只负责喊，判据全在 ui_kit.audit()
# ============================================================

func _audit(tag: String, node: Node) -> void:
    var bad := Ui.audit(node)
    print("[UI-尺] %s：%d 条" % [tag, bad.size()])
    for s in bad:
        print("[UI-尺]   · " + String(s))


func _snap(name: String, settle := 0.0) -> void:
    # settle：这一屏带进场动效（主菜单整页淡入、结算屏逐行揭示）时，先把动效等完再拍，
    # 否则拍到的是半透明的中途帧 —— 那种图查不出排版问题，只会让人以为字发灰。
    if settle > 0.0:
        await get_tree().create_timer(settle).timeout
    for i in 4:
        await get_tree().process_frame
    # 自标注：把文件名烧进画面（最上层）——先加层、等它真的画进帧里再取图，
    # 否则拿到的是上一帧（上次就是这么把图文对错位的）。
    var tag_layer := CanvasLayer.new()
    tag_layer.layer = 100
    get_tree().root.add_child(tag_layer)
    var tag := Label.new()
    tag.text = "▍" + name
    tag.add_theme_font_size_override("font_size", 13)
    tag.add_theme_color_override("font_color", Color(1, 0.25, 0.25))
    tag.position = Vector2(4, 2)
    tag.size = Vector2(340, 16)
    tag_layer.add_child(tag)
    for i in 3:
        await get_tree().process_frame
    await RenderingServer.frame_post_draw
    # 再把 HUD 当前那段目标行打进 stdout，图文对不上的时候以这条为准。
    var hud := get_tree().get_first_node_in_group("ui_shot_hud") as HUD
    if hud != null:
        print("[UI] %s  目标行=「%s」 简报=%s 交互=「%s」" % [
            name, hud._objective.text, str(hud._briefing_card.visible), hud._prompt.text])
        print("[UI]      简报卡框=%s 富文本框=%s 内容高=%.0f 文本=%s" % [
            str(hud._briefing_card.size), str(hud._briefing.size),
            hud._briefing.get_content_height(),
            hud._briefing.text.left(46).replace("\n", "⏎")])
    else:
        print("[UI] %s" % name)
    var img := get_viewport().get_texture().get_image()
    var path := OUT + name
    img.save_png(path)
    print("[UI] 已保存 %s（%dx%d）" % [path, img.get_width(), img.get_height()])
    tag_layer.queue_free()
    await get_tree().process_frame
