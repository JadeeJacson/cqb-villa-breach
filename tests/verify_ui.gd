extends Node
## UI 排版回归：把每一屏按**真实文案**搭出来，等容器排完版，再用 `ui_kit.audit()` 问判据。
##
## 用法：godot --headless --path . res://tests/verify_ui.tscn   （退出码 = 失败条数）
##
## 与 tests/shot_ui.tscn 的分工：那边出图给人看"好不好看"，这边钉"不许再画错"。
## 判据四条（撑破 / 出屏 / 偏心 / 压叠）全在 ui_kit.audit()，两边共用同一把尺 ——
## 否则"图上是好的、回归是绿的"可以各说各话。
##
## 为什么单独一个场景而不塞进 verify.gd：排版要等**一帧**容器才排序，
## verify.gd 的步机在 _finish() 那一堆活体检查里同步跑，等不了帧。
##
## 结算屏那条路径会写 user://settings.cfg（apply_career / add_record），
## 所以这里先把 career / records / best_scores 抄一份，跑完原样还回去再存盘 ——
## 回归不该改制作人的生涯档案。

const Ui := preload("res://scripts/ui/ui_kit.gd")
const Objectives := preload("res://scripts/world/objectives.gd")
const Gate := preload("res://scripts/ui/loading_gate.gd")
const LegacySelect := preload("res://scripts/world/legacy/legacy_select.gd")

var _checks := 0
var _errors := 0
var _save_backup: Dictionary = {}


func _ready() -> void:
    _save_backup = {
        "career": GameState.career.duplicate(true),
        "records": GameState.records.duplicate(true),
        "best": GameState.best_scores.duplicate(true),
        "mission": GameState.mission, "op": GameState.op,
    }
    # 契约值钉死（与 verify.gd 同一条纪律）：制作人的偏好不能变成回归的起点
    GameState.mission = 0
    GameState.op = Objectives.RESCUE
    _run()


func _run() -> void:
    await _audit_nonvisual_nodes()
    await _screen_menu()
    await _screen_legacy()
    await _screen_plan()
    await _screen_loading()
    await _screen_hud()
    await _screen_pause()
    await _screen_results()
    _restore_save()
    print("[UI-TEST] 通过 %d / 共 %d，失败 %d" % [_checks - _errors, _checks, _errors])
    AudioManager.request_quit(_errors)


func _audit_nonvisual_nodes() -> void:
    var root := Node.new()
    add_child(root)
    var timer := Timer.new()
    root.add_child(timer)
    var visible_label := Ui.label(timer, "VISIBLE DESCENDANT", 20, Ui.INK,
        Vector2(1278, 0), Vector2(8, 8))
    var hidden := Control.new()
    hidden.visible = false
    root.add_child(hidden)
    Ui.label(hidden, "HIDDEN DESCENDANT", 20, Ui.INK, Vector2(1278, 0), Vector2(8, 8))
    await _settle()
    var report := Ui.audit(root, Ui.FRAME, false)
    _ok(not report.is_empty(), "Timer与普通Node不终止审计，仍量测可见后代")
    var found_visible := false
    var found_hidden := false
    for row in report:
        found_visible = found_visible or row.contains(visible_label.text.left(18))
        found_hidden = found_hidden or row.contains("HIDDEN DESCENDANT")
    _ok(found_visible, "非视觉节点下的文字仍参与越界检查")
    _ok(not found_hidden, "隐藏CanvasItem子树仍跳过")
    root.free()


# ============================================================
#  每一屏
# ============================================================

## 加载门（2026-10-25 新增）：begin 后动画真的在转、排版干净、finish 能收干净。
## 注意这里 new 的是第二份实例（autoload 那份不经过 begin，不该被点亮）。
func _screen_loading() -> void:
    var gate := Gate.new()
    add_child(gate)
    _ok(not gate.visible, "加载门默认不显示（不 begin 就不出现）")
    gate.begin("别墅 · 带人出来", "构建关卡几何")
    await _settle()
    _audit("加载门", gate)
    _ok(gate._title.text == "别墅 · 带人出来", "标题写进加载门")
    _ok(absf(gate._reticle.rotation_degrees) > 0.0,
        "加载动画在转（准星已转过 %.0f°）" % absf(gate._reticle.rotation_degrees))
    gate.finish()
    # headless 跑帧飞快、每帧真实 delta 极小：按帧数等凑不满 0.35s 淡出，得按真实时间等
    var waited := 0.0
    while gate.visible and waited < 3.0:
        await get_tree().create_timer(0.1).timeout
        waited += 0.1
    _ok(not gate.visible, "finish 后加载门收起")
    gate.queue_free()
    await get_tree().process_frame

## 「经典地图」页（2026-12-07 方向 C 改完新增的门）：
## 这一页以前不在任何一屏的审计里，所以它能一直顶着旧的取景器装饰层不变。
func _screen_legacy() -> void:
    var page := LegacySelect.new()
    add_child(page)
    await _settle()
    _audit("经典地图页", page)
    var cards := 0
    for c in _controls_of(page):
        if c is Button and c.is_visible_in_tree() and c.text.contains("老图"):
            cards += 1
    _ok(cards == 5, "老图卡五张都在（实际 %d 张）" % cards)
    page.queue_free()
    await get_tree().process_frame


## 行动计划面板（2026-12-07 方向 C 改完新增的门）：
## 以前它一行 ui_kit 都不引（纯 Button.new + 手写字号颜色，平面图里的中文房名还用的是引擎兼容字体），
## 所以一直没人量它。def 传 null 时它仍然把静态版式搭完（标题 / 三个小标题 / 底行两颗按钮）。
func _screen_plan() -> void:
    var panel := PlanPanel.new()
    add_child(panel)
    panel.setup(null, {}, "别人 · 清剿
一层干净再上二层。", "细节")
    await _settle()
    _audit("行动计划面板", panel)
    var flat := 0
    for c in _controls_of(panel):
        if c is Button and c.theme_type_variation == &"PanelButton":
            flat += 1
    _ok(flat == 5, "面板五颗按钮全是 PanelButton（实际 %d 颗）" % flat)
    panel.queue_free()
    await get_tree().process_frame


func _screen_menu() -> void:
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
    await _settle()
    _audit("主菜单", mm)
    var entries: Array[Control] = []
    for c in _controls_of(mm):
        if c is BaseButton and c.is_visible_in_tree(): entries.append(c)
    var overlaps := 0
    for i in entries.size():
        for j in range(i + 1, entries.size()):
            if entries[i].get_global_rect().intersects(entries[j].get_global_rect()): overlaps += 1
    _ok(overlaps == 0, "主线地图、训练与回放入口没有按钮重叠（%d）" % overlaps)

    mm._help_panel.visible = true
    await _settle()
    _audit("操作说明面板", mm._help_panel)
    for entry in entries:
        if entry is Button and entry.text == "已保存回放":
            _ok(not entry.is_visible_in_tree(), "面板展开时回放库入口隐藏")

    mm._refresh_loadout()
    mm._loadout_panel.visible = true
    await _settle()
    _audit("装备与配件面板", mm._loadout_panel)
    # 主行动与四个开局条目必须同宽同左缘：旧版实测中心 642/700/663/640…，
    # 因为 Button 的最小尺寸跟着文字长，把 `pos - (140,0)` 的居中假设顶破了。
    # 方向 C（2026-12-07）改成左列版式后，这条判据从"同中心"换成"同左缘 + 同宽"。
    # 只认「按钮列」那一根 VBox：面板里也有按钮，它们的坐标是面板内的，混进来就是假红。
    var widths := {}
    var off := 0
    for c in _controls_of(mm):
        if not (c is Button) or (c.get_parent() as Node).name != "按钮列":
            continue
        widths[int(c.size.x)] = true
        # 容器里的子节点 position 是**父节点内**的坐标（这里是 0），要拿屏幕位置得用 global_position
        if absf(c.global_position.x - 84.0) > 1.0:
            off += 1
    _ok(off == 0, "主菜单按钮左缘全部对齐 84（偏的 %d 颗）" % off)
    _ok(widths.size() == 1, "主菜单按钮同宽（实测量出 %d 种宽度）" % widths.size())

    mm._loadout_panel.visible = false
    mm._refresh_achievements()
    mm._ach_panel.visible = true
    await _settle()
    _audit("战功与称号面板", mm._ach_panel)
    await _screen_graphics_entry(mm, "主菜单")
    mm.queue_free()
    await get_tree().process_frame


## 画质与性能入口（主菜单右栏 / 暂停菜单底栏）：按下去要真能打开那一层，
## 且那一层自己的排版要干净。入口本身也是契约 —— 没有入口这套设置等于没做。
func _screen_graphics_entry(host: Node, where: String) -> void:
    var btn: Button = null
    for c in _controls_of(host):
        # 主菜单那颗写的是「画 质 与 性 能」（字距），暂停菜单那颗是「画质与性能」——
        # 去掉空格再比，两边都算数。
        if c is Button and String(c.text).replace(" ", "").contains("画质与性能"):
            btn = c
    _ok(btn != null, "%s有「画质与性能」入口" % where)
    var panel: CanvasLayer = host.get("_graphics_panel") as CanvasLayer
    if btn == null or panel == null:
        return
    btn.pressed.emit()
    await _settle()
    _ok(panel.visible, "%s点入口能打开画质与性能面板" % where)
    _audit("画质与性能面板（%s）" % where, panel)
    panel.close_panel()
    await _settle()


func _screen_hud() -> void:
    var hud := HUD.new()
    add_child(hud)
    hud.visible = true
    hud._timer.text = "04:12"
    hud._objective.text = "需制服 4 / 12"
    hud._objective_sub.text = "3 人待上铐 · 人质 1 / 2 待解缚 · 证据 3 处待收"
    hud._buddy_lbl.text = "VIPER-2 ●●●●○ 交战中 · 闪 2 · 雷 1"
    hud._buddy_lbl.visible = true
    hud._flashlight_hint.text = "手电 开（T）"
    hud._weapon_name.text = "AR-15 CARBINE · 抑制器 · 3 倍镜"
    hud._ammo_big.text = "17"
    hud._ammo_reserve.text = "/ 62"
    hud._throwables.text = "闪光 ×3　破片 ×2"
    hud.show_prompt("点按", "F", "开一条缝",
        ["Ctrl+F 拉向自己", "贴门按住 F 前后走推拉", "点按 F 关门", "V 踹门", "C+F 低姿观察"])
    for i in 4:
        hud._feed_lines.append({"text": "只跟着听得见的人走 —— 别离开他半步", "t": 4.0, "tier": 2})
    hud._render_feed()
    await _settle()
    _audit("HUD 战斗中", hud)

    # 交互提示必须真的居中：旧版框从 640 起、宽 500、居中对齐 → 字画在 842~938
    var ir := Rect2(hud._prompt.global_position, hud._prompt.size)
    _ok(absf(ir.position.x + ir.size.x * 0.5 - 640.0) <= 1.0,
        "交互提示中心在 640（实际 %.0f）" % (ir.position.x + ir.size.x * 0.5))
    _ok(ir.end.x <= 1280.0 and ir.end.y <= 720.0, "交互提示整框在屏内")
    # 上面两条量的是框，框里得真有东西：主行 = 键帽 + 动词，次行在主行下面。
    _ok(hud._prompt.visible and hud._prompt.cap.visible and hud._prompt.verb_label.text != "",
        "交互提示主行有键帽和动词")
    _ok(hud._prompt.hints_label.visible and hud._prompt.hints_label.global_position.y
            > hud._prompt.verb_label.global_position.y + hud._prompt.verb_label.size.y,
        "其余按法降级到主行下面那一行")
    var hints := ["完成后自动保存"]
    hud.show_prompt("按住", "F", "确认", hints, 0.25)
    hud.show_prompt("按住", "F", "确认", hints, 0.75)
    _ok(is_equal_approx(hud._prompt.bar.size.x, hud._prompt.bar_bg.size.x * 0.75),
        "长按同一条提示时进度条会持续刷新")
    hints[0] = "已保存"
    hud.show_prompt("按住", "F", "确认", hints)
    _ok(not hud._prompt.bar.visible and hud._prompt.hints_label.text == "已保存",
        "同数组原地修改和进度条开关会触发更新")
    hud._prompt.hide_prompt()
    hud.show_prompt("按住", "F", "确认", hints)
    _ok(hud._prompt.visible and hud._prompt.text.contains("已保存"), "隐藏后同一条提示可以再次出现")
    # 消息栈分级：四档四个色，不能又退回一色（旧版整栈一个琥珀，击毙和电台词长得一样）
    var seen := {}
    for k in [HUD.TIER_TACTIC, HUD.TIER_ORDER, HUD.TIER_RADIO, HUD.TIER_ALERT]:
        seen[HUD.TIER_COLOR[k]] = true
    _ok(seen.size() == 4, "消息栈四档四个不同颜色（实际 %d 种）" % seen.size())
    # 这条里面要等帧（_settle），必须 await —— 不 await 的话它一挂起，
    # 下面那行 queue_free 就把 HUD 提前拆了（实测：_audit 收到一个已释放的对象）
    await _screen_hud_briefing(hud)
    hud.queue_free()
    await get_tree().process_frame


func _screen_hud_briefing(hud: HUD) -> void:
    hud.show_briefing("别墅 · 带人出来\n夜间行动 · 把别墅里的两组人质带到前院撤离点\n" +
        "屋内绑着 2 名人质 · 误伤即任务失败\n桌上 3 处物证记得收走 · 门可以踹\n" +
        "失踪第三天，钱进了这栋楼。人在里面，枪也在里面。\n" +
        "出发装备：无抑制器 + 红点 · 步枪枪声半径 12m（别墅纵深约 34 m）")
    hud._briefing_time = 99.0
    hud._show_briefing(true)
    await _settle()
    _audit("HUD 简报屏", hud)
    _ok(hud._briefing.get_content_height() > 100,
        "简报卡里真的有字（内容高 %d）" % hud._briefing.get_content_height())
    _ok(hud._briefing_card.global_position.y + hud._briefing_card.size.y <= 360.0,
        "简报卡不盖住准星（卡片底 y=%.0f）" % (hud._briefing_card.global_position.y
            + hud._briefing_card.size.y))
    _ok(not hud._task_box.visible, "简报期间任务区让位（右上那块地只有一个主人）")


func _screen_pause() -> void:
    var pm := PauseMenu.new()
    add_child(pm)
    pm.visible = true
    await _settle()
    _audit("暂停菜单", pm)
    pm._bind_panel.visible = true
    await _settle()
    _audit("键位设置面板", pm._bind_panel)
    await _screen_graphics_entry(pm, "暂停菜单")
    pm.queue_free()
    await get_tree().process_frame


func _screen_results() -> void:
    var r := ResultsScreen.new()
    add_child(r)
    r.show_result({
        "won": true, "rank": "S", "reason": "",
        "time": 149.4, "kills": 7, "headshots": 4, "surrenders": 3, "executed": 0,
        "arrests": 5, "accuracy": 0.62, "shots_hit": 33, "shots_fired": 53,
        "damage_taken": 2.0, "hostage_total": 2, "hostage_rescued": 2, "hostage_killed": 0,
        "evidence_total": 3, "evidence_taken": 3,
        "badges": ["干净行动", "教科书", "铁证如山", "爆头大师"], "badges_dark": [],
        "ach_new": ["民不为敌", "省弹药"], "daily": false, "par_s": 170.0,
    })
    await _settle()
    _audit("结算屏（胜·信息最满）", r)
    # 统计块不许长到按钮头上：旧版 17 行装进 240px 的框，尾巴直接盖住「再来一次」
    var body := Rect2(r._body.global_position, r._stats.size + Vector2(0, r._honor.size.y))
    _ok(body.end.y <= 566.0, "统计与荣誉块收在按钮之上（块底 y=%.0f）" % body.end.y)

    r.show_result({
        "won": false, "rank": "F", "reason": "hostage_died",
        "time": 233.0, "kills": 11, "headshots": 2, "surrenders": 1, "executed": 1, "roe_violations": 4,
        "arrests": 0, "accuracy": 0.31, "shots_hit": 12, "shots_fired": 39,
        "damage_taken": 6.0, "hostage_total": 2, "hostage_rescued": 1, "hostage_killed": 1,
        "evidence_total": 3, "evidence_taken": 1, "badges": [],
        "badges_dark": ["鲁莽", "人质杀手"], "ach_new": [], "daily": false, "par_s": 170.0,
    })
    await _settle()
    _audit("结算屏（败·带处决与交战违规）", r)
    var roe_visible := false
    for c in _controls_of(r):
        if c is Label and c.text.contains("射击犹豫/举手者") and c.text.contains("4 次"):
            roe_visible = true
    _ok(roe_visible, "结算明确显示交战违规次数、原因与评级封顶")
    _ok(r._body.global_position.y + r._body.get_combined_minimum_size().y <= 566.0,
        "最坏处决+违规文案仍收在按钮上方")
    r.queue_free()
    await get_tree().process_frame


# ============================================================
#  帮手
# ============================================================

## 容器要一帧才排序，字体量具要一帧才拿到 shaped 结果 —— 多等几帧，别拿半成品比
func _settle() -> void:
    for i in 6:
        await get_tree().process_frame


func _audit(where: String, root: Node) -> void:
    var bad := Ui.audit(root)
    _ok(bad.is_empty(), "%s 排版 0 条违规（实际 %d 条）" % [where, bad.size()])
    for s in bad:
        print("       · ", s)


## 整棵子树里的 Control。默认参数不能写 `[]`（GDScript 的默认值是共享的，第二次调用会带着上次的）
func _controls_of(n: Node) -> Array[Control]:
    var out: Array[Control] = []
    _collect(n, out)
    return out


func _collect(n: Node, out: Array[Control]) -> void:
    for c in n.get_children():
        if c is Control:
            out.append(c)
            _collect(c, out)


func _ok(cond: bool, label: String) -> void:
    _checks += 1
    if cond:
        print("  OK   ", label)
    else:
        _errors += 1
        print("[FAIL] ", label)


func _restore_save() -> void:
    GameState.career = _save_backup["career"]
    GameState.records = _save_backup["records"]
    GameState.best_scores = _save_backup["best"]
    GameState.mission = int(_save_backup["mission"])
    GameState.op = int(_save_backup["op"])
    GameState.save_settings()
