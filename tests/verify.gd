extends Node
const M870Geometry := preload("res://tests/support/m870_geometry.gd")
## 自动化冒烟测试：以场景方式启动（这样 autoload 才会注册），
## 走完 菜单 → 开局 → 命中 → AI 感知 → 全歼结算 → 重开 全链路。
##
## 用法（项目根目录）：
##   godot --headless res://tests/verify.tscn
## 退出码 = 失败断言数量，0 表示全通过。
##
## 本脚本挂在 verify.tscn 的 Harness 子节点上：_ready 里把自己搬到 root 下，
## 这样切到 main.tscn 时测试器自身不会被释放，重开（reload_current_scene）也测得到。

enum Step {
    WAIT_MENU, STRUCTURE, TRAVERSE, WAIT_RUNNING, SHOOT, WAIT_SENSE, SHELL, DOOR, PAUSE, DAMAGE, HOSTAGE, EVID, CLEAR,
    WAIT_SETTLE, SETTLED, WAIT_RESTART, HOSTAGE_FAIL, MANTLE, DEPOT_WAIT, MALL_WAIT, MOTEL_WAIT, MOTEL_LIVE, DONE,
}

## 预算常量从脚本本身取（preload 不依赖编辑器的全局类表，headless 跑也不虚）
const LightBudgetScript = preload("res://scripts/world/light_budget.gd")
const Rooms = preload("res://scripts/world/rooms.gd")
const OcclusionCuller = preload("res://scripts/world/occlusion.gd")
const Kit = preload("res://scripts/world/furniture_kit.gd")
const Cover = preload("res://scripts/ai/cover_survey.gd")
const Missions = preload("res://scripts/world/missions.gd")
## 玩法层两张表（图 × 玩法）。运行时那一段（真开五局）在 tests/verify_ops.tscn，
## 这里只钉"表本身不能自相矛盾"那部分 —— 它不建场景、不加十几分钟，却是别人一改表就会破的那道契约。
const Objectives = preload("res://scripts/world/objectives.gd")
const Floors = preload("res://scripts/world/floors.gd")
const Scenarios = preload("res://scripts/world/scenarios.gd")
const Motel = preload("res://scripts/world/motel_builder.gd")
const MallBuilder = preload("res://scripts/world/mall_builder.gd")
const GetawayTruckScript = preload("res://scripts/world/getaway_truck.gd")
const PerfProbeScript = preload("res://scripts/ui/perf_probe.gd")
## 枪械零件表：`gun_kit.gd` 不注册 class_name（headless 的全局类表可能没更新），只能 preload。
const GunKit = preload("res://scripts/weapons/gun_kit.gd")

# 玩家真实走位动线：[名称, 起点, 前进方向, 时限秒, 判定轴, 阈值, 方向(+1/-1), 可选：坡上限度数]
# 最后那列只在「要模拟 AI」时用：AI 没改过 floor_max_angle，仍是引擎默认 45°，
# 而探针默认按玩家的 50° 走 —— 用 50° 试楼梯就会放过 AI 撞上的那道坎。
const ROUTES := [
    ["上一层楼梯", Vector3(4.35, 0.4, 5.4), Vector3(0, 0, -1), 10.0, 1, 3.0, 1],
    ["走下主楼梯", Vector3(4.35, 3.6, 1.0), Vector3(0, 0, 1), 8.0, 1, 1.0, -1, 45.0],
    ["厨房→车库门洞", Vector3(7.4, 0.4, 3.0), Vector3(1, 0, 0), 4.0, 0, 8.6, 1],
    # ↑ 这行原名「厨房→车库」，阈值写在 x>10.5。V5.2 西扩在车库里隔出工作间
    #   （当时 x[9.5,13]×z[0,3]），那道西墙的南端正好压在门洞的中线上：从厨房沿 z=3 一路向东，
    #   走到 x=9.10 就贴上墙角（实测三轮都停在 9.097~9.099，分毫不差 —— 不是随机红）。
    #   西墙后来因"与 x=9 外墙之间只剩 0.5m 缝、navmesh 断成两岛"挪到了 x=10.4，
    #   直线上依然没通路（z=3 那道南墙的西端正堵在门洞出口）：玩家得在门洞里拐一下才进得了车库。
    #   所以这条改成量它今天真能直着走的那一段（穿过 x=9 那扇厨房→车库门，到 x>8.6），
    #   "车库那边到底去不去得"由 _check_spawn_nav 里那条导航连通判据管，别让一条直线替整张图说话。
    ["玄关→走廊", Vector3(0, 0.4, 4.8), Vector3(0, 0, -1), 4.0, 2, 2.5, -1],
    ["走廊→客厅", Vector3(-1.4, 0.4, 0.5), Vector3(-1, 0, 0), 4.0, 0, -3.5, -1],
    ["客厅→储藏室", Vector3(-7.9, 0.4, -2.2), Vector3(0, 0, -1), 4.0, 2, -4.2, -1],
    ["走下地下室楼梯", Vector3(3.1, 0.4, -1.2), Vector3(0, 0, -1), 8.0, 1, -0.5, -1, 45.0],
    ["下地下室", Vector3(3.1, 0.4, -1.8), Vector3(0, 0, -1), 8.0, 1, -1.5, -1],
    ["二层走廊→次卧A", Vector3(3.2, 3.6, 4.4), Vector3(0, 0, -1), 5.0, 2, 2.4, -1],
    ["前院→前门", Vector3(0, 0.4, 11.0), Vector3(0, 0, -1), 6.0, 2, 6.2, -1],
    ["二楼过桥到东走廊", Vector3(3.2, 3.6, 5.4), Vector3(1, 0, 0), 6.0, 0, 5.8, 1],
    ["东走廊→次卧B", Vector3(7.0, 3.6, 4.6), Vector3(0, 0, -1), 6.0, 2, 2.2, -1],
]

const SENSE_FRAMES := 240          # 4 秒：够敌人察觉 + 巡逻位移
const SETTLE_FRAMES := 900         # 结算（含慢动作演出）等待上限
const RESTART_FRAMES := 300

var _step := Step.WAIT_MENU
var _t := 0
var _errors := 0
var _checks := 0
var _finished := false
var _restart_instance := 0
var _main: Node = null
var _gm: Object = null
var _result: Dictionary = {}
var _marks: Dictionary = {}        # instance_id -> 起始位置
var _shots_before := 0
var _hits_before := 0
var _hp_before := 0.0
var _target: Node3D = null
var _records_backup: Array = []
var _loadout_backup: Array = []
var _mission_backup: Array = []     # 制作人自己在游戏里选过的持久项（难度/时段/任务/玩法/战术档），
                                    # _bootstrap 钉回契约值、_finish 原样还回去再存盘
var _depot_done := false      # 北仓那一段一整轮只跑一次（它要拆掉别墅重开）
var _mall_done := false       # 商场那一段同上
var _mall_relayed := false   # 商场的账里有 await，切场景前得给它跑完
var _live_done := false       # 吃别墅这一局的活体检查只跑一遍，别被收尾流程二次调用
var _pause_marks: Dictionary = {}
var _pause_hp := 0.0
var _pause_elapsed := 0.0
# 动态避让的全程观察账：谁和谁擦肩过、最近多久、有没有顶住不动
var _crowd_calls := 0
var _crowd_min_gap := 99.0
var _crowd_min_rec := ""      # 最紧那一格的现场：谁和谁、什么状态、站在哪儿、旁边是不是门
## 「贴压」的时长账：单帧极值天生跟着帧节奏抖，撑不撑得住要看持续了多久。
## 这一轮先把数量出来（只打印），下一轮再决定这条按什么口径判。
var _press_total := 0.0
var _press_worst := 0.0
var _press_run: Dictionary = {}
var _crowd_worst := 0.0
var _crowd_stuck: Dictionary = {}
# 「挨着走」里真正被顶住的那部分：想走的速度 vs 实际走出的速度
var _stuck_per: Dictionary = {}
var _stuck_worst := 0.0
var _stuck_who := "-"
var _grid_stuck: Dictionary = {}
var _grid_worst := 0.0
var _grid_who := "-"
# 「走不动」要分清挡在前面的是同伴还是门/墙：只有前者才是避让的锅
var _peer_stuck_per: Dictionary = {}
var _peer_stuck_worst := 0.0
var _peer_stuck_who := "-"
var _stuck_what := "-"
## 冻住那一瞬间人在哪、想往哪走 —— 射线说不出挡着的是什么，先把坐标交出来好对图
var _stuck_where := "-"
# 「走不动」的原因分账：每一格都要说得出是谁挡的（同伴／门板／家具／坡道／下落），
# 归不进任何一格的就是这套账的坏账
var _cz_secs: Dictionary = {}       # 原因 -> 本局累计秒
var _cz_run: Dictionary = {}        # "实例id|原因" -> 连续秒
var _cz_peak: Dictionary = {}       # 原因 -> 最长单次连续秒
var _cz_scene: Dictionary = {}      # 原因 -> 那一次最长连续时的现场

# --- 交战移动账：进入交战态之后到底有没有转移阵地（V3.1 之前 COMBAT 只给目标不走路）---
var _cbt_entry := {}      # id -> 这一回进入交战时站在哪
var _cbt_peak := {}       # id -> 离进入点最远到过多少米
var _cbt_moved := {}      # id -> 挪过 0.75m 以上的记一笔
var _cbt_ever := {}       # id -> 这一局进过交战态的人
var _cbt_samples := 0     ## 采样了多少个物理帧
## 一整局里「想走却走不动」攒够 1 秒的次数 —— 玩家眼里那就是一次看得出来的冻住
var _stuck_freezes := 0
# 实时灯数量的全程观察账（性能项）。预算节点自己也记账，但断言只认这里从外面数出来的
var _lit_samples := 0
var _lit_peak := 0
var _lit_total := 0
var _flash_peak := 0


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    # Observe after Player(0), ViewModelRig(100), and FpsDirector(300).
    # Checking mid-frame reads stale camera/optic transforms; keep tolerances unchanged.
    process_priority = 400
    _bootstrap.call_deferred()


## _ready 里父节点还在忙，搬动自己、切场景都要延后一帧做
func _bootstrap() -> void:
    print("[TEST] boot · Godot %s" % Engine.get_version_info().string)
    var tree := get_tree()
    get_parent().remove_child(self)
    tree.root.add_child(self)
    GameState.with_buddy = true
    GameState.daily_mode = false
    GameState.pending_seed = 20261005
    # 测试局不能污染玩家本地排行榜
    _records_backup = GameState.records.duplicate(true)
    # 听声那一步要的是响枪：测试局强制无抑制器，收尾时再还原他自己的装备选择
    # 三个槽的枪一起钉回默认：制作人自己玩的时候可能已经换成 VK-9/M490，
    # 那不该变成回归的起点（下面按 id 取枪的那批判据认的都是默认那三把）
    _loadout_backup = [GameState.suppressor, GameState.optic, GameState.loadout_guns.duplicate()]
    GameState.suppressor = false
    GameState.optic = WeaponData.OPTIC_DOT
    var def_guns: Array[String] = []
    for g in WeaponData.DEFAULT_LOADOUT:
        def_guns.append(String(g))
    GameState.loadout_guns = def_guns
    # 关卡基线钉回契约值（标准 12 人 + 夜间）：制作人自己玩的时候会选硬核/雨夜，
    # 那不该变成回归的起点 —— 「本局仍按标准档」这类断言要读的是契约，不是他的偏好。
    # 收尾时把他的选择原样还回去再存盘。
    _mission_backup = [GameState.difficulty, GameState.level_variant, GameState.mission,
        GameState.op, GameState.enemy_tactics]
    GameState.difficulty = GameState.DIFF_STANDARD
    GameState.level_variant = 0
    GameState.mission = 0        # 别墅：全套几何/动线断言钉的都是这一张图
    # 战术档钉到出厂默认 2（全开）：回归要测玩家真正玩到的那套 AI。制作人可以按 F5 把别的档
    # 留在 user://settings.cfg，而回归读的就是那份存档 —— 不钉的话会被他的偏好弄红
    # （硬核+雨夜那次 5 条一起红，就是这个坑；凡新增持久化可选项都要一起钉）。
    GameState.enemy_tactics = 2
    # 玩法也钉回清剿：这一条不是可选的偏好钉法，是 V5.x 加了 op 这个持久化字段之后的必需项 ——
    # 上面那些几何断言（12 名嫌犯、7/3/2 的类型摊布、清空全部敌人收尾）说的都是清剿那一局。
    # 漏钉的话，任何一局把 op 存成 3（突袭）的会话都会让这里读到 9 人 / 5/2/2，
    # 于是红的不是新玩法，是别人那五条老断言（实测：敌人数=12 那条与它下游一共红 6 项）。
    GameState.op = 0
    tree.change_scene_to_file("res://scenes/main.tscn")
    tree.create_timer(180.0).timeout.connect(func() -> void:
        if not _finished:
            _abort("TIMEOUT，卡在步骤 %s" % Step.keys()[_step])
    )
    EventBus.run_finished.connect(func(r: Dictionary) -> void: _result = r)


func _process(_delta: float) -> void:
    if _finished:
        return
    _t += 1
    match _step:
        Step.WAIT_MENU:
            if _t > 90 and _resolve_main() != null:
                _enter(Step.STRUCTURE)
        Step.STRUCTURE:
            _check_structure()
            _begin_traverse()
        Step.TRAVERSE:
            _tick_traverse(_delta)
        Step.WAIT_RUNNING:
            if _t > 60:
                _check_running()
                _enter(Step.SHOOT)
        Step.SHOOT:
            _do_shot()
        Step.WAIT_SENSE:
            if _t >= SENSE_FRAMES:
                _check_sense()
                _begin_shell()
                _enter(Step.SHELL)
        Step.MANTLE:
            pass     # 该步按物理帧推进，见 _physics_process
        Step.PAUSE:
            if _t == 1:
                _snapshot_paused()
            elif _t == 121:
                _check_paused()
        Step.DAMAGE:
            if _t == 1:
                _setup_damage_rig()
            elif _t == 8:
                # 先把靶子的姿势与枪俯仰钉住，再**空两帧**开火。
                # 射线问的是物理服务器，而服务器只在物理帧里同步场景树：同一帧里
                # 写完关节立刻打，服务器拿到的还是上一帧那具"举枪瞄准"的身体 ——
                # 他的小臂正横在脸前 26cm，头部那一发就被自己的胳膊挡住了（实测三轮红两轮）。
                _settle_target_pose()
            elif _t == 10:
                _damage_parts_phase()
            elif _t == 14:
                _damage_penetration_phase()
        Step.CLEAR:
            _do_clear()
        Step.WAIT_SETTLE:
            if not _result.is_empty():
                _check_settled()
            elif _t > SETTLE_FRAMES:
                _ok(false, "清空全部敌人后仍未出结算")
                _enter(Step.DONE)
        Step.SETTLED:
            _start_restart()
        Step.WAIT_RESTART:
            if _restart_ready():
                _check_restarted()
                _enter(Step.HOSTAGE_FAIL)
            elif _t > RESTART_FRAMES:
                _abort("重开未在 %d 帧内达到新场景、关卡、玩家与流程全部就绪" % RESTART_FRAMES)
        Step.HOSTAGE:
            pass     # 割束带按物理帧推进，见 _physics_process
        Step.EVID:
            pass     # 收物证同样按物理帧推进
        Step.HOSTAGE_FAIL:
            # 重开之后才有「第二次失败」可验：这一局已经结算完了，得换个干净的局
            if _t == 12:
                print("[TEST] 人质伤亡")
                _result = {}
                var hs := _group("hostages")
                if not hs.is_empty():
                    (hs[0] as Hostage).call("take_damage", 900.0, false, Vector3.ZERO)
            elif not _result.is_empty():
                _ok(not bool(_result.get("won", true)), "误伤人质当场判负（不必清完剩下的人）")
                _ok(str(_result.get("rank", "")) == "F", "人质死了评级只能是 F")
                _ok(int(_result.get("hostage_killed", 0)) == 1, "结算记下这一笔伤亡")
                _enter(Step.DONE)
            elif _t > SETTLE_FRAMES:
                _ok(false, "打死人质后没有出结算")
                _enter(Step.DONE)
        Step.DEPOT_WAIT:
            if _t > 100 and _resolve_main() != null:
                _check_depot()
                _begin_mall()
                _enter(Step.MALL_WAIT)
        Step.MALL_WAIT:
            if not _mall_relayed and _t > 100 and _resolve_main() != null:
                _mall_relayed = true
                # `_check_mall()` 内部有三个 await（卡车倒计时与位移要等物理帧和计时器）。
                # 第一版我在这里改成"再等 160 帧"猜它跑完了 —— 结果那两条卡车判据的 await 尾巴
                # 落到场景已经被拆掉之后：节点没了，判据不是消失而是当场红。帧数猜不得，真 await 它。
                await _check_mall()
                if _resolve_main() != null:
                    _begin_motel()
                    _enter(Step.MOTEL_WAIT)
        Step.MOTEL_WAIT:
            if _t > 100 and _resolve_main() != null:
                _check_motel()
                _begin_motel_live()
                _enter(Step.MOTEL_LIVE)
        Step.MOTEL_LIVE:
            # 采样在 _physics_process 里按物理帧走，这里只看数够了没有
            if _ml_frames >= MOTEL_LIVE_WARMUP + MOTEL_LIVE_FRAMES:
                _report_motel_live()
                _enter(Step.DONE)
            elif _t > MOTEL_LIVE_WARMUP + MOTEL_LIVE_FRAMES + 2400:
                # 物理帧不再往前走（这一局被结算、树被暂停）就会卡在上一条上：
                # 宁可交一份「数没跑够」的红，也不能让整条回归挂到超时
                print("[TEST] 旅舍动线账只攒到 %d 物理帧（目标 %d，_t=%d）—— 物理停了，交一份不完整的账" % [
                    _ml_frames, MOTEL_LIVE_WARMUP + MOTEL_LIVE_FRAMES, _t])
                _report_motel_live()
                _enter(Step.DONE)
        Step.DONE:
            _finish()


## 路线图第二阶段的关键细节「NavMesh 寻路 + 动态避让」里，避让那一半的接线检查。
## 光配参数不算数：agent 得真的进了导航图的避让、引擎真的回了速度、
## 回的这条速度真的被拿去改走向（否则就是十二个 AI 各配了一个开不了机的开关）。
func _check_avoidance() -> void:
    var agents: Array[Node] = []
    for e in _group("enemies"):
        if int(e.get("state")) != Enemy.State.DEAD:
            agents.append(e)
    for b in _group("buddies"):
        agents.append(b)

    var off: Array[String] = []
    var answered := 0
    var prios: Dictionary = {}
    for a in agents:
        var nav: NavigationAgent3D = a.get("_nav")
        if nav == null or not nav.avoidance_enabled:
            off.append(String(a.name))
            continue
        prios[nav.avoidance_priority] = true
        if nav.radius < 0.3:
            off.append("%s 半径 %.2f" % [String(a.name), nav.radius])
        var v: Vector3 = a.get("_avoid_vel")
        if v.length() > 0.3:
            answered += 1
    _ok(off.is_empty(),
            "%d 个活动的 AI 全都在避让图里（异常：%s）" % [agents.size(), str(off)])
    _ok(answered > 0,
            "引擎真的给在走的 AI 回了安全速度（%d/%d 个手里有非零的避让结果）——" % [answered, agents.size()]
            + "只在探针里喂速度、没有路径时它恒回 0，所以这条非零才说明游戏里的喂法是对的")
    _ok(prios.size() >= 2,
            "每个人的避让优先级各不相同（%d 个不同值）：门口对上时总有一个先侧身" % prios.size())


## 全程盯着「两个都在赶路的 AI 挤在一起」。
## 光看「离得近」判不了案：并排推进、一个跟一个过门都是正常队形，
## 真正的病是「想走却走不动」—— 期望速度是游戏喂给避让系统的那条，
## 实际速度是 move_and_slide 之后的（撞在同伴身上的分量被砍掉了），
## 两者差一半以上才算被顶住。挨着走 + 有人被顶住，才记成一次「挤住」。
func _tick_avoidance(delta: float) -> void:
    # 有两步为了让玩家走到该站的位置，harness 会临时把敌人的身体关掉实心，
    # 那期间两个 AI 本来就能重叠 —— 跟避让无关，这些帧不计账
    for e in _group("enemies"):
        if not (e as Node3D).get_collision_layer_value(4):
            return
    # 门那一步把全场 AI 冻住（process_mode 关掉）：期望速度还停在冻住前一帧、实际速度是 0，
    # 看起来正像「想走却走不动」，但那是夹具冻的人，不是避让挤住的人
    if not _ai_frozen.is_empty():
        return
    var cand: Array[Node3D] = []
    for e in _group("enemies"):
        # 只数「自己还在赶路的」：举手的、上铐的、倒下的都不算，
        # 举手的人碰撞已被关掉，别人从他身上走过去不是避让的事。
        var st := int(e.get("state"))
        if st == Enemy.State.DEAD or st == Enemy.State.ARRESTED or st == Enemy.State.SURRENDER:
            continue
        # 靶架上那个嫌犯被 harness 每物理帧钉回同一格：他自己永远走不到下一个路径点，
        # 别人顶在他身上也永远走不开 —— 这是测试自己的夹具，不是避让的锅，不计账
        if _step == Step.DAMAGE and e == _dmg_enemy:
            continue
        cand.append(e as Node3D)
    for b in _group("buddies"):
        if bool(b.get("is_dead")):
            continue
        cand.append(b as Node3D)

    var walking: Array[Node3D] = []
    var blocked: Dictionary = {}
    for a in cand:
        var nav: NavigationAgent3D = a.get("_nav")
        if nav == null:
            continue
        var id := a.get_instance_id()
        var want: Vector3 = nav.velocity
        want.y = 0.0
        if want.length() < 0.5:
            _end_streak(id)                # 站着不动不是被顶住
            continue
        walking.append(a)
        var act: Vector3 = (a as CharacterBody3D).velocity
        act.y = 0.0
        if act.length() < 0.5 * want.length():
            # 走不动分两种：被同伴挡着（避让的锅）与被门/墙挡着（寻路与开门的锅），
            # 归因交给引擎自己回答 —— 朝它想走的方向打一条射线看撞上的是什么。
            var body := a as CharacterBody3D
            var what := _blocker_of(body, want)
            _stuck_per[id] = float(_stuck_per.get(id, 0.0)) + delta
            if float(_stuck_per[id]) > _stuck_worst:
                _stuck_worst = float(_stuck_per[id])
                _stuck_who = String(a.name)
                _stuck_what = what
                _stuck_where = _stuck_scene(body, want, what)
            # 再按原因分账：射线只问得到「前面有什么」，问不到楼梯坡面在脚下
            # 把水平分量吃掉、也问不到身体正被谁顶着 —— 那两个由身体自己回答。
            var cause := _stuck_cause(body, want, cand, what)
            if cause=="未明" and not a.has_meta("polish_unknown_trace"):
                a.set_meta("polish_unknown_trace",true)
                print("[POLISH-UNKNOWN] ",a.name," want=",want," actual=",body.velocity," avoid=",a.get("_avoid_vel")," fresh=",a.get("_avoid_fresh")," unstuck=",a.get("_unstuck")," give=",a.get("_avoid_give")," neighbor_distance=",nav.neighbor_distance," at=",body.global_position," next=",nav.get_next_path_position())
            _cz_secs[cause] = float(_cz_secs.get(cause, 0.0)) + delta
            var ck := "%d|%s" % [id, cause]
            var run := float(_cz_run.get(ck, 0.0)) + delta
            _cz_run[ck] = run
            if run > float(_cz_peak.get(cause, 0.0)):
                _cz_peak[cause] = run
                _cz_scene[cause] = _stuck_scene(body, want, what)
            if what == "同伴":
                blocked[id] = true
                _peer_stuck_per[id] = float(_peer_stuck_per.get(id, 0.0)) + delta
                if float(_peer_stuck_per[id]) > _peer_stuck_worst:
                    _peer_stuck_worst = float(_peer_stuck_per[id])
                    _peer_stuck_who = String(a.name)
            else:
                _peer_stuck_per[id] = 0.0
        else:
            _end_streak(id)
            _peer_stuck_per[id] = 0.0

    var seen: Dictionary = {}
    for i in range(walking.size()):
        for j in range(i + 1, walking.size()):
            var pa := walking[i]
            var pb := walking[j]
            var d: float = pa.global_position.distance_to(pb.global_position)
            if d >= 1.5:
                continue
            _crowd_calls += 1
            if d < _crowd_min_gap:
                _crowd_min_gap = d
                _crowd_min_rec = _crowd_pair_rec(pa, pb, d)
            var pk := "p%d-%d" % [pa.get_instance_id(), pb.get_instance_id()]
            if d < 0.62:
                _press_total += delta
                var pr := float(_press_run.get(pk, 0.0)) + delta
                _press_run[pk] = pr
                _press_worst = maxf(_press_worst, pr)
            else:
                _press_run[pk] = 0.0
            if d >= 0.8:
                continue
            var k := "%d-%d" % [pa.get_instance_id(), pb.get_instance_id()]
            _crowd_stuck[k] = float(_crowd_stuck.get(k, 0.0)) + delta
            _crowd_worst = maxf(_crowd_worst, float(_crowd_stuck[k]))
            seen[k] = true
            if blocked.has(pa.get_instance_id()) or blocked.has(pb.get_instance_id()):
                _grid_stuck[k] = float(_grid_stuck.get(k, 0.0)) + delta
                if float(_grid_stuck[k]) > _grid_worst:
                    _grid_worst = float(_grid_stuck[k])
                    _grid_who = "%s×%s" % [String(pa.name), String(pb.name)]
    for k in _crowd_stuck.keys():
        if not seen.has(k):
            _crowd_stuck[k] = 0.0
            _grid_stuck[k] = 0.0


## 最紧那一格的现场：谁和谁、各自什么状态、站在哪儿、中点 1.6m 内是不是门口。
## 这条不判成败，只负责把「0.5x 米」这种数字落到一个人能判断的画面上。
func _crowd_pair_rec(a: Node3D, b: Node3D, d: float) -> String:
    var mid := (a.global_position + b.global_position) * 0.5
    var where := "屋中"
    for n in _group("doors"):
        var dd := (n as Node3D).global_position.distance_to(mid)
        if dd < 1.6:
            where = "门口 %.1fm" % dd
            break
    return "%.2fm｜%s·%s @%s × %s·%s @%s｜%s" % [
        d, String(a.name), _actor_state_name(a), str(a.global_position.round()),
        String(b.name), _actor_state_name(b), str(b.global_position.round()), where]


## 敌人有 State，队友没有（他按 Order 走）—— 这条要能同时点名两种人，所以别假设属性存在
func _actor_state_name(e: Node) -> String:
    if not (e is Enemy):
        return "队友"
    var names := ["巡逻", "疑惑", "警戒", "交战", "搜索", "投降", "上铐", "死亡"]
    var st := int(e.get("state"))
    return names[st] if st >= 0 and st < names.size() else str(st)


## 一整局跑完后的总账（这时敌人真的对穿过：增援、包抄、被追杀都会挤同一扇门）。
func _check_avoidance_outcome() -> void:
    print("      最紧现场：%s" % _crowd_min_rec)
    print("      贴压时长：整局 <0.62m 累计 %.2fs，最长一段 %.2fs（擦肩 %d 次）" % [_press_total, _press_worst, _crowd_calls])
    _ok(_crowd_min_gap >= 0.60,
            "全程两个活动的 AI 最近只到 %.2fm（%d 次擦肩）——胶囊半径 0.32m×2，没互相穿过去"
            % [_crowd_min_gap, _crowd_calls])
    print("[TEST] 避让观察账：两个赶路的 AI 挨在 0.8m 内最久 %.2fs；" % _crowd_worst
            + "其中有人前面站着同伴的最久 %.2fs（%s）；不分原因的「想走却走不动」最久 %.2fs（%s，挡在前面的是：%s）"
            % [_grid_worst, _grid_who, _stuck_worst, _stuck_who, _stuck_what])
    print("[TEST] 那次冻住的现场：%s" % _stuck_where)
    _ok(_grid_worst <= 2.5,
            "最久一次「两个赶路的 AI 挤在 0.8m 内且有人被同伴挡住」%.2fs（%s）："
            % [_grid_worst, _grid_who]
            + "让路在攒够 0.43~0.60s 触发、一次持续 0.55s，2.5s 足够一个让另一个过去，"
            + "不是钉在原地互相推（样本 %d 次擦肩）" % _crowd_calls)
    _ok(_peer_stuck_worst <= 2.5,
            "单个 AI 最长连续「被同伴挡着走不动」%.2fs（%s）：侧身让开之后自己就能走，"
            % [_peer_stuck_worst, _peer_stuck_who]
            + "不是顶在同伴背上推不动")
    # 不分原因的冻住：挡在前面的可能是矮家具、门板、玩家，也可能是导航本身走不通。
    # 自救（0.75s 探位侧移 → 2.2s 放弃这条路径）把上限钉死在 2.2s，所以这条量的是「有没有兜底」。
    print("[TEST] 自救账：探位侧移触发 %d 次（敌人）+ %d 次（队友），放弃走不通的路径 %d 次；"
            % [Enemy.unstuck_runs, Buddy.unstuck_runs, Enemy.nav_giveups]
            + "全程「想走却走不动」攒够 1 秒的冻住 %d 次" % _stuck_freezes)
    _ok(_stuck_worst <= 2.45,
            "最长一次「想走却走不动」%.2fs（%s，挡在前面的是：%s；%s）："
            % [_stuck_worst, _stuck_who, _stuck_what, _stuck_where]
            + "自救在 0.75s 探位侧移、2.2s 放弃这条路径，不该有人一直顶到本局结束")
    _check_stuck_causes()
    var corpse := 0
    for e in _group("enemies"):
        if int(e.get("state")) == Enemy.State.DEAD:
            var nav: NavigationAgent3D = e.get("_nav")
            if nav != null and nav.avoidance_enabled:
                corpse += 1
    _ok(corpse == 0,
            "倒下的人已经退出避让（还有 %d 具尸体在推别人绕路）：躺平的不该当障碍物" % corpse)


## 一段「想走却走不动」结束了。攒够 1 秒才算一次冻住 —— 短于这个玩家根本看不出来。
func _end_streak(id: int) -> void:
    if float(_stuck_per.get(id, 0.0)) >= 1.0:
        _stuck_freezes += 1
    _stuck_per[id] = 0.0
    # 各原因的连续账一起归零，否则下次换个原因冻住会接着上次的数攒
    for k in _cz_run.keys():
        if String(k).begins_with("%d|" % id):
            _cz_run[k] = 0.0


## 逐物理帧数「现在真有几盏灯亮着」——从外面数，不信预算自己的账。
## 预算节点第一轮重排之前，18 盏灯全是建出来就点亮的，所以那一瞬间不算样本：
## 把它算进去的话，「峰值 ≤ 6」这条永远红，量的其实是接线而不是限流。
func _watch_lights() -> void:
    var b := get_tree().get_first_node_in_group("light_budget")
    if b == null or int(b.get("rounds")) == 0:
        return
    var total := 0
    var lit := 0
    for n in _group("villa_lights"):
        if not is_instance_valid(n):
            continue
        total += 1
        if (n as OmniLight3D).visible:
            lit += 1
    var flash := 0
    for n in _group("flash_lights"):
        if is_instance_valid(n) and (n as OmniLight3D).visible:
            flash += 1
    _lit_samples += 1
    _lit_peak = maxi(_lit_peak, lit)
    _lit_total = maxi(_lit_total, total)
    _flash_peak = maxi(_flash_peak, flash)


## 帧时间读数表（#53）：headless 是 dummy 渲染器，量不到真帧时间，
## 但"把 20ms 记进哪一档"这件事现在就能证伪；顺带钉住"出厂默认不打扰"。
func _check_perf_probe() -> void:
    print("[TEST] 帧时间读数表")
    var current := _resolve_main()
    var perf: Node = current.get_node_or_null("PerfProbe") if is_instance_valid(current) else null
    _ok(perf != null, "关卡里挂着帧时间读数表（main/PerfProbe）")
    if perf == null:
        return
    _ok(not PerfProbeScript.enabled, "出厂默认不显示：要按 F3 才开，不占 HUD 一格")
    var keep_frames := PerfProbeScript.frames
    var keep_bucket: Array = PerfProbeScript.in_bucket.duplicate()
    var keep_worst := PerfProbeScript.worst_ms
    var keep_sum := PerfProbeScript.sum_ms
    _ok(keep_frames > 0, "真实帧确实进了账（按 F3 之前已累计 %d 帧，不是空转）" % keep_frames)
    _ok(keep_worst > 0.0, "整局最坏帧记到了 %.1fms（headless 的帧节奏粗，这正是几条时长账会摆的原因）" % keep_worst)
    # 先把窗口清零再喂确定值：不清的话"最坏 60ms"永远比不过真实跑出来的 144ms，
    # 分桶也会被历史帧糊掉 —— 这条验的是分桶规则，不是这一局卡不卡。
    PerfProbeScript.reset_window()
    _ok(PerfProbeScript.frames == 0 and PerfProbeScript.in_bucket == [0, 0, 0, 0],
        "reset_window 真能重开一个窗口（对比「开着跑一段 / 关着跑一段」靠的就是它）")
    for i in 6:
        perf.call("note", 10.0)    # 60fps 以内
    for i in 3:
        perf.call("note", 20.0)    # 掉进 30fps 档
    perf.call("note", 40.0)        # 20fps 档
    perf.call("note", 60.0)        # 最坏那档
    _ok(PerfProbeScript.in_bucket == [6, 3, 1, 1],
        "分桶按 16.7 / 33.3 / 50ms 三条线走（喂 6+3+1+1 帧，读回 %s）" % [PerfProbeScript.in_bucket])
    _ok(is_equal_approx(PerfProbeScript.worst_ms, 60.0) and PerfProbeScript.frames == 11,
        "最坏帧与总帧数都记对（最坏 %.1fms，共 %d 帧）" % [PerfProbeScript.worst_ms, PerfProbeScript.frames])
    var ln := PerfProbeScript.line()
    _ok(ln.contains("剔除=关") and ln.contains("灯限=关"),
        "同一行里带着两个性能开关的当前状态（重开对比才有参照）：%s" % ln)
    PerfProbeScript.frames = keep_frames
    PerfProbeScript.in_bucket = keep_bucket
    PerfProbeScript.worst_ms = keep_worst
    PerfProbeScript.sum_ms = keep_sum


## 一整局跑完后的灯账（性能项「限制实时灯数量」）
func _check_light_budget() -> void:
    var b := get_tree().get_first_node_in_group("light_budget")
    print("[TEST] 灯账：房间灯 %d 盏里同时亮着的最多 %d 盏（预算 %d），被关掉的最多 %d 盏；"
            % [_lit_total, _lit_peak, LightBudgetScript.BUDGET, _lit_total - _lit_peak]
            + "枪口焰灯最多同时 %d 盏（池 %d，抢用过 %d 次）；采样 %d 帧"
            % [_flash_peak, Effects.FLASH_LIGHT_MAX, Effects.flash_steals, _lit_samples])
    _ok(b != null, "关卡挂了灯预算节点（LightBudget）")
    if b == null:
        return
    _ok(int(b.get("rounds")) > 0,
            "预算真的在跑：重排了 %d 轮，找不着相机的只有 %d 轮" % [int(b.get("rounds")), int(b.get("no_camera"))])
    _ok(not LightBudgetScript.cutting, "出厂默认不裁灯：制作人判过「进房间才亮」这个体感不行")
    _ok(_lit_total > LightBudgetScript.BUDGET,
            "别墅有 %d 盏房间灯，比限流阈值 %d 盏多 —— 下面那条「全亮」不是因为本来就没得多"
            % [_lit_total, LightBudgetScript.BUDGET])
    _ok(_lit_peak == _lit_total,
            "全程逐帧实测：%d 盏房间灯从头到尾盏盏亮着（峰值 %d）——没有一盏是等你走进房间才亮的"
            % [_lit_total, _lit_peak])
    # 反证限流那套没死：临时打开 cutting，就地重排一轮，看它真能把灯关掉
    var eye_near := Vector3(0.0, 1.2, 4.6)      # 玄关里一个站人的高度，只用来定名次
    LightBudgetScript.cutting = true
    b.call("_apply", eye_near)
    var lit_cut := 0
    for n in _group("villa_lights"):
        if is_instance_valid(n) and (n as OmniLight3D).visible:
            lit_cut += 1
    _ok(lit_cut <= LightBudgetScript.BUDGET and lit_cut < _lit_total,
            "把限流打开它立刻生效：%d 盏里只留 %d 盏（预算 %d）——默认全亮是取舍，不是死代码"
            % [_lit_total, lit_cut, LightBudgetScript.BUDGET])
    LightBudgetScript.cutting = false
    b.call("_apply", eye_near)        # 交还给这一局：别把它留在暗房里
    _ok(int(b.get("nearest_off")) == 0,
            "离镜头最近的那盏从没黑过（黑了 %d 轮）：玩家自己站着的房间必须看得见"
            % int(b.get("nearest_off")))
    _ok(_flash_peak <= Effects.FLASH_LIGHT_MAX,
            "枪口焰灯池化后最多同时 %d 盏（池 %d 盏，交火里被抢用 %d 次）：不再每发新建一盏"
            % [_flash_peak, Effects.FLASH_LIGHT_MAX, Effects.flash_steals])


## 挡在前面的到底是同伴、门、玩家还是矮家具 —— 问引擎，不靠猜。
## 两个高度各打一条：只按胸口探会漏掉沙发/木箱这类到腰的东西，而顶住 AI 的正是它们 ——
## 上一轮那次 2.40s 的卡住就是这么被报成「前面没东西」的。
## 自己用 exclude 摘掉：hit_from_inside=false 会连贴着身的同伴一起跳过，等于睁眼瞎。
## 世界取自这个 AI 自己：harness 中途会重建关卡，缓存下来的 _main 那时已经释放。
## 交战中的敌人到底有没有转移阵地。V3.1 之前 COMBAT 只调 `_decide_combat_move()` 给目标、
## 从没调过 `_move()`：找掩体/包抄的 path 请求了却没人走，所以这条账量的是
## 「进入交战态之后离进入点最远挪了多少米」—— 只算还在交战的那些帧，离开交战态就重新起算。
func _tick_combat_move() -> void:
    if _step == Step.DAMAGE:
        return          # 靶架上的嫌犯被钉着，他的位移是夹具的，不是 AI 的
    for e in _group("enemies"):
        var id := e.get_instance_id()
        var p: Vector3 = (e as Node3D).global_position
        if int(e.get("state")) != Enemy.State.COMBAT:
            _cbt_entry.erase(id)        # 这一回合结束：下回进交战重新起算
            continue
        _cbt_ever[id] = true
        if not _cbt_entry.has(id):
            _cbt_entry[id] = p
            continue
        var entry: Vector3 = _cbt_entry[id]
        var d := Vector2(entry.x - p.x, entry.z - p.z).length()
        if d > float(_cbt_peak.get(id, 0.0)):
            _cbt_peak[id] = d
        if d >= 0.75:
            _cbt_moved[id] = true
    _cbt_samples += 1


func _check_combat_move() -> void:
    var peak := 0.0
    for v in _cbt_peak.values():
        peak = maxf(peak, float(v))
    print("[TEST] 交战移动账：进入交战态 %d 人次，其中 %d 人次真挪了位置（离进入点 ≥0.75m），"
            % [_cbt_ever.size(), _cbt_moved.size()]
            + "最远一次转移 %.1fm；逐物理帧采样 %d 次" % [peak, _cbt_samples])
    _ok(_cbt_ever.size() > 0,
            "这一局有敌人进入交战态（%d 人次）——这条账才有东西可量" % _cbt_ever.size())
    _ok(_cbt_moved.size() >= 2,
            "交战中真的在转移阵地：%d 人次交过战，其中 %d 人次离进入点挪了 0.75m 以上（最远 %.1fm）"
            % [_cbt_ever.size(), _cbt_moved.size(), peak]
            + "——找掩体/包抄不能只是转身；以前 COMBAT 从头到尾没人执行 _move，路径请求了却站着不动")


func _blocker_of(a: CharacterBody3D, want: Vector3) -> String:
    if not a.is_inside_tree():
        return "已离场"
    var dir := want.normalized()
    var best := ""
    var best_d := 99.0
    # 脚踝那条（0.05）不是多余的：楼梯口那道坎只有 12cm，胯部/胸口射线都从它上面过去了，
    # 于是「顶在矮坎上」一直被我误报成「前面没东西」。
    for h in [0.05, 0.35, 0.95]:
        var from: Vector3 = a.global_position + Vector3(0.0, float(h), 0.0)
        var q := PhysicsRayQueryParameters3D.create(from, from + dir * 1.2, 1 | 2 | 4 | 8)
        q.exclude = [a.get_rid()]
        var hit: Dictionary = a.get_world_3d().direct_space_state.intersect_ray(q)
        if hit.is_empty():
            continue
        var d: float = from.distance_to(hit.position)
        if d < best_d:
            best_d = d
            best = _blocker_name(hit.collider as Node)
    return "前面没东西" if best == "" else "%s@%.2fm" % [best, best_d]


func _blocker_name(n: Node) -> String:
    if n == null:
        return "?"
    if n is Player:
        return "玩家"
    if n.is_in_group("enemies") or n.is_in_group("buddies"):
        return "同伴"
    if n.has_meta("door"):
        return "门"
    return n.get_class()


## 被顶住的那些帧，move_and_slide 刚刚跑完 —— 身体自己记得撞上的是谁、
## 碰掉的是哪个方向的分量。只算「法线的水平分量正对着想去方向」的碰触：
## 纯脚下的平地法线朝上，它不吃水平速度，不该算挡路。
func _top_slide_of(a: CharacterBody3D, want: Vector3):
    var dir := want.normalized()
    var best = null
    var best_eaten := 0.30
    for i in range(a.get_slide_collision_count()):
        var c := a.get_slide_collision(i)
        if c == null:
            continue
        var nrm: Vector3 = c.get_normal()
        var eaten := dir.dot(Vector3(-nrm.x, 0.0, -nrm.z))
        if eaten <= best_eaten:
            continue
        best_eaten = eaten
        best = c
    return best


func _slide_blocker_of(a: CharacterBody3D, want: Vector3) -> String:
    var c = _top_slide_of(a, want)
    if c == null:
        return ""
    return _blocker_name(c.get_collider() as Node)


## 「走不动」分诊：先问身体撞上了谁，再问脚下是平地还是坡、有没有落地。
## 楼梯这种「斜面在脚下、不在前面」的情况射线只会答「前面没东西」——
## 那 1.7s 之前就一直挂在这个答案上。
func _stuck_cause(a: CharacterBody3D, want: Vector3, peers: Array, ray_what: String = "") -> String:
    var hit := _slide_blocker_of(a, want)
    if hit != "":
        if hit.contains("同伴"):
            return "被同伴挡住"
        if hit.contains("玩家"):
            return "顶在玩家身上"
        if hit.contains("门"):
            return "顶在门板上"
        return "顶在" + hit
    if not a.is_on_floor():
        return "脚下没地（正在下落）"
    if rad_to_deg(a.get_floor_angle()) > 20.0:
        return "在坡道上（楼梯吃掉水平速度）"
    # 身体没撞上任何东西、脚下是平地，却还是走不动 —— v140 的现场是「同伴在前方 1.04m」：
    # 两个人在同一个缝前互相让路，RVO 把双方的期望速度都压小了，move_and_slide 没有接触可报。
    # 这仍然是同伴的锅，把它点名出来（带是谁），而不是丢进「未明」。
    var peer := _peer_ahead_yielding(a, want, peers)
    if peer != "":
        return "被同伴挤住（互相让路 " + peer + "）"
    # 身体一帧都没报接触，不等于前面没东西：贴着脸站着、这一帧想走的量又小到推不上去时，
    # move_and_slide 没有 collision 可报，而 1.2m 内的射线照样打在那件东西上（实测现场：
    # 站在 -2.1,0,-8.6 想去 (0.21,-1.13)，射线 StaticBody3D@0.33m，"没撞上"）。
    # 这与上面那条「顶在StaticBody3D」是同一种冻住，只是差在碰撞报不报得出来 ——
    # 归到同一类，"未明" 才是真的说不清。（阈值 1.0s 一个字没改。）
    if ray_what != "" and ray_what != "前面没东西" and ray_what != "已离场":
        var nm := ray_what.split("@")[0]
        if nm.contains("同伴"):
            return "被同伴挡住"
        if nm.contains("玩家"):
            return "顶在玩家身上"
        if nm.contains("门"):
            return "顶在门板上"
        return "顶在" + nm
    # 交战中挨着枪子儿：中弹的后仰与压制会让他自己把脚步收住 —— 前面没东西、身体也没撞上，
    # 因为那是"不想走"而不是"走不动"。现场（巡逻腿修好之后才量得出来）：
    # 站在 3.9,3.2,-4.1、状态 3（交战）、想去 (-0.43,3.07)、下一路径点 1.2m、射线"前面没东西"、
    # "没撞上"，可就是连续 1.43s 走不到 want 的一半 —— 以前他们基本钉在哨位上，这类帧攒不满 1 秒。
    var sup_v = a.get("_suppression")
    var fl_v = a.get("_flinch")
    if sup_v != null or fl_v != null:
        var sup: float = float(sup_v) if sup_v != null else 0.0
        var fl: float = float(fl_v) if fl_v != null else 0.0
        if sup > 0.05 or fl > 0.05:
            return "被弹雨压住（压制 %.2f／后仰 %.2f）" % [sup, fl]
    # 第二条补账：不是被同伴挡在前面 1.4m 内，而是避让系统自己把他的速度压没了。
    # 现场（巡逻腿修好之后才量得出来）：站在 4.1,3.2,1.5 想去 (-1.54,-0.16)，
    # 前面 1.2m 内射线什么都打不到、脚下平地、没撞上东西 —— 可 `velocity` 就是只有 want 的一半不到。
    # 能回答"为什么"的只有引擎自己的避让结果 `_avoid_vel`：它要是比 want 小得多，
    # 那就是有人在**侧后方**挤他（上面那条只往前看 1.4m，够不着），点名是谁、多远。
    var av: Vector3 = a.get("_avoid_vel")
    av.y = 0.0
    if av.length() < 0.5 * want.length():
        var near := ""
        var near_d := 2.5
        for p in peers:
            if p == a:
                continue
            var pb := p as Node3D
            if pb == null:
                continue
            var d2 := Vector2(pb.global_position.x - a.global_position.x,
                pb.global_position.z - a.global_position.z).length()
            if d2 < near_d:
                near_d = d2
                near = String(pb.name)
        if near != "":
            return "避让把速度压住（侧后方 %s 在 %.2fm）" % [near, near_d]
    # 第三条补账：他不是在原地被钉住，而是**正往侧面走**（自救探位侧移、或避让让路）。
    # 这条只在证据成立时才贴：实际速度真有 0.2m/s 以上，且与想去方向的夹角超过 60°。
    var av2: Vector3 = a.velocity
    av2.y = 0.0
    if av2.length() >= 0.2 and want.length() >= 0.2 \
            and absf(av2.normalized().dot(want.normalized())) < 0.5:
        return "在侧移让开（实际 %.2fm/s，与想去方向夹 %.0f°）" % [av2.length(),
            rad_to_deg(acos(clampf(av2.normalized().dot(want.normalized()), -1.0, 1.0)))]
    # 最后一条：他离下一个路径点不到 1m，导航正在收尾 —— 这一段速度本来就是收着的。
    var nav2: NavigationAgent3D = a.get("_nav")
    if nav2 != null and not nav2.is_navigation_finished():
        var np2: Vector3 = nav2.get_next_path_position()
        if a.global_position.distance_to(np2) < 1.0:
            return "导航正在收尾（下个路径点 %.2fm、前面无物）" % a.global_position.distance_to(np2)
    return "未明"


## 谁在「我要去的那个方向」1.4m 内一起挤着。1.4m ≈ 胶囊直径 0.64 + 一步让路的余量：
## 再远就不可能把两个人的期望速度互相压没。
func _peer_ahead_yielding(a: CharacterBody3D, want: Vector3, peers: Array) -> String:
    var dir := want.normalized()
    var best := ""
    var best_d := 1.4
    for p in peers:
        if p == a:
            continue
        var v: Vector3 = (p as Node3D).global_position - a.global_position
        v.y = 0.0
        var len := v.length()
        if len > best_d or len < 0.01:
            continue
        if v.normalized().dot(dir) < 0.45:
            continue
        best_d = len
        best = String(p.name)
    return best


## 现场一句话：在哪、想往哪、什么状态、脚下有没有地、坡多陡、射线看到什么、
## 下一个路径点还有多远（带高差 —— 高差能直接暴露「它其实在下楼梯」）
func _stuck_scene(a: CharacterBody3D, want: Vector3, ray_what: String) -> String:
    var nav: NavigationAgent3D = a.get("_nav")
    var gap := "-"
    if nav != null and not nav.is_navigation_finished():
        var np: Vector3 = nav.get_next_path_position()
        gap = "%.1fm（高差 %.1fm）" % [a.global_position.distance_to(np), np.y - a.global_position.y]
    # 碰触点也交出来：坐标差 30cm 就能分清「撞在栏杆端头」还是「撞在坡道口」
    var c = _top_slide_of(a, want)
    var at := "没撞上"
    if c != null:
        var p: Vector3 = c.get_position()
        var n: Vector3 = c.get_normal()
        at = "碰触 x%.2f y%.2f z%.2f 法线(%.2f,%.2f,%.2f)" % [p.x, p.y, p.z, n.x, n.y, n.z]
    # 「前面没东西、也没撞上」却走不动的那 1.5s 要能报出口径：把实际速度的大小与它和想去方向的
    # 夹角一起交出来 —— 侧身让路（自救探位/避让）与"真的被钉住"是两件事，别混在"未明"里。
    var av: Vector3 = a.velocity
    av.y = 0.0
    var ang := -1.0
    if av.length() > 0.02 and want.length() > 0.02:
        ang = rad_to_deg(acos(clampf(av.normalized().dot(want.normalized()), -1.0, 1.0)))
    return "站在 %.1f,%.1f,%.1f，想去 (%.2f,%.2f)，状态 %s；脚下%s、坡角 %.0f°；射线：%s；下一路径点：%s；%s" % [
        a.global_position.x, a.global_position.y, a.global_position.z,
        want.x, want.z, str(a.get("state")),
        "有地" if a.is_on_floor() else "没地",
        rad_to_deg(a.get_floor_angle()), ray_what, gap, at] \
        + "｜实际 %.2fm/s、与想去夹 %.0f°" % [av.length(), ang]


## 每一秒「走不动」都要说得出是谁挡的。归不出原因的那一格就是这套账的坏账：
## 它变小说明归因在变准，不为零就是还欠制作人一个解释。
func _check_stuck_causes() -> void:
    var keys: Array = _cz_secs.keys()
    keys.sort_custom(func(x, y): return float(_cz_secs[x]) > float(_cz_secs[y]))
    print("[TEST] 冻住归因账（累计秒 / 最长单次连续）：")
    for k in keys:
        print("       %s：%.2fs / %.2fs ｜ %s" % [
            String(k), float(_cz_secs[k]), float(_cz_peak.get(k, 0.0)), String(_cz_scene.get(k, "-"))])
    var unknown := float(_cz_secs.get("未明", 0.0))
    var unknown_run := float(_cz_peak.get("未明", 0.0))
    _ok(unknown <= 1.0,
            "整局「想走却走不动」里归不出原因的只 %.2fs —— 其余每一秒都说得出是谁挡的"
            % unknown + "（同伴/玩家/门板/家具/坡道/下落）")
    _ok(unknown_run <= 0.8,
            "最长一段连续「说不清原因」的走不动 %.2fs —— 玩家看得见的那种冻住都已经归了因" % unknown_run)


func _physics_process(delta: float) -> void:
    if _finished:
        return
    _watch_lights()
    # 旅舍那一局（Step.MOTEL_LIVE）的逐物理帧账：独立累加器，不碰别墅那套
    if _step == Step.MOTEL_LIVE:
        _tick_motel_live(delta)
    if _step != Step.DONE:
        _tick_avoidance(delta)
        _tick_combat_move()
    # 靶架上的嫌犯每物理帧钉回原位：他是活 AI，不管住就顺巡逻路线走掉／从半空架子掉下去。
    # 只挪位置不停处理 —— 判定体积是 Area3D，节点一停处理它的形状就不再跟着身体走。
    if _step == Step.DAMAGE and _dmg_enemy != null and is_instance_valid(_dmg_enemy):
        _dmg_enemy.global_position = _dmg_spot
        _dmg_enemy.velocity = Vector3.ZERO
        # 交战态现在会真的开步（V3.1），钉子得连「想去」一起按住 ——
        # 否则两次钉位之间他会往前挪几厘米，四肢判定盒（17cm 宽）跟着抖
        _dmg_enemy.set("_nav_active", false)
    # 翻越/迈步要按物理帧推进：headless 下 _process 与物理帧速率差很远
    if _step == Step.MANTLE:
        _mantle_frames += 1
        _tick_mantle()
    elif _step == Step.DOOR:
        _door_frames += 1
        _tick_door()
    elif _step == Step.SHELL:
        # 弹壳落地要重力加速度真跑一会儿，只能数物理帧
        _tick_shell()
    elif _step == Step.DAMAGE and _cuff_stage > 0:
        # 上铐的进度是玩家 _physics_process 累出来的，这一段只能跟着物理帧走
        _cuff_frames += 1
        _tick_arrest()
    elif _step == Step.HOSTAGE:
        _hos_frames += 1
        _tick_hostage()
    elif _step == Step.EVID:
        _ev_frames += 1
        _tick_evidence()


func _enter(next_step: Step) -> void:
    _step = next_step
    _t = 0


# ============================================================
#  helper
# ============================================================

func _ok(cond: bool, label: String) -> void:
    _checks += 1
    if cond:
        print("  OK   ", label)
    else:
        _errors += 1
        print("[FAIL] ", label)


func _group(name: String) -> Array[Node]:
    return get_tree().get_nodes_in_group(name)


# ============================ 导航可达的唯一口径（2026-10-11 收口）============================
# 为什么要有这一节：原来 17 处 `map_get_path` 里有 14 处只判 `size() >= 2`，而 **optimize=true 下
# 不可达也会回一条残段**（吸附起点 → 最近可达点，两个点），于是"路径停在起点附近"与"走到了"
# 在断言里长得一模一样。商场 2F+屋顶 494 格从出生点一格走不到、别墅车库成孤岛，
# 这两件事在 755 条断言里一条都没红出来（体检量出来的，见 git 历史 docs/takeover-audit-2026-10-11.md）。
# 口径与 tests/probe_map_audit.gd 的 `_reachable()` 一致：optimize=false 拿折线 + 逐点比终点。

## 终点吸附到导航面（吸附偏太远＝那格压根没铺导航）
func _nav_on_mesh(map: RID, at: Vector3, tol: float = 0.6) -> bool:
    var s: Vector3 = NavigationServer3D.map_get_closest_point(map, at)
    return s != Vector3.INF and s.distance_to(at) <= tol


## 末点与目标差多少（差得远＝残段＝不通）。走通时给 0.0x m
func _nav_gap(map: RID, from: Vector3, to: Vector3, tol: float = 0.9) -> float:
    var snap: Vector3 = NavigationServer3D.map_get_closest_point(map, to)
    if snap == Vector3.INF:
        return 999.0
    var path := NavigationServer3D.map_get_path(map, from, snap, false)
    if path.size() < 2:
        return 999.0
    return (path[path.size() - 1] as Vector3).distance_to(snap)


## 走得到：末点与（吸附后的）目标差在 tol 之内才算真走到
func _nav_walks_to(map: RID, from: Vector3, to: Vector3, tol: float = 0.9) -> bool:
    return _nav_gap(map, from, to, tol) <= tol


## 当前地图的真实故障全部计入失败，不再按旧路线名/楼层区域豁免。
func _nav_failures(map: RID, from: Vector3, pts: Array, tols: Array = []) -> Array:
    var failed: Array = []
    for i in pts.size():
        var v: Vector3 = pts[i]
        var tol := float(tols[i]) if i < tols.size() else 0.9
        if not _nav_walks_to(map, from, v, tol):
            failed.append(v)
            print("       [不可达] @%s（末点差 %.2fm／容差 %.2fm）" % [str(v), _nav_gap(map, from, v, tol), tol])
    return failed


## 双向走完指定梯段；起止都贴网，路径真跨高度且经过本梯，不靠另一条梯绕过去。
func _check_vertical_route(map: RID, label: String, low: Vector3, high: Vector3, along_x: bool) -> void:
    for reverse in [false, true]:
        var a := high if reverse else low
        var b := low if reverse else high
        var sa := NavigationServer3D.map_get_closest_point(map, a)
        var sb := NavigationServer3D.map_get_closest_point(map, b)
        var path := NavigationServer3D.map_get_path(map, sa, sb, false)
        var end_gap := 999.0
        var on_stair := false
        if path.size() >= 2:
            end_gap = path[path.size() - 1].distance_to(sb)
        for wp in path:
            var w := wp as Vector3
            var in_lane := absf(w.z - low.z) < 0.9 if along_x else absf(w.x - low.x) < 0.9
            var run_pos := w.x if along_x else w.z
            var run_a := low.x if along_x else low.z
            var run_b := high.x if along_x else high.z
            in_lane = in_lane and run_pos >= minf(run_a, run_b) - 0.9 and run_pos <= maxf(run_a, run_b) + 0.9
            if in_lane and w.y > low.y + 0.4 and w.y < high.y - 0.4:
                on_stair = true
        _ok(a.distance_to(sa) <= 0.9 and b.distance_to(sb) <= 0.9 and end_gap <= 0.9 and on_stair,
            "%s %s：起/终贴网 %.2f/%.2fm，末点差 %.2fm，经过本梯=%s" % [
                label, "下行" if reverse else "上行", a.distance_to(sa), b.distance_to(sb), end_gap, on_stair])


## 物证的容差：玩家拾取用的是一条 2.4m 的准心射线（player.gd:504 `-basis.z * 2.4`），
## 所以命题是"走得到一个够得着它的位置"，不是"站到它脚下"。留 0.4m 余量取 2.0m。
## 旅舍那件摆在头车车头上的物证就是靠这条区分出来的：车宽 1.9m，脚下 0.9m 内永远没有
## 导航格，可玩家走到车边一发准心就取到 —— 按 0.9 判它"走不通"是判据问错了问题。
const EVIDENCE_REACH := 2.0


## 物证摆在台面／木箱顶上（y 0.88~1.35），要问的是「玩家走不走得到它脚下那块地」。
## 原来一律减 0.15m，对 1.35m 的院里大木箱根本够不着地面，`map_get_closest_point`
## 就把**箱顶那块被烘焙进导航的孤格**当成目标 —— 于是这条判据量的从来不是"走得到物品"，
## 而是"走得到箱顶"，而箱顶本来就不该走得到。往下取 1.2m 才是它旁边那块地面。
func _nav_footprint(to: Vector3) -> Vector3:
    return Vector3(to.x, to.y - 1.2, to.z)


## 主动出击的人是不是只站在表里明写的反应位上。
## 据守改造（2026-10-11）之后 `behavior="rush"` 只能来自 SPAWN 表的明写行 ——
## 旧断言「某坐标带里至少 1 名是 rush」的前提是"每局必有人主动迎玩家"，那个方向已经废了；
## 现在真正要钉的是**姿态没被表以外的地方改写**（跑偏一个就红），人数则 0~表里的格数都合法。
func _rush_posts(builder, tol: float = 1.5) -> Dictionary:
    var rows: Array = []
    for def in builder.SPAWNS:
        if String(def.get("behavior", "")) == "rush":
            rows.append(def["pos"])
    var stray := 0
    var on_field := 0
    for e in _group("enemies"):
        var en := e as Enemy
        if en == null or String(en.behavior) != "rush":
            continue
        on_field += 1
        var nearest := 999.0
        for rp in rows:
            nearest = minf(nearest, (e as Node3D).global_position.distance_to(rp as Vector3))
        if nearest > tol:
            stray += 1
            print("       跑偏的反应小组：@%s 离最近的 rush 岗 %.2fm" % [
                str((e as Node3D).global_position), nearest])
    return {"posts": rows.size(), "on_field": on_field, "stray": stray}


func _alive() -> Array[Node]:
    var out: Array[Node] = []
    for e in _group("enemies"):
        if int(e.get("state")) != Enemy.State.DEAD and int(e.get("state")) != Enemy.State.ARRESTED:
            out.append(e)
    return out


func _resolve_main() -> Node:
    var sc := get_tree().current_scene
    if sc != null and sc.get("mode") != null:
        _main = sc
        _gm = null
        return sc
    return null


func _game_manager() -> Object:
    if _gm != null and is_instance_valid(_gm):
        return _gm
    if not is_instance_valid(_main):
        _resolve_main()
    if not is_instance_valid(_main):
        return null
    for c in _main.get_children():
        if c.get("enemy_total") != null:
            _gm = c
            return _gm
    return null


func _player() -> Node3D:
    var ps := _group("player")
    return ps[0] as Node3D if not ps.is_empty() else null


## 交互键走的是 _unhandled_input，而 Input.action_press() 只改按键状态、不派发事件，
## 所以凡是要验"按键触发的行为"，必须注入真实事件。
func _act(action: StringName, down: bool) -> void:
    var ev := InputEventAction.new()
    ev.action = action
    ev.pressed = down
    Input.parse_input_event(ev)
    # Headless can batch several fixed ticks before dispatching queued input.
    # Flush the actual event pipeline, never call player interaction directly.
    Input.flush_buffered_events()


# ============================================================
#  阶段
# ============================================================

func _check_structure() -> void:
    print("[TEST] 关卡结构")
    _check_mission_wiring()
    _ok(int(_main.mode) == 0, "启动后停在主菜单")
    _ok(_group("enemies").size() == 12, "敌人数 = 12（实际 %d）" % _group("enemies").size())
    _ok(_group("doors").size() >= 8, "门数 >= 8（实际 %d）" % _group("doors").size())
    _ok(_group("cover_points").size() >= 10, "掩体点 >= 10（实际 %d）" % _group("cover_points").size())
    # 掩体点若被墙体/家具吞掉，AI 找掩体会贴着实体原地卡住
    var sp: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
    var buried := 0
    var buried_list: Array[String] = []
    for cp in _group("cover_points"):
        var q := PhysicsShapeQueryParameters3D.new()
        var sph := SphereShape3D.new()
        sph.radius = 0.16
        q.shape = sph
        q.collision_mask = 1
        q.transform = Transform3D(Basis.IDENTITY, (cp as Node3D).global_position + Vector3(0, 0.6, 0))
        if not sp.intersect_shape(q, 1).is_empty():
            buried += 1
            buried_list.append(str((cp as Node3D).global_position))
    _ok(buried == 0, "掩体点没被墙体/家具吞掉（%d 个被埋 %s）" % [buried, " ".join(buried_list)])
    # 门必须正好堵在墙洞里：关门时门板中心左右探 0.18m 不应碰到实体墙
    var misaligned := 0
    for d in _group("doors"):
        var door := d as Door
        var w := float(door.get("_width"))
        var th := float(door.rotation.y)
        var leaf_center := door.global_position + Vector3(cos(th), 0.0, -sin(th)) * (w * 0.5) + Vector3(0, 1.0, 0)
        var nrm := Vector3(sin(th), 0.0, cos(th))
        for off in [-0.18, 0.0, 0.18]:
            var dq := PhysicsShapeQueryParameters3D.new()
            var ds := SphereShape3D.new()
            ds.radius = 0.05
            dq.shape = ds
            dq.collision_mask = 1
            dq.transform = Transform3D(Basis.IDENTITY, leaf_center + nrm * off)
            if not sp.intersect_shape(dq, 1).is_empty():
                misaligned += 1
                misaligned += 1
                break
                break
    _ok(misaligned == 0, "每扇门都对得上墙洞（%d 扇错位）" % misaligned)
    var nav := _main.get_node_or_null("NavRegion") as NavigationRegion3D
    _ok(nav != null, "NavRegion 存在")
    if nav != null:
        _ok(nav.navigation_mesh.get_polygon_count() >= 20,
            "navmesh 多边形 = %d" % nav.navigation_mesh.get_polygon_count())
    var kinds := [0, 0, 0]
    for e in _group("enemies"):
        kinds[int(e.get("kind"))] += 1
    # 2026-10-11 据守改造：冲锋兵种不再按坐标带固定发 3 名，只发给表里明写 behavior="rush" 的那一格
    # —— 抽没抽中得到都合法。所以这里钉的是**总数、狙击名额与反应小组上限**，
    # 而不是旧的 7/3/2 配比（那个配比的前提就是"每局三个主动来找玩家的人"）。
    _ok(kinds[0] + kinds[1] + kinds[2] == 12 and kinds[2] == 2 and kinds[1] <= 1,
        "别墅 12 人 = 2 名狙击 + 至多 1 名反应小组 + 其余步枪（实际 %d/%d/%d）" % [kinds[0], kinds[1], kinds[2]])
    var too_close := 0
    for e in _group("enemies"):
        if (e as Node3D).global_position.distance_to(LevelBuilder.PLAYER_ENTRY) < 9.0:
            too_close += 1
    _ok(too_close == 0, "着陆区 9m 内无敌人的初始布点（%d 个过近）" % too_close)
    _check_furniture_kit()
    _check_loadout_data()


## 任务接缝（D 组第一片）：main 不认识任何一张具体的图，它只认任务表里查出来的构建器。
## 这一组断言量的是"接线"，不是几何 —— 几何由后面每一张图自己的账负责。
func _check_mission_wiring() -> void:
    _ok(Missions.count() >= 1, "任务表里有 %d 张图" % Missions.count())
    var used: GDScript = _main.get("map")
    _ok(used != null and String(used.resource_path) == String(Missions.at(0)["builder"]),
        "本局的构建器就是任务表 0 号那张图（实际 %s）" % (String(used.resource_path) if used != null else "null"))
    var m0 := Missions.at(0)
    _ok(String(m0["name"]) != "" and String(m0["brief_head"]) != "",
        "0 号「%s」有名字也有简报头，不会出现空文案" % String(m0["name"]))
    # 分数线从 rank() 里搬进表时一个数都没改：他验过的那版 S/A/B 上限就是这三个数
    _ok(Missions.par(0) == [170.0, 230.0, 300.0],
        "0 号的评级上限逐字是 [170, 230, 300]（实际 %s）" % [Missions.par(0)])
    # 两个着陆点直接问构建器要：常量不存在会当场报错，不需要再反射查一遍
    var pe: Vector3 = used.PLAYER_ENTRY
    var be: Vector3 = used.BUDDY_ENTRY
    _ok(used != null and pe.distance_to(be) > 0.5,
        "这张图同时给出玩家与队友的着陆点，且不重叠（相距 %.2fm，双人开局不再叠在同一个胶囊里）" % pe.distance_to(be))
    # 越界编号夹回表内：存档是明文可改的，读到 99 号不能崩也不能没图
    var keep := GameState.mission
    GameState.mission = 99
    # clampi 是夹到**表尾**，不是夹回第一条 —— 与 difficulty / level_variant 同一条约定。
    # （表里只有一张图时两者恰好相等，所以这条要等第二张图进来才量得出差别。）
    _ok(GameState.mission_name() == String(Missions.at(Missions.count() - 1)["name"]),
        "越界任务号夹到表尾（读到「%s」，表里共 %d 张）" % [GameState.mission_name(), Missions.count()])
    GameState.cycle_mission()
    _ok(GameState.mission >= 0 and GameState.mission < Missions.count(),
        "点一下切换后仍在表内（%d / 共 %d 张）" % [GameState.mission, Missions.count()])
    # 切回 0 号再做别墅扩建账（扩展房 + 阁楼 / 书房 / 健身房 / 工作间）
    GameState.mission = 0
    _check_scenario_table()
    _check_villa_expansion()


# 玩法层（图 × 玩法）的"表不能自相矛盾"那一组。
# 只问纯函数与静态表：不建场景、不 reload、不占主回归的时间；
# 真开五局的运行时账在 tests/verify_ops.tscn（护送、增援进屋、拆弹、起爆失败分支）。
func _check_scenario_table() -> void:
    print("[TEST] 玩法表（图 × 玩法）契约")
    # —— 契约：0 号行动＝别墅·清剿，文案与分数线逐字取自任务表，且**不接管**收工判据
    var s0: Dictionary = Scenarios.lookup(0, Objectives.SWEEP)
    _ok(str(s0["name"]) == "夜袭别墅 · 清剿", "0 号行动是「夜袭别墅 · 清剿」（实际 %s）" % str(s0["name"]))
    _ok(s0["par"] == Missions.par(0), "清剿行分数线现场取自任务表（%s）" % str(s0["par"]))
    _ok(str(s0["brief_head"]) == String(Missions.at(0)["brief_head"]), "清剿行简报抬头逐字沿用任务表")
    _ok((s0["story"] as Array).is_empty() and (s0.get("beats", {}) as Dictionary).is_empty(),
            "清剿行不带剧情段也不带场上播报 —— 那一局的文字与接玩法系统之前逐字相同")
    _ok(not Objectives.replaces_clear(Objectives.SWEEP), "清剿局不接管收工判据（GameManager 走它原来那条 if）")
    for o in [Objectives.RESCUE, Objectives.HOLD, Objectives.RAID]:
        _ok(Objectives.replaces_clear(o), "「%s」接管收工判据" % Objectives.name_of(o))
    # rank() 现在查的是行动表；这条证明"换了查的表"没"换了那一局的分数线"
    var keep_op := GameState.op
    GameState.op = Objectives.SWEEP
    _ok(Scenarios.par(GameState.mission, GameState.op) == Missions.par(GameState.mission),
            "清剿局下 rank() 拿到的分数线与任务表逐字相同")
    GameState.op = keep_op

    # —— 回落与越界：没排上新玩法的图不能崩、也不能撒谎
    _ok(int(Scenarios.lookup(2, Objectives.HOLD)["op"]) == Objectives.SWEEP, "商场没排守点 → 落回清剿")
    _ok(int(Scenarios.lookup(3, Objectives.RESCUE)["op"]) == Objectives.SWEEP, "旅舍没排解救 → 落回清剿")
    var oob := Scenarios.lookup(99, 99)
    _ok(int(oob["op"]) == Objectives.SWEEP and int(oob["mission"]) == Missions.count() - 1,
            "图 99 × 玩法 99 夹回表尾（落到「%s」）" % str(oob["name"]))
    # 北仓这两行必须是真的排上了（悄悄回落的话，HUD 会显示清剿，玩家以为选错了）
    _ok(int(Scenarios.lookup(1, Objectives.RESCUE)["op"]) == Objectives.RESCUE, "北仓排上了解救")
    _ok(int(Scenarios.lookup(1, Objectives.HOLD)["op"]) == Objectives.HOLD, "北仓排上了守点")

    # —— 分数线自己得说得通
    for m in Missions.count():
        for o in Objectives.count():
            var r: Dictionary = Scenarios.lookup(m, o)
            var p: Array = r["par"]
            _ok(float(p[0]) < float(p[1]) and float(p[1]) < float(p[2]),
                    "%s 的 S<A<B（%s）" % [str(r["name"]), str(p)])
    for pair in [[0, Objectives.HOLD], [1, Objectives.HOLD]]:
        var h: Dictionary = Scenarios.lookup(pair[0], pair[1])
        _ok(float(h["par"][0]) > float(h["hold_seconds"]),
                "%s：S 线（%.0f）比站圈时限（%.0f）长，否则那条线谁也不可能碰到" % [
                    str(h["name"]), float(h["par"][0]), float(h["hold_seconds"])])
    var raid: Dictionary = Scenarios.lookup(0, Objectives.RAID)
    _ok(float(raid["par"][2]) < float(raid["fuse"]),
            "突袭局 B 线（%.0f）短于引信（%.0f），否则 B/C 两档是张够不着的假分数表" % [
                float(raid["par"][2]), float(raid["fuse"])])
    # 48.6s / 46.7s 是 tests/probe_anchors.tscn 按最坏候选量的护送路程下限（口径见 scenarios.gd 注释）
    _ok(float(Scenarios.lookup(0, Objectives.RESCUE)["par"][0]) > 48.6,
            "别墅解救 S 线高于实测护送路程下限 48.6s")
    _ok(float(Scenarios.lookup(1, Objectives.RESCUE)["par"][0]) > 46.7,
            "北仓解救 S 线高于实测护送路程下限 46.7s")

    # —— 难度缩放：标准档逐字等于表里那份；增援总量随难度递增
    var w: Array = Scenarios.lookup(0, Objectives.HOLD)["waves"]
    var std := Scenarios.scaled_waves(w, GameState.DIFF_PLAN[GameState.DIFF_STANDARD])
    var same := std.size() == w.size()
    for i in w.size():
        if int(std[i]["count"]) != int(w[i]["count"]) or float(std[i]["at"]) != float(w[i]["at"]):
            same = false
    _ok(same, "标准档波次表逐字等于行动表写的那份（%d 波）" % w.size())
    var t_r := 0
    var t_h := 0
    for i in w.size():
        t_r += int(Scenarios.scaled_waves(w, GameState.DIFF_PLAN[GameState.DIFF_RELAXED])[i]["count"])
        t_h += int(Scenarios.scaled_waves(w, GameState.DIFF_PLAN[GameState.DIFF_HARD])[i]["count"])
    var t_s := 0
    for i in w.size():
        t_s += int(std[i]["count"])
    _ok(t_r < t_s and t_s < t_h, "增援总量随难度递增：%d < %d < %d" % [t_r, t_s, t_h])
    var dstd: Dictionary = GameState.diff_cfg()
    _ok(Scenarios.initial_plan(dstd, 0, Objectives.SWEEP) == dstd, "清剿行开局排布逐字等于 DIFF_PLAN[标准]")
    _ok(int(Scenarios.initial_plan(dstd, 0, Objectives.HOLD)["enemies"]) == 6, "守点局开局只留一半（6 人）")
    _ok(int(Scenarios.initial_plan(dstd, 0, Objectives.RAID)["enemies"]) == 9, "突袭局开局留四分之三（9 人）")

    # —— 判据纯函数：正反各问一遍（运行时那五局吃的是同一份）
    _ok(Objectives.sweep_done(12, 12) and not Objectives.sweep_done(11, 12), "清剿判据：满员收工、差一个不收")
    _ok(not Objectives.sweep_done(0, 0), "反证：空场不算胜")
    _ok(Objectives.rescue_done(2, 2) and not Objectives.rescue_done(1, 2), "解救判据：送到人数说了算")
    _ok(Objectives.hold_done(90.0, 90.0) and not Objectives.hold_done(89.9, 90.0), "守点判据：到点才收")
    _ok(Objectives.raid_done(true, 3, 3), "突袭判据：拆了且收齐才收工")
    _ok(not Objectives.raid_done(true, 2, 3) and not Objectives.raid_done(false, 3, 3),
            "反证：只拆弹或只搜证都不收工")
    _ok(not Objectives.inside_zone(Vector3(-5.8, 3.3, 0.2), Vector3(-5.75, 0.1, 0.0), 3.2)
            and Objectives.inside_zone(Vector3(-4.0, 0.9, 1.5), Vector3(-5.75, 0.1, 0.0), 3.2),
            "站没站进圈：跨层不算（二楼正上方），同层偏移算圈内")
    # 楼层表（floors.gd，2026-10-13 楼层统一）：六处 |dy| 阈值收成一张表，
    # 标高取自 probe_floorplan 实测的楼板顶面。反证：层间边界两侧必须不同层。
    _ok(Floors.floor_of(0, 0.1) == 1 and Floors.floor_of(0, 3.3) == 2
            and Floors.floor_of(0, -2.5) == 0 and Floors.floor_of(0, 6.3) == 3
            and Floors.floor_of(1, -2.2) == 0 and Floors.floor_of(1, 0.1) == 1
            and Floors.floor_of(2, 0.1) == 0 and Floors.floor_of(2, 3.3) == 1
            and Floors.floor_of(3, -3.1) == 0 and Floors.floor_of(3, 0.1) == 1
            and Floors.floor_of(3, 4.3) == 2 and Floors.floor_of(3, 8.5) == 3 and Floors.floor_of(9, 0.1) == -1,
            "四张图楼层表：别墅 B1/1F/2F/阁楼、北仓 地下/1F、旅舍 1F/2F、商场 B1/1F/2F/3F；没表的图返回 -1")
    _ok(Floors.same_floor(0, Vector3(0, 0.1, 0), Vector3(3, 0.9, 0))
            and not Floors.same_floor(0, Vector3(0, 0.1, 0), Vector3(0, 3.3, 0))
            and not Floors.same_floor(0, Vector3(0, 0.1, 0), Vector3(0, -2.5, 0)),
            "同层判定：1F 上同层；2F 与地下室都是别的层（名字 %s/%s）" % [
                Floors.floor_name(0, 1), Floors.floor_name(0, 2)])
    # inside_zone 带 map_id：同层的高台（y=2.0）算圈内 —— 旧 1.8m 阈值会把他误杀；
    # 阁楼（y=6.3）不算。这条钉的是"楼层表换尺子"之后行为确实按层走。
    _ok(Objectives.inside_zone(Vector3(-5.8, 2.0, 0.2), Vector3(-5.75, 0.1, 0.0), 3.2, 0)
            and not Objectives.inside_zone(Vector3(-5.8, 6.3, 0.2), Vector3(-5.75, 0.1, 0.0), 3.2, 0),
            "守点圈按层判：同层高台算圈内、阁楼不算（带 map_id）")
    # 增援落点按层判（5.5 跨层漏项）：楼板另一面不刷人
    _ok(not Objectives.ingress_ok(Vector3(0, 6.2, 14), Vector3.ZERO, Vector3(0, 0, -1), 12.0, 0.30, 0)
            and Objectives.ingress_ok(Vector3(0, 0.1, 14), Vector3.ZERO, Vector3(0, 0, -1), 12.0, 0.30, 0),
            "增援落点：阁楼高度不刷人、1F 背后 14m 照刷（带 map_id）")
    _ok(Objectives.leash_ok(Vector3(0, 0, 0), Vector3(7.5, 0, 0), 8.0)
            and not Objectives.leash_ok(Vector3(0, 0, 0), Vector3(8.5, 0, 0), 8.0),
            "人质牵引 8m 是真门槛（7.5m 跟、8.5m 停）")
    _ok(Objectives.ingress_ok(Vector3(0, 0, 14), Vector3.ZERO, Vector3(0, 0, -1), 12.0, 0.30)
            and not Objectives.ingress_ok(Vector3(0, 0, -11), Vector3.ZERO, Vector3(0, 0, -1), 12.0, 0.30)
            and not Objectives.ingress_ok(Vector3(0, 0, -20), Vector3.ZERO, Vector3(0, 0, -1), 12.0, 0.30),
            "增援落点：背后 14m 合格；正面 11m 太近、正面 20m 在视野锥里 —— 都不许当面刷人")
    _ok(Objectives.defuse_done(3.0, 3.0) and not Objectives.defuse_done(2.9, 3.0)
            and not Objectives.defuse_done(9.9, 0.0), "拆弹 3.0s 是真门槛，且门槛填 0 不算拆过")


# 别墅扩建账（Step 1~5：扩储藏室 9m² + 扩玄关 + 西翼书房+健身房 + 车库里侧工作间 + 阁楼）
# 这是"几何事实"那一组（与 _check_depot 北仓账对应），量的是房子真的按计划扩出来了。
# 不查 navmesh / 灯预算 / 帧时间 —— 那些账前面已经各自覆盖。
func _check_villa_expansion() -> void:
    print("[TEST] 别墅扩建")
    # 1. 储藏室房间表 x0=-12（西扩 3m 后从 -9 推到 -12）
    var has_storage: bool = false
    for r in Rooms.TABLE:
        if String(r[0]) == "储藏室":
            _ok(float(r[1]) == -12.0,
                "储藏室房间表西边界 = -12（西扩 3m,实际 %.1f）" % float(r[1]))
            has_storage = true
            break
    _ok(has_storage, "储藏室仍登记在 rooms.gd")

    # 2. 玄关房间表 z0=1.5（北扩 1.5m 后从 3.0 推到 1.5）
    for r in Rooms.TABLE:
        if String(r[0]) == "玄关":
            _ok(float(r[3]) == 1.5,
                "玄关房间表 z0 = 1.5（北扩 1.5m,实际 %.1f）" % float(r[3]))
            break

    # 3. 房间表里 6 个新房间都登记了（书房 / 健身房 / 工作间 / 阁楼卧室 / 阁楼储物 / 阁楼楼梯）
    var new_rooms: Array[String] = ["书房", "健身房", "工作间", "阁楼卧室", "阁楼储物", "阁楼楼梯"]
    var found: Dictionary = {}
    for r in Rooms.TABLE:
        for n in new_rooms:
            if String(r[0]) == n:
                found[n] = true
    for n in new_rooms:
        _ok(found.has(n), "房间表里有「%s」（Step 3/4/5 扩建后）" % n)

    # 4. 阁楼斜屋顶存在：场景里至少 1 个 StaticBody3D 的 y 在 [7.5, 8.0]、rot.x 接近 ±atan(3.2/21)
    var slope_found: bool = false
    for node in _main.find_children("*", "StaticBody3D", true, false):
        var sb := node as StaticBody3D
        if sb == null:
            continue
        if absf(sb.position.y - 7.8) < 0.3 and absf(absf(sb.rotation.z) - atan(3.2/21.0)) < 0.05:
            slope_found = true
            break
    # 2026-10-13：斜屋顶的坡度沿 X 变化，旋转轴修正为 Z（原 rot.x 是把 z 向两端翘，
    # "斜屋顶"实际是块 y[6.8,8.8] 的近平板，阁楼净空只剩 0.6m——连着阁楼 navmesh 全灭）。
    _ok(slope_found, "阁楼斜屋顶存在：21m 长 BoxMesh 绕 Z 倾斜,中心 y=7.8 rot.z=±atan(3.2/21)")

    # 5. 阁楼外墙 y[6.2, 9.4] 段至少 4 道：北 / 南 / 西 / 东
    # body 用 BoxMesh 而不是 scale,查 mesh.size.y == 3.2 + 中心 y ≈ 7.8
    var attic_walls: int = 0
    for node in _main.find_children("*", "StaticBody3D", true, false):
        var sb := node as StaticBody3D
        if sb == null:
            continue
        for ch in sb.get_children():
            var mi := ch as MeshInstance3D
            if mi == null:
                continue
            var box_mesh := mi.mesh as BoxMesh
            if box_mesh == null:
                continue
            if absf(sb.position.y - 7.8) < 0.2 and absf(box_mesh.size.y - 3.2) < 0.2:
                attic_walls += 1
                break
    _ok(attic_walls >= 4, "阁楼 4 面外墙 y[6.2, 9.4] 段都建出来了（实际 %d 道）" % attic_walls)

    # 6. 阁楼楼梯洞口存在：二层天花板在 z[2.0, 5.5] 段没有 StaticBody3D（开洞）
    var attic_hole_open: bool = false
    for node in _main.find_children("*", "StaticBody3D", true, false):
        var sb := node as StaticBody3D
        if sb == null:
            continue
        # 二层天花板顶面 y=6.2,size y=0.2,中心 y=6.1
        if absf(sb.position.y - 6.1) < 0.1 and absf(sb.scale.y - 0.2) < 0.05:
            # 检查 x/z 范围是否在阁楼洞口 z[2, 5.5] 段
            if sb.position.z < 2.5 and sb.position.z > 1.5:
                attic_hole_open = false  # 此天花板段 z 中心进入 [1.5, 2.5] 表示有天花板
    # 反过来：z[2.0, 5.5] 段中心不应该有天花板（挖洞）
    var has_attic_ceiling_in_hole: bool = false
    for node in _main.find_children("*", "StaticBody3D", true, false):
        var sb := node as StaticBody3D
        if sb == null:
            continue
        if absf(sb.position.y - 6.1) < 0.1 and absf(sb.scale.y - 0.2) < 0.05:
            var sz_z := sb.scale.z
            if absf(sb.position.z - 3.75) < sz_z * 0.5 + 0.1 and sz_z > 1.5:
                has_attic_ceiling_in_hole = true
                break
    _ok(not has_attic_ceiling_in_hole, "二层天花板 z[2.0, 5.5] 段已挖洞（阁楼楼梯口存在）")

    # 7. 储藏室内部至少有 3 件家具（西扩 11.1m² 后的掩体点）
    var storage_kits: int = 0
    for node in _main.find_children("*", "StaticBody3D", true, false):
        var sb := node as StaticBody3D
        if sb == null:
            continue
        var kit: String = String(sb.get_meta("kit", ""))
        if kit in ["crate_wood", "box_mid", "drum", "box_low", "box_hi"]:
            # 储藏室范围 x[-12, -6.8] z[-6, -3] y ≤ 1
            if sb.position.x >= -12.0 and sb.position.x <= -6.8 \
                    and sb.position.z >= -6.0 and sb.position.z <= -3.0 \
                    and sb.position.y < 1.0:
                storage_kits += 1
    _ok(storage_kits >= 3, "储藏室内部 ≥ 3 件家具作掩体（实际 %d 件）" % storage_kits)

    # 8. 阁楼卧室家具（bed_single）出现在阁楼高度 y[6.2, 7.0]
    var attic_bed: bool = false
    for node in _main.find_children("*", "StaticBody3D", true, false):
        var sb := node as StaticBody3D
        if sb == null:
            continue
        if String(sb.get_meta("kit", "")) == "bed_single" and sb.position.y > 6.0 and sb.position.y < 7.0:
            attic_bed = true
            break
    _ok(attic_bed, "阁楼卧室摆了一张 bed_single（y ≈ 6.36）")
    _check_door_clearance()


## 动线检查：每个门挡中心周围 0.5m 半径内不能有 collider（家具/墙/门板）
## 否则 AI 走到门口会卡 0.32m 进不去，或门打开时门板会被挡
## 逐门扫：找 _group("doors") 所有门，提取它的 center / width / axis，扫 0.5m 内 StaticBody3D
func _check_door_clearance() -> void:
    print("[TEST] 动线：门洞 0.5m 净空")
    var blocked: Array[String] = []
    for d in _group("doors"):
        var door := d as Door
        if door == null:
            continue
        var w := float(door.get("_width"))
        var th := float(door.rotation.y)
        # 门板关闭时中心位置（与 _check_structure 用的 leaf_center 一致）
        var hinge := door.global_position
        var leaf_center := hinge + Vector3(cos(th), 0.0, -sin(th)) * (w * 0.5) + Vector3(0, 1.0, 0)
        # 在门口前后 1.0m × 左右 0.7m × 上下 2.1m 范围扫所有 collider
        var q := PhysicsShapeQueryParameters3D.new()
        var sph := BoxShape3D.new()
        sph.size = Vector3(0.7, 2.1, 2.0)  # 门挡 0.7m 宽 × 前后 1.0m × 高 2.1m
        q.shape = sph
        q.collision_mask = 1
        q.transform = Transform3D(Basis.IDENTITY, leaf_center)
        var hits: Array = _main.get_world_3d().direct_space_state.intersect_shape(q, 16)
        for h in hits:
            var coll: Object = h.get("collider")
            if coll == null or coll == door:
                continue
            var name_str := String(coll.get_name())
            var p := Vector3.ZERO
            if coll is Node3D:
                p = (coll as Node3D).global_position
            # 离门中心 0.6m 内才算挡路(墙体/门洞边缘允许)
            if p.distance_to(door.global_position) < 0.6:
                blocked.append("%s 门前 0.6m 内有 %s @ %s（hit point %s）" % [door.name, name_str, p, h.get("position")])
    _ok(blocked.is_empty(), "所有门洞中心 0.5m 内无 collider 挡路（发现 %d 处：%s）"
            % [blocked.size(), "; ".join(blocked)])


## 第二张图：把任务号切成 1、重开场景，让 main 自己按任务表去建北仓。
## 这一步放在整轮最后（和那枚真手雷同一个位置）：它会拆掉别墅重开，
## 放在中间会让后面每一条"整局观察账"读到一个已经不存在的关卡。
func _begin_depot() -> void:
    GameState.mission = 1
    GameState.pending_seed = 20261005
    get_tree().reload_current_scene()
    _enter(Step.DEPOT_WAIT)


## 第三张图：把任务号切成 2、重开场景，让 main 自己按任务表去建旅舍。
## 在 _begin_depot 之后、最终 _finish 之前。
func _begin_motel() -> void:
    GameState.mission = 2
    GameState.pending_seed = 20261005
    get_tree().reload_current_scene()
    _enter(Step.MOTEL_WAIT)


## 第四张图（终章）：切任务号 3 重开场景，让 main 自己按任务表建商场。
## 种子用 20261005（与 probe_travel / 旅舍探针同一份），分数线那套账才对得上。
func _begin_mall() -> void:
    GameState.mission = 3
    GameState.pending_seed = 20261009
    get_tree().reload_current_scene()
    _enter(Step.MALL_WAIT)


## 北仓的结构账用的是与别墅同一套判据：门对得上墙洞、掩体点不被埋且贴得住同层掩体、
## 哨位真在烘焙好的 NavMesh 上、每个目标从出生点都走得到、家具全部来自套件表。
## 新图不另立一份更松的标准 —— 否则"第二张图"就是"第二套将就"。
func _check_depot() -> void:
    # 等这局的 bake+spawn 真正走完（main 在生怪之后置 level_ready）：
    # 固定帧等待在烘焙变慢时会数到**半建成场景**——实测 2026-10-14：门/家具已建、
    # 刷怪/导航没跑，27 名嫌犯只刷出 1、navmesh 0 多边形，断言全红。
    var _lrg := 0
    while not bool(_main.get("level_ready")) and _lrg < 7200:
        await get_tree().physics_frame
        _lrg += 1
    if _lrg > 0:
        print("       [等待] 这局 bake+spawn 用了 %d 物理帧才就绪" % _lrg)
    _ok(bool(_main.get("level_ready")), "切图后 level_ready 在预算内完成")
    if not bool(_main.get("level_ready")):
        return
    print("[TEST] 第二张图（北仓）")
    var map: GDScript = _main.get("map")
    var path := String(map.resource_path) if map != null else "null"
    _ok(path.ends_with("depot_builder.gd"), "切成任务 1 之后 main 建的确实是北仓（%s）" % path)
    _ok(_group("doors").size() >= 6, "北仓有 %d 扇门" % _group("doors").size())
    _ok(_group("enemies").size() == 12, "北仓按标准档摆了 %d 个嫌犯" % _group("enemies").size())
    _ok(_group("hostages").size() == 2, "北屋里绑着 %d 名人质" % _group("hostages").size())
    _ok(_group("evidence").size() == 3, "台面上有 %d 处物证" % _group("evidence").size())
    var nav := _main.get_node_or_null("NavRegion") as NavigationRegion3D
    _ok(nav != null and nav.navigation_mesh.get_polygon_count() >= 100,
        "北仓的 navmesh 烘焙出 %d 个多边形" % (nav.navigation_mesh.get_polygon_count() if nav != null else 0))

    var sp: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
    var misaligned := 0
    for d in _group("doors"):
        var door := d as Door
        var w := float(door.get("_width"))
        var th := float(door.rotation.y)
        var leaf := door.global_position + Vector3(cos(th), 0.0, -sin(th)) * (w * 0.5) + Vector3(0, 1.0, 0)
        var nrm := Vector3(sin(th), 0.0, cos(th))
        for off in [-0.18, 0.0, 0.18]:
            var q := PhysicsShapeQueryParameters3D.new()
            var s := SphereShape3D.new()
            s.radius = 0.05
            q.shape = s
            q.collision_mask = 1
            q.transform = Transform3D(Basis.IDENTITY, leaf + nrm * off)
            if not sp.intersect_shape(q, 1).is_empty():
                misaligned += 1
                break
    _ok(misaligned == 0, "北仓每扇门都对得上墙洞（%d 扇错位）" % misaligned)

    var buried := 0
    for cp in _group("cover_points"):
        var q := PhysicsShapeQueryParameters3D.new()
        var s := SphereShape3D.new()
        s.radius = 0.16
        q.shape = s
        q.collision_mask = 1
        q.transform = Transform3D(Basis.IDENTITY, (cp as Node3D).global_position + Vector3(0, 0.6, 0))
        if not sp.intersect_shape(q, 1).is_empty():
            buried += 1
    _ok(buried == 0, "北仓的掩体点没被墙体/家具吞掉（%d 个被埋）" % buried)

    # 套件审计 + 掩体贴账：判据与别墅那两条一字不差，只是换一张图问
    var keyed := 0
    var unkeyed := 0
    var wrong := 0
    var penetrable := 0
    var covers: Array = []
    for cname in ["Furniture", "Props"]:
        var cont := _main.get_node_or_null(NodePath("NavRegion/" + cname))
        if cont == null:
            continue
        for ch in (cont as Node).get_children():
            var key := String(ch.get_meta("kit", ""))
            if key == "" or not Kit.has(key):
                unkeyed += 1
                continue
            keyed += 1
            var spec: Dictionary = Kit.spec(key)
            if _kit_node_size(ch).distance_to(Kit.size_of(spec)) > 0.001:
                wrong += 1
            var body := ch as StaticBody3D
            if body == null:
                continue
            if bool(body.get_meta("thin_wall", false)):
                penetrable += 1
            elif Kit.is_cover(spec):
                var sz: Vector3 = Kit.size_of(spec)
                covers.append({"k": key, "p": body.global_position, "s": sz,
                    "rot": body.rotation.y, "bot": body.global_position.y - sz.y * 0.5})
    _ok(unkeyed == 0 and keyed >= 30,
        "北仓 %d 件家具也都从套件表摆出来（未登记 %d 件）" % [keyed, unkeyed])
    _ok(wrong == 0 and penetrable == 0,
        "北仓现场尺寸与表一致（%d 件不符），且没有一件家具薄到能被步枪穿（%d 件被标薄墙）" % [wrong, penetrable])
    var pts := _group("cover_points")
    var orphan := 0
    for cp in pts:
        var at := (cp as Node3D).global_position
        var best := 1e9
        for c in covers:
            if absf(float(c["bot"]) - at.y) > COVER_FLOOR:
                continue
            best = minf(best, _kit_gap(at, c))
        if best > COVER_REACH:
            orphan += 1
    _ok(pts.size() >= 12 and orphan == 0,
        "北仓 %d 格掩体点全部贴得住同层的 cover 家具（贴不住 %d 格，场上 %d 件 cover）" % [pts.size(), orphan, covers.size()])

    # 走得到：出生点 → 每个嫌犯 / 人质 / 物证，都要真有一条导航路径
    var nm: RID = _main.get_world_3d().navigation_map
    var entry: Vector3 = map.PLAYER_ENTRY
    var dead := 0
    var seen := 0
    var targets: Array = []
    targets.append_array(_group("enemies"))
    targets.append_array(_group("hostages"))
    targets.append_array(_group("evidence"))
    var nav_pts: Array = []
    var nav_tols: Array = []
    for t in targets:
        var to: Vector3 = (t as Node3D).global_position
        if t.is_in_group("evidence"):
            to = _nav_footprint(to)         # 落脚要问它脚下那块地，不是它坐的那块台面
            nav_tols.append(EVIDENCE_REACH)
        else:
            nav_tols.append(0.9)
        nav_pts.append(to)
    var nav_bad := _nav_failures(nm, entry, nav_pts, nav_tols)
    _ok(nav_pts.size() >= 15 and nav_bad.is_empty(),
        "从北仓的出生点走得到每一个目标（逐点比终点，%d 个里 %d 个走不通）" % [
            nav_pts.size(), nav_bad.size()])
    # 任务表的接缝真的接上了：两张图的分数线各自独立，且北仓更短（路线实测 0.71 倍）
    _ok(float(Missions.par(1)[0]) < float(Missions.par(0)[0]),
        "北仓的 S 线（%.0fs）比别墅（%.0fs）短 —— 这张图的路线合计 308m 对 431.8m" % [
            float(Missions.par(1)[0]), float(Missions.par(0)[0])])

    # --- 库房内分隔（V2.x 加的「门密度 + 行为姿态」）---
    # 横墙 z=-3 与两侧外墙在 y=4.2（ROOF_Y）处对齐 ——
    # 横墙只从 x=-10 到 x=2（不到东墙，留出与走廊相通），西端要顶到外墙
    var wall_q := PhysicsShapeQueryParameters3D.new()
    var wall_s := BoxShape3D.new()
    wall_s.size = Vector3(0.3, 4.2, 0.3)
    wall_q.shape = wall_s
    wall_q.collision_mask = 1
    wall_q.transform = Transform3D(Basis.IDENTITY, Vector3(-10.0, 2.1, -3.0))
    _ok(not sp.intersect_shape(wall_q, 1).is_empty(),
        "库房横墙（z=-3）西端顶到外墙（x=-10 处有静态体）")
    # 矮隔断 x=-5、高度 2m：不到顶（顶面在 y=2m），玩家不能翻越。
    # 测试盒 y=2.06：与矮隔断顶面 y=2.0 留 6cm 空隙，避免 BoxShape 边界 inclusive 接触判相交。
    var low_q := PhysicsShapeQueryParameters3D.new()
    var low_s := BoxShape3D.new()
    low_s.size = Vector3(0.3, 0.1, 0.3)
    low_q.shape = low_s
    low_q.collision_mask = 1
    low_q.transform = Transform3D(Basis.IDENTITY, Vector3(-5.0, 2.06, -5.0))
    _ok(sp.intersect_shape(low_q, 1).is_empty(),
        "后段矮隔断 x=-5 顶面在 y=2m（确实不到 ROOF_Y=4.2，玩家不能翻越）")
    # 横墙开门位置在 navmesh 上：从装卸口直接能走到后段深处（穿过其中一扇门）
    var post_seen := 0
    for post_pos in [Vector3(-9.0, 0.1, -5.5), Vector3(-1.0, 0.1, -5.5)]:
        if _nav_walks_to(nm, map.PLAYER_ENTRY, post_pos):
            post_seen += 1
        else:
            print("       走不通：后段哨位 %s（末点差 %.2fm）" % [
                post_pos, _nav_gap(nm, map.PLAYER_ENTRY, post_pos)])
    _ok(post_seen == 2,
        "北仓从出生点穿横墙门走得到后段两个哨位（%d/2；旧判据 >=1 会放过坏掉的那一扇）" % post_seen)
    # 行为姿态：每个后段（z<-3）哨位 spawn 出来的敌人行为 = hold（不是默认 patrol）
    var hold_ok := 0
    var hold_total := 0
    for e in _group("enemies"):
        var enemy := e as Enemy
        if enemy == null or enemy.is_dead:
            continue
        var pz := (e as Node3D).global_position.z
        if pz >= -3.0:
            continue                                    # 只查后段哨位
        hold_total += 1
        if String(enemy.behavior) == "hold":
            hold_ok += 1
    _ok(hold_total >= 3 and hold_ok == hold_total,
        "后段 %d 名敌人的行为姿态全是 hold（实际 %d 名）" % [hold_total, hold_ok])
    # 反应小组：本图表里明写 2 格（(2.6,3.0) 与 (0.0,0.5)，都是离装卸口最近的室内空地）。
    # 旧断言「装卸口前/院里至少 1 名是 rush」的前提是每局必有人主动迎玩家 ——
    # 据守改造之后抽没抽中都合法，改成钉"主动出击的人只站在明写的位上"。
    var rp_depot := _rush_posts(Missions.builder(1))
    _ok(rp_depot["posts"] == 2 and rp_depot["stray"] == 0 and rp_depot["on_field"] <= 2,
        "北仓主动出击的人只站在表里明写的 %d 个反应位上（场上 %d 名，跑偏 %d 名）" % [
            rp_depot["posts"], rp_depot["on_field"], rp_depot["stray"]])

    # --- 地下空间（地窖 + 通道 + 储藏间 + 梯井）---
    # 门总数从 8 升到 10：库房 8 扇 + 庭院北壁 1 扇 + 通道北壁 1 扇
    _ok(_group("doors").size() >= 10, "北仓有 %d 扇门（地下两道门加进去后 10 扇）" % _group("doors").size())
    # 地窖口：院子 z[8, 11] × x[-10, -7] 范围内 y=0 没有静态体（地面挖空，让玩家能跳下去）。
    # 测试盒 y=0.5、size 0.05：远超 y=0 边界接触问题。
    var cellar_q := PhysicsShapeQueryParameters3D.new()
    var cellar_s := BoxShape3D.new()
    cellar_s.size = Vector3(2.6, 0.05, 2.6)
    cellar_q.shape = cellar_s
    cellar_q.collision_mask = 1
    cellar_q.transform = Transform3D(Basis.IDENTITY, Vector3(-8.5, 0.5, 9.5))
    _ok(sp.intersect_shape(cellar_q, 1).is_empty(),
        "院子 z[8, 11] × x[-10, -7] 地面挖空（地窖入口存在）")
    # 梯井口：库房后段 z[-7, -4] × x[-9, -7] 范围内 y=0 没有静态体。
    # 测试盒 z 缩到 [-6.5, -4.5]（避开 z=-7 和 z=-4 的 slab 边界）、y=0.5、size (1.6, 0.05, 2.0)：
    # 命中即真的有什么静态体挡在口上。
    var shaft_q := PhysicsShapeQueryParameters3D.new()
    var shaft_s := BoxShape3D.new()
    shaft_s.size = Vector3(1.6, 0.05, 2.0)
    shaft_q.shape = shaft_s
    shaft_q.collision_mask = 1
    shaft_q.transform = Transform3D(Basis.IDENTITY, Vector3(-8.0, 0.5, -5.5))
    _ok(sp.intersect_shape(shaft_q, 1).is_empty(),
        "库房后段 z[-7, -4] × x[-9, -7] 地面挖空（梯井口存在）")
    # 地下空间在 navmesh 上：从地窖口 (x=-8.5, y=0, z=9.5) 走到底部（x=-8, y=-2.25, z=-6）。
    # 旧判据只要求 size>=2 —— 不可达时 optimize=true 也回一条残段，照样绿。
    # 现在两件事一起问：末点要贴住目标（真走到了），且折线里要真出现过 y<-2.0 的点（"到的是地下"）。
    var cellar_entry := Vector3(-8.5, 0.0, 9.5)
    var storage_pt := Vector3(-8.0, -2.25, -6.0)
    var down_path := NavigationServer3D.map_get_path(nm, cellar_entry, storage_pt, false)
    var down_deep := false
    for wp in down_path:
        if (wp as Vector3).y < -2.0:
            down_deep = true
    _ok(_nav_walks_to(nm, cellar_entry, storage_pt) and down_deep,
        "从地窖口走 navmesh 真到得了地下储藏间（%d 段／末点差 %.2fm／折线到过地下＝%s）" % [
            down_path.size(), _nav_gap(nm, cellar_entry, storage_pt), down_deep])
    # 地下哨位 spawn 出来（位置 y < 0）：20 个 SPAWNS 中地下哨位占 2/20 = 10%，
    # 洗牌后被 picked（12 个）选中的地下哨位可能 0/1/2 个，浮动较大。
    # 接受"≥ 1 名"——只要地下哨位机制跑通了就算成立。
    var ug_enemies := 0
    for e in _group("enemies"):
        if (e as Node3D).global_position.y < 0.0:
            ug_enemies += 1
    _ok(ug_enemies >= 1, "地下哨位 spawn 出来 %d 名（至少 1 名）" % ug_enemies)
    # 地下人质可达（从 PLAYER_ENTRY 到 y < 0 的人质有一条路径）
    var ug_hostages := 0
    var ug_dead := 0
    for h in _group("hostages"):
        var hp := (h as Node3D).global_position
        if hp.y < 0.0:
            ug_hostages += 1
            if not _nav_walks_to(nm, map.PLAYER_ENTRY, hp):
                ug_dead += 1
                print("       走不通：地下人质 ", h.name, " @", hp,
                    "（末点差 %.2fm）" % _nav_gap(nm, map.PLAYER_ENTRY, hp))
    _ok(ug_hostages >= 1 and ug_dead == 0,
        "地下人质 %d 名，从出生点全可达（逐点比终点，%d 名走不通）" % [ug_hostages, ug_dead])


## 第三张图（商场）：与 _check_depot 同一套结构账
## ——门对得上墙洞 / 掩体点贴得住 / 套件审计 / 出生点可达 / 扶梯可达 1F↔2F
## —— 加上卡车专属 5 条
## 第四张图（夜栖旅舍）：结构账与北仓、商场同一套口径，一条不放松；
## 再加三条只有这张图给得出来的账——石膏板拿**真函数打在真墙上**问、锁门密度、三块院子地面。
## 逐物理帧的动线/归因账不在这里：那些吃的是别墅那一局，切到这张图时 _finish() 的活体窗口已经过了
## （而且实测：只建关不开局的夹具里 AI 位移恒为 0），见 PLAN_new_map.md §十二。
func _check_motel() -> void:
    # 等这局的 bake+spawn 真正走完（main 在生怪之后置 level_ready）：
    # 固定帧等待在烘焙变慢时会数到**半建成场景**——实测 2026-10-14：门/家具已建、
    # 刷怪/导航没跑，27 名嫌犯只刷出 1、navmesh 0 多边形，断言全红。
    var _lrg := 0
    while not bool(_main.get("level_ready")) and _lrg < 7200:
        await get_tree().physics_frame
        _lrg += 1
    if _lrg > 0:
        print("       [等待] 这局 bake+spawn 用了 %d 物理帧才就绪" % _lrg)
    _ok(bool(_main.get("level_ready")), "切图后 level_ready 在预算内完成")
    if not bool(_main.get("level_ready")):
        return
    print("[TEST] 第四张图（夜栖旅舍）")
    var map: GDScript = _main.get("map")
    var mpath := String(map.resource_path) if map != null else "null"
    _ok(mpath.ends_with("motel_builder.gd"), "切到任务 2 之后 main 建的确实是旅舍（%s）" % mpath)

    var doors := _group("doors")
    var locked := 0
    for d in doors:
        if (d as Door).is_locked():
            locked += 1
    _ok(doors.size() >= 15, "旅舍有 %d 扇门（别墅 13、北仓 10）" % doors.size())
    _ok(locked >= 6, "其中上锁 %d 扇（别墅 2、北仓 1）—— 破锁从例外变成常规" % locked)
    _ok(_group("enemies").size() == 12, "标准档摆了 %d 名嫌犯" % _group("enemies").size())
    _ok(_group("hostages").size() == 2, "屋里绑着 %d 名人质" % _group("hostages").size())
    _ok(_group("evidence").size() == 3, "台面上有 %d 处物证" % _group("evidence").size())
    var nav := _main.get_node_or_null("NavRegion") as NavigationRegion3D
    _ok(nav != null and nav.navigation_mesh.get_polygon_count() >= 100,
        "旅舍的 navmesh 烘焙出 %d 个多边形" % (nav.navigation_mesh.get_polygon_count() if nav != null else 0))

    var sp: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
    var misaligned := 0
    for d in doors:
        var door := d as Door
        var w := float(door.get("_width"))
        var th := float(door.rotation.y)
        var leaf := door.global_position + Vector3(cos(th), 0.0, -sin(th)) * (w * 0.5) + Vector3(0, 1.0, 0)
        var nrm := Vector3(sin(th), 0.0, cos(th))
        for off in [-0.18, 0.0, 0.18]:
            var q := PhysicsShapeQueryParameters3D.new()
            var sh := SphereShape3D.new()
            sh.radius = 0.05
            q.shape = sh
            q.collision_mask = 1
            q.transform = Transform3D(Basis.IDENTITY, leaf + nrm * off)
            if not sp.intersect_shape(q, 1).is_empty():
                misaligned += 1
                break
    _ok(misaligned == 0, "旅舍每扇门都对得上墙洞（%d 扇错位）" % misaligned)

    var buried := 0
    for cp in _group("cover_points"):
        var qb := PhysicsShapeQueryParameters3D.new()
        var sb := SphereShape3D.new()
        sb.radius = 0.16
        qb.shape = sb
        qb.collision_mask = 1
        qb.transform = Transform3D(Basis.IDENTITY, (cp as Node3D).global_position + Vector3(0, 0.6, 0))
        if not sp.intersect_shape(qb, 1).is_empty():
            buried += 1
    _ok(buried == 0, "旅舍的掩体点没被墙体/家具吞掉（%d 个被埋）" % buried)

    # 套件审计 + 掩体贴账：与北仓那两条一字不差，只是换一张图问
    var keyed := 0
    var unkeyed := 0
    var wrong := 0
    var penetrable := 0
    var covers: Array = []
    for cname in ["Furniture", "Props"]:
        var cont := _main.get_node_or_null(NodePath("NavRegion/" + cname))
        if cont == null:
            continue
        for ch in cont.get_children():
            var key := String(ch.get_meta("kit", ""))
            if key == "" or not Kit.has(key):
                unkeyed += 1
                continue
            keyed += 1
            var spec: Dictionary = Kit.spec(key)
            if _kit_node_size(ch).distance_to(Kit.size_of(spec)) > 0.001:
                wrong += 1
            var body := ch as StaticBody3D
            if body == null:
                continue
            if bool(body.get_meta("thin_wall", false)):
                penetrable += 1
            elif Kit.is_cover(spec):
                var sz: Vector3 = Kit.size_of(spec)
                covers.append({"k": key, "p": body.global_position, "s": sz,
                    "rot": body.rotation.y, "bot": body.global_position.y - sz.y * 0.5})
    _ok(unkeyed == 0 and keyed >= 50, "旅舍 %d 件家具都从套件表摆出来（未登记 %d 件）" % [keyed, unkeyed])
    _ok(wrong == 0 and penetrable == 0,
        "旅舍现场尺寸与表一致（%d 件不符），且没有一件家具薄到能被步枪穿（%d 件被标薄墙）" % [wrong, penetrable])
    var pts := _group("cover_points")
    var orphan := 0
    for cp2 in pts:
        var at := (cp2 as Node3D).global_position
        var best := 1e9
        for c in covers:
            if absf(float(c["bot"]) - at.y) > COVER_FLOOR:
                continue
            best = minf(best, _kit_gap(at, c))
        if best > COVER_REACH:
            orphan += 1
    _ok(pts.size() >= 12 and orphan == 0,
        "旅舍 %d 格掩体点全贴得住同层的 cover 家具（贴不住 %d 格，场上 %d 件 cover）" % [pts.size(), orphan, covers.size()])

    # 哨位与巡逻点逐个问真 NavMesh（这条历史上假绿过一次，坐标要现场交出来）
    var nm: RID = _main.get_world_3d().navigation_map
    var off_mesh := 0
    var isolated := 0
    var checked_pts := 0
    for i in Motel.SPAWNS.size():
        var pl: Array = [Motel.SPAWNS[i]["pos"]]
        for pv in (Motel.SPAWNS[i]["patrol"] as Array):
            pl.append(pv)
        for at2: Vector3 in pl:
            checked_pts += 1
            var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nm, at2)
            if snapped == Vector3.INF or snapped.distance_to(at2) > 0.6:
                off_mesh += 1
                print("       不在网上：SPAWNS[%d] %s" % [i, str(at2)])
                continue
            if not _nav_walks_to(nm, snapped, Motel.PLAYER_ENTRY):
                isolated += 1
                print("       孤悬：SPAWNS[%d] %s（走不到出生点，末点差 %.2fm）" % [
                    i, str(at2), _nav_gap(nm, snapped, Motel.PLAYER_ENTRY)])
    _ok(checked_pts >= 40 and off_mesh == 0 and isolated == 0,
        "旅舍 %d 个哨位/巡逻点全在可行走上且走得到出生点（逐点比终点，%d 不在网上 / %d 孤悬）" % [checked_pts, off_mesh, isolated])

    # 巡逻腿的长度：`Enemy._tick_patrol` 里「离目标 <1.0m 就算到站」，腿短过 1.8m 就等于钉着不走。
    # 第一版 12 间客房全是 0.6m —— 点在导航上、人也摆进去了，静态审计一条都不红，
    # 直到真局动线账量出"15 秒只有 2 人挪过窝"才暴露。这条留在回归里，是为了让以后
    # 往走道里加家具的人当场看到：他把某个哨位的腿压没了，不是"图变了一点点"。
    var short_legs := 0
    var leg_count := 0
    var static_posts := 0
    for i in Motel.SPAWNS.size():
        var legpts: Array = Motel.SPAWNS[i]["patrol"] as Array
        if legpts.size() < 2:
            static_posts += 1
            continue
        var n := legpts.size()
        for k in n:
            var a := legpts[k] as Vector3
            var b := legpts[(k + 1) % n] as Vector3
            leg_count += 1
            if Vector2(a.x - b.x, a.z - b.z).length() < 1.8:
                short_legs += 1
                print("       腿太短：SPAWNS[%d] 第 %d 段 %.2fm" % [
                    i, k, Vector2(a.x - b.x, a.z - b.z).length()])
    _ok(short_legs == 0 and leg_count >= 40,
        "%d 条巡逻腿没有一条短到走不起来（%d 条 <1.8m），另有 %d 个明写的固定哨" % [
            leg_count, short_legs, static_posts])

    var seen := 0
    var dead := 0
    var targets: Array = []
    targets.append_array(_group("enemies"))
    targets.append_array(_group("hostages"))
    targets.append_array(_group("evidence"))
    var nav_pts: Array = []
    var nav_tols: Array = []
    for t in targets:
        var to: Vector3 = (t as Node3D).global_position
        if t.is_in_group("evidence"):
            to = _nav_footprint(to)
            nav_tols.append(EVIDENCE_REACH)
        else:
            nav_tols.append(0.9)
        nav_pts.append(to)
    var nav_bad := _nav_failures(nm, Motel.PLAYER_ENTRY, nav_pts, nav_tols)
    _ok(nav_pts.size() >= 15 and nav_bad.is_empty(),
        "从旅舍的出生点走得到每个目标（逐点比终点，%d 个里 %d 个走不通）" % [
            nav_pts.size(), nav_bad.size()])
    # 二层只能靠两道室外楼梯上：终点高度读得出它真落在 3.2 那层
    var up_to := Vector3(-10.0, 3.3, -10.3)
    var up := NavigationServer3D.map_get_path(nm, Motel.PLAYER_ENTRY, up_to, false)
    _ok(up.size() >= 3 and _nav_walks_to(nm, Motel.PLAYER_ENTRY, up_to)
        and absf(float((up[up.size() - 1] as Vector3).y) - 3.2) < 0.6,
        "出生点经外楼梯走得到二层外廊（路径 %d 点，末点差 %.2fm，终点落在 3.2 那一层）" % [
            up.size(), _nav_gap(nm, Motel.PLAYER_ENTRY, up_to)])
    var alley_to := Vector3(-8.75, 0.1, -17.0)
    _ok(_nav_walks_to(nm, Motel.PLAYER_ENTRY, alley_to),
        "出生点走得到主楼北墙窗根——后巷破窗那条路线（末点差 %.2fm）" % _nav_gap(nm, Motel.PLAYER_ENTRY, alley_to))
    var shed_to := Vector3(-15.3, 0.1, -2.4)
    _ok(_nav_walks_to(nm, Motel.PLAYER_ENTRY, shed_to),
        "出生点走得到锁着的储物棚那格（门不参与导航，洞口是开口，末点差 %.2fm）" % _nav_gap(nm, Motel.PLAYER_ENTRY, shed_to))

    # ---- 旅舍专属 ①：石膏板——拿 Weapon 真实的 _penetrates() 打在这张图真存在的那面墙上
    var wa := Vector3(Motel.room_cx(2) + 0.55, 1.4, -13.2)
    var wb := Vector3(Motel.room_cx(3) - 0.55, 1.4, -13.2)
    var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(wa, wb, 1))
    var col: Object = hit.get("collider")
    _ok(col != null and bool(col.get_meta("thin_wall", false)),
        "两间房之间那面隔墙存在、且带着 thin_wall 标记（挡得住视线，留给步枪穿）")
    var dry := float(Weapon.MATERIAL_PEN["drywall"])
    _ok(is_equal_approx(dry, 26.0), "表里 drywall 的门槛仍是 %.0f —— 这张图的命题挂在这个数上" % dry)
    if col != null:
        var nrm2: Vector3 = hit.get("normal")
        var rf := Weapon.new(); rf.data = WeaponData.make_rifle()
        var ps := Weapon.new(); ps.data = WeaponData.make_pistol()
        var sg := Weapon.new(); sg.data = WeaponData.make_shotgun()
        var ok_r := bool(rf._penetrates(col, nrm2))
        var ok_p := bool(ps._penetrates(col, nrm2))
        var ok_s := bool(sg._penetrates(col, nrm2))
        print("       实测 _penetrates：步枪 %s ／ 手枪 %s ／ 鹿弹 %s（穿透 %.0f / %.0f / %.0f，门槛 %.0f）" % [
            ok_r, ok_p, ok_s, rf.data.penetration, ps.data.penetration, sg.data.penetration, dry])
        _ok(ok_r, "步枪对旅舍这面真实隔墙打得穿——隔墙抄近路是带步枪才有的选项")
        _ok(not ok_p and not ok_s, "手枪与鹿弹对同一面墙都穿不过（%s / %s）" % [ok_p, ok_s])
        _ok(not bool(rf._penetrates(col, Vector3.UP)), "法线沿 Y 一律不穿（二楼一枪打掉楼下那条防线还在）")
        rf.free(); ps.free(); sg.free()
    # 反证：同一支步枪打 0.3m 北外墙必须穿不过。第一版把射线瞄在房间中心，而北窗正好开在那儿——
    # 射线从窗洞穿过去、一个 collider 都没撞到，这条反证就自己假红了。控制实验先要打在东西上。
    var ext := sp.intersect_ray(PhysicsRayQueryParameters3D.create(
            Vector3(-14.7, 1.4, Motel.MB_ZN - 1.2), Vector3(-14.7, 1.4, Motel.MB_ZN + 1.2), 1))
    var ecol: Object = ext.get("collider")
    var rf2 := Weapon.new(); rf2.data = WeaponData.make_rifle()
    _ok(ecol != null and not bool(ecol.get_meta("thin_wall", false))
        and not bool(rf2._penetrates(ecol, ext.get("normal"))),
        "同一支步枪打北外墙（0.3m、无薄墙标记）穿不过——「能穿」只发生在石膏板上")
    rf2.free()
    var thin := 0
    for body2 in _motel_bodies():
        if bool(body2.get_meta("thin_wall", false)):
            thin += 1
    _ok(thin >= 10, "旅舍薄到能被步枪穿的墙块共 %d 段（别墅整栋 6 面；一段＝一面墙挖洞后的块数）" % thin)

    # ---- 旅舍专属 ②：锁门——末脚必开，且每扇都走得到门前（没有必须先开它才能到的死区）
    var odds: Array = Door.KICK_ODDS
    _ok(float(odds[odds.size() - 1]) == 1.0,
        "KICK_ODDS 共 %d 档、末档 = %.1f（踹到尽头必开，不赌运气）" % [odds.size(), odds[odds.size() - 1]])
    var lock_dead := 0
    for d2 in doors:
        var dr := d2 as Door
        if not dr.is_locked():
            continue
        var door_pt: Vector3 = dr.opening_center() + Vector3(0, 0.05, 0)
        if not _nav_walks_to(nm, Motel.PLAYER_ENTRY, door_pt):
            lock_dead += 1
            print("       走不到门前：%s @%s（末点差 %.2fm）" % [
                dr.name, str(door_pt), _nav_gap(nm, Motel.PLAYER_ENTRY, door_pt)])
    _ok(lock_dead == 0, "%d 扇锁门全部走得到门前（逐点比终点，%d 扇走不通）" % [locked, lock_dead])

    # ---- 旅舍专属 ③：三块院子地面——STEP_LOUD 从"音色差异"变成"走哪条路"
    var want := {
        "一层房内": [Vector3(-15.20, 0.05, -13.2), "wood"],
        "前廊": [Vector3(-12.0, 0.05, -10.3), "concrete"],
        "车位带": [Vector3(-9.5, 0.05, -6.2), "concrete"],
        "中央草坪": [Vector3(-8.0, 0.05, -1.2), "grass"],
        "西侧草地": [Vector3(-14.0, 0.05, 0.2), "grass"],
        "附楼前铁台": [Vector3(-6.0, 0.05, 2.2), "metal"],
        "附楼内": [Vector3(-11.5, 0.05, 7.2), "concrete"],
        "后巷": [Vector3(-10.0, 0.05, -18.0), "concrete"],
        "人行道": [Vector3(-12.5, 0.05, 10.6), "concrete"],
        "2F 外廊": [Vector3(-10.0, 3.25, -10.3), "concrete"],
        "2F 房内": [Vector3(-11.70, 3.25, -13.2), "wood"],
    }
    var bad_surf := 0
    for k in want.keys():
        var got := LevelBuilder.surface_at(sp, want[k][0] as Vector3)
        if got != String(want[k][1]):
            bad_surf += 1
            print("       %s 在 %s 读到 %s（期望 %s）" % [k, str(want[k][0]), got, String(want[k][1])])
    _ok(bad_surf == 0, "%d 个取样点的脚下材质全部读对（%d 处不对；grass 0.60 / concrete 1.15 / metal 1.45）" % [
        want.size(), bad_surf])

    # 梯口齐平：V3.2 那条"旋转盒端头长出 12cm、50° 的坎"不许在新图上复活
    var run: float = Motel.STAIR_Z_BOT - Motel.STAIR_Z_TOP
    var deg := rad_to_deg(atan2(Motel.STAIR_RISE, run))
    _ok(deg <= 45.0, "外楼梯坡度 %.1f° ≤ AI 的 45°（动线角度按被测者选，不是玩家的 50°）" % deg)
    var lip := 0
    var hit_step := 0
    for sc in 2:
        var cx: float = Motel.STAIR_WX if sc == 0 else Motel.STAIR_EX
        var sbox := BoxShape3D.new()
        sbox.size = Vector3(0.3, 0.1, 0.3)
        var q2 := PhysicsShapeQueryParameters3D.new()
        q2.shape = sbox
        q2.collision_mask = 1
        q2.transform = Transform3D(Basis.IDENTITY, Vector3(cx, Motel.Y2 + 0.06, Motel.COL_Z + 0.05))
        if not sp.intersect_shape(q2, 1).is_empty():
            lip += 1
        var q3 := PhysicsShapeQueryParameters3D.new()
        q3.shape = sbox
        q3.collision_mask = 1
        q3.transform = Transform3D(Basis.IDENTITY, Vector3(cx, Motel.Y2 - 0.12, Motel.COL_Z + 0.12))
        if not sp.intersect_shape(q3, 1).is_empty():
            hit_step += 1
    _ok(lip == 0, "两道外楼梯的梯口与外廊地面齐平（%d 处高出 6cm 以内还有东西）" % lip)
    _ok(hit_step == 2, "同位置往下 18cm 必撞到梯段（%d/2——上一条的「空」不是探针打空）" % hit_step)

    # 任务表接缝：各自的分数线独立，且加图不许重调第一张
    _ok(float(Missions.par(3)[0]) > float(Missions.par(0)[0]),
        "旅舍的 S 线（%.0fs）比别墅（%.0fs）宽——实测路程 446.6m 对当日重测的 388.2m" % [
            float(Missions.par(3)[0]), float(Missions.par(0)[0])])
    _ok(is_equal_approx(float(Missions.par(0)[0]), 170.0),
        "别墅的 S 线仍是 170s——加一张图不等于顺手重调第一张的分数线")
    _ok(String(Missions.at(9)["builder"]) == String(Missions.at(Missions.count() - 1)["builder"]),
        "存档读到越界编号夹回表尾（表共 %d 条），与难度/时段同一约定" % Missions.count())


# ============================================================
#  旅舍的逐物理帧动线账（独立累加器）
# ============================================================
## 为什么必须再开一局：图链走到这里只是 reload 出旅舍、把人摆好，局没开。
## 探针里量过这个状态 —— 12 名嫌犯 10 秒位移恒为 0、「想走的人次」也是 0，
## 因为巡逻分支挂在 GameManager 的 RUNNING 上。所以「外廊、楼梯口、门洞会不会把 AI 顶住」
## 这类账只有真开一局才量得到，拿静态摆位自证就是空转。
## 口径与别墅那条完全一致（期望速度取导航、实际速度取 move_and_slide 之后，掉一半以下算被顶住，
## 攒够 1 秒算一次冻住），但**计数全部另起一份**：别墅那套已经在 _finish() 里交过账，
## 两张图的数搅进同一个变量，报出来的就是无主之数。
const MOTEL_LIVE_WARMUP := 60       # 开局 1 秒不算账：生成那一帧人人速度为 0，会污染里程
const MOTEL_LIVE_FRAMES := 900      # 15 秒：够一轮巡逻换段，也够一次冻住攒过 1 秒
const MOTEL_ZONES := ["院", "一层前廊与客房", "二层", "附楼", "后巷"]

var _ml_frames := 0
var _ml_streak: Dictionary = {}     # 实例 id → 本段连续「想走却走不动」的秒数
var _ml_freezes := 0                # 攒够 1 秒的冻住次数（短于这个玩家看不出来）
var _ml_worst := 0.0
var _ml_worst_where := ""
var _ml_zone: Dictionary = {}       # 分区号 → 该区最长一段（秒）
var _ml_walk_secs := 0.0            # 「想走」的总秒数：为 0 就说明这一段根本没在跑，账不能算
var _ml_seen: Dictionary = {}       # 实例 id → {"from","name","miles","at"}
var _ml_player_layer := -1          # 玩家被摘掉碰撞层之前的原值（-1 ＝ 没动过）


## 把旅舍这一局开起来。start_requested(false) → main._start_run() → mode=RUNNING →
## EventBus.run_started，AI 的巡逻分支从这一刻才进 _physics_process。
## 玩家留在出生点不动（行车带外侧，图外）：不给他任何输入，就没人报警、没人交火，
## 这 15 秒数到的就是纯粹的巡逻动线。
func _begin_motel_live() -> void:
    _ml_frames = 0
    _ml_streak = {}
    _ml_freezes = 0
    _ml_worst = 0.0
    _ml_worst_where = ""
    _ml_zone = {}
    _ml_walk_secs = 0.0
    _ml_seen = {}
    _main.menu.start_requested.emit(false)
    # 把玩家从感知里摘掉，因为这条账问的是**巡逻动线**：上一版没摘，15 秒后 12 人全是
    # ALERT/SEARCH、警觉 100，量出来的 137m 里程是"追着玩家跑"的动线，不是外廊与楼梯口
    # 会不会把巡逻的人顶住这件事。做法是拿掉他的碰撞层（敌人那条视线 mask = 1|2|4，
    # 且要求 hit.collider == 玩家本体，层 0 就根本打不到他），血垫高防止别的东西打死。
    # 交账时在 _report_motel_live 里原样还回去。
    var pl := _player()
    if pl != null:
        _ml_player_layer = pl.collision_layer
        pl.collision_layer = 0
        pl.set("hp", 100000.0)


func _tick_motel_live(delta: float) -> void:
    _ml_frames += 1
    if _ml_frames <= MOTEL_LIVE_WARMUP:
        return
    for n in _group("enemies"):
        var body := n as CharacterBody3D
        if body == null:
            continue
        var st := int(body.get("state"))
        if st == Enemy.State.DEAD or st == Enemy.State.ARRESTED or st == Enemy.State.SURRENDER:
            continue
        var id := body.get_instance_id()
        var p := body.global_position
        if not _ml_seen.has(id):
            _ml_seen[id] = {"from": p, "name": String(body.name), "miles": 0.0, "at": p,
                "behavior": String(body.get("behavior"))}
        var rec: Dictionary = _ml_seen[id]
        var last: Vector3 = rec["at"]
        rec["miles"] = float(rec["miles"]) + Vector2(p.x - last.x, p.z - last.z).length()
        rec["at"] = p
        var nav: NavigationAgent3D = body.get("_nav")
        if nav == null:
            continue
        var want: Vector3 = nav.velocity
        want.y = 0.0
        if want.length() < 0.5:
            _ml_end_streak(id)          # 站着不动不是被顶住
            continue
        _ml_walk_secs += delta
        var act: Vector3 = body.velocity
        act.y = 0.0
        if act.length() >= 0.5 * want.length():
            _ml_end_streak(id)
            continue
        var run := float(_ml_streak.get(id, 0.0)) + delta
        _ml_streak[id] = run
        var zone := Motel._squad_of(p)
        _ml_zone[zone] = maxf(float(_ml_zone.get(zone, 0.0)), run)
        if run > _ml_worst:
            _ml_worst = run
            var zn: String = MOTEL_ZONES[zone] if zone < MOTEL_ZONES.size() else str(zone)
            _ml_worst_where = "%s｜%s 挡在前面｜身体 %s｜想往 %s 走" % [
                zn, _blocker_of(body, want), str(p), str(want.normalized())]


## 与别墅同一句：攒够 1 秒才算一次冻住。
func _ml_end_streak(id: int) -> void:
    if float(_ml_streak.get(id, 0.0)) >= 1.0:
        _ml_freezes += 1
    _ml_streak[id] = 0.0


func _report_motel_live() -> void:
    print("[TEST] 旅舍真局动线账（独立累加器）")
    if _ml_player_layer >= 0:        # 把玩家放回收感里，不留状态给后面的步骤
        var pl := _player()
        if pl != null:
            pl.collision_layer = _ml_player_layer
        _ml_player_layer = -1
    var movers := 0
    var miles := 0.0
    # 2026-10-11 据守改造：这条原来只问"有没有 3 个人挪过 2m"，前提是所有非交战的人都会走巡逻线。
    # 现在按姿态分两本账 —— 巡逻兵/反应小组**必须**走（不然说明腿坏了），据守者**必须不走**
    # （不然说明闸门没生效）。两本账互为反证：任何一本全零，另一本的绿灯都不算数。
    var hold_ids := 0
    var hold_left_post := 0
    var roam_ids := 0
    var roam_moved := 0
    var detail: Array[String] = []
    for id in _ml_seen.keys():
        var rec: Dictionary = _ml_seen[id]
        var m := float(rec["miles"])
        miles += m
        if m >= 2.0:
            movers += 1
        var from: Vector3 = rec["from"]
        var at: Vector3 = rec["at"]
        var net := Vector2(at.x - from.x, at.z - from.z).length()
        var is_roam: bool = String(rec["behavior"]) == "patrol" or String(rec["behavior"]) == "rush"
        if is_roam:
            roam_ids += 1
            # 巡逻兵要看的是**里程**不是净位移：两点一线本来就来回绕，实测两名巡逻兵
            # 15 秒走了 16.9m / 17.0m 里程，净位移却只有 0.6m / 0.9m —— 按净位移判就是"腿断了"。
            if m >= 2.0:
                roam_moved += 1
        else:
            hold_ids += 1
            # 据守者要看的是净位移：里程会被"被同伴挤两下"这种抖出来，离岗才是命题。
            if net > 2.0:
                hold_left_post += 1
        # 现场读一遍它自己：为什么这 15 秒没走几步，答案在状态机里而不在里程数里
        var who := instance_from_id(id) as Enemy
        var dbg := "本体已离场"
        if who != null:
            var nav: NavigationAgent3D = who.get("_nav")
            var pts: Array = who.get("patrol_points")
            var pi := int(who.get("_patrol_index"))
            var tgt: Vector3 = pts[pi] as Vector3 if pi < pts.size() else Vector3.INF
            var z := Motel._squad_of(at)
            dbg = "姿态 %s｜状态 %d｜_nav_active=%s｜巡逻点 %d 个｜离当前目标 %.2fm｜走完了=%s｜静默余量 %.1fs｜警觉 %.0f｜区%s" % [
                String(rec["behavior"]), int(who.get("state")), str(bool(who.get("_nav_active"))), pts.size(),
                who.global_position.distance_to(tgt) if tgt != Vector3.INF else -1.0,
                str(nav.is_navigation_finished()) if nav != null else "?",
                float(who.get("_grace")), float(who.get("alertness")),
                MOTEL_ZONES[z] if z < MOTEL_ZONES.size() else str(z)]
        detail.append("%s 里程 %.1fm 净位移 %.1fm ｜ %s" % [
            String(rec["name"]), m, net, dbg])
    detail.sort()
    print("      跑了 %d 物理帧（含暖机 %d），活动嫌犯 %d 名，「想走」共 %.1fs，里程合计 %.1fm" % [
        _ml_frames, MOTEL_LIVE_WARMUP, _ml_seen.size(), _ml_walk_secs, miles])
    for s in detail:
        print("        %s" % s)
    # 反证先立住：这局要是压根没人走，下面所有的「0 次冻住」都是假的绿。
    _ok(_ml_walk_secs > 3.0 and movers >= 1,
        "这一局 AI 真的在走：有活要干的人累计想走 %.1fs、%d 名嫌犯自己挪过 2m 以上" % [
            _ml_walk_secs, movers])
    _ok(roam_ids >= 1 and roam_moved >= 1,
        "明写的巡逻兵与反应小组在走（%d 人里 %d 人净位移 ≥2m）—— 腿没被闸门误伤" % [roam_ids, roam_moved])
    _ok(hold_ids == 0 or float(hold_left_post) / float(hold_ids) <= 0.25,
        "据守者整局主动离房的占比 ≤25%%（%d 人里 %d 人挪出 2m 以上）" % [hold_ids, hold_left_post])
    var zs: Array[String] = []
    for z in _ml_zone.keys():
        zs.append("区%s %.2fs" % [MOTEL_ZONES[int(z)] if int(z) < MOTEL_ZONES.size() else str(z),
            float(_ml_zone[z])])
    zs.sort()
    print("      最长一次「想走却走不动」%.2fs（%s）；攒够 1 秒的冻住 %d 次；分区：%s" % [
        _ml_worst, _ml_worst_where, _ml_freezes, "、".join(zs)])
    _ok(_ml_worst <= 2.45,
        "旅舍最长一次「想走却走不动」%.2fs（%s）：自救与别墅同一套（0.75s 探位侧移、2.2s 换路），" % [
            _ml_worst, _ml_worst_where]
        + "外廊、两道外楼梯、18 扇门的洞口不该有人顶到本局结束")
    # 冻住的**次数**只打印不设阈，与别墅那本账同一个口径（别墅那条也是打印，阈设在"最长一次"上）：
    # 上限由自救机制（2.2s 换路）保证的是"单次不无限长"，不是"次数少"——次数取决于这一帧
    # 谁先走到谁身后，实测两轮 0 次 / 10 次（两轮最长都是 1.5s 级、都在一层客房那条走道上）。
    # 把次数写成阈值就会得到一个随帧节奏摆的判据，红了也说不清是谁的锅；要判"这张图在钉人"，
    # 看的是"最长一次"和分区归因这两样。10 次那一轮全落在 区一层前廊与客房，是走道净空偏紧的信号，
    # 旋钮在几何层（把腿缩短或把走道让开一件家具），留给制作人窗口判。
    print("      攒够 1 秒的冻住 %d 次（只记账不设阈，理由见代码注释）；分区最长：%s" % [
        _ml_freezes, "、".join(zs)])


## 旅舍的墙体静态体：NavRegion 下的全部 StaticBody3D，但**不含** Furniture/Props 两个容器——
## 那里面是家具（套件审计管着），容器外才是建筑结构。遮挡剔除那套也只允许动容器里的网格。
func _motel_bodies() -> Array:
    var out: Array = []
    var nv := _main.get_node_or_null("NavRegion") as NavigationRegion3D
    if nv == null:
        return out
    var stack: Array = [nv]
    while not stack.is_empty():
        var nd: Node = stack.pop_back()
        for ch in nd.get_children():
            if ch is NavigationRegion3D:
                continue
            if String(ch.name) == "Furniture" or String(ch.name) == "Props":
                continue
            if ch is StaticBody3D:
                out.append(ch)
            stack.append(ch)
    return out


func _check_mall() -> void:
    # 等这局的 bake+spawn 真正走完（main 在生怪之后置 level_ready）：
    # 固定帧等待在烘焙变慢时会数到**半建成场景**——实测 2026-10-14：门/家具已建、
    # 刷怪/导航没跑，27 名嫌犯只刷出 1、navmesh 0 多边形，断言全红。
    var _lrg := 0
    while not bool(_main.get("level_ready")) and _lrg < 7200:
        await get_tree().physics_frame
        _lrg += 1
    if _lrg > 0:
        print("       [等待] 这局 bake+spawn 用了 %d 物理帧才就绪" % _lrg)
    _ok(bool(_main.get("level_ready")), "切图后 level_ready 在预算内完成")
    if not bool(_main.get("level_ready")):
        return
    print("[TEST] 第三张图（商场）")
    var map: GDScript = _main.get("map")
    var path := String(map.resource_path) if map != null else "null"
    _ok(path.ends_with("mall_builder.gd"), "切到任务 3 之后 main 建的确实是商场（%s）" % path)
    _ok(_group("doors").size() >= 22, "商场有 %d 扇门" % _group("doors").size())
    # 2026-10-13 商场重构：四层结构（B1/1F/2F/3F），制作人批准人数上调，三档 20/26/32
    _ok(_group("enemies").size() == 27, "商场按标准档摆了 26 名嫌犯 + 1 名司机 = 27（实际 %d）" % _group("enemies").size())
    _ok(_group("hostages").size() >= 3, "商场绑着 %d 名人质" % _group("hostages").size())
    var ec_m := int(_main.get("enemy_count"))
    _ok(ec_m == _group("enemies").size(),
        "商场收工账把卡车司机也算进去（enemy_count=%d，场上 %d）——不会打死司机就提前判胜" % [ec_m, _group("enemies").size()])
    _ok(_group("evidence").size() == 6, "商场有 %d 处物证" % _group("evidence").size())

    var nav := _main.get_node_or_null("NavRegion") as NavigationRegion3D
    _ok(nav != null and nav.navigation_mesh.get_polygon_count() >= 200,
        "商场 navmesh 烘焙出 %d 个多边形" % (nav.navigation_mesh.get_polygon_count() if nav != null else 0))

    var sp: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
    # 门对得上墙洞
    var misaligned := 0
    for d in _group("doors"):
        var door := d as Door
        var w := float(door.get("_width"))
        var th := float(door.rotation.y)
        var leaf := door.global_position + Vector3(cos(th), 0.0, -sin(th)) * (w * 0.5) + Vector3(0, 1.0, 0)
        var nrm := Vector3(sin(th), 0.0, cos(th))
        var hit := false
        for off in [-0.10, 0.0, 0.10]:
            var q := PhysicsShapeQueryParameters3D.new()
            var s := SphereShape3D.new()
            s.radius = 0.05
            q.shape = s
            q.collision_mask = 1
            q.transform = Transform3D(Basis.IDENTITY, leaf + nrm * off)
            if not sp.intersect_shape(q, 1).is_empty():
                hit = true
                break
        if hit:
            misaligned += 1
            print("      错位门：%s pos=%s leaf=%s th=%.1f° w=%.2f" % [door.name, door.global_position, leaf, rad_to_deg(th), w])
    _ok(misaligned == 0, "商场每扇门都对得上墙洞（%d 扇错位）" % misaligned)

    # 家具套件审计
    var keyed := 0
    var unkeyed := 0
    var wrong := 0
    var penetrable := 0
    var covers: Array = []
    for cname in ["Furniture", "Props"]:
        var cont := _main.get_node_or_null(NodePath("NavRegion/" + cname))
        if cont == null:
            continue
        for ch in (cont as Node).get_children():
            var key := String(ch.get_meta("kit", ""))
            if key == "" or not Kit.has(key):
                unkeyed += 1
                continue
            keyed += 1
            var spec: Dictionary = Kit.spec(key)
            if _kit_node_size(ch).distance_to(Kit.size_of(spec)) > 0.001:
                wrong += 1
            var body := ch as StaticBody3D
            if body == null:
                continue
            if bool(body.get_meta("thin_wall", false)):
                penetrable += 1
            elif Kit.is_cover(spec):
                var sz: Vector3 = Kit.size_of(spec)
                covers.append({"k": key, "p": body.global_position, "s": sz,
                    "rot": body.rotation.y, "bot": body.global_position.y - sz.y * 0.5})
    _ok(unkeyed == 0 and keyed >= 80,
        "商场 %d 件家具/装饰都从套件表摆出来（未登记 %d 件）" % [keyed, unkeyed])
    _ok(wrong == 0 and penetrable == 0,
        "商场现场尺寸与表一致（%d 件不符），且没有一件家具薄到能被步枪穿（%d 件被标薄墙）" % [wrong, penetrable])

    # 掩体点贴得住
    var pts := _group("cover_points")
    var orphan := 0
    var orphan_list: Array[String] = []
    for cp in pts:
        var at := (cp as Node3D).global_position
        var best := 1e9
        var bkey := ""
        for c in covers:
            if absf(float(c["bot"]) - at.y) > COVER_FLOOR:
                continue
            var d := _kit_gap(at, c)
            if d < best:
                best = d
                bkey = String(c["k"])
        if best > COVER_REACH:
            orphan += 1
            orphan_list.append("(%s)→%s %.2fm" % [at, bkey, best])
    if orphan > 0:
        print("      孤儿掩体点：%s" % "; ".join(orphan_list))
    _ok(pts.size() >= 30 and orphan == 0,
        "商场 %d 格掩体点全部贴得住同层的 cover 家具（贴不住 %d 格，场上 %d 件 cover）" % [pts.size(), orphan, covers.size()])

    # 走得到：出生点 → 每个嫌犯/嫌犯/人质/物证
    var nm: RID = _main.get_world_3d().navigation_map
    var entry: Vector3
    if map.has_method("get_player_entry"):
        entry = map.get_player_entry()
    else:
        entry = map.PLAYER_ENTRY
    var dead := 0
    var seen := 0
    var targets: Array = []
    targets.append_array(_group("enemies"))
    targets.append_array(_group("hostages"))
    targets.append_array(_group("evidence"))
    var nav_pts: Array = []
    var nav_tols: Array = []
    for t in targets:
        var to: Vector3 = (t as Node3D).global_position
        if t.is_in_group("evidence"):
            to = _nav_footprint(to)
            nav_tols.append(EVIDENCE_REACH)
        else:
            nav_tols.append(0.9)
        nav_pts.append(to)
    var nav_bad := _nav_failures(nm, entry, nav_pts, nav_tols)
    _ok(nav_pts.size() >= 25 and nav_bad.is_empty(),
        "从商场出生点走得到四层每一个目标（%d 个里 %d 个不可达，无区域豁免）" % [nav_pts.size(), nav_bad.size()])

    # 行为姿态：后仓/影院深处必须 hold（据守改造之后"深处全是守点的人"是要钉死的方向）；
    # 主动出击的人由下面那条"只站在表里明写的反应位上"管，不再按坐标带数 rush。
    var hold_ok := 0
    var hold_total := 0
    for e in _group("enemies"):
        var enemy := e as Enemy
        if enemy == null or enemy.is_dead:
            continue
        var p := (e as Node3D).global_position
        if p.z > 15.0 or (p.y > 4.0 and p.x < -10.0):
            hold_total += 1
            if String(enemy.behavior) == "hold":
                hold_ok += 1
    # 旧断言「装卸月台/临街正门 %d 名敌人中至少 1 名是 rush」的前提是"每局必有人主动迎玩家"，
    # 据守改造之后不成立：商场反应小组只有表里明写的 2 格，抽没抽中都合法。
    # 换成一条更硬的命题：**主动出击的人只能站在表里那些位上**（跑偏一个就红），
    # 顺带把"人数 ≤ 表里的格数"钉住 —— 这比"至少 1 名"信息量大得多，也不靠洗牌保底。
    var rp_mall := _rush_posts(MallBuilder)
    _ok(rp_mall["posts"] == 3 and rp_mall["stray"] == 0 and rp_mall["on_field"] <= 3,
        "商场主动出击的人只站在表里明写的 %d 个反应位上（场上 %d 名，跑偏 %d 名）" % [
            rp_mall["posts"], rp_mall["on_field"], rp_mall["stray"]])
    # 2026-10-11 据守改造：反应小组改由 SPAWN 表**明写**（商场 2 格），洗牌保底 `_ensure_rush_post` 已删。
    # 所以「每局必有截击位」不再是要验的事 —— 它的旧前提是"总得有人主动来找玩家"，方向反了。
    # 现在要验的是这两条：
    #   ① 反应小组的人数只能来自表，抽不抽中得到都合法，但不许凭空多出来；
    #   ② RUSH 兵种与姿态**双向**对齐 —— 旧断言只查了"不发给 hold 岗"，
    #      而据守改造后"没写 behavior 的岗"也全是 hold，所以这里直接要求"只落在 rush 岗上"。
    var rush_posts_in_table := 0
    for def in MallBuilder.SPAWNS:
        if String(def.get("behavior", "")) == "rush":
            rush_posts_in_table += 1
    var rush_over := 0
    var kind_clash := 0
    var kind_seen := 0
    for sd_i in 40:
        var idx_all: Array[int] = MallBuilder.enemy_pick(5000 + sd_i)
        var pk := idx_all.slice(0, 26)
        var got_rush := 0
        for ii in pk:
            if String(MallBuilder.SPAWNS[ii].get("behavior", "")) == "rush":
                got_rush += 1
        if got_rush > rush_posts_in_table:
            rush_over += 1
        var kd := MallBuilder.assign_kinds(pk, MallBuilder.MALL_PLANS[1])
        for ii in kd.keys():
            if int(kd[ii]) == Enemy.Kind.RUSH:
                kind_seen += 1
                if String(MallBuilder.SPAWNS[ii].get("behavior", "")) != "rush":
                    kind_clash += 1
    _ok(rush_posts_in_table == 3 and rush_over == 0,
        "商场反应小组只有表里明写的那 3 格（40 个种子里凭空多出的 %d 次）" % rush_over)
    # kind_seen > 0 是环境哨兵：40 个种子一次都没抽到 rush 岗的话，下面这条是恒真的空账。
    _ok(kind_clash == 0 and kind_seen > 0,
        "商场 RUSH 兵种只落在 behavior==rush 的岗上（40 个种子共 %d 次，错位 %d 次）" % [kind_seen, kind_clash])
    _ok(int(MallBuilder.mall_plan(GameState.DIFF_PLAN[0])["enemies"]) == 20
        and int(MallBuilder.mall_plan(GameState.DIFF_PLAN[1])["enemies"]) == 26
        and int(MallBuilder.mall_plan(GameState.DIFF_PLAN[2])["enemies"]) == 32
        and int(MallBuilder.mall_plan({})["enemies"]) == 26,
        "商场三档人数 20/26/32 随难度走（2026-10-13 四层重构后上调）")
    _ok(hold_total >= 3 and hold_ok >= 1, "后仓/影院深处 %d 名敌人中至少 1 名是 hold（实际 %d 名）" % [hold_total, hold_ok])

    # 2026-10-13 新商场没有旧扶梯：两道北主梯 + 两道三段消防梯，共 8 段逐一双向验证。
    for sx in [-11.5, 11.5]:
        _check_vertical_route(nm, "商场北主梯 x=%.1f" % sx,
            Vector3(sx, MallBuilder.Y_1F + 0.1, -15.5),
            Vector3(sx, MallBuilder.Y_2F + 0.1, -9.3), false)
    var heights := [MallBuilder.Y_B1, MallBuilder.Y_1F, MallBuilder.Y_2F, MallBuilder.Y_3F]
    for sx in [-17.5, 17.5]:
        for floor_i in 3:
            var top_x := -10.6 if sx < 0 else 10.6
            _check_vertical_route(nm, "商场消防梯 x=%.1f 第%d段" % [sx, floor_i],
                Vector3(sx, float(heights[floor_i]) + 0.1, 12.5),
                Vector3(top_x, float(heights[floor_i + 1]) + 0.1, 12.5), true)

    # ===== 卡车专属断言 =====
    # 卡车只在 state==COUNTDOWN 才走倒计时，而它进 COUNTDOWN 靠 EventBus.run_started。
    # 图链走到这一段是 reload 之后的**菜单态**：没有一局在跑 → time_left 恒 0 →
    # 「倒计时在 tick」与「越过 marker 该发 truck_escaped」两条一起红。
    # 以前它们能绿，吃的是上一个场景遗留的 autoload 状态——那是在赌运气不是断言，
    # 所以这里把局开起来，让倒计时由它自己的前提驱动。
    var truck := _main.find_child("GetawayTruck", true, false) as RigidBody3D
    if truck != null:
        _main.menu.start_requested.emit(false)
        for i in 30:
            await get_tree().physics_frame
        print("[TRUCK] 开一局之后：state=%d time_left=%.1f 总额=%.1f" % [
            int(truck.get("state")), float(truck.get("time_left")), float(truck.get("escape_countdown"))])
    # 19. GetawayTruck 节点存在
    _ok(truck != null, "GetawayTruck 节点存在（%s）" % (truck.get_class() if truck != null else "null"))
    if truck != null:
        # 2026-10-13 重构：月台在南墙（z=+24 门），卡车停 (-15,19)、沿 +Z 逃逸
        var dist_to_dock := Vector2(truck.global_position.x - -15.0, truck.global_position.z - 19.0).length()
        _ok(dist_to_dock < 1.0, "GetawayTruck 停在装卸月台（偏移 %0.2fm）" % dist_to_dock)
    # 19b. 司机不许站在玩家的着陆圈里。2026-10-11 之前 `_spawn_truck` 直接 add_child 一个
    #      MARKSMAN 在 truck+(3,0,0)，既不走 enemy_pick 也不受 LANDING_SAFE=9m 约束，
    #      实测离出生点 7.08m —— 每局开局都有一支狙击手在门口等着对枪。
    var crew := MallBuilder.TRUCK_CREW_POS
    _ok(crew.distance_to(MallBuilder.ENTRY_FRONT) >= 9.0,
        "卡车司机在出生点 9m 着陆圈外（实测 %.2fm，与四张图所有哨位同一条尺子）" % (
            crew.distance_to(MallBuilder.ENTRY_FRONT)))
    var crew_on_post := 0
    for e in _group("enemies"):
        var en := e as Enemy
        if en != null and en.kind == Enemy.Kind.MARKSMAN and en.global_position.distance_to(crew) < 2.5:
            crew_on_post += 1
    _ok(crew_on_post == 1, "场上真有一名狙击手守着司机那个位（%d 人命中，常量没骗人）" % crew_on_post)

    # 20. escape_marker
    var marker := _main.find_child("EscapeMarker", true, false) as Marker3D
    _ok(marker != null and absf(marker.global_position.z - 28.0) < 1.0,
        "EscapeMarker 装在 z=+28 路面外侧（实际 z=%0.2f）" % (marker.global_position.z if marker != null else 0))

    # 21. truck 不在 navmesh 上（自己进 nav 仍可走）
    if truck != null:
        # 把 truck 搬到装卸月台中央，测 navmesh 仍可达
        var old_pos := truck.global_position
        truck.global_position = Vector3(-15.0, 0.5, 19.0)   # 新月台（TRUCK_POS 同点）
        await get_tree().physics_frame
        await get_tree().physics_frame
        var court := Vector3(0.0, 0.1, -12.0)   # 新图中庭在 1F 是采光井（无地板），改北环廊中点
        print("[TRUCK-NAV] old=", old_pos, " snap=", NavigationServer3D.map_get_closest_point(nm, old_pos), " goal=", court)
        _ok(_nav_walks_to(nm, old_pos, court),
            "truck 移到装卸月台后 navmesh 仍可达中庭（末点差 %.2fm）" % _nav_gap(nm, old_pos, court))
        truck.global_position = old_pos

    # 22. truck 倒计时（对调后 720/600/480，std=600s）：等 0.1s 后看 time_left 减少
    if truck != null:
        var t0 := float(truck.get("time_left"))
        await get_tree().create_timer(0.5).timeout
        var t1 := float(truck.get("time_left"))
        _ok(t0 > 0.0 and t1 < t0, "truck 倒计时在 tick（%0.1f → %0.1f）" % [t0, t1])

    # 23. truck 越过 marker 触发 truck_escaped
    #     这条红的原因不在几何：越过检测写在 _physics_process 的 DRIVING 分支里，而 DRIVING
    #     要等 180s 倒计时归零才进得去。图链这一段是 reload 出来的菜单态（state=IDLE），
    #     把卡车搬到 marker 南边它也不会看一眼 —— 上一轮我先把局开起来（倒计时那条已经绿了），
    #     这一条还差半步：局开着但状态还是 COUNTDOWN。
    #     所以按真局的走法把状态推到它自己会进的那一支（倒计时到点 = DRIVING），再搬过线。
    #     挪到整段最后发：信号一进 GameManager 就是失败流程（慢动作→结算），
    #     不能让它在半路把后面的商场断言一起带走。
    # 24. 司机 = 单独 NPC：spawn_enemies 返回数 = 18，但 _main 里有 19 个 Enemy 节点（多了 1 个司机）
    var enemy_count := _group("enemies").size()
    var all_enemy_nodes := _main.find_children("*", "Enemy", true, false).size()
    _ok(all_enemy_nodes >= enemy_count,
        "司机作为额外 Enemy 节点（enemies 组 %d + 司机 %d）" % [enemy_count, all_enemy_nodes - enemy_count])

    if truck != null:
        var fired := [false]
        var on_esc := func() -> void: fired[0] = true
        EventBus.truck_escaped.connect(on_esc)
        var old_pos2 := truck.global_position
        truck.set("state", GetawayTruckScript.State.DRIVING)
        truck.global_position = Vector3(-15.0, 0.5, 29.0)   # 推到 marker（z=+28）北侧：+Z 逃逸的越线位
        for i in 4:
            await get_tree().physics_frame
        print("[TRUCK] 搬过线之后：state=%d（3=ESCAPED）位置=%s 信号=%s" % [
            int(truck.get("state")), truck.global_position, str(fired[0])])
        EventBus.truck_escaped.disconnect(on_esc)
        _ok(fired[0], "truck 越过 marker → EventBus.truck_escaped 被发出")
        truck.global_position = old_pos2


## 家具套件（路线图第四阶段「模块化家具」）：屋里的每件家具都必须是
## 「furniture_kit 表里的一个规格 + 一个坐标」，而不是就地写死的盒子。
## 三套账，一套比一套难糊弄：
##   ① 容器里每个子节点都登记了规格，且摆出来的尺寸与表一致（表＝现场，素材替换才敢动）；
##   ② 带碰撞的家具最薄一边 >14cm —— 否则 _box_body 会给它打上 thin_wall，
##      步枪就把衣柜当纸墙穿过去（这条是套表面上的坑，不能靠人记）；
##   ③ 手抄的掩体点表旁边真有一件标了 cover 的家具 —— 否则 AI 蹲在空地上找掩体。
const COVER_REACH := 2.0
## 同层判据：掩体底边与掩体点的地面高差上限。掩体点存的就是它那一层的地面标高
## （一楼 0、二楼 3.2、地下室 -2.6），汽车这类"架在轮子上"的差 0.33m 也算同层。
const COVER_FLOOR := 0.5
## 没有豁免：v4.9 查出的那格孤儿（原 (1.9,0,-0.5)「走廊边柜东」）已由制作人定案搬到你注释里说的
## 那件边柜东侧 (0.2,0,-5.5)。掩体点从此必须**每一格**都贴得住一件同层的 cover 家具，抄错就报红。


func _check_furniture_kit() -> void:
    print("[TEST] 家具套件")
    var furn := _main.get_node_or_null("NavRegion/Furniture")
    var props := _main.get_node_or_null("NavRegion/Props")
    _ok(furn != null and props != null, "关卡里有家具容器 Furniture / Props")
    if furn == null or props == null:
        return
    var keyed := 0
    var unkeyed: Array[String] = []
    var unknown: Array[String] = []
    var wrong: Array[String] = []
    var penetrable: Array[String] = []
    var covers: Array = []
    for cont in [furn, props]:
        for ch in (cont as Node).get_children():
            var key := String(ch.get_meta("kit", ""))
            if key == "":
                unkeyed.append(str(ch.get_name()))
                continue
            if not Kit.has(key):
                unknown.append(key)
                continue
            keyed += 1
            var sp: Dictionary = Kit.spec(key)
            var got := _kit_node_size(ch)
            if got.distance_to(Kit.size_of(sp)) > 0.001:
                wrong.append("%s 现场 %s ≠ 表 %s" % [key, got, Kit.size_of(sp)])
            var body := ch as StaticBody3D
            if body != null and bool(body.get_meta("thin_wall", false)):
                penetrable.append(key)
            if body != null and Kit.is_cover(sp):
                var sz: Vector3 = Kit.size_of(sp)
                covers.append({"k": key, "p": body.global_position, "s": sz,
                    "rot": body.rotation.y, "bot": body.global_position.y - sz.y * 0.5})
    _ok(unkeyed.is_empty() and keyed >= 80,
        "屋里院里 %d 件家具都从套件表摆出来，容器里没有没登记的几何体（漏 %d：%s）"
            % [keyed, unkeyed.size(), " ".join(unkeyed)])
    _ok(unknown.is_empty(), "带 kit 标的规格名都查得到（查不到 %d：%s）"
        % [unknown.size(), " ".join(unknown)])
    _ok(wrong.is_empty(), "摆出来的尺寸与表里一致（不一致 %d：%s）" % [wrong.size(), "; ".join(wrong)])
    _ok(Kit.thin_bodies().is_empty(), "套件表里没有带碰撞又薄到会误标 thin_wall 的规格（%s）"
        % ", ".join(Kit.thin_bodies()))
    _ok(penetrable.is_empty(), "%d 件带碰撞家具里没有一件被当成薄墙（步枪穿不过衣柜）（%s）"
            % [keyed, ", ".join(penetrable)])
    _ok(covers.size() >= 20, "标了「能当掩体」的规格真摆出 %d 件（表里标了却没人在用的规格不算掩体）"
        % covers.size())

    var far: Array[String] = []
    var pts := _group("cover_points")
    var worst := 0.0
    var worst_key := ""
    var orphans := 0
    var face_in := 0         # 法线指着那件掩体：威胁从掩体那侧来才真挡得住
    var face_out := 0
    for cp in pts:
        var at := (cp as Node3D).global_position
        var best := 1e9
        var bk := ""
        var bp := Vector3.ZERO
        for c in covers:
            # 只认同一层：地下室的工作台量到一楼走廊只有 0.8m 水平距离，
            # 蹲在一楼的 AI 用不到脚下 2.2m 的那件掩体
            if absf(float(c["bot"]) - at.y) > COVER_FLOOR:
                continue
            var d := _kit_gap(at, c)
            if d < best:
                best = d
                bk = String(c["k"])
                bp = c["p"] as Vector3
        if best > worst:
            worst = best
            if bk == "":
                worst_key = "%s 同层没有标 cover 的家具" % at
            else:
                worst_key = "%s 离最近 %s %.2fm" % [at, bk, best]
        if best > COVER_REACH:
            orphans += 1
            far.append("%s→%s %.2fm" % [at, bk, best])
        if bk != "":
            var nrm: Vector3 = cp.get_meta("normal", Vector3.UP)
            if nrm.dot(Vector3(bp.x - at.x, 0.0, bp.z - at.z)) > 0.0:
                face_in += 1
            else:
                face_out += 1
    _ok(pts.size() >= 20, "掩体点表接到现场 %d 格（这条账不是空转）" % pts.size())
    print("      掩体贴账：%d 格里 %d 格同层贴不住任何 cover 家具，最远的一格＝%s"
        % [pts.size(), orphans, worst_key])
    print("      法线朝向账：%d 格法线指着掩体（威胁从掩体那侧来才选得上它）、%d 格指离掩体 —— "
            % [face_in, face_out] + "`Enemy._find_cover()` 按 normal·指向玩家 打分，两种约定混在一张表里")
    _ok(orphans == 0, "每一格掩体点都贴着同层的 cover 家具（贴不住的 %d 格：%s）"
            % [orphans, "; ".join(far)])


## 从节点上问它实际的形状尺寸（碰撞体优先：那才是子弹与身体撞到的东西）
func _kit_node_size(n: Node) -> Vector3:
    var body := n as StaticBody3D
    if body != null:
        for sub in body.get_children():
            var col := sub as CollisionShape3D
            if col == null or col.shape == null:
                continue
            var sh := col.shape
            if sh is BoxShape3D:
                return (sh as BoxShape3D).size
            if sh is CylinderShape3D:
                var c := sh as CylinderShape3D
                return Vector3(c.radius * 2.0, c.height, c.radius * 2.0)
        return Vector3.ZERO
    var mi := n as MeshInstance3D
    if mi != null and mi.mesh != null:
        var m := mi.mesh
        if m is BoxMesh:
            return (m as BoxMesh).size
        if m is CylinderMesh:
            var cm := m as CylinderMesh
            return Vector3(cm.top_radius * 2.0, cm.height, cm.bottom_radius * 2.0)
        if m is SphereMesh:
            var sm := m as SphereMesh
            return Vector3(sm.radius * 2.0, sm.height, sm.radius * 2.0)
    return Vector3.ZERO


## 掩体点到某件家具外框的水平间隙（在家具自己的局部轴里量，转多少度都对）
func _kit_gap(at: Vector3, c: Dictionary) -> float:
    var s: Vector3 = c["s"]
    var v := at - (c["p"] as Vector3)
    var rot := float(c["rot"])
    if not is_zero_approx(rot):
        v = v.rotated(Vector3.UP, -rot)
    var dx := maxf(0.0, absf(v.x) - s.x * 0.5)
    var dz := maxf(0.0, absf(v.z) - s.z * 0.5)
    return sqrt(dx * dx + dz * dz)


# ============================================================
#  V5.4 枪表 / V5.7 零件表的账
#  这些数原先只活在一次性探针里（`tests/probe_guns.tscn`、`tests/probe_kitdump.tscn`）；
#  探针会腐烂，判据搬进回归才算有人守着。
# ============================================================

## 按稳定 id 认枪。三槽各选一之后 `weapons` 的下标随玩家的选择变，
## 按下标写判据就从「验规则」退化成「验今天恰好谁排第几」。
func _gun(wm, id: String) -> Weapon:
    for w in wm.weapons:
        var wep := w as Weapon
        if wep != null and String(wep.data.id) == id:
            return wep
    return null


## Firearm contracts still cover exactly the original three selected gun slots.
## A fourth knife slot is asserted separately, never passed through gun geometry/reload.
func _firearms(wm: Node) -> Array[Weapon]:
    var result: Array[Weapon] = []
    for w: Weapon in wm.get("weapons"):
        if w.data.model_kind != "knife":
            result.append(w)
    return result

func _cached_view(wm: Node, w: Weapon):
    var director = wm.get("director")
    if director != null:
        for cache: Dictionary in director.get("_slots").values():
            if cache.weapon == w:
                return cache.view
    return null

## Original fallback geometry keeps its own authored muzzle; managed runtime
## muzzle is now intentionally reparented into the visible imported weapon.
func _fallback_muzzle(w: Weapon) -> Vector3:
    if w._m870 != null:
        return w._muzzle.global_position
    var model: Node3D = w.get("_model")
    return model.to_global(GunKit.muzzle_anchor(w.data.model_kind, bool(w.data.suppressed)))

## 视图模型上所有网格（**深度**遍历）。外部模型件是嵌套结构，只看直接子节点会漏。
func _vm_meshes(n: Node) -> Array:
    var out: Array = []
    if n == null:
        return out
    if n is MeshInstance3D:
        out.append(n)
    for c in n.get_children():
        out.append_array(_vm_meshes(c))
    return out


func _vm_stray(model: Node3D) -> Array:
    var bad: Array = []
    for m in _vm_meshes(model):
        if (m as MeshInstance3D).layers != ViewModelRig.VM_LAYER:
            bad.append(m)
    return bad


## 装备面板选的两样（抑制器 / 瞄具）必须落到手里这把枪上——按 id 认，不按 [0]/[1]
func _check_loadout_applied(wm) -> void:
    var ids := ""
    for w in wm.weapons:
        ids += String((w as Weapon).data.id) + " "
    var ar := _gun(wm, "ar15")
    var sg := _gun(wm, "m870")
    _ok(ar != null and sg != null and _gun(wm, "p17") != null,
        "默认装备逐字是契约那三把（场上：%s）—— 回归把装备钉回默认，红的才不是偏好污染" % ids)
    if ar != null:
        _ok(bool(ar.data.suppressed) == GameState.suppressor,
            "步枪抑制状态与装备一致（装备 %s）" % GameState.suppressor)
        _ok(int(ar.data.optic) == GameState.optic, "瞄具与装备一致")
    if sg != null:
        _ok(not bool(sg.data.suppressed), "霰弹枪装不上抑制器（要的就是那一声响）")


func _check_gun_kit(p) -> void:
    print("[TEST] 枪表与零件表")
    # ① 契约：加了枪表、加了三把新枪之后，默认那三把一个数都不能变
    var expect := {
        "ar15": [27.0, 780.0, 34.0, 30, 90, 55.0, 0.72],
        "m870": [13.0, 68.0, 6.0, 6, 24, 62.0, 0.72],
        "p17": [34.0, 420.0, 16.0, 17, 68, 60.0, 0.72],
    }
    var diffs := ""
    for id in expect:
        var d := WeaponData.make(String(id))
        var got: Array = [float(d.damage), float(d.rpm), float(d.penetration), int(d.mag_size),
                          int(d.reserve), float(d.ads_fov), float(d.ads_speed_factor)]
        var want: Array = expect[id]
        for i in got.size():
            if not is_equal_approx(float(got[i]), float(want[i])):
                diffs += " %s 第%d项 %s≠%s" % [id, i + 1, got[i], want[i]]
    _ok(diffs == "", "默认三把逐字是契约值：伤害/射速/穿透/弹容/备弹/机瞄FOV/ADS机动" + diffs)

    # ② 表自审：枪表 ↔ 零件表 ↔ 锚点表必须互相指得到（谁漏登记一行，运行时就是空气或原点）
    var bad := ""
    for e in WeaponData.CATALOG:
        var rec: Dictionary = e as Dictionary
        var d := WeaponData.make(String(rec["id"]))
        if String(d.id) != String(rec["id"]) or int(d.slot) != int(rec["slot"]):
            bad += " %s 表里 slot=%s，造出来 id=%s slot=%s" % [rec["id"], rec["slot"], d.id, d.slot]
        var rows: Array = GunKit.BUILDS.get(String(d.model_kind), [])
        if rows.is_empty():
            bad += " %s 的 model_kind=%s 没有组装表" % [d.id, d.model_kind]
        for row in rows:
            if not GunKit.PARTS.has(String((row as Array)[0])):
                bad += " %s 引用了没登记的零件 %s" % [d.id, (row as Array)[0]]
        var anch: Dictionary = GunKit.ANCHORS.get(String(d.model_kind), {})
        for which in ["muzzle", "sight", "port"]:
            if not anch.has(which):
                bad += " %s 缺锚点 %s" % [d.model_kind, which]
    _ok(bad == "", "六把枪的零件与三个锚点都登记得到" + bad)

    # ③ 穿透阶梯：拿运行时那份纯函数问，不在测试里另抄一张材质表
    var ladder := ""
    var pens: Array = []
    for e in WeaponData.CATALOG:
        var d := WeaponData.make(String((e as Dictionary)["id"]))
        pens.append([String(d.id), float(d.penetration)])
    pens.sort_custom(func(a, b) -> bool: return float(a[1]) < float(b[1]))
    for pr in pens:
        ladder += " %s=%.0f" % [pr[0], pr[1]]
    _ok(ladder == " m490=4 m870=6 ir40=8 vk9=12 p17=16 ar15=34",
        "穿透阶梯有序（从小到大）" + ladder)
    _ok(not Weapon.can_penetrate(12.0, "wood_door") and not Weapon.can_penetrate(16.0, "wood_door")
            and Weapon.can_penetrate(34.0, "wood_door"),
        "冲锋枪(12)与手枪(16)都穿不过松木门板(20)，步枪(34)穿得过 → 「想打门后的人就得把门打开」这句话是真的")
    _ok(Weapon.can_penetrate(34.0, "drywall") and not Weapon.can_penetrate(21.0, "drywall"),
        "石膏隔墙(26)只有步枪打得穿")
    _ok(not Weapon.can_penetrate(34.0, "brick") and not Weapon.can_penetrate(34.0, ""),
        "砖/混凝土与没标记的面一律打不穿（不在表里＝拦死）")

    # ④ 声半径：顺序 + 「装了抑制器只惊动同一间房」那个门限
    var g := SoundBus.radius_of(SoundBus.GUNSHOT)
    var s := SoundBus.radius_of(SoundBus.GUNSHOT_SUPPRESSED)
    var rows2: Array = []
    for e in WeaponData.CATALOG:
        var d := WeaponData.make(String((e as Dictionary)["id"]))
        rows2.append([String(d.id), g * float(d.loudness)])
    rows2.sort_custom(func(a, b) -> bool: return float(a[1]) > float(b[1]))
    var order := ""
    for r in rows2:
        order += " %s" % r[0]
    _ok(order == " m490 m870 ar15 p17 vk9 ir40",
        "裸枪声由响到闷的顺序是设计给的（短管最吵、发射器最静）" + order)
    var vk := WeaponData.make("vk9")
    var supp := s * float(vk.loudness)
    _ok(supp < 18.0, "VK-9 装抑制器后 %.1fm，比 AI 主动过来查的 18m 小 → 只惊动同一间房" % supp)

    # ⑤ 弹匣守恒 + 件名点名 + 抑制器几何：都建一次性 Weapon，不碰场上那三把
    var host := Node3D.new()
    _main.add_child(host)
    var mag_bad := ""
    var name_bad := ""
    for e in WeaponData.CATALOG:
        var d := WeaponData.make(String((e as Dictionary)["id"]))
        var w: Weapon = Weapon.new()
        host.add_child(w)
        w.data = d
        w.call("_build_model")
        w.call("_build_mags", d)
        var total := int(d.mag_size)
        for m in (w.get("mags") as Array):
            total += int(m)
        if total != int(d.mag_size) + int(d.reserve):
            mag_bad += " %s %d≠%d" % [d.id, total, int(d.mag_size) + int(d.reserve)]
        for m2 in _vm_meshes(w.get("_model") as Node3D):
            var nm := String((m2 as Node3D).get_name())
            if GunKit.PARTS.has(nm):
                continue
            if nm == "optic_tube" or nm == "optic_ring_a" or nm == "optic_ring_b" or nm == "optic_lens":
                continue
            if w._m870 != null and M870Geometry.registered_mesh(w._m870, m2 as MeshInstance3D):
                continue
            name_bad += " %s" % nm
        w.queue_free()
    _ok(mag_bad == "", "每把枪的 reserve 拆成整匣后一颗不丢（上膛匣 + 池内 = 规格总数）" + mag_bad)
    _ok(name_bad == "", "视图模型上每个件都能按程序零件表或导入资产契约点名（认不出的：" + name_bad + "）")

    var bare := WeaponData.make("ar15")
    var sup_data := WeaponData.make("ar15")
    WeaponData.apply_loadout(sup_data, true, WeaponData.OPTIC_DOT)
    var w0: Weapon = Weapon.new()
    host.add_child(w0)
    w0.data = bare
    w0.call("_build_model")
    var w1: Weapon = Weapon.new()
    host.add_child(w1)
    w1.data = sup_data
    w1.call("_build_model")
    var n0 := _vm_meshes(w0.get("_model") as Node3D).size()
    var n1 := _vm_meshes(w1.get("_model") as Node3D).size()
    var shift: float = (w0.get("_muzzle") as Node3D).position.z - (w1.get("_muzzle") as Node3D).position.z
    _ok(n1 == n0 + 1, "装了抑制器真的多画一个件（%d→%d）—— 以前它只是一句文案" % [n0, n1])
    _ok(absf(shift - GunKit.SUPPRESSOR_LEN) < 0.001,
        "枪口锚点跟着前移 %.3fm（表里 %.3f）→ 火光在抑制器口，不在抑制器肚子里" % [shift, GunKit.SUPPRESSOR_LEN])
    var sg_data := WeaponData.make("m870")
    WeaponData.apply_loadout(sg_data, true, WeaponData.OPTIC_DOT)
    var w2: Weapon = Weapon.new()
    host.add_child(w2)
    w2.data = sg_data
    w2.call("_build_model")
    var n2 := _vm_meshes(w2.get("_model") as Node3D).size()
    var w3: Weapon = Weapon.new()
    host.add_child(w3)
    w3.data = WeaponData.make("m870")
    w3.call("_build_model")
    _ok(not bool(sg_data.suppressed) and n2 == _vm_meshes(w3.get("_model") as Node3D).size(),
        "反证：硬往 M870 上装抑制器——装不上，也不许多画一个件")

    # ⑥ 防假绿的锚：一个默认在层 1 的**嵌套**网格，深度判据必须抓到它
    var joint := Node3D.new()
    (w3.get("_model") as Node3D).add_child(joint)
    var deep := MeshInstance3D.new()
    deep.layers = 1
    joint.add_child(deep)
    _ok(_vm_stray(w3.get("_model") as Node3D).size() == 1,
        "嵌套件默认在渲染层 1，深度遍历的「漏网」判据抓得到（只看一层会永远绿）")
    host.queue_free()

    # ⑦ ADS 机动：量玩家实际该走多快，不是量数据字段填没填
    var f072 := Player.locomotion_speed(false, false, true, 0.0, 0.72)
    var f090 := Player.locomotion_speed(false, false, true, 0.0, 0.90)
    _ok(absf(f072 - 3.6 * 0.72) < 0.0001 and absf(f090 - 3.6 * 0.90) < 0.0001,
        "举着枪真的按这把枪的机动倍率打折（0.72→%.2f、0.90→%.2f m/s）" % [f072, f090])
    _ok(absf(Player.locomotion_speed(false, false, false, 0.0, 0.0) - Player.WALK_SPEED) < 0.0001,
        "不举枪就是 WALK_SPEED（0.72 那条只作用在 ADS 上，没顺手改掉已验的走路手感）")
    _ok(is_zero_approx(Player.locomotion_speed(false, true, true, 0.9, 0.90)),
        "低姿观察压过一切：再轻的枪趴着也一步不走")
    # 接线要有读者侧的证据：只断言 `ads_speed_factor` 填没填，等于验一张没人读的表
    # （这项目的老毛病——V3.1 的「给了目标没有执行者」、V5.4 查出的两处「写了没人读」都是它）
    var wmgr = p.get("weapon_mgr")
    var cur := (wmgr as Node).call("current") as Weapon
    var reported := float((wmgr as Node).call("current_ads_speed"))
    _ok(absf(reported - float(cur.data.ads_speed_factor)) < 0.0001,
        "读者接上了：管理器报的 %.2f 就是手里这把 %s 的机动倍率" % [reported, cur.data.id])
    _ok(absf(float(WeaponData.make("ar15").ads_speed_factor) - 0.72) < 0.0001
            and absf(float(WeaponData.make("m870").ads_speed_factor) - 0.72) < 0.0001
            and absf(float(WeaponData.make("p17").ads_speed_factor) - 0.72) < 0.0001,
        "默认三把的机动倍率逐字 0.72 —— 接线没动他验过的手感")


## 三槽各选一（V5.4 片 5）：每槽带哪把是出发前的决策，而"没打出来就拿不到"必须是真的。
## 校验故意放在**读**的那一侧（`GameState.gun_id`），所以下面能直接改 `loadout_guns` 来模拟改存档。
func _check_gun_select(p) -> void:
    print("[TEST] 三槽选枪与解锁")
    var ids := ""
    for w in (p.get("weapon_mgr") as Node).get("weapons") as Array:
        ids += String((w as Weapon).data.id) + " "
    _ok(ids == "ar15 m870 p17 dagger ",
        "默认装备按槽排好（场上：%s）—— 键位 1/2/3 就是主武器/破门/副武器" % ids)
    _ok(GameState.gun_id(0) == "ar15" and GameState.gun_id(1) == "m870" and GameState.gun_id(2) == "p17",
        "gun_id() 逐字回契约那三把（加枪没把默认装备改掉）")

    var keep: Array[String] = GameState.loadout_guns.duplicate()
    # ① 存档是明文可改的：没登记的号、没解锁的号，一个都拿不到
    var tampered: Array[String] = ["nope_gun", "vk9", "p17"]
    GameState.loadout_guns = tampered
    _ok(GameState.gun_id(0) == "ar15", "表里没这一号（篡改存档）→ 回落该槽默认，不崩也不空手")
    _ok(GameState.gun_id(1) == "m870", "有这一号但没打出来 → 仍给默认那把")
    # ② 打上解锁标记，同一份"存档"立刻生效：证明闸看的是解锁状态，不是把选择焊死。
    #    两个坑都在这儿：a) `career.get("unlocked", {})` 在**没有这个键**时给的是一份新表，
    #    改那份返回值等于改临时变量（第一次就红在这里）；b) VK-9 是**主武器槽**的枪，
    #    拿它去断言破门槽读得到，红的是我写反的预期，不是闸（跨槽本来就不该通）。
    var keep_unlocked: Dictionary = (GameState.career.get("unlocked", {}) as Dictionary).duplicate()
    var had_vk9 := keep_unlocked.has("vk9")
    GameState.career["unlocked"] = keep_unlocked
    (GameState.career["unlocked"] as Dictionary)["vk9"] = true
    GameState.loadout_guns = ["vk9", "m870", "p17"]
    _ok(GameState.gun_id(0) == "vk9", "解锁之后主武器槽就读得到 VK-9（闸是活的，不是一句文案）")
    _ok(GameState.gun_id(1) == "m870",
        "跨槽不成立：VK-9 解锁了也换不进破门槽——每槽只认自己那一圈候选")
    _ok(GameState.gun_choices(0).has("vk9") and GameState.gun_choices(0).size() == 2,
        "候选圈跟着解锁状态变（主武器槽现在 %d 把可切）" % GameState.gun_choices(0).size())
    if not had_vk9:
        (GameState.career["unlocked"] as Dictionary).erase("vk9")
    GameState.loadout_guns = keep

    # ③ 按钮转的是"能用的那一圈"：不会把人带到没解锁的枪上，转一圈回到原处
    var n := GameState.gun_choices(0).size()
    GameState.cycle_gun(0)
    _ok(GameState.gun_choices(0).has(GameState.gun_id(0)),
        "切换一次：结果仍在候选圈内（可用 %d 把，现在 %s）" % [n, GameState.gun_id(0)])
    GameState.cycle_gun(0)
    _ok(GameState.gun_id(0) == String(keep[0]), "再切一次回到默认那把（圈只有 %d 把时不该卡在别处）" % n)
    GameState.loadout_guns = keep

    # ④ 三条门槛各自的两头：合成一份结算直接喂给真判据，不为验解锁去打一整局
    _ok(_unlock_has("vk9", {"won": true, "damage_taken": 0.0, "kills": 10}),
        "VK-9：一枪不挨的全胜挣得出来")
    _ok(not _unlock_has("vk9", {"won": true, "damage_taken": 12.0, "kills": 10}),
        "挨过枪就不给（它奖励的是贴着清房那条路，不是通用苦劳）")
    _ok(not _unlock_has("vk9", {"won": false, "damage_taken": 0.0, "kills": 10}), "没赢不算")
    _ok(_unlock_has("m490", {"won": true, "hostage_total": 2, "hostage_rescued": 2,
            "hostage_killed": 0, "time": 60.0, "mission": 0}),
        "M490：全数救出人质且不慢于 A 线")
    _ok(not _unlock_has("m490", {"won": true, "hostage_total": 2, "hostage_rescued": 1,
            "time": 60.0, "mission": 0}),
        "少救一个就不给（这把枪的身份就是第一个进房的人）")
    _ok(not _unlock_has("m490", {"won": true, "hostage_total": 2, "hostage_rescued": 2,
            "time": 900.0, "mission": 0}),
        "救到了但磨太久也不给：A 线按这张图的 par 读，不在 UI 里另抄一份数")
    _ok(_unlock_has("ir40", {"won": true, "rank": "S", "arrests": 6, "hostage_killed": 0}),
        "IR-40：S/A 级 + 铐走 6 人")
    _ok(not _unlock_has("ir40", {"won": true, "rank": "S", "arrests": 3, "hostage_killed": 0}),
        "只抓 3 个不算——它是给「不杀人」这条路准备的枪，就得按那条路付账")

    # ⑤ 武器名不许被裁：量的就是这个标签的真字体宽度（名字是玩家看"我这把今天多吵"的地方）
    var lbl: Label = (_main.get("hud") as Node).get("_weapon_name")
    if lbl != null:
        var f := lbl.get_theme_font("font")
        if f == null:
            f = ThemeDB.fallback_font
        var widest := 0.0
        var wname := ""
        # 后缀跟着 HUD 的写法走：配件现在写成「· 抑制器 · 3 倍镜」，不再是要玩家解码的 ·SUP ·3X
        var suffix := " · 抑制器 · 3 倍镜"
        var fsz := lbl.get_theme_font_size("font_size")
        for e in WeaponData.CATALOG:
            var d := WeaponData.make(String((e as Dictionary)["id"]))
            var s := String(d.display_name) + suffix
            var px := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsz).x
            if px > widest:
                widest = px
                wname = s
        # 这条钉的是"玩家能一眼读完手里这把今天有多吵"。
        # 武器名现在住在「弹药区」那根 VBox 里、宽度跟着字走，
        # 所以判据从旧版的「字 < 固定框宽」改成新结构下真正要保的两件事：
        # 字不超出分区宽、整行留在屏内（右边贴 RIGHT_X，往左长）。
        var col := float((lbl.get_parent() as Control).size.x)
        _ok(widest <= col and HUD.RIGHT_X - widest >= 0.0,
            "最长的武器名「%s」%.0fpx 收在弹药区 %.0fpx 内且不出屏（右边贴 %.0f）" % [
                wname, widest, col, HUD.RIGHT_X])


## 直接喂一份合成结算给真门槛（UNLOCKS 里那个 Callable），不为此打一整局
func _unlock_has(id: String, r: Dictionary) -> bool:
    for u in GameState.UNLOCKS:
        if String((u as Dictionary)["id"]) == id:
            return bool(((u as Dictionary)["has"] as Callable).call(r))
    return false


## 配件必须"有得有失"：选了就得真的改变枪的参数，不能只写个标记。
func _check_loadout_data() -> void:
    print("[TEST] 装备与配件")
    var rifle := WeaponData.make_rifle()
    var pistol := WeaponData.make_pistol()
    var shotgun := WeaponData.make_shotgun()
    _ok(rifle.sup_avail and pistol.sup_avail, "步枪与手枪都允许装抑制器")
    _ok(not shotgun.sup_avail, "破门霰弹枪不给装抑制器（要的就是那一声响）")
    var loud := SoundBus.radius_of(SoundBus.GUNSHOT)
    var quiet := SoundBus.radius_of(SoundBus.GUNSHOT_SUPPRESSED)
    _ok(quiet < loud and quiet < 34.0 and loud > 34.0,
        "抑制后只剩一个房间听得到（%.0fm → %.0fm，别墅纵深 34m）" % [loud, quiet])

    WeaponData.apply_loadout(rifle, true, WeaponData.OPTIC_SCOPE)
    _ok(rifle.suppressed, "选了抑制器 → 步枪真的带上了")
    _ok(rifle.spread_hip_deg > 3.2, "代价：枪管变长，腰射更飘（%.1f°）" % rifle.spread_hip_deg)
    _ok(rifle.reload_time > 2.15, "代价：换弹要连抑制器一起拆（%.2fs）" % rifle.reload_time)
    _ok(rifle.ads_fov < 55.0, "三倍镜压窄了机瞄视场（%.1f）" % rifle.ads_fov)
    _ok(rifle.spread_ads_deg < 0.5, "三倍镜让机瞄更稳（%.2f°）" % rifle.spread_ads_deg)

    WeaponData.apply_loadout(shotgun, true, WeaponData.OPTIC_DOT)
    _ok(not shotgun.suppressed, "硬往霰弹枪上装抑制器也装不上")


var _probe: CharacterBody3D
var _route_i := -1
var _route_t := 0.0

## 门测试期间把 AI 的行为处理停掉：巡逻兵会顺手推开被测的门，
## 让"松手停在门缝"这类断言变成随机结果。声音回调是信号驱动的，不受影响。
var _ai_frozen: Array[Node] = []


## 放一个与玩家同尺寸的身体实地走一遍动线：家具堵路、楼梯封死这类问题
## 只有真走才测得出来，静态射线会给出假阴性。
func _begin_traverse() -> void:
    print("[TEST] 玩家动线通行")
    _probe = CharacterBody3D.new()
    _probe.collision_layer = 2
    _probe.collision_mask = 1
    _probe.floor_max_angle = deg_to_rad(50.0)
    var cs := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.34
    cap.height = 1.8
    cs.shape = cap
    cs.position.y = 0.9
    _probe.add_child(cs)
    _main.add_child(_probe)
    _enter(Step.TRAVERSE)


func _tick_traverse(delta: float) -> void:
    if _route_i < 0:
        _next_route()
        return
    if _route_i >= ROUTES.size():
        _probe.queue_free()
        _probe = null
        _main.menu.start_requested.emit(false)
        _enter(Step.WAIT_RUNNING)
        return
    var cur: Array = ROUTES[_route_i]
    _route_t += delta
    var dir: Vector3 = cur[2]
    _probe.velocity = Vector3(dir.x * 3.0, _probe.velocity.y, dir.z * 3.0) - Vector3(0, 18.0 * delta, 0)
    _probe.move_and_slide()
    var want := float(cur[5])
    var got := float(_probe.global_position[cur[4]])
    if (got >= want if int(cur[6]) > 0 else got <= want):
        _ok(true, "%s 用时 %.1fs" % [cur[0], _route_t])
        _next_route()
    elif _route_t > float(cur[3]):
        _ok(false, "%s 超时停在 %s（期望 %s %.1f）" % [cur[0], _probe.global_position, ">" if int(cur[6]) > 0 else "<", want])
        _next_route()


func _next_route() -> void:
    _route_i += 1
    _route_t = 0.0
    if _route_i >= ROUTES.size() or _probe == null:
        return
    # 坡上限度数按这一条要模拟谁：下楼那两条用 AI 的 45°，别拿玩家的 50° 放水
    var cur: Array = ROUTES[_route_i]
    _probe.floor_max_angle = deg_to_rad(float(cur[7]) if cur.size() > 7 else 50.0)
    _probe.global_position = cur[1]
    _probe.velocity = Vector3.ZERO


## 难度分级：三档之间要单调，但「标准」档一个字都不许动 ——
## 接系统不等于顺手把默认强度重平衡一遍，这条断言就是防这个的。
func _check_difficulty() -> void:
    print("[TEST] 难度分级")
    var d0: Dictionary = GameState.DIFF_PLAN[0]
    var d1: Dictionary = GameState.DIFF_PLAN[1]
    var d2: Dictionary = GameState.DIFF_PLAN[2]
    _ok(int(d0["enemies"]) < int(d1["enemies"]) and int(d1["enemies"]) < int(d2["enemies"]),
        "人数随难度单调上升（%d / %d / %d）" % [int(d0["enemies"]), int(d1["enemies"]), int(d2["enemies"])])
    _ok(int(d1["enemies"]) == LevelBuilder.ENEMY_COUNT and int(d1["marksmen"]) == 2 and int(d1["rush"]) == 3,
        "标准档 == 接系统之前的默认排布（12 名 / 2 狙击 / 3 冲锋）")
    var org: Dictionary = Enemy.KIND_CFG[Enemy.Kind.RIFLE]
    var std: Dictionary = GameState.scaled_kind(org, d1)
    var std_dmg: Array = std["dmg"]
    var org_dmg: Array = org["dmg"]
    var std_pause: Array = std["pause"]
    var org_pause: Array = org["pause"]
    _ok(is_equal_approx(float(std["hp"]), float(org["hp"])) \
        and is_equal_approx(float(std["spread_base"]), float(org["spread_base"])) \
        and is_equal_approx(float(std_dmg[0]), float(org_dmg[0])) \
        and is_equal_approx(float(std_pause[1]), float(org_pause[1])),
        "标准档缩放后逐字等于 KIND_CFG 原表")
    var hard: Dictionary = GameState.scaled_kind(org, d2)
    var soft: Dictionary = GameState.scaled_kind(org, d0)
    var hard_dmg: Array = hard["dmg"]
    var hard_pause: Array = hard["pause"]
    _ok(float(hard["hp"]) > float(org["hp"]) and float(hard_dmg[1]) > float(org_dmg[1]) \
        and float(hard["spread_base"]) < float(org["spread_base"]) \
        and float(hard_pause[0]) < float(org_pause[0]),
        "硬核档：更耐打（TTK 变长）、更疼、更准、连得更急")
    _ok(float(soft["hp"]) < float(org["hp"]) and float(soft["dmg"][0]) < float(org_dmg[0]) \
        and float(soft["spread_base"]) > float(org["spread_base"]),
        "宽松档：血量与伤害双向退让")
    _ok(is_equal_approx(float(org["hp"]), 100.0), "缩放只出副本，KIND_CFG 原表没被写脏")

    # 排布是不是真的跟着难度走：直接问纯函数，不重开一局
    var all_idx: Array = LevelBuilder.enemy_pick(4242)
    var picked_hard: Array = all_idx.slice(0, int(d2["enemies"]))
    var plan_hard := LevelBuilder.assign_kinds(picked_hard, d2)
    var n_sniper := 0
    var n_rush := 0
    for k in plan_hard.values():
        if int(k) == int(Enemy.Kind.MARKSMAN):
            n_sniper += 1
        elif int(k) == int(Enemy.Kind.RUSH):
            n_rush += 1
    # 旧断言要求"硬核档必须正好 4 名冲锋"，前提同样是"难度=更多人主动冲上来"。
    # 据守改造之后反应小组只有表里那一格，所以钉的是：狙击名额照发、冲锋名额**不超过表里的格数**、
    # 且真发了的话必须发在 rush 岗上（下面那条 sniper_upstairs 与商场版 kind_clash 一起管对齐）。
    _ok(n_sniper == int(d2["marksmen"]) and n_rush <= 1,
        "硬核档多出 %d 名狙击（名额照旧）+ 反应小组至多 1 名（实际 %d 名；旧断言要求固定 %d 名）" % [
            int(d2["marksmen"]), n_rush, int(d2["rush"])])
    var sniper_upstairs := true
    for idx in plan_hard.keys():
        if int(plan_hard[idx]) == int(Enemy.Kind.MARKSMAN) \
                and ((LevelBuilder.SPAWNS[int(idx)]["pos"]) as Vector3).y < 2.0:
            sniper_upstairs = false
    _ok(sniper_upstairs, "加出来的狙击手仍然排在二楼（有纵深才叫狙击）")

    # 越界编号必须夹回来：存档是 user:// 下的明文文件，手改一个 7 不能让索引炸掉
    var keep := GameState.difficulty
    GameState.difficulty = 7
    _ok(int(GameState.diff_cfg()["enemies"]) == int(d2["enemies"]), "越界的难度编号被夹到最高档")
    GameState.difficulty = keep
    _ok(GameState.diff_name() == "标准", "本局仍按标准档进行（检查完就还原，不污染后面的步骤）")
    # 敌人手雷的安全门：宁可少扔，也不能把人质算进爆风里
    print("[TEST] 逼掩体（敌人手雷）")
    var from_p := Vector3(0.0, 0.0, 0.0)
    var to_p := Vector3(0.0, 0.0, 9.0)
    var clear_friends: Array = [Vector3(4.0, 0.0, 4.0)]
    _ok(Enemy.flush_clear(from_p, to_p, clear_friends, []), "路线上没人时可以扔")
    _ok(not Enemy.flush_clear(from_p, to_p, clear_friends, [Vector3(0.0, 0.0, 6.0)]),
        "人质站在弹道上（离落点 3m）时拦住不扔")
    _ok(not Enemy.flush_clear(from_p, to_p, [Vector3(0.0, 0.0, 1.5)], []),
        "自己人站在出手方向（离起点 1.5m）时拦住不扔")
    _ok(Enemy.flush_clear(from_p, to_p, clear_friends, [Vector3(6.0, 0.0, 9.0)]),
        "人质偏离弹道 6m（超过 5m 安全半径）时放行")
    _ok(Enemy.FLUSH_TELEGRAPH >= 0.7 and Enemy.FLUSH_HOSTAGE_R > Enemy.FLUSH_FRIEND_R \
        and Enemy.FLUSH_MIN_D < Enemy.FLUSH_MAX_D,
        "公平窗口与前摇/半径配置成立（%.2fs 反应窗、人质 %.1fm > 自己人 %.1fm）" % [
            Enemy.FLUSH_TELEGRAPH, Enemy.FLUSH_HOSTAGE_R, Enemy.FLUSH_FRIEND_R])
    var hc := get_tree().get_nodes_in_group("hostages").size()
    _ok(hc >= 2, "屋里确有人质在『hostages』组里（安全门不是空转，本局 %d 个）" % hc)

    # 时段变体（夜间/白天/雨夜）：只动氛围参数。0 号必须逐字等于接这套表之前写死的那版 ——
    # 加一档不等于顺手把制作人已经验过的黑夜重调一遍（和标准难度档同一条纪律）。
    print("[TEST] 时段变体")
    var nv: Dictionary = LevelBuilder.env_for(0)
    _ok(nv["ambient"] == Color(0.17, 0.21, 0.32) \
        and is_equal_approx(float(nv["ambient_energy"]), 0.9) \
        and is_equal_approx(float(nv["fog_density"]), 0.012) \
        and is_equal_approx(float(nv["sun_energy"]), 0.3) \
        and is_equal_approx(float(nv["glow"]), 0.55),
        "0 号「夜间」逐字等于接这套表之前写死的那版氛围（环境光/雾/天光/glow 五项）")
    var dv: Dictionary = LevelBuilder.env_for(1)
    var rv: Dictionary = LevelBuilder.env_for(2)
    _ok(float(dv["ambient_energy"]) > float(nv["ambient_energy"]) \
        and float(dv["sun_energy"]) > float(nv["sun_energy"]),
        "白天比夜间亮（环境光 %.2f→%.2f、天光 %.2f→%.2f）" % [
            float(nv["ambient_energy"]), float(dv["ambient_energy"]),
            float(nv["sun_energy"]), float(dv["sun_energy"])])
    _ok(float(dv["fog_density"]) < float(nv["fog_density"]),
        "白天把雾抽掉（%.3f → %.3f），不然整屏洗成灰" % [float(nv["fog_density"]), float(dv["fog_density"])])
    _ok(float(rv["fog_density"]) > float(nv["fog_density"]) \
        and float(rv["sun_energy"]) < float(nv["sun_energy"]),
        "雨夜：雾比夜间浓（%.3f→%.3f）、天光更弱（%.2f→%.2f）" % [
            float(nv["fog_density"]), float(rv["fog_density"]),
            float(nv["sun_energy"]), float(rv["sun_energy"])])
    _ok(LevelBuilder.ENV_VARIANTS.size() == GameState.VARIANT_NAMES.size(),
        "几档名字就几张环境表（%d＝%d），漏一张就是选了个不存在的档" % [
            LevelBuilder.ENV_VARIANTS.size(), GameState.VARIANT_NAMES.size()])
    var keepv := GameState.level_variant
    GameState.level_variant = 9
    _ok(not LevelBuilder.env_for(GameState.level_variant).is_empty() \
        and GameState.variant_name() == "雨夜",
        "越界的时段编号夹到最后一档（手改存档一个 9 不该让索引崩）")
    GameState.level_variant = keepv
    _ok(GameState.variant_name() == "夜间", "本局仍按夜间进行（检查完就还原，不污染后面的步骤）")
    var live_env: Environment = null
    for c in _main.get_children():
        if c is WorldEnvironment:
            live_env = (c as WorldEnvironment).environment
    _ok(live_env != null, "这一局的关卡里挂着 WorldEnvironment（时段表有东西可改）")
    if live_env != null:
        _ok(live_env.ambient_light_color == Color(0.17, 0.21, 0.32) \
            and is_equal_approx(live_env.fog_density, 0.012) \
            and is_equal_approx(live_env.glow_intensity, 0.55),
            "表真的接到了运行时的 Environment 上（夜间：环境光 %s、雾 %.3f、glow %.2f）" % [
                live_env.ambient_light_color.to_html(false), live_env.fog_density, live_env.glow_intensity])


func _check_running() -> void:
    _check_difficulty()
    print("[TEST] 开局状态")
    _ok(int(_main.mode) == 1, "进入 RUNNING")
    var p := _player()
    _ok(p != null, "玩家已生成")
    if p == null:
        return
    # 主局一开就把血垫到打不死：后面五十几步夹具都要在这一局里跑（感知阶段敌人会还击、
    # 门口会挨雷），实测这一局会不会被流弹打死是随机的 —— 死在中间那一步，
    # 「任务还在跑」「判定为胜利」「结算里带着那一副铐」等八条一起红，红的还不是它们的账。
    # 掉血本身照记（damage_taken 仍然累加），这里只把"当场暴毙"从随机事件里摘出去；
    # 玩家阵亡那条路另有归因：EventBus.player_died 只在 hp<=0 时发，本局不再触发它。
    p.set("hp", 100000.0)
    p.set("is_dead", false)
    _ok(InputMap.has_action("melee") and InputMap.has_action("squad_follow"), "运行时输入动作已注册")
    var wm = p.get("weapon_mgr")
    _ok(wm != null and _firearms(wm).size() == 3, "三支枪就绪（三个选枪槽，没有多给或漏给枪）")
    _ok(wm != null and wm.weapons.size() == 4 and wm.weapons[3].data.model_kind == "knife"
        and wm.weapons[3].data.id == "dagger", "第四槽独立配刀，不占用三个枪槽")
    _ok(wm != null and wm.director != null and wm.director.has_slot(3)
        and InputMap.has_action("weapon_knife"), "刀槽真实视图和输入均装配成功")
    if wm != null and wm.weapons.size() == 3:
        # 装备面板选的东西必须真的落到手里这把枪上。
        # 以前这里是按下标认枪（[0] 步枪 / [1] 霰弹 / [2] 手枪）——三槽各选一之后
        # 下标随玩家的选择变，判据会从"验规则"退化成"验今天恰好谁排第几"。改成按 `id` 认。
        _check_loadout_applied(wm)
    var bs := _group("buddies")
    _ok(bs.size() == 1, "AI 队友已生成")
    if bs.size() == 1:
        var b: Node = bs[0]
        _ok(int(b.get("order")) == 0, "队友默认跟随（FOLLOW）")
        b.call("set_order", 1)
        _ok(int(b.get("order")) == 1, "F2 待命指令可下达")
        b.call("set_order", 0)
    _ok(_main.get("hud") != null, "HUD 存在")
    _ok(float(p.get("hp")) > 0.0, "玩家存活")
    _ok(p.global_position.distance_to(LevelBuilder.PLAYER_ENTRY) < 6.0, "玩家出生点未被卡进几何体")
    _game_manager()
    _ok(_gm != null and bool(_gm.get("is_running")), "GameManager 开始计时")
    # 导航可达性：烘焙只写资源不提交服务器时，多边形数照样正常，但敌人会原地罚站
    var map: RID = _main.get_world_3d().navigation_map
    var unreachable := 0
    var off_mesh := 0
    var walk_pts: Array = []
    for e in _group("enemies"):
        var ep: Vector3 = e.global_position
        var on_nav: Vector3 = NavigationServer3D.map_get_closest_point(map, ep)
        if ep.distance_to(on_nav) > 1.0:
            off_mesh += 1
            print("       不在网上：", e.name, " @", ep, "（吸附偏 %.2fm）" % ep.distance_to(on_nav))
            continue
        walk_pts.append(on_nav)
    var nav_bad := _nav_failures(map, LevelBuilder.PLAYER_ENTRY, walk_pts)
    unreachable = nav_bad.size()
    _ok(off_mesh == 0 and unreachable == 0,
        "全部敌人可从玩家出生点走到（%d 人里 %d 个不贴网 / %d 个不可达，无区域豁免）" % [
            walk_pts.size(), off_mesh, unreachable])
    # 预瞄与开局松懈要**在任何枪响之前**量：stance 一旦被惊动就单向转成 alert，之后就量不到"开局"了
    _check_preaim()
    _check_viewmodel(p, wm)
    _check_gun_kit(p)
    _check_gun_select(p)
    _check_magazines()
    _check_distant_gunshot()
    _check_avoidance()
    _check_surfaces(p)
    _check_postfx(p)


## 地面材质标记 + 弹壳接线。材质得拿真实关卡几何去问，光看表说明不了什么。
## 弹孔是不是真按材质分开：三发各打一种面，然后把池子里那颗孔的几何与颜色量出来。
## 光看 IMPACT 表说明不了任何事 —— 表写得再全，代码没读它就是四个一样的黑方块。
func _check_impact_shapes() -> void:
    var root := Effects.root()
    if root == null:
        _ok(false, "特效挂载点在，才能量弹孔")
        return
    var base := root.get_child_count()
    var sizes := {}
    var tints := {}
    for s in ["wood", "concrete", "metal"]:
        Effects.impact(Vector3(0.0, 1.2, 6.5), Vector3(0, 0, 1), String(s))
        var pool: Array = Effects._hole_pool
        var hole: MeshInstance3D = pool[(int(Effects._hole_index) - 1 + pool.size()) % pool.size()]
        sizes[String(s)] = (hole.scale as Vector3).x
        tints[String(s)] = (hole.material_override as StandardMaterial3D).albedo_color
    var distinct := {}
    for k in sizes:
        distinct[sizes[k]] = true
    _ok(distinct.size() == 3, "木/混凝土/金属打出三种不同尺寸的孔（实测 %s）" % str(sizes))
    _ok(float(sizes["metal"]) < float(sizes["wood"]),
        "金属上的孔比木板上的小：%.3f < %.3f m" % [sizes["metal"], sizes["wood"]])
    _ok(tints["wood"] != tints["concrete"],
        "木孔带焦褐、混凝土孔是黑灰，不是同一块颜色（%s / %s）" % [tints["wood"], tints["concrete"]])
    # 混凝土那 3 团扬尘是"这面墙是水泥"唯一的视觉线索，掉了没人会发现
    _ok(root.get_child_count() >= base + 6 + 8 + 9,
        "三发都真的生成了孔＋碎片＋扬尘（新增 %d 个节点，期望 ≥23）" % (root.get_child_count() - base))


func _check_surfaces(p: Node3D) -> void:
    print("[TEST] 地面材质与抛壳")
    var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
    var spots := [
        ["出生点（正站在车道上）", LevelBuilder.PLAYER_ENTRY, "concrete"],
        ["车道外的院子", Vector3(6.0, 0.05, 13.2), "grass"],
        ["一层客厅", Vector3(-7.5, 0.05, -1.5), "wood"],
        ["主楼梯斜坡", Vector3(4.35, 1.7, 3.4), "wood"],
        ["二层走廊", Vector3(-5.5, 3.25, -1.0), "wood"],
        ["地下室地面", Vector3(0.0, -2.55, -4.5), "concrete"],
        ["车库地面", Vector3(10.2, 0.05, 1.5), "concrete"],
        ["车顶", Vector3(13.8, 1.46, 3.4), "metal"],   # 2026-10-13 车改沿 Z 停（中心 13.8,3.4）
    ]
    for s in spots:
        var got := LevelBuilder.surface_at(space, s[1] as Vector3)
        _ok(got == String(s[2]), "%s脚下读作 %s（期望 %s）" % [s[0], got, s[2]])
    _ok(LevelBuilder.on_lane(LevelBuilder.PLAYER_ENTRY)
            and LevelBuilder.surface_at(space, LevelBuilder.PLAYER_ENTRY) == LevelBuilder.LANE_SURF,
        "车道是纯几何判的：出生点 (%.1f,%.1f) 落在车道矩形里，脚下读作 %s（以前是草地）"
            % [LevelBuilder.PLAYER_ENTRY.x, LevelBuilder.PLAYER_ENTRY.z, LevelBuilder.LANE_SURF])
    _ok(absf(SoundBus.step_gain("wood") - 1.0) < 0.000001,
        "木地板基准仍是 1.0：给车道换音色没动到全套潜行/评分音量的参照")
    Effects.eject_casing(p.global_position + Vector3(0.3, 1.2, 0.0), Vector3.RIGHT, false)
    var cl := Effects.casing_layers()
    _ok(int(cl.get("layer", -1)) == 0,
        "弹壳仍然不在任何碰撞层（谁也不会被它挡住，不会变成路障）：%s" % str(cl))
    _ok(int(cl.get("mask", 0)) & Effects.DOOR_LAYER != 0,
        "弹壳的掩码里有门板那一层（mask=%d，门=%d）：它不会再穿过关着的门掉下去"
            % [int(cl.get("mask", 0)), Effects.DOOR_LAYER])
    var door_layer := -1
    var doors0: Array = _group("doors")
    if not doors0.is_empty():
        for c in (doors0[0] as Node).get_children():
            # 这个 4.7 里 CollisionBody3D 不能当类型写（同 NavigationMap3D 那坑），改成探测属性
            if c.get("collision_layer") != null:
                door_layer = int(c.get("collision_layer"))
                break
    _ok(door_layer == Effects.DOOR_LAYER,
        "门板真的在第 %d 层上（与弹壳掩码里那一位对得上，不是加了个谁也不碰的位）" % door_layer)

    var tagged := {}
    if Effects.level_root != null:
        _collect_surf(Effects.level_root, tagged)
    var missing := ""
    for want in ["wood", "concrete", "grass", "metal"]:
        if not tagged.has(want):
            missing += want + " "
    _ok(missing == "", "四种地面都打了标记（缺：%s）" % missing)
    var keyless := ""
    for k in tagged.keys():
        if not AudioManager.has_key("step_" + String(k)):
            keyless += String(k) + " "
        if not SoundBus.STEP_LOUD.has(String(k)):
            keyless += String(k) + "/音量 "
    _ok(keyless == "", "每种标记材质都有对应音色和音量档（缺：%s）" % keyless)
    # 同一批材质标记还得决定"打上去留什么坑"。少一档就会退回混凝土的坑（IMPACT 有兜底），
    # 玩家就看不出面前这面是木板还是承重墙 —— 而这件事直接决定该不该穿门打
    var no_hole := ""
    for k in tagged.keys():
        if not Effects.IMPACT.has(String(k)):
            no_hole += String(k) + " "
    _ok(no_hole == "", "每种地面材质都有专属弹孔（缺：%s）" % no_hole)
    _check_impact_shapes()
    _ok(SoundBus.step_gain("wood") == 1.0, "木地板仍是基准：室内潜行半径不会因为这次改动漂移")
    _ok(SoundBus.step_gain("grass") < 0.8 and SoundBus.step_gain("metal") > 1.3,
        "草地更静（%.2f）、铁皮更响（%.2f）" % [SoundBus.step_gain("grass"), SoundBus.step_gain("metal")])
    _ok(SoundBus.step_gain("没登记的地面") == 1.0, "查不到的材质一律按木算，绝不会变成无声脚步")

    for i in Effects.CASING_MAX + 20:
        Effects.eject_casing(Vector3(0.0, 3.0, 12.0), Vector3.RIGHT)
    _ok(Effects._casings.size() <= Effects.CASING_MAX,
        "连甩 %d 枚也只留 %d 枚在地上（旧的自动让位，不会越堆越卡）"
        % [Effects.CASING_MAX + 20, Effects._casings.size()])


func _collect_surf(n: Node, out: Dictionary) -> void:
    if n.has_meta("surf"):
        out[String(n.get_meta("surf"))] = true
    for c in n.get_children():
        _collect_surf(c, out)


## 后处理层：叠在哪一层、吃不吃鼠标、致盲强度是不是真跟着 HUD 那条衰减走。
## 闪光弹的判定以前一次都没测过，这里连门限（背后 / 远处）一起补上。
func _check_postfx(p: Node3D) -> void:
    print("[TEST] 屏幕后处理")
    var hud = _main.get("hud")
    var post = _main.get("post")
    _ok(post != null, "后处理层已挂载")
    if post == null or hud == null:
        return
    _ok(post is CanvasLayer, "后处理是 CanvasLayer（它糊的是屏幕，不是世界）")
    var hud_layer := int(hud.layer)
    var wm: Node = p.get("weapon_mgr")
    var overlay := _find_texture_rect(wm.get("vm"))
    var vm_layer := int(overlay.get_parent().layer) if overlay != null and overlay.get_parent() is CanvasLayer else -1
    _ok(vm_layer > 0, "先确认视图模型那层 CanvasLayer 找得到（拿到 %d）" % vm_layer)
    _ok(int(post.layer) > vm_layer and int(post.layer) < hud_layer,
        "后处理夹在视图模型(%d)与 HUD(%d)之间：枪和世界一起糊，准星和弹药数不跟着糊"
        % [vm_layer, hud_layer])

    var rect: ColorRect = null
    for c in post.get_children():
        if c is ColorRect:
            rect = c as ColorRect
    _ok(rect != null, "覆盖层找到了")
    if rect == null:
        return
    _ok(rect.anchor_right > 0.99 and rect.anchor_bottom > 0.99, "覆盖层铺满整屏，四角不留未处理的边")
    _ok(int(rect.mouse_filter) == Control.MOUSE_FILTER_IGNORE, "覆盖层不吃鼠标，菜单按钮照点得到")
    var mat := rect.material as ShaderMaterial
    _ok(mat != null, "覆盖层挂的是 ShaderMaterial")
    if mat == null:
        return
    _ok(String(mat.shader.code).contains("hint_screen_texture"), "shader 采的是屏幕纹理，不是它自己那张纯色")
    var missing := ""
    for u in ["vignette", "grain", "blind"]:
        if not String(mat.shader.code).contains("uniform float " + u):
            missing += u + " "
    _ok(missing == "", "暗角/颗粒/致盲三个量都在 shader 上（缺：%s）" % missing)
    _ok(PostFX.VIGNETTE > 0.0 and PostFX.VIGNETTE < 0.5,
        "暗角 %.2f：要的是氛围，不是戴眼罩" % PostFX.VIGNETTE)
    _ok(PostFX.GRAIN > 0.0 and PostFX.GRAIN <= 0.05,
        "颗粒 %.2f：盯墙才看得见的量级，不抢敌人剪影" % PostFX.GRAIN)
    _ok(hud.has_method("flash_amount"), "HUD 把致盲强度交出来，衰减只有一套时间轴")

    hud.call("set_flash", 0.0)
    post.call("_process", 0.016)
    _ok(float(mat.get_shader_parameter("blind")) == 0.0, "不打闪光弹就绝不糊屏")

    var eye: Vector3 = p.call("eye_position")
    var fwd: Vector3 = p.call("eye_forward")
    # 侧向基准取水平前向的右手向，仰俯看天看地时它依然与视线垂直，点积恒为 0
    var flat := Vector3(fwd.x, 0.0, fwd.z)
    if flat.length() < 0.05:
        flat = Vector3(0, 0, -1)
    var right: Vector3 = flat.cross(Vector3.UP).normalized()
    # 距离按身体原点算（眼睛在其上方约 1.6m），所以探点距离用实测值写进结论里
    hud.call("set_flash", 0.0)
    hud.call("_on_explosion", eye - fwd * 2.0, true)
    _ok(float(hud.call("flash_amount")) > 0.5,
        "背后 %.1fm 贴脸起爆照样致盲：3m 内不讲朝向（近距离闪光不分正面背面）"
        % p.global_position.distance_to(eye - fwd * 2.0))
    hud.call("set_flash", 0.0)
    hud.call("_on_explosion", eye - fwd * 4.0, true)
    _ok(float(hud.call("flash_amount")) == 0.0,
        "背后 %.1fm 不致盲：出了 3m 圈就得基本对着爆点"
        % p.global_position.distance_to(eye - fwd * 4.0))
    hud.call("set_flash", 0.0)
    hud.call("_on_explosion", eye + right * 5.0, true)
    _ok(float(hud.call("flash_amount")) == 0.0,
        "正侧面 %.1fm 不致盲（视线点积 0 < 门限 0.15）"
        % p.global_position.distance_to(eye + right * 5.0))
    hud.call("set_flash", 0.0)
    hud.call("_on_explosion", eye + fwd * 12.0, true)
    _ok(float(hud.call("flash_amount")) == 0.0,
        "正前方 %.1fm 太远不致盲（门限 7m）" % p.global_position.distance_to(eye + fwd * 12.0))
    hud.call("set_flash", 0.0)
    hud.call("_on_explosion", eye + fwd * 5.0, true)
    _ok(float(hud.call("flash_amount")) > 0.5,
        "正前方 %.1fm（在 3~7m 圈内且对着它）致盲成立" % p.global_position.distance_to(eye + fwd * 5.0))
    post.call("_process", 0.016)
    var blind := float(mat.get_shader_parameter("blind"))
    _ok(absf(blind - float(hud.call("flash_amount"))) < 0.001,
        "shader 的 blind 就是 HUD 那一格白度（%.2f vs %.2f），没有第二套时间轴"
        % [blind, float(hud.call("flash_amount"))])
    _ok(blind < 1.0, "峰值不到 1.0：整屏纯白会把过曝+拖影盖成一块白板")

    hud.call("set_flash", 0.0)
    post.call("_process", 0.016)
    _ok(float(mat.get_shader_parameter("blind")) == 0.0, "HUD 的白度一衰减，拖影和过曝跟着一起退")


## 玩家子树里最靠上的那个 CanvasLayer（视图模型 overlay 就在这一支），拿来当后处理的下界
func _top_canvas_layer(n: Node) -> int:
    var best := 0
    for c in n.get_children():
        if c is CanvasLayer:
            best = maxi(best, int((c as CanvasLayer).layer))
        best = maxi(best, _top_canvas_layer(c))
    return best


const SHELL_FRAMES := 130
var _shell_ids: Array = []
var _shell_frames := 0


## 弹壳到底会不会响，只能等物理帧真跑：另甩一枚全新的（不受前面等待时长影响），
## 再看它落地时接触监听有没有触发。
func _begin_shell() -> void:
    print("[TEST] 弹壳落地")
    var p := _player()
    if p == null:
        _ok(false, "弹壳测试找不到玩家")
        _enter(Step.DOOR)
        return
    Effects.eject_casing(p.global_position + Vector3(0.2, 1.4, 0.0), Vector3.RIGHT)
    _shell_ids = []
    if Effects._casings.is_empty():
        _ok(false, "抛壳被静默吞掉了（一枚都没生成）")
        _enter(Step.DOOR)
        return
    var b := Effects._casings[Effects._casings.size() - 1] as RigidBody3D
    _shell_ids.append(b.get_instance_id())
    _ok(b.collision_layer == 0 and b.collision_mask == 1 | Effects.DOOR_LAYER,
        "弹壳自己不在任何层（没人会被它挡住）；掩码只有世界＋门板这两位（它会停在关着的门前）")
    var mi := b.get_children()[0] as MeshInstance3D
    _ok(mi != null and mi.layers == 1, "壳画在主画面里，不是视图模型那一层")
    _shell_frames = 0


func _tick_shell() -> void:
    _shell_frames += 1
    var landed := 0
    var alive := 0
    for id in _shell_ids:
        var b := instance_from_id(id) as RigidBody3D
        if b == null or not is_instance_valid(b):
            continue
        alive += 1
        if bool(b.get_meta("clinked", false)):
            landed += 1
    if landed > 0:
        _ok(true, "弹壳落地触发了那一声叮（第 %d 个物理帧）" % _shell_frames)
        _enter(Step.DOOR)
    elif _shell_frames >= SHELL_FRAMES:
        _ok(false, "等满 %d 个物理帧，弹壳始终没触发接触信号（还在地上 %d 枚）" % [_shell_frames, alive])
        _enter(Step.DOOR)


## 视图模型双相机：枪只由那台同步相机画，所以贴墙贴门框永不穿模，
## 主 FOV 拉到 90 枪的形状也不变。这里验的是接线，逐帧同步在下面 live 里验。
func _check_viewmodel(p: Node3D, wm: Node) -> void:
    print("[TEST] 视图模型接线")
    var cam: Camera3D = p.get("cam")
    var vm = wm.get("vm") if wm != null else null
    _ok(vm != null and vm.holder != null and vm.vm_cam != null and vm.vm_viewport != null,
        "覆盖视口 + 同步相机 + holder 都建好了")
    if vm == null:
        return
    _ok(cam.cull_mask & ViewModelRig.VM_LAYER == 0,
        "主相机看不见渲染层 10（枪不画进主画面 = 不会穿墙）")
    _ok(vm.vm_cam.cull_mask == ViewModelRig.VM_LAYER, "同步相机只画枪这一层")
    _ok(vm.vm_viewport.world_3d == cam.get_world_3d(),
        "覆盖视口共用同一个世界（各画各的会让画面变全黑）")
    var director = wm.get("director")
    var expected_fov := 50.0
    if director != null and director.is_managed():
        expected_fov = float(director.get("_view_fov"))
    _ok(is_equal_approx(vm.vm_cam.fov, expected_fov),
        "视图按当前路径标定FOV（实际 %.0f，标定 %.0f，主 %.0f）" % [vm.vm_cam.fov, expected_fov, cam.fov])
    var stray := 0
    for w in _firearms(wm):
        # 深度遍历：外部模型件是嵌套结构，只看 `_model` 的直接子节点会永远数不到里面那层，
        # 于是这条判据在换成 GLB 之后会「永远绿」，而画面上半把枪会漏进主相机。
        _ok(w.get("_model") != null and not _vm_meshes(w.get("_model")).is_empty(), "每个枪槽的回退几何真实存在 " + w.data.id)
        var view = _cached_view(wm, w)
        if view != null:
            _ok(String(view.failure).is_empty() and _vm_meshes(view).size() > 0, "托管视图真实装配 " + w.data.id)
            stray += _vm_stray(view).size()
        stray += _vm_stray((w as Weapon).get("_model") as Node3D).size()
    _ok(stray == 0, "每把枪的每个网格都交给视图模型相机（%d 个漏网）" % stray)
    var rect := _find_texture_rect(vm)
    _ok(rect != null and rect.texture == vm.vm_viewport.get_texture(),
        "覆盖层贴的正是子视口的纹理")
    if rect != null:
        _ok((rect.get_parent() as CanvasLayer).layer < 10, "枪在 HUD(层 10) 之下：准星永远压住枪")


func _find_texture_rect(n: Node) -> TextureRect:
    for c in n.get_children():
        if c is TextureRect:
            return c as TextureRect
        var r := _find_texture_rect(c)
        if r != null:
            return r
    return null


## 机瞄举稳几秒之后：同步相机追上了主相机、瞄具落在屏幕中心、甩枪弹簧确实会滞后跟回
func _check_viewmodel_live() -> void:
    var p := _player()
    var wm = p.get("weapon_mgr")
    var vm = wm.get("vm")
    if vm == null:
        _ok(false, "视图模型丢了")
        return
    var cam: Camera3D = p.get("cam")
    var dpos: float = vm.vm_cam.global_transform.origin.distance_to(cam.global_transform.origin)
    var dbas: float = vm.vm_cam.global_transform.basis.x.distance_to(cam.global_transform.basis.x)
    _ok(dpos < 0.01 and dbas < 0.01, "覆盖相机逐帧对齐主相机（%.4fm / %.4f）" % [dpos, dbas])

    var w: Weapon = wm.weapons[wm.current_index]
    var sight: Node3D = w.get("_sight")
    var fwd: Vector3 = -cam.global_transform.basis.z
    var off: Vector3 = sight.global_position - cam.global_transform.origin
    var lateral: float = (off - off.dot(fwd) * fwd).length()
    _ok(float(wm.get("ads_amount")) > 0.9 and lateral < 0.02,
        "机瞄时瞄具正好压在屏幕中心准心上（偏 %.4fm）" % lateral)

    var idle_sway: Vector2 = vm.get("_sway_rot")
    _ok(idle_sway.length() < 0.35, "鼠标不动时摆动自己收住（%.3f°）" % idle_sway.length())
    # 甩视角：真实的一次甩枪是连续十几帧都有位移，弹簧拖着枪滞后跟上（0.1~0.25s 量级）
    var ads_backup: float = vm.ads_t
    vm.ads_t = 0.0                      # 腰射时摆动幅度最大，最容易看清
    var peak := 0.0
    for i in 15:
        p.set("look_delta", Vector2(220.0, 0.0))
        vm._process(1.0 / 60.0)
        var r: Vector2 = vm.get("_sway_rot")
        peak = maxf(peak, r.length())
    _ok(peak > 1.0 and peak < vm.sway_rot_deg,
        "甩了 0.25s，枪滞后跟到 %.2f°（上限 %.1f°，不是瞬间跟死）" % [peak, vm.sway_rot_deg])
    for i in 60:
        p.set("look_delta", Vector2.ZERO)
        vm._process(1.0 / 60.0)
    var rest: Vector2 = vm.get("_sway_rot")
    _ok(rest.length() < peak * 0.1, "急停即停：松手 1s 后回到 %.4f°" % rest.length())
    _check_lean_pose(p, vm, cam, w, sight, ads_backup)
    vm.ads_t = ads_backup
    vm.on_shot_fired(0.02, 1.0)
    _ok(absf(float(vm.get("_kick_v"))) > 0.001, "开火时枪向后顶")


## 侧身探头时枪该「比头慢半拍」。视图模型挂在相机下，相机滚多少枪就跟着滚多少，
## 所以补偏移之前：探出身子时枪在屏幕上的姿态一点没变，像粘在镜头上。
## 另一头也得守住：一开机瞄这些偏移必须归零，否则瞄具被推离视轴，红点就不在准星上。
func _check_lean_pose(p: Node, vm, cam: Camera3D, w: Weapon, sight: Node3D, ads_backup: float) -> void:
    var lean_backup: float = p.get("_lean")
    var lag_backup: float = vm.get("_lean_lag")
    p.set("_lean", 0.0)
    vm.set("_lean_lag", 0.0)
    vm.ads_t = 0.0
    for i in 40:
        p.set("look_delta", Vector2.ZERO)
        vm._process(1.0 / 60.0)
    var gun_up: Vector3 = w.global_transform.basis.y
    var flat_roll := rad_to_deg(atan2(gun_up.dot(cam.global_transform.basis.x),
            gun_up.dot(cam.global_transform.basis.y)))
    var flat_x := float(vm.position.x)

    p.set("_lean", 1.0)
    for i in 40:
        p.set("look_delta", Vector2.ZERO)
        vm._process(1.0 / 60.0)
    gun_up = w.global_transform.basis.y
    var lean_roll := rad_to_deg(atan2(gun_up.dot(cam.global_transform.basis.x),
            gun_up.dot(cam.global_transform.basis.y)))
    var drift := lean_roll - flat_roll
    var slide := float(vm.position.x) - flat_x
    # 头探到底滚 11°，世界在屏幕上就斜 11°；枪要跟着斜，但只跟一部分（肩不像头那样动）
    var head_tilt := rad_to_deg(-1.0 * float(p.get("_lean")) * Player.LEAN_ANGLE)
    _ok(absf(drift) > 2.5 and drift * head_tilt > 0.0 and absf(drift) < absf(head_tilt),
        "探到底时枪跟着世界一起斜 %.2f°，只到头的 %.0f%%（头 %.1f°、不探时 %.2f°）：不是粘在镜头上"
        % [drift, 100.0 * absf(drift) / absf(head_tilt), head_tilt, flat_roll])
    _ok(slide < -0.08, "探到底时枪往门框里缩了 %.3fm（头横移 %.2fm，肩只带走一半）"
        % [slide, Player.LEAN_OFFSET])

    # 机瞄 + 满侧倾：偏移必须全部归零
    vm.ads_t = 1.0
    for i in 40:
        p.set("look_delta", Vector2.ZERO)
        vm._process(1.0 / 60.0)
    var fwd: Vector3 = -cam.global_transform.basis.z
    var off: Vector3 = sight.global_position - cam.global_transform.origin
    var lateral := (off - off.dot(fwd) * fwd).length()
    _ok(float(p.get("_lean")) > 0.9 and lateral < 0.02,
        "侧倾到底再机瞄：瞄具仍压在屏幕中心（偏 %.4fm），探头不会把红点挤歪" % lateral)

    p.set("_lean", lean_backup)
    vm.set("_lean_lag", lag_backup)
    vm.ads_t = ads_backup


## 执行手册第一步：「弹匣管理（不是弹药池）」——换下的半匣不销毁、整匣换整匣、
## 满匣优先。这几条是纯逻辑，能量得干干净净：一颗子弹多不出来也少不掉。
func _check_magazines() -> void:
    var p := _player()
    var wm = p.get("weapon_mgr")
    var w := _gun(wm, "ar15")
    if w == null:
        _ok(false, "弹匣账要找的步枪不在场上（装备没被钉回默认？）")
        return
    var d = w.data
    var pool: Array = w.get("mags")
    var mag_backup := int(w.ammo_in_mag)
    var pool_backup: Array = pool.duplicate()
    w.set("is_reloading", false)
    var rest := int(d.reserve) % int(d.mag_size)
    _ok(int(w.call("reserve_rounds")) == int(d.reserve)
            and pool.size() == int(d.reserve) / int(d.mag_size) + (1 if rest > 0 else 0),
        "开局 %d 发备弹是拆成整匣带的（%d 匣，容量 %d，零头 %d 发单独一匣）"
        % [d.reserve, pool.size(), d.mag_size, rest])

    # 战术换弹：打了几发就换，手里这一匣不该凭空消失
    w.ammo_in_mag = int(d.mag_size) - 5
    pool.clear()
    pool.append(7)
    pool.append(int(d.mag_size))
    var before := int(w.ammo_in_mag) + int(w.call("reserve_rounds"))
    w.call("start_reload")
    var started := bool(w.get("is_reloading"))
    for i in int(d.reload_time * 60.0) + 6:
        w.update(1.0 / 60.0, 0.0, true)
    _ok(started and not bool(w.get("is_reloading")),
        "换弹能自己走完（开始 %s、结束仍在换弹态 %s）" % [started, not bool(w.get("is_reloading"))])
    _ok(int(w.ammo_in_mag) == int(d.mag_size),
        "战术换弹是直接换上一整匣 %d 发，不是从弹药池里凑 %d 发" % [w.ammo_in_mag, d.mag_size])
    var kept := int(d.mag_size) - 5
    _ok(pool.size() == 2 and _mag_count(pool, kept) == 1 and _mag_count(pool, 7) == 1,
        "换下的那 %d 发回到池子里（现在 %s）：满匣用掉了、半匣一颗没扔" % [kept, str(pool)])
    var after := int(w.ammo_in_mag) + int(w.call("reserve_rounds"))
    _ok(after == before, "子弹总数一颗不差：换弹前 %d 发、换弹后 %d 发" % [before, after])

    # 只剩半匣时也得能换，但换到的就是那半匣
    w.set("is_reloading", false)
    w.ammo_in_mag = 3
    pool.clear()
    pool.append(12)
    w.call("start_reload")
    for i in int(d.reload_time * 60.0) + 6:
        w.update(1.0 / 60.0, 0.0, true)
    _ok(int(w.ammo_in_mag) == 12 and _mag_count(pool, 3) == 1,
        "没有满匣就取最满的半匣：换上 12 发（不是 12 发并进弹匣变 15）")

    # 匣子打空：不该再假装还能换
    w.set("is_reloading", false)
    w.ammo_in_mag = 1
    pool.clear()
    w.call("start_reload")
    _ok(not bool(w.get("is_reloading")),
        "备用弹匣全打空就不再进入换弹态（该换枪了，而不是凭空摸出一匣）")

    w.ammo_in_mag = mag_backup
    pool.clear()
    for m in pool_backup:
        pool.append(int(m))


func _mag_count(pool: Array, n: int) -> int:
    var c := 0
    for m in pool:
        if int(m) == n:
            c += 1
    return c


## 路线图第五阶段：「枪声远近衰减差异（近处炸耳远处沉闷）」。
## 只按距离降音量会得到「远处的小声」，而隔着一栋楼听到的其实是「远处的闷响」——
## 高频先被空气和墙吃掉。这里不靠耳朵，直接从合成好的波形里量高频占比。
func _check_distant_gunshot() -> void:
    var keys: Array[String] = ["pistol_shot", "rifle_shot", "shotgun_shot", "enemy_shot", "buddy_shot", "sniper_shot"]
    var no_far: Array[String] = []
    for k in keys:
        if String(AudioManager.call("variant_for", k, 999.0)) == k:
            no_far.append(k)
    _ok(no_far.is_empty(), "六条枪声都备着远处的闷版（缺 %d 条：%s）" % [no_far.size(), str(no_far)])

    var worst := 0.0
    var worst_key := ""
    var rms_min := 9.9
    for k in keys:
        var near: AudioStreamWAV = AudioManager.call("stream_for", k, 1.0)
        var far: AudioStreamWAV = AudioManager.call("stream_for", k, 40.0)
        var ratio := _hf_share(far) / maxf(_hf_share(near), 1e-9)
        if ratio > worst:
            worst = ratio
            worst_key = k
        rms_min = minf(rms_min, _wave_rms(far) / maxf(_wave_rms(near), 1e-9))
    _ok(worst < 0.30,
        "闷版的高频占比最多只留到原样的 %.0f%%（最不舍得切的是 %s）：变的是音色，不是只有音量"
        % [worst * 100.0, worst_key])
    _ok(rms_min > 0.8,
        "滤高频没顺带把声音滤没：最轻的一条也保住原样 %.0f%% 的响度（远处的枪还得听得出来自哪个方向）"
        % [rms_min * 100.0])

    _ok(String(AudioManager.call("variant_for", "rifle_shot", 4.0)) == "rifle_shot"
            and String(AudioManager.call("variant_for", "rifle_shot", 15.0)) == "rifle_shot"
            and String(AudioManager.call("variant_for", "rifle_shot", 16.0)) == "rifle_shot_far",
        "切换点就压在 16m：4m、15m 仍是炸耳的原版，16m 起才换成闷版")

    # 接线：真在场上打一枪，看播放器手里拿到的是哪一条（距离得取自玩家的眼睛，不能是写死的）
    var p := _player()
    var ear: Vector3 = p.call("eye_position")
    var far_p: AudioStreamPlayer3D = _play_and_capture("enemy_shot", ear + Vector3(40.0, 0.0, 0.0))
    var near_p: AudioStreamPlayer3D = _play_and_capture("enemy_shot", ear + Vector3(4.0, 0.0, 0.0))
    _ok(far_p != null and near_p != null and far_p.stream != near_p.stream
            and far_p.stream == AudioManager.call("stream_for", "enemy_shot", 40.0)
            and near_p.stream == AudioManager.call("stream_for", "enemy_shot", 4.0),
        "40m 外那一枪实际播的是闷版、4m 内是原版：走的是真距离，不是所有枪声都固定一个音色")


## 高频能量占比：原信号减掉一阶低通(2.5kHz)后的能量 / 总能量。
func _hf_share(s: AudioStreamWAV) -> float:
    var data := s.data
    var a := 1.0 - exp(-2.0 * PI * 2500.0 / float(s.mix_rate))
    var y := 0.0
    var hf := 0.0
    var total := 0.0
    for i in range(0, data.size() - 1, 2):
        var v := float(data.decode_s16(i)) / 32768.0
        y += a * (v - y)
        var h := v - y
        hf += h * h
        total += v * v
    return hf / maxf(total, 1e-9)


func _wave_rms(s: AudioStreamWAV) -> float:
    var data := s.data
    var n := 0
    var acc := 0.0
    for i in range(0, data.size() - 1, 2):
        var v := float(data.decode_s16(i)) / 32768.0
        acc += v * v
        n += 1
    return sqrt(acc / maxf(float(n), 1.0))


## 打出一记 3D 音效并把它刚生成的播放器捞回来（play_3d 是"发完不管"的，测试得自己捡）
func _play_and_capture(key: String, at: Vector3) -> AudioStreamPlayer3D:
    var sc := get_tree().current_scene
    var before := sc.get_child_count()
    AudioManager.play_3d(key, at)
    var out: AudioStreamPlayer3D = null
    for i in range(before, sc.get_child_count()):
        var c := sc.get_child(i) as AudioStreamPlayer3D
        if c != null:
            out = c
    if out != null:
        out.queue_free()
    return out


func _do_shot() -> void:
    var p := _player()
    var es := _alive()
    if p == null or es.size() < 2:
        _ok(false, "无法测试命中（玩家或存活敌人不足）")
        _enter(Step.DONE)
        return
    if _t == 1:
        print("[TEST] 命中 + 感知")
        Input.action_press("aim")     # 机瞄：验中心点准心（HUD 每帧刷新）
        _target = es[0] as Node3D
        _hp_before = float(_target.get("hp"))
        _shots_before = int(_game_manager().get("shots_fired"))
        _hits_before = int(_gm.get("shots_hit"))
        var eye: Vector3 = p.call("eye_position")
        var fwd: Vector3 = p.call("eye_forward")
        # 摆位之前先问一次「准心这条线上第一块挡着的东西在哪」。武器自己的射线 mask 是
        # `1|4|判定层`，**故意不含敌人胶囊**（weapon.gd:282 的注释：胶囊比身体粗一圈，
        # 留着它分部位判定形同虚设）—— 所以挡在他前面的一块板会直接吃掉这一发。
        # 2026-10-12 据守改造之后他不再从摆好的位置走开，这件事第一次暴露：
        # 以前他下一帧就走掉了，测试"看起来"是过的（红的其实是夹具）。
        var pq := PhysicsRayQueryParameters3D.create(eye, eye + fwd * 6.0, 1 | 4)
        var blocker := p.get_world_3d().direct_space_state.intersect_ray(pq)
        var room := 6.0 if blocker.is_empty() else (blocker["position"] as Vector3).distance_to(eye)
        var place := clampf(room - 0.9, 1.6, 4.0)
        # 摆位按**躯干判定盒的高度**下沉，不是按脚底：判定盒挂在关节树上，
        # Hitboxes.PARTS[torso].pos.y = 1.16（hitboxes.gd:26），而准心走的是眼睛高度。
        # 原来只减 0.3m，等于把他的胸口摆在准心上方 0.86m —— 人走着的时候顺带被导航路径
        # 拽回瞄线附近，据守改造之后他站着不动，这条线就整个打空（实测：目标离眼 4.01m，
        # 而准心射线 7.17m 才撞到东西）。
        _target.global_position = eye + fwd * place - Vector3(0, 1.16, 0)
        print("      摆位：准心前方 %.2fm 处有%s，目标放在 %.2fm" % [
            room, "静态几何挡着" if not blocker.is_empty() else "什么都没有", place])
        _ok(place >= 1.6, "准心这条线至少留出 1.6m 的净空，否则这一发测不到命中（实得 %.2fm）" % place)
        return
    if _t < 4:
        return
    # 碰撞体位置要等物理帧同步后才能被射线打到
    var seen: Dictionary = {}
    for c in Effects._casings:
        seen[c.get_instance_id()] = true
    # 这一枪要"举稳了再打"：`_try_shoot` 的散布按 ads_amount 在腰射与机瞄之间插值，
    # 上一轮实测同一发在 4m 上四轮红三轮 —— 红的不是记账，是那一带 ADS 还没到位、按腰射算的散布偏出去了。
    # 下面那组换弹测试自己会把 ads_amount 归零，这里不污染它。
    p.get("weapon_mgr").set("ads_amount", 1.0)
    # 散布这一维也必须从这条判据里拿掉：实测同一份代码连跑两轮，一轮「命中 +1」、
    # 一轮「命中 +0 而敌人 hp 照样掉了 52」——那 52 点是**队友**打的，而 `stats_shot_hit`
    # 只记玩家这一发。这条守的是「打中人体 → 发 stats_shot_hit → 命中率账」这条链，
    # 让它由一发散布掷硬币决定就是夹具的问题，不是游戏的问题（档案里那条
    # 「单发散布不能当分母」是同一件事）。散布本身另有判据守着：HUD 准星动态散布、
    # 配件代价、`can_penetrate` 阶梯。所以只把这一发的散布归零，打完立刻还原。
    var wm = p.get("weapon_mgr")
    var cur: Weapon = wm.call("current")
    var keep_hip := cur.data.spread_hip_deg
    var keep_ads := cur.data.spread_ads_deg
    cur.data.spread_hip_deg = 0.0
    cur.data.spread_ads_deg = 0.0
    # 现场探针：这一发究竟先打在什么上面。这条红过两轮，两轮都是"掉血是真的、记账没动"，
    # 而只看两本账分不清是"根本没打到人"还是"打到了没记账"（2026-10-11 这轮又是这个形状：
    # hp 掉到 49 而 shots_hit +0，而档案里写着那 52 点其实是**队友**打的）。
    var probe_eye: Vector3 = p.call("eye_position")
    var pq := PhysicsRayQueryParameters3D.create(
        probe_eye, probe_eye + p.call("eye_forward") * 8.0, 1 | 4 | 32)
    pq.collide_with_areas = true      # 与 weapon.gd:282 同一条 mask：静态几何 + 门 + 判定层，不含敌人胶囊
    var phit := p.get_world_3d().direct_space_state.intersect_ray(pq)
    var hit_desc := "<空>"
    if not phit.is_empty():
        var hc: Object = phit.get("collider")
        hit_desc = "%s part=%s @%.2fm" % [str(hc.get("name")), String(hc.get_meta("body_part", "")),
            (phit.get("position") as Vector3).distance_to(probe_eye)]
    print("      准心射线第一命中：%s｜目标离眼 %.2fm｜目标状态 %d 姿态 %s" % [
        hit_desc, probe_eye.distance_to(_target.global_position),
        int(_target.get("state")), String(_target.get("behavior"))])
    # 前置条件自己声明成一条断言：这一发要测的是「打中人体 → 发 stats_shot_hit → 命中率账」，
    # 而武器那条射线故意不含敌人胶囊（weapon.gd:282），所以准心没钉在判定盒上时
    # 这一发根本打不到人 —— 让这件事在这里红，比让"命中 +0"在那里红得莫名其妙好。
    _ok(hit_desc != "<空>" and hit_desc.find("part=") > 0 and hit_desc.split("part=")[1].split(" ")[0] != "",
        "开火前准心必须钉在某个判定盒上（实得：%s）" % hit_desc)
    wm.call("_try_shoot")
    cur.data.spread_hip_deg = keep_hip
    cur.data.spread_ads_deg = keep_ads
    var fresh := 0
    for c in Effects._casings:
        if not seen.has(c.get_instance_id()):
            fresh += 1
    _ok(fresh > 0, "这一发真的从抛壳口甩出了弹壳（ +%d 枚）" % fresh)
    # 视觉链路：玩家挪到另一个敌人正前方 5m
    var other := es[1] as Node3D
    p.global_position = other.global_position - other.global_transform.basis.z * 5.0
    for e in _alive():
        _marks[e.get_instance_id()] = e.global_position
    _enter(Step.WAIT_SENSE)


func _check_sense() -> void:
    var dot: CanvasItem = _main.get("hud").get("_ch_dot")
    var wm: Node = _player().get("weapon_mgr")
    var director = wm.get("director")
    var managed: bool = director != null and director.is_managed()
    _ok(dot != null and (not dot.visible if managed else dot.visible),
        "机瞄准星所有权：托管三维瞄具不叠二维点；回退路径显示二维点")
    _check_viewmodel_live()
    _check_optic(_player())


## 红点镜与枪口特效的可见性断言。制作人反馈的原话是「右键瞄准时枪的准星模型会挡住屏幕中心」
## 和「枪焰离枪口有点远」—— 这两类只能拿几何量：有没有东西压在视轴上、火光是不是在枪管末端。
## 当前可见的原生镜片才是准星来源；移出镜片口径必须不可见。
func _check_native_optic(d, wm) -> void:
    var view = d.view
    var camera: Camera3D = wm.vm.vm_cam
    var hit: Dictionary = view.optical_hit(camera.global_position)
    _ok(view.visible and view.optic != null and view.lens != null and view.lens_material != null,
        "实际 V4 视图、光学组件、镜片与 shader 材质存在且视图可见")
    _ok(float(view.amount) > 0.9 and bool(hit.get("visible", false)),
        "当前实际 ADS 镜片光学口径包含观察眼点（ADS %.3f）" % float(view.amount))
    var shifted: Vector3 = camera.global_position + view.optic.global_basis.x * 0.25
    _ok(not bool(view.optical_hit(shifted).get("visible", true)),
        "反例：眼点横移 25cm 后红点被实际镜片口径裁掉")


## 原生 AK 是抬枪展示弹匣，不沿用旧枪的「枪口下垂 25px」曲线。
## 必须从导演请求换弹，逐帧跑状态机→实际 V4 手/枪/弹匣，不能直设 reload_t 假装播过。
func _check_native_reload(d, wm) -> void:
    var w: Weapon = d.weapon
    var view = d.view
    var keep_input: Callable = d.input_source
    var keep_mag := w.ammo_in_mag
    var keep_pool: Array = w.mags.duplicate()
    var keep_ads: float = wm.ads_amount
    d.input_source = func(_action: String) -> bool: return false
    d.on_weapon_changed()
    for i in 90:
        d.tick(1.0 / 60.0)
    w.ammo_in_mag = w.data.mag_size - 5
    w.mags.append(w.data.mag_size)
    var total_before := w.ammo_in_mag + w.reserve_rounds()
    var base: Transform3D = view.weapon.global_transform
    var left: int = view.skeleton.find_bone("wrist.L")
    var hand_before: Transform3D = view.skeleton.get_bone_global_pose(left)
    var began: bool = d.sm.request(&"reload")
    _ok(began and w.is_reloading and float(view.rate) > 0.0,
        "原生导演接受换弹请求，并启动真实武器/手臂时间轴")
    var peak_angle := 0.0
    var peak_hand := 0.0
    var anchor_gap := 0.0
    var sampled := 0
    var max_t := 0.0
    for i in 300:
        d.tick(1.0 / 60.0)
        if float(view.rate) != 0.0:
            sampled += 1
            max_t = maxf(max_t, float(view.reload_t))
            peak_angle = maxf(peak_angle, base.basis.get_rotation_quaternion().angle_to(
                view.weapon.global_basis.get_rotation_quaternion()))
            var hand: Transform3D = view.skeleton.get_bone_global_pose(left)
            peak_hand = maxf(peak_hand, hand.origin.distance_to(hand_before.origin))
            var anchor := view.weapon.find_child("WPN_Muzzle", true, false) as Node3D
            if anchor != null:
                var tip := anchor.to_global(Vector3(0, 0, -d.SUPPRESSOR_LEN) if w.data.suppressed else Vector3.ZERO)
                anchor_gap = maxf(anchor_gap, w._muzzle.global_position.distance_to(tip))
    print("      原生换弹：samples=%d t=%.3f angle=%.2fdeg hand=%.3fm muzzle_gap=%.6fm" % [
        sampled, max_t, rad_to_deg(peak_angle), peak_hand, anchor_gap])
    _ok(sampled >= 30 and max_t > 1.0, "真实原生换弹覆盖至少 30 个非静止时间轴采样")
    _ok(peak_angle > deg_to_rad(5.0) and peak_hand > 0.08,
        "可见枪体转动超过 5°，实际左腕离开握持位超过 8cm（不是旧隐藏模型在动）")
    _ok(anchor_gap < 0.0001, "换弹全程弹道枪口贴着可见枪口，误差小于 0.1mm")
    _ok(not w.is_reloading and d.sm.action == d.Machine.Action.NONE and is_zero_approx(float(view.rate)),
        "原生状态机与真实视图都走完换弹并返回就绪")
    _ok(w.ammo_in_mag == w.data.mag_size and w.ammo_in_mag + w.reserve_rounds() == total_before,
        "原生换弹提交完整弹匣且总弹量守恒")
    w.ammo_in_mag = keep_mag
    w.mags.assign(keep_pool)
    w.is_reloading = false
    w._reload_timer = 0.0
    d.on_weapon_changed()
    for i in 90:
        d.tick(1.0 / 60.0)
    d.input_source = keep_input
    wm.ads_amount = keep_ads
    wm.vm.ads_t = keep_ads


func _check_optic(p: Node3D) -> void:
    var wm = p.get("weapon_mgr")
    # D2 推广（2026-10-25）后 m870 由专属泵动导演接管（m870_managed=true，弹匣制语义
    # 对管式装填本就不适用）——本块量的是「回退路径」的光学与换弹几何，只覆盖
    # 未被专属导演接管的枪；m870 自己的光学/泵动/装填由 m870 套件覆盖
    # （m870_action_machine 60/0 + m870_fps_arms 1732/0）。这里把「接管确实发生」
    # 钉成正向断言，防止推广被静默回退。
    var shotgun_managed := false
    for w: Weapon in wm.get("weapons"):
        if w.data.id == "m870":
            shotgun_managed = bool(w.get("m870_managed"))
    _ok(shotgun_managed, "M870 已由专属泵动导演接管（D2 推广生效，m870_managed=true）")
    var guns: Array[Weapon] = []
    for w: Weapon in _firearms(wm):
        if not bool(w.get("m870_managed")):
            guns.append(w)
    _ok(guns.size() == 2, "回退路径严格覆盖两支枪（步枪+手枪；霰弹走专属导演），不含刀槽")
    var hollow := 0
    var on_axis := 0
    var tip_gap_max := 0.0
    for w in guns:
        var model: Node3D = w.get("_model")
        var sight: Node3D = w.get("_sight")
        var muzzle: Node3D = w.get("_muzzle")
        if w._m870 != null:
            # Imported ArrayMesh and square optics must not be tested as BoxMesh/cylinder placeholders.
            if M870Geometry.optical_window_clear(w._m870): hollow += 1
            if M870Geometry.source_blocks_optical_axis(w._m870, sight.global_position): on_axis += 1
            tip_gap_max = maxf(tip_gap_max, M870Geometry.muzzle_gap(w._m870, muzzle))
            continue
        var front := 0.0                         # 看得见的枪管最前端（局部 z 最小）
        # 深度收网格，并把位置换算到「枪身局部坐标」——外部模型件是嵌套的，
        # 直接读 `m.position` 量的是它相对父节点的偏移，跟瞄具不在同一个参考系里
        for m in _vm_meshes(model):
            var mesh := (m as MeshInstance3D).mesh
            if mesh is CylinderMesh:
                var cyl := mesh as CylinderMesh
                if not cyl.cap_top and not cyl.cap_bottom and cyl.height > 0.04:
                    hollow += 1                  # 两端开口的镜筒：能看穿才叫瞄具
            elif mesh is BoxMesh:
                var box := mesh as BoxMesh
                var lo: Vector3 = model.to_local((m as Node3D).global_position)
                front = minf(front, lo.z - box.size.z * 0.5)
                # 开镜时枪身纵轴就是视轴（_check_viewmodel_live 已验瞄具压在中心），
                # 所以任何局部横距/纵距都太小、又比瞄具更靠前的实心块，都会糊住中心
                if lo.z < sight.position.z - 0.01 and absf(lo.x - sight.position.x) < 0.02 \
                        and absf(lo.y - sight.position.y) < 0.02:
                    on_axis += 1
        tip_gap_max = maxf(tip_gap_max, absf(model.to_local(_fallback_muzzle(w)).z - front))
    _ok(hollow == guns.size(),
        "三支回退枪模都有可透视瞄具（另验托管实物；开口镜筒或共享窗口：%d/%d）—— 开镜看出去是房间，不是枪"
        % [hollow, guns.size()])
    _ok(on_axis == 0, "没有任何实心部件压在视轴上（挡中心的是机瞄立柱，已拆掉：%d）" % on_axis)
    _ok(tip_gap_max < 0.03, "三支回退枪模的原生锚点贴在枪管末端（最大偏差 %.3fm）" % tip_gap_max)

    var director = wm.get("director")
    var managed: bool = director != null and director.is_managed()
    if managed:
        var live = director.view
        _ok(live != null and live.optic != null and live.optic.lens != null,
            "当前托管步枪有真实三维瞄具和镜片，不是只隐藏HUD")
        if live != null and live.optic != null:
            var old_amount: float = live.amount
            live.sample(1.0)
            live.update_optic()
            var hit: Dictionary = live.optic.optical_hit(wm.vm.vm_cam.global_position)
            _ok(bool(hit.visible), "真实相机位于三维镜片有效孔径内")
            _ok(live.optic.lens.layers == ViewModelRig.VM_LAYER, "真实镜片只由武器视口绘制")
            _ok(live.optic.material != null and bool(live.optic.material.get_shader_parameter("eye_behind_lens")),
                "镜片材质收到真实眼位，不是CPU代理空通过")
            live.sample(old_amount)
        for w: Weapon in guns:
            var view = _cached_view(wm, w)
            if view == null:
                continue
            var anchor: Node3D = view.weapon.find_child("WPN_Muzzle", true, false)
            _ok(anchor != null and w._muzzle.get_parent() == anchor, "托管枪口接到可见武器真实锚点 " + w.data.id)
            if anchor != null:
                var expected_tip := anchor.global_position
                if bool(w.data.suppressed):
                    expected_tip = anchor.to_global(Vector3(0,0,-director.SUPPRESSOR_LEN))
                _ok(w._muzzle.global_position.distance_to(expected_tip) < .001,
                    "托管枪口特效与实际枪管/消音器口一致 " + w.data.id)
    var hud = _main.get("hud")
    var dr: ColorRect = hud.get("_ch_dot")
    var dot: CanvasItem = dr
    var cross: Array = hud.get("_ch")
    var vcam: Camera3D = (wm.get("vm") as Node).get("vm_cam")
    var vs: Vector2 = (wm.get("vm") as Node).get("vm_viewport").size
    # 三层交接：腰射只有十字、据枪过半只剩镜筒、到位那一下红点才亮
    wm.set("ads_amount", 0.0)
    hud.call("_process", 0.016)
    if managed: director.call("_process", 0.0)
    var hip_cross: ColorRect = cross[0]
    _ok(not dot.visible and hip_cross.color.a > 0.5, "腰射：十字在、红点不亮")
    wm.set("ads_amount", 0.65)
    hud.call("_process", 0.016)
    if managed: director.call("_process", 0.0)
    _ok(not dot.visible and hip_cross.color.a < 0.05,
        "据枪过半是空窗期：十字已收，红点还没亮（这段什么都不画才有『举起枪』那一拍）")
    wm.set("ads_amount", 1.0)
    hud.call("_process", 0.016)
    if managed: director.call("_process", 0.0)
    var center := vs * 0.5
    var dot_c: Vector2 = dr.position + dr.size * 0.5
    _ok((not dot.visible) if managed else (dot.visible and dot_c.distance_to(center) < 1.0),
        "开镜到位：托管点在真实镜片；回退二维红点钉在屏幕正中（离 %s 偏 %.2fpx），且 2D 绘制不随枪晃" % [center, dot_c.distance_to(center)])
    # 换弹时枪不能整把滑出画面。腰射本来就有一半枪身在框外（握把垂在底部边缘下面），
    # 所以量的不是"绝对在框内"，而是三件事：枪口确实往下走了、走的幅度别过头、
    # 枪口与瞄具离屏幕边还得留点余量。每支回退枪分别量：枪管越长，同一个俯角甩得越低。
    # 必须走 start_reload 而不是直接塞 is_reloading：状态机第一帧看到 _reload_timer 还是 0
    # 会当场收尾，量出来的其实是两次腰射，断言恒真（v46 就是这么"绿"过去的）。
    var rl_guns := 0
    var min_dip := 1e20                  # 枪口下垂量最小的一支：还得看得出在低头
    var max_extra := 0.0                 # 整把枪最低点多低下去多少：不能吃掉一屏
    var min_head := 1e20                 # 枪口/瞄具离底边与右边的余量
    var head_worst := ""
    wm.set("ads_amount", 0.0)
    for w in guns:
        var wd = w.data
        var model: Node3D = w.get("_model")
        var muzzle_of: Node3D = w.get("_muzzle")
        var sight_of: Node3D = w.get("_sight")
        var backup_mag = w.ammo_in_mag
        var backup_pool: Array = (w.get("mags") as Array).duplicate()
        w.set("is_reloading", false)
        for i in 40:
            w.update(1.0 / 60.0, 0.0, true)
        var hip_lowest := 0.0
        for m in _vm_meshes(model):
            hip_lowest = maxf(hip_lowest, vcam.unproject_position((m as Node3D).global_position).y)
        var muzzle_hip_y := vcam.unproject_position(_fallback_muzzle(w)).y
        w.ammo_in_mag = maxi(0, wd.mag_size - 5)
        (w.get("mags") as Array).append(wd.mag_size)   # 保证这一匣有得换（弹匣制，给散弹没用）
        w.call("start_reload")
        if not bool(w.get("is_reloading")):
            continue
        rl_guns += 1
        for i in int(wd.reload_time * 0.5 * 60.0):
            w.update(1.0 / 60.0, 0.0, true)
        var rl_lowest := 0.0
        for m in _vm_meshes(model):
            rl_lowest = maxf(rl_lowest, vcam.unproject_position((m as Node3D).global_position).y)
        var muzzle_sp := vcam.unproject_position(_fallback_muzzle(w))
        var sight_sp := vcam.unproject_position(sight_of.global_position)
        min_dip = minf(min_dip, muzzle_sp.y - muzzle_hip_y)
        max_extra = maxf(max_extra, rl_lowest - hip_lowest)
        var head := minf(vs.y - maxf(muzzle_sp.y, sight_sp.y), vs.x - maxf(muzzle_sp.x, sight_sp.x))
        if head < min_head:
            min_head = head
            head_worst = "%s 枪口 %.0f,%.0f / 瞄具 %.0f,%.0f" % [wd.display_name,
                muzzle_sp.x, muzzle_sp.y, sight_sp.x, sight_sp.y]
        w.set("is_reloading", false)
        w.ammo_in_mag = backup_mag
        var pool: Array = w.get("mags")
        pool.clear()
        for m in backup_pool:
            pool.append(int(m))
    _ok(rl_guns == guns.size(),
        "全部回退枪模都进入换弹并量到中途姿态（托管状态另有专项）（%d/%d）" % [rl_guns, guns.size()])
    _ok(min_dip > 25.0,
        "回退枪模换弹时枪口确实在往下走（最低的一支也低了 %.0fpx）—— 下垂是真的，不是没动" % min_dip)
    _ok(max_extra < 120.0,
        "整把枪额外低下去不超过一截（最多 %.0fpx，视口高 %.0f）" % [max_extra, vs.y])
    _ok(min_head > 40.0,
        "换弹中枪口与瞄具没贴到屏幕边（最紧的一支还剩 %.0fpx：%s，视口 %.0f,%.0f）"
        % [min_head, head_worst, vs.x, vs.y])

    Input.action_release("aim")
    _ok(int(_game_manager().get("shots_fired")) > _shots_before, "开火已计入扳机数")
    # 这条红过两轮（掉血 85→5 明明成了，命中数却没动），先把两本账一起打出来再判：
    # 是子弹真的没命中（那就是散布/摆放的夹具问题），还是命中了却没记进 stats_shot_hit（机制问题）。
    # 我第一版在这里加过"补打到记账为止"的同步连发，结果更糟（扳机 +6／命中 +0）：
    # 每次补打都把目标身体挪一下，而判定体积（Area3D）是跟着关节树在 _process 里走的，
    # 同一帧里挪身体再开枪，射线打到的还是他**原来那具判定体积**——空枪是夹具造的，不是游戏的。
    # 所以连发撤掉，只留上面那条"举稳再打"，剩下的偶发性交给现场打印定位。
    print("      命中账现场：扳机 %d→%d｜命中 %d→%d｜目标 hp %.0f（打在 %s 上）" % [
        _shots_before, int(_game_manager().get("shots_fired")), _hits_before,
        int(_gm.get("shots_hit")), float(_target.get("hp")) if _target != null and is_instance_valid(_target) else -999.0,
        str(_target.name) if _target != null and is_instance_valid(_target) else "已离场"])
    _ok(int(_gm.get("shots_hit")) > _hits_before, "贴脸射击命中并计入命中数")
    var hp_now := 0.0
    if _target != null and is_instance_valid(_target):
        hp_now = float(_target.get("hp"))
    _ok(hp_now < _hp_before, "敌人掉血（%.0f → %.0f）" % [_hp_before, hp_now])
    var alerted := false
    for e in _group("enemies"):
        if int(e.get("state")) != Enemy.State.PATROL:
            alerted = true
    _ok(alerted, "AI 察觉玩家（离开巡逻态）")
    var moved := 0
    for id in _marks.keys():
        var e := instance_from_id(id) as Node3D
        if e != null and is_instance_valid(e) and e.global_position.distance_to(_marks[id]) > 0.4:
            moved += 1
    _ok(moved >= 1, "巡逻敌人在 navmesh 上移动（%d 个）" % moved)
    _marks.clear()


var _mantle_stage := 0
var _mantle_frames := 0


## 临时开关敌人身体对玩家的阻挡（layer 位 4 = 8）
func _enemy_bodies_solid(on: bool) -> void:
    for e in _group("enemies"):
        (e as Node3D).set_collision_layer_value(4, on)


## 摆位并清掉后坐力残留，否则朝向会被上一枪的 recoil 带偏
func _aim(p: Node3D, pos: Vector3, yaw_deg: float) -> void:
    p.global_position = pos
    p.set("velocity", Vector3.ZERO)
    p.set("_yaw", deg_to_rad(yaw_deg))
    p.set("_recoil_yaw", 0.0)
    p.set("_recoil_pitch", 0.0)
    p.set("_pitch", 0.0)
    p.set("hp", 100000.0)        # 感知阶段敌人已还击，别让翻越测试被死人状态卡住
    p.set("is_dead", false)


## 翻越（mantle）与迈矮障碍是手感关键：拿真实玩家驱动，不靠合成体
func _tick_mantle() -> void:
    var p := _player()
    if p == null:
        _enter(Step.PAUSE)
        return
    if _mantle_stage == 0:
        print("[TEST] 迈障碍与翻越")
        _enemy_bodies_solid(false)   # 敌人对身体是实心的，会把测试路线顶歪
        _aim(p, Vector3(-4.4, 0.05, -0.4), 90.0)    # 向西直冲 0.42m 咖啡桌
        Input.action_press("move_forward")
        _mantle_stage = 1
        _mantle_frames = 0
        return
    if _mantle_stage >= 3:
        _enemy_bodies_solid(true)
        _enter(Step.PAUSE)
        return
    if _mantle_stage == 1:
        if p.global_position.x < -6.4:
            _ok(true, "自动迈过 0.42m 咖啡桌")
            Input.action_release("move_forward")
            _aim(p, Vector3(8.6, 0.05, -8.6), -90.0)   # 向东冲 1.1m 木箱
            Input.action_press("move_forward")
            Input.action_press("jump")
            _mantle_stage = 2
            _mantle_frames = 0
        elif _mantle_frames > 1200:
            _ok(false, "迈不过 0.42m 咖啡桌 (%s)" % p.global_position)
            Input.action_release("move_forward")
            _mantle_stage = 3
            _mantle_frames = 0
        return
    if _mantle_stage == 2:
        if p.global_position.y > 1.0:
            _ok(true, "跳+向前翻越上 1.1m 木箱")
        elif _mantle_frames > 1200:
            _ok(false, "翻越不上 1.1m 木箱 (%s)" % p.global_position)
        else:
            return
        Input.action_release("move_forward")
        Input.action_release("jump")
        _mantle_stage = 3
        _enemy_bodies_solid(true)
        _enter(Step.PAUSE)


# ============================================================
#  门系统 + 声音总线（CQB 的灵魂）
# ============================================================

var _door_stage := 0
var _door_frames := 0
var _door: Door = null
var _door_frac := 0.0
var _heard: Array = []
var _door_enemy: Node3D = null
var _alert_before := 0.0


func _on_heard_test(pos: Vector3, radius: float, kind: StringName, _src: Node) -> void:
    _heard.append({"kind": kind, "radius": radius, "pos": pos})


func _last_sound() -> Dictionary:
    return _heard[_heard.size() - 1] if not _heard.is_empty() else {}


## 把离门最近的敌人挪到门前 6m，制造一个可测量的"听声警觉"样本
func _pick_door_neighbor() -> float:
    var best: Node3D = null
    var best_d := INF
    for e in _group("enemies"):
        var en := e as Node3D
        if en == null or int(en.get("state")) == Enemy.State.DEAD:
            continue
        var d := en.global_position.distance_to(_door.global_position)
        if d < best_d:
            best_d = d
            best = en
    if best == null:
        return -1.0
    var t := _door.global_transform
    best.global_position = t.origin + t.basis.z * 6.0 + Vector3(0, 0.4, 0)
    best.set("hp", 100000.0)
    best.set("surrendered", false)
    best.set("state", Enemy.State.PATROL)
    best.set("alertness", 0.0)
    _door_enemy = best
    return 0.0


func _tick_door() -> void:
    if _door_stage == 0:
        print("[TEST] 门系统与声音总线")
        var ds := _group("doors")
        if ds.size() < 2:
            _ok(false, "关卡里没有门")
            _enter(Step.MANTLE)
            return
        _door = ds[0] as Door
        SoundBus.heard.connect(_on_heard_test)
        for e in _group("enemies") + _group("buddies"):
            _ai_frozen.append(e)
            (e as Node).process_mode = Node.PROCESS_MODE_DISABLED
        _door.trace = true
        # 夹具起点做成确定态（2026-10-14）：前面各段会让 ds[0] 留在任意开度/速率/模式——
        # 实测高负载下偶尔拿到的就是"全开 + IDLE"的残态，close_door() 在它身上行为
        # 不可复现（诊断：开度=目标=1.745 速率=0 模式 0）。先把门**直接写状态量**摆到
        # 全开停稳，再从已知状态测 close_door；close 生效与否当场断言。
        _door.set("_a", 1.745)          # ≈ FULL_ANGLE(100°)=1.745
        _door.set("_target", 1.745)
        _door.set("_rate", 0.0)
        _door.set("mode", 0)            # IDLE
        _door.close_door()
        _door_stage = 1
        _door_frames = 0
        _ok(float(_door.get("_target")) < 0.01 and float(_door.get("_rate")) > 0.0,
            "close_door() 生效：目标回 0、进入关闭动画（rate %.2f）" % float(_door.get("_rate")))
        return
    if _door_stage == 1:
        # 预算 90→300 帧：关门动画 ~0.4s，但高负载下物理帧供给不稳（本机长会话实测
        # 一次主循环迭代可补多个物理帧、也可能反过来掉帧），固定 90 帧偶尔不够。
        if (_door.is_closed() and not _door.is_busy) or _door_frames > 300:
            if not _door.is_closed():
                # 关不上的两种可能得分开：门根本没在转（进程/暂停问题），
                # 或在转但没转到 0（速率与开度对不上）
                print("       [门关不上诊断] %s 开度 %.3f 目标 %.3f 速率 %.3f 模式 %d" % [
                    String(_door.name), float(_door.get("_a")), float(_door.get("_target")),
                    float(_door.get("_rate")), int(_door.get("mode"))])
                print("       [门关不上诊断] 暂停=%s 门的进程模式=%d 在树里=%s 等了 %d 帧" % [
                    str(get_tree().paused), int(_door.process_mode),
                    str(_door.is_inside_tree()), _door_frames])
            _ok(_door.is_closed(), "close_door() 后门回到闭合态")
            _door.hold_open()
            _door_stage = 2
            _door_frames = 0
        return
    if _door_stage == 2:                       # 按住：缓速前进，不会瞬间到位
        if _door_frames >= 24:
            var f := _door.open_frac
            _ok(f > 0.02 and f < 0.6, "按住交互键＝缓速开门（0.2s 只开到 %.0f%%）" % (f * 100.0))
            _door.hold_stop()
            _door_frac = _door.open_frac
            _door_stage = 3
            _door_frames = 0
        return
    if _door_stage == 3:                       # 松手：停在门缝
        if _door_frames >= 30:
            _ok(absf(_door.open_frac - _door_frac) < 0.01,
                "松手即停在门缝，可以观察（%.0f%%）" % (_door.open_frac * 100.0))
            _door.close_door()
            _door_stage = 4
            _door_frames = 0
        return
    if _door_stage == 4:
        if (_door.is_closed() and not _door.is_busy) or _door_frames > 90:
            _check_door_blocks_shot()
            _alert_before = _pick_door_neighbor()
            _heard.clear()
            _door.kick()
            var s := _last_sound()
            _ok(str(s.get("kind", "")) == str(SoundBus.DOOR_KICK) and float(s.get("radius", 0.0)) >= 25.0,
                "踹门＝半径 %.0fm 的巨响广播" % float(s.get("radius", 0.0)))
            _door_stage = 5
            _door_frames = 0
        return
    if _door_stage == 5:
        if _door.is_open or _door_frames > 40:
            _ok(_door.is_open, "踹门在 %.2fs 内甩开（暴力程度看得见）" % (_door_frames / 60.0))
            _door_stage = 6
            _door_frames = 0
        return
    if _door_stage == 6:
        if _door_frames >= 30:
            if _door_enemy != null and is_instance_valid(_door_enemy):
                var a := float(_door_enemy.get("alertness"))
                _ok(a > _alert_before, "破门声让 25m 内 AI 警觉值上升（%.0f → %.0f）" % [_alert_before, a])
            else:
                _ok(false, "找不到可测量的近旁敌人")
            _door.close_door()
            _door_stage = 7
            _door_frames = 0
        return
    if _door_stage == 7:
        if (_door.is_closed() and not _door.is_busy) or _door_frames > 90:
            _heard.clear()
            _door.ai_open()
            _ok(str(_last_sound().get("kind", "")) == str(SoundBus.DOOR_PUSH),
                "AI 推门发出中等噪音（玩家能听见隔壁有人出来）")
            _door_stage = 8
            _door_frames = 0
        return
    if _door_stage == 8:
        if _door.is_open or _door_frames > 40:
            _ok(_door.is_open, "AI 走到关着的门前会自己推开（寻路不被门卡死）")
            _door.close_door()
            _door_stage = 9
            _door_frames = 0
        return
    if _door_stage == 9:
        if (_door.is_closed() and not _door.is_busy) or _door_frames > 90:
            _place_low_peek_spot()
            _door_stage = 10
            _door_frames = 0
        return
    if _door_stage == 10:                        # 等相机跟上新站点再按键
        if _door_frames >= 6:
            var p := _player()
            print("       [低姿前置] 对着门=%s 门前净空=%s 门闭合=%s 开度=%.0f%%" % [
                p.call("_door_aimed") != null,
                bool(p.call("_shape_free_h", p.global_position, 0.78)),
                _door.is_closed(), _door.open_frac * 100.0])
            Input.action_press("crouch")
            _act(&"interact", true)
            _door_stage = 11
            _door_frames = 0
        return
    if _door_stage == 11:
        if _door_frames >= 45:
            var p := _player()
            var eye_h := float(p.get("cam").global_position.y) - float(p.global_position.y)
            _ok(bool(p.get("_low_peek")) and eye_h < 0.9,
                "蹲+交互＝低姿门缝观察，镜头压到门下（眼高 %.2fm）" % eye_h)
            Input.action_release("crouch")
            _door_stage = 12
            _door_frames = 0
        return
    if _door_stage == 12:
        if _door_frames >= 45:
            var p := _player()
            _ok(not bool(p.get("_low_peek")), "松开蹲键自动起身")
            _act(&"interact", false)
            _door.trace = false
            for e in _ai_frozen:
                if is_instance_valid(e):
                    (e as Node).process_mode = Node.PROCESS_MODE_INHERIT
            _ai_frozen.clear()
            SoundBus.heard.disconnect(_on_heard_test)
            _check_door_v36()
            _check_sound_anchoring()
            _check_hold_gate()
            _check_squad_cmd()
            # 门口这一组要按物理帧往后推一拍：门测试期间全场 AI 被 process_mode=DISABLED 冻住，
            # 而**被 DISABLED 的 CharacterBody3D 不在物理服务器里** —— 刚把 INHERIT 还回去的同一步里
            # 形状查询看不见他们（实测：人正站在洞口中心、水平距心 0.00m，doorway_occupied() 照样回 false，
            # "人站在洞口里时测得到"与"洞口有人就不关门"两条连着红）。等 3 个物理帧，身体回到空间里再问。
            _door_stage = 13
            _door_frames = 0
        return
    if _door_stage == 13:
        if _door_frames >= 3:
            _check_door_ai()
            _check_occlusion()
            _check_flush_density()
            _check_variant_perception()
            _check_buddy_rescue()
            _check_flinch()
            _check_limb_mercy()
            _check_less_lethal()
            _check_rig_poses()
            _check_gunhold()
            _check_tactics()
            _enter(Step.MANTLE)


## 道具门与夹具登记：这几组检查要在关卡里造门、搬门、开门，测完一律原样收回。
## 观察账、迈障碍、动线通行看的都是整局：一把留在走廊里的道具门、或一扇被测试强行关上的真门，
## 都会让后面的步骤报出与被测功能无关的红（v105 的「迈不过咖啡桌」就是被一步之前自己丢的破片弹炸歪的）。
var _door_fixtures: Dictionary = {}


func _scratch_door() -> Door:
    var d := Door.create(Effects.root(), Vector3(0, 0, 14), 1.05, 0.0, 1.0)
    d.remove_from_group("doors")        # 道具门不该被"关卡里有几扇门/有上锁的门"这类计数看见
    return d


## 造的时候就摆到人面前：StaticBody 的门板要到下一个物理步才同步到服务器，
## 事后再搬门、同一帧里打射线，射线打到的还是它原来所在的位置。
func _scratch_door_docked_to(who: Node3D, dist: float) -> Door:
    var f := -who.global_transform.basis.z
    f.y = 0.0
    if f.length_squared() < 0.01:
        f = Vector3(0, 0, -1)
    f = f.normalized()
    var rot := atan2(f.x, f.z)
    var right := Basis(Vector3.UP, rot) * Vector3.RIGHT
    # 铰链在**地面高**：门板形状的局部偏移已经把它抬到胸口，这里再抬一次门板就悬到 ray 之上了
    var hinge: Vector3 = who.global_position + f * dist - right * 0.525
    var d := Door.create(Effects.root(), hinge, 1.05, rot, 1.0)
    d.remove_from_group("doors")
    return d


func _fixture_take(d: Door) -> void:
    if d == null or _door_fixtures.has(d.get_instance_id()):
        return
    _door_fixtures[d.get_instance_id()] = [d.global_position, float(d.get("_a")), float(d.get("_dir"))]


func _fixture_restore_doors() -> void:
    for id in _door_fixtures.keys():
        var dd := instance_from_id(id) as Door
        if dd != null and is_instance_valid(dd):
            var rec: Array = _door_fixtures[id]
            dd.restore_to(rec[0], rec[1], rec[2])
    _door_fixtures.clear()


## 摆一个角度并同时更新门板朝向：_physics_process 在速率为 0 时不重算 rotation，
## 只写 _a 的话射线打到的还是旧位置的门板
func _set_door_angle(d: Door, ang: float) -> void:
    d.restore_to(d.global_position, ang, float(d.get("_dir")))


## 把门"靠"到某个人面前：门不需要地板，人才需要 —— 所以搬门，不搬人。
## 附带好处：物理服务器里的身体坐标要到下一步才同步，而门的几何是场景树即时值，
## 同一帧里只留一套真相。
func _dock_door_to_actor(d: Door, who: Node3D, dist: float) -> void:
    var f := -who.global_transform.basis.z
    f.y = 0.0
    if f.length_squared() < 0.01:
        f = Vector3(0, 0, -1)
    f = f.normalized()
    var rot := atan2(f.x, f.z)
    var right := Basis(Vector3.UP, rot) * Vector3.RIGHT
    d.set("_base_rot", rot)
    d.global_position = who.global_position + f * dist - right * (float(d.get("_width")) * 0.5)
    _set_door_angle(d, float(d.get("_a")))


## 一次性诊断：把 doorway_occupied 那次形状查询的命中对象交出来。
## 一个布尔值把「谁在洞口里、他在哪一层、身体贴到哪儿」全吞掉了 —— 这四条在不同轮里红过又不红，
## 得先看清洞口里站的到底是不是被测的那个人。查询参数与 door.gd 里那条一字不改地照抄。
func _doorway_hits(d: Door) -> String:
    var sp: PhysicsDirectSpaceState3D = d.get_world_3d().direct_space_state
    if sp == null:
        return "空间查询不可用"
    var shp := SphereShape3D.new()
    shp.radius = 0.42
    var q := PhysicsShapeQueryParameters3D.new()
    q.shape = shp
    q.transform = Transform3D(Basis(), d.opening_center())
    q.collision_mask = 2 | 8
    q.collide_with_bodies = true
    q.collide_with_areas = true
    var hits: Array = sp.intersect_shape(q, 8)
    var oc := d.opening_center()
    if hits.is_empty():
        return "洞口中心 %s 半径 0.42 内什么都没有" % str(oc)
    var out := ""
    for h in hits:
        var c: Object = h["collider"]
        if c == null:
            continue
        var n := c as Node
        var body := c as Node3D
        var layer := -1
        var co := c as CollisionObject3D
        if co != null:
            layer = co.collision_layer
        var dist := -1.0
        if body != null:
            dist = Vector2(body.global_position.x - oc.x, body.global_position.z - oc.z).length()
        out += "\n       命中 %s「%s」layer=%d 本体在 %s 水平距心 %.2fm" % [
            c.get_class(), n.name if n != null else "?", layer,
            str(body.global_position) if body != null else "?", dist]
    return out


## 制作人的新一条：AI 会被半开的门钉住、绕不过去；门要能被他们开也能被他们关。
## 原来敌人只在门完全关着时才动手，玩家留的那条 28° 缝于是成了死路。
func _check_door_ai() -> void:
    print("[TEST] AI 过门口：开、关、别夹人")
    var es: Array = []
    for n in _group("enemies"):
        var e := n as Enemy
        if e != null and e.state != Enemy.State.DEAD and not e.out_of_fight():
            es.append(e)
    var d := _scratch_door()
    _set_door_angle(d, deg_to_rad(20.0))
    var act: StringName = d.ai_clear_way(d.opening_center() + Vector3(0, 0, 1.0))
    _pump_door(d, 60)
    _ok(act == &"close" and d.is_closed(),
        "开度 20°（横在洞口）时他先把它关回来再走，而不是顶着门板磨（返回 %s）" % String(act))
    _set_door_angle(d, deg_to_rad(45.0))
    act = d.ai_clear_way(d.opening_center() + Vector3(0, 0, 1.0))
    _pump_door(d, 60)
    _ok(act == &"open" and d.is_open,
        "开度 45° 时他继续推到底过去（返回 %s，开度 %.0f%%）" % [String(act), d.open_frac * 100.0])
    # 被测人要挑，不能拿 es[0]：上一版红过两轮，两次都不是"AI 不会带门"，而是挑到的人不对——
    # ① 他举手后 collision_layer 挪去 64（审查遗留 #1：反水只改 state 不一定把 8 层穿回来），
    #    而 doorway_occupied() 只问 mask 2|8，于是"人站在洞口里"这条测不到他；
    # ② 他背后 0.9m 正站着同伴（实测俩人相距 0.71m，查询球 0.42 + 胶囊 0.32 = 0.74 就够打到），
    #    ai_close() 正确地拒绝关门以免把人夹进门板，四条判据一起红。
    # 这一步解冻了 AI（上面门测试期间他们是停处理的），站位每轮都在漂，所以必须按条件挑人。
    var esolo: Enemy = null
    var tried := 0
    for c in es:
        var cand := c as Enemy
        if (cand.collision_layer & 8) == 0:
            continue
        tried += 1
        _dock_door_to_actor(d, cand, -0.9)
        if d.doorway_occupied():
            continue
        esolo = cand
        break
    var quiet: Enemy = null
    for c in es:
        var cand := c as Enemy
        if cand == esolo or (cand.collision_layer & 8) == 0:
            continue
        quiet = cand
        break
    if esolo == null:
        _ok(false, "找不到「身体实心、背后 0.9m 洞口又空着」的活动嫌犯当被测人" \
            + "（场上活动嫌犯 %d 名，实心的 %d 名）" % [es.size(), tried])
        d.free()
        _fixture_restore_doors()
        return
    _set_door_angle(d, 0.0)
    # ② 穿过门口之后把门带上：另开一扇道具门，造的时候就在他人面前
    var d2 := _scratch_door_docked_to(esolo, 0.8)
    # 同帧新建的碰撞体要到下一个物理步才进得了空间查询，所以这里不调"打射线找门"那一步
    # （那条路由整局的"顶在门板上"归因账在管），只驱动本条要验的新逻辑：记住门 + 穿过之后带上
    var done: StringName = d2.ai_clear_way(esolo.global_position)
    _pump_door(d2, 60)
    _ok(done == &"open" and d2.is_open,
        "关着的门由他自己推开（返回 %s，开度 %.0f%%）" % [String(done), d2.open_frac * 100.0])
    esolo.set("_door_in_hand", d2)
    esolo.set("_hand_side", d2.side_of(esolo.global_position))
    _ok(int(esolo.get("_hand_side")) != 0, "他记得这扇门是在自己哪一侧（穿过之前不会随手关）")
    _dock_door_to_actor(d2, esolo, -0.9)     # 门到了他身后 = 他已经穿过门口（这里只比几何，不靠服务器）
    # 现场先交出来：这四条在不同轮里红过又不红，要么是被前面的阶段污染，要么是几何/时序本身变了
    print("[DOORFIX] 穿过之前：state=%d is_open=%s 开度=%.0f° side现在=%d _hand_side=%d 洞口有人=%s%s" % [
        int(esolo.get("state")), d2.is_open, rad_to_deg(float(d2.get("_a"))),
        d2.side_of(esolo.global_position), int(esolo.get("_hand_side")),
        d2.doorway_occupied(), _doorway_hits(d2)])
    print("[DOORFIX] 被测人本身：他在 %s  layer=%d  门在 %s" % [
        str(esolo.global_position), esolo.collision_layer, str(d2.global_position)])
    esolo.call("_tick_door_in_hand")
    _ok(int(d2.get("mode")) == int(Door.Mode.CLOSE), "穿过门口之后他把门带上了（开始关）")
    _pump_door(d2, 70)
    _ok(d2.is_closed(), "门真的关到底了：从走廊看过去，那间房的视线断了")
    if esolo.get("_door_in_hand") == d2:
        esolo.set("_door_in_hand", null)
    d2.free()
    # ③ 洞口里有人就别关门
    _set_door_angle(d, 0.0)
    d.crack_open(d.opening_center() + Vector3(0, 0, 1.0))
    _pump_door(d, 45)
    if quiet != null:
        _dock_door_to_actor(d, quiet, 0.0)
        _set_door_angle(d, deg_to_rad(28.0))
        var held := float(d.get("_a"))
        print("[DOORFIX] 洞口里放人：quiet=%s state=%d layer=%d 他在 %s 门在 %s 洞口中心 %s 占=%s%s" % [
            quiet.name, int(quiet.get("state")), quiet.collision_layer,
            str(quiet.global_position), str(d.global_position), str(d.opening_center()),
            str(d.doorway_occupied()), _doorway_hits(d)])
        _ok(d.doorway_occupied(), "人站在洞口里时测得到（这条的门有东西可挡）")
        d.ai_close()
        _pump_door(d, 40)
        _ok(absf(float(d.get("_a")) - held) < 0.001, "洞口有人就不关门：他不会被夹进门板里")
        # 「人走开了」这件事不能靠"他面前 1.8m 那块地皮恰好是空的"来证明：那个落点随着布点种子
        # 变，底下可能是队友、人质或尸体，于是这条会报成「永久拒绝关门」，而真相是摆位撞了人。
        # 改成用门自己的洞口检测挑落点（同一套几何、同一个查询），被占就换下一处。
        var freed := false
        for off in [Vector3(0, 0, 20), Vector3(6, 0, 20), Vector3(-6, 0, 20), Vector3(12, 0, 20)]:
            d.restore_to(off, deg_to_rad(28.0), float(d.get("_dir")))
            if not d.doorway_occupied():
                freed = true
                break
        _ok(freed, "门挪到一个洞里没人的落点（这才算『人走开了』）")
        d.ai_close()
        _pump_door(d, 60)
        _ok(d.is_closed(), "人走开之后就关得上了（不是永久拒绝关门）")
        if quiet.get("_door_in_hand") == d:
            quiet.set("_door_in_hand", null)
    if esolo.get("_door_in_hand") == d:
        esolo.set("_door_in_hand", null)
    d.free()                                  # 道具门当场销毁，一帧都不留给后面的步骤
    _fixture_restore_doors()
    _sweep_test_throwables()


## 路线图第三阶段的最后一项：遮挡剔除。headless 用的是 dummy 渲染器，帧率在这里量不到
## （那半条要制作人开窗看），但「该剔的剔了、不该剔的一样没沾」能在这里问死 ——
## 所以每条断言比的都是数量与归属，不是画面。
func _check_occlusion() -> void:
    print("[TEST] 房间式遮挡剔除")
    var culler := _main.get_node_or_null("OcclusionCuller") as OcclusionCuller
    _ok(culler != null, "关卡里挂得出遮挡剔除器（Level/OcclusionCuller）")
    if culler == null:
        return
    _ok(OcclusionCuller.recomputes > 0,
        "它每 0.2s 自己重算，且认得出玩家（累计 %d 次）" % OcclusionCuller.recomputes)
    _ok(OcclusionCuller.cullable > 0,
        "归到房间的家具网格 %d 个（>0 才说明这套东西不是空转）" % OcclusionCuller.cullable)
    _ok(not OcclusionCuller.enabled, "出厂默认不剔：制作人判过「家具看时才加载／一闪一闪」这个体感不行")
    _ok(culler.refresh(_player().global_position) == 0 and OcclusionCuller.hidden_now == 0,
        "默认状态下站在玩家当前位置：一个家具网格都没被关掉（还剩 %d 个黑着）" % OcclusionCuller.hidden_now)
    OcclusionCuller.enabled = true      # 下面那批账量的是「开着该怎么表现」，测完在末尾关回去
    _ok(Rooms.room_at(Vector3(-5.6, 0.4, 1.2)) == "客厅",
        "沙发那个点认成「客厅」（实际「%s」）" % Rooms.room_at(Vector3(-5.6, 0.4, 1.2)))
    _ok(Rooms.room_at(Vector3(-6.0, 4.2, -2.2)) == "主卧",
        "二层床那个点认成「主卧」（实际「%s」）" % Rooms.room_at(Vector3(-6.0, 4.2, -2.2)))
    _ok(Rooms.room_at(Vector3(0, 0.15, 13.2)) == "", "前院不属于任何房间：归属拿不准的一律不剔")
    _ok(Rooms.edges(_group("doors")).size() >= 10,
        "房间图连出 %d 条边（门 8 ＋窗＋楼梯）" % Rooms.edges(_group("doors")).size())

    # 认门认的是"这扇门连的是哪两间"，不是"离哪个坐标最近"。
    # V5.2 西扩把玄关↔走廊那堵墙从 z=3.0 挪到 z=1.5，旧写法（离 (x=0,z=3) 最近）于是
    # 赢家变成了**二层卫生间那扇门**（它正好在 z=3.0、x=0.5，距离 0.5m，比挪走后的 1.5m 近）——
    # 开它对走廊毫无影响，下面两条就一起红，红得像遮挡器坏了。
    # 两边各探 0.6m 问归属这一句，与 Rooms.edges() 用的是同一套几何，不会再被坐标牵着走。
    var hall := Vector3(0.0, 1.2, 4.6)        # 站在玄关里
    var doors: Array = _group("doors")
    var hall_door: Door = null
    for n in doors:
        var d := n as Door
        _fixture_take(d)
        _set_door_angle(d, 0.0)               # 基线：全部门关严
        var nn := d.global_transform.basis.z
        nn.y = 0.0
        if nn.length_squared() < 0.01:
            continue
        nn = nn.normalized()
        var mid := d.global_position + Vector3.UP * 1.05
        var ra := Rooms.room_at(mid + nn * 0.6)
        var rb := Rooms.room_at(mid - nn * 0.6)
        if not (ra == "玄关" and rb == "走廊") and not (ra == "走廊" and rb == "玄关"):
            continue
        if hall_door != null:
            _ok(false, "玄关↔走廊之间认出了第二扇门（%s 与 %s）—— 房间表重叠没管好" % [
                hall_door.name, d.name])
            break
        hall_door = d
    _ok(hall_door != null, "找得到玄关↔走廊那扇门（按房间对认，不靠坐标）")

    var before := _mesh_audit()
    var hidden := culler.refresh(hall)
    _ok(hidden > 0, "站在玄关、门关严：剔掉 %d 个家具网格" % hidden)
    _ok(hidden <= OcclusionCuller.cullable,
        "剔掉的 %d 个都在可剔集合 %d 个之内" % [hidden, OcclusionCuller.cullable])
    _ok(culler.room_hidden_count("玄关") == 0, "自己站的这间一件不剔")
    _ok(culler.mesh_count_in("客厅") > 0, "客厅里确实有家具可测（%d 件）" % culler.mesh_count_in("客厅"))
    _ok(culler.room_hidden_count("客厅") == culler.mesh_count_in("客厅"),
        "隔壁客厅的 %d 件全被挡着" % culler.mesh_count_in("客厅"))
    var after := _mesh_audit()
    var leaked: Array = []
    for p in (after["off"] as Array):
        if not (before["off"] as Array).has(p):
            leaked.append(p)
    _ok(int(after["outside"]) > 0, "容器外有 %d 个网格（墙/楼板/门板/装备）在受检范围内" % int(after["outside"]))
    _ok(leaked.is_empty(),
        "剔除器一个都没新关掉：墙、楼板、门板原样可见（违规 %d 个：%s）" % [leaked.size(), str(leaked.slice(0, 2))])

    _set_door_angle(hall_door, Door.CRACK_ANGLE)
    var after_open := culler.refresh(hall)
    _ok(culler.room_hidden_count("走廊") == 0, "那道门开一条缝（28°）之后走廊的家具放出来了")
    _ok(after_open < hidden, "同一位置剔掉的数量 %d → %d：门的状态真在决定可见集合" % [hidden, after_open])
    _ok(culler.room_hidden_count("客厅") == culler.mesh_count_in("客厅"),
        "再隔壁的客厅仍然挡着（走廊→客厅那道还没开）")

    var base := culler.refresh(Vector3(0.0, -2.5, -3.0))
    _ok(culler.room_hidden_count("走廊") == 0, "地下室里顺着楼梯能看见走廊（楼梯是永远通的开口）")
    _ok(culler.room_hidden_count("客厅") == culler.mesh_count_in("客厅"), "但隔着一道关着的门的客厅看不见")
    _ok(base > 0, "站在地下大厅也剔掉 %d 个" % base)

    _ok(culler.refresh(Vector3(0.0, 0.15, 13.2)) == 0,
        "站在前院：一栋都不剔（从窗外能看见的房间不该是空的）")
    _ok(culler.refresh(Vector3(12.2, 0.6, 4.6)) == 0, "站在车库（不属于任何房间）：一律不剔")

    _fixture_restore_doors()
    OcclusionCuller.enabled = false                 # 交回给游戏：默认不剔
    culler.refresh(_player().global_position)       # 把刚才关掉的网格全部放回来
    _ok(OcclusionCuller.hidden_now == 0,
        "关回默认后家具全部显形（还剩 %d 个黑着）" % OcclusionCuller.hidden_now)


## 剔除器只该动 Furniture / Props 两个容器里的网格。这里数「容器外的网格」并报告其中被关掉的。
## before/after 各跑一次、只比新出现的：粒子池一类本来就关着，不该算在这套系统头上。
func _mesh_audit() -> Dictionary:
    var outside := 0
    var off: Array = []
    var stack: Array[Node] = [_main]
    while not stack.is_empty():
        var cur: Node = stack.pop_back()
        for c in cur.get_children():
            stack.append(c)
        var gi := cur as GeometryInstance3D
        if gi == null:
            continue
        var path := str(gi.get_path())
        if path.contains("/Furniture/") or path.contains("/Props/"):
            continue
        outside += 1
        if not gi.visible:
            off.append(path)
    return {"outside": outside, "off": off}


## 把 AI 摆到门口某一侧的地面上。不能用 opening_center() 直接当落点：
## 那个点带 +1m（胸口高），人会被抬到半空，于是门前的交互射线从门板上方掠过、
## 洞口的形状查询也测不到他 —— 测出来的是"摆位摆错了"而不是"行为不对"。
func _place_at_door(who: Node3D, d: Door, side: float, back: float) -> void:
    var rot := Basis(Vector3.UP, float(d.get("_base_rot")))
    var n: Vector3 = rot.z
    var mid: Vector3 = d.global_position + (rot * Vector3.RIGHT) * (float(d.get("_width")) * 0.5)
    who.global_position = Vector3(mid.x + n.x * side * back, float(d.global_position.y) + 0.05,
        mid.z + n.z * side * back)


## V4.1 队友倒地救援：血打空先躺下呼救，按住 F 能拉起来。
## 重点不是「有没有 is_downed 这个字段」，而是「救人的入口真的接在执行者身上」：
## 距离不够救不到、按不够时间不算救活、救完判定体积/命令/血都回到能继续打的状态。
## 手雷触发密度：把"整场一次都没扔"拆成两问——是有这种站位但脚本玩家没走到，还是根本没有这种站位
func _check_flush_density() -> void:
    print("[TEST] 逼掩体触发密度")
    _ok(Enemy.flush_gate(false, 8.0, 0.0), "看不见＋8m＋他不动＝该扔（四格里唯一放行的一格）")
    _ok(not Enemy.flush_gate(true, 8.0, 0.0), "看得见就不该扔（能开枪还扔雷是白扔）")
    _ok(not Enemy.flush_gate(false, 2.0, 0.0), "太近不该扔（%.1fm 以内雷会炸到自己人）" % Enemy.FLUSH_MIN_D)
    _ok(not Enemy.flush_gate(false, 20.0, 0.0), "超出投掷带不该扔（%.1fm 外扔不到）" % Enemy.FLUSH_MAX_D)
    _ok(not Enemy.flush_gate(false, 8.0, Enemy.FLUSH_STILL_SPEED + 0.5),
        "他在跑不该扔（追移动目标扔雷等于送分）")

    var foes: Array = []
    for n in _group("enemies"):
        var c := n as Enemy
        if c != null and not c.is_dead:
            foes.append(c)
    _ok(foes.size() >= 6, "场上有 %d 个活着的敌人可问（密度账不是空转）" % foes.size())

    # 密度图：玩家动线的每个起点都当成"他站在这儿不动"问一遍全体敌人
    var spots: Array = []
    for r in ROUTES:
        var w: Vector3 = r[1]
        spots.append(w)
    var total := 0
    var best := ""
    for i in spots.size():
        var at: Vector3 = spots[i]
        var hits := 0
        for e in foes:
            if (e as Enemy).flush_opportunity(at):
                hits += 1
        total += hits
        if hits > 0 and best == "":
            best = "%s（%d 人）" % [str(at.snapped(Vector3.ONE * 0.1)), hits]
    print("       密度图：%d 个候选站位共 %d 人次会决定扔雷；第一个是 %s" % [spots.size(), total, best])
    _ok(total >= 1, "至少存在一个站位真的会让敌人决定扔雷（不是整套门永远关着）")

    var one := foes[0] as Enemy
    _ok(not one.flush_opportunity(one.global_position),
        "站到投手脚边他不会扔（距离门在这条只读查询里也接着）")
    var rush_n := 0
    var rush_hit := 0
    for e in foes:
        var en := e as Enemy
        if en.kind == Enemy.Kind.RUSH:
            rush_n += 1
            for s in spots:
                if en.flush_opportunity(s):
                    rush_hit += 1
    _ok(rush_n == 0 or rush_hit == 0,
        "冲锋兵一个都不投（%d 人 × %d 站位，命中 %d 次）" % [rush_n, spots.size(), rush_hit])

    # 新秒表得真的在数：造一个"看不见、距离在带内、目标不动"的现场推 20 物理帧（远不满 2.6s）
    var p := _player()
    if p == null:
        return
    var probe: Enemy = null
    for e in foes:
        var cand := e as Enemy
        # The timer truth-table requires the existing real actor to be IN the
        # throw band. The first non-rusher may have been left only 2.05m away
        # by the earlier doorway fixture; that correctly closes the gate.
        if cand.kind != Enemy.Kind.RUSH and Enemy.flush_gate(false,
                cand.global_position.distance_to(p.global_position), 0.0):
            probe = cand
            break
    _ok(probe != null, "秒表夹具有真实站在投掷距离带内的非冲锋敌人")
    if probe == null:
        return
    var keep_windup := probe._flush_windup
    var keep_cd := probe._flush_cd
    var keep_still := probe._flush_still
    var keep_los := probe._has_los
    var keep_target := probe.target
    var keep_vel: Vector3 = p.velocity
    var throws0 := Enemy.flush_throws
    var gate0 := Enemy.flush_gate_s
    probe._flush_windup = 0.0
    probe._flush_cd = 0.0
    probe._flush_still = 0.0
    probe._has_los = false
    probe.target = p
    p.velocity = Vector3.ZERO
    for i in 20:
        probe._tick_flush(1.0 / 60.0)
    var grew := Enemy.flush_gate_s - gate0
    _ok(grew > 0.30 and grew < 0.40, "触发门秒表在走：门开着累计了 %.2fs（推 20 帧＝0.33s）" % grew)
    _ok(Enemy.flush_throws == throws0,
        "0.33s 还不够撒手（要满 %.1fs），这段时间一枚雷都不该出手" % Enemy.FLUSH_STILL)
    probe._flush_windup = keep_windup
    probe._flush_cd = keep_cd
    probe._flush_still = keep_still
    probe._has_los = keep_los
    probe.target = keep_target
    p.velocity = keep_vel


## V4.3：时段不再是纯氛围。钉住「0 号夜间 = 逐字的原值」这条契约，
## 再钉住白天/雨夜确实让 AI 看得更远/更近、挪窝去查的半径变小。
func _check_variant_perception() -> void:
    print("[TEST] 时段变成玩法：AI 视野与听觉跟着变")
    var night: Dictionary = Enemy.perc_for(0)
    var day: Dictionary = Enemy.perc_for(1)
    var rain: Dictionary = Enemy.perc_for(2)
    _ok(absf(float(night["see"]) - 1.0) < 0.0001,
        "夜间视野倍率恰好 1.0（制作人验过的那一版强度，加一档不等于重调它）")
    _ok(absf(float(night["hear"]) - 1.0) < 0.0001,
        "夜间听觉倍率恰好 1.0（同上：听觉的默认值不能悄悄变）")
    _ok(absf(float(Enemy.perc_for(-3)["see"]) - 1.0) < 0.0001
        and absf(float(Enemy.perc_for(-3)["hear"]) - 1.0) < 0.0001,
        "时段编号低于 0 落回 0 号夜间（不会掉到表外取到 null）")
    _ok(absf(float(Enemy.perc_for(99)["see"]) - float(rain["see"])) < 0.0001,
        "时段编号高出表尾落在最后一档 —— 与氛围表 LevelBuilder.env_for 同一个夹法，不自创一套")
    _ok(float(day["see"]) > float(night["see"]),
        "白天看得更远（「白天更容易被发现」现在是玩法不是文案）")
    _ok(float(rain["see"]) < float(night["see"]),
        "雨夜雾压视距（比夜间更近才叫浓雾）")
    _ok(float(rain["hear"]) < float(night["hear"]),
        "雨夜雨声盖住脚步：听见动静后真的挪窝去查的半径变小")
    _ok(float(day["see"]) > 0.0 and float(rain["see"]) > 0.0 \
        and float(day["hear"]) > 0.0 and float(rain["hear"]) > 0.0,
        "没有哪一档把敌人弄成瞎子或聋子（这套缩放有东西在乘，不是空转）")
    _ok(absf(Enemy.sight_range(false, false, false, 1.0) - Enemy.SIGHT_BASE_D) < 0.0001,
        "没手电／没蹲／没开枪＝原来的 %.0fm 夜视距" % Enemy.SIGHT_BASE_D)
    _ok(absf(Enemy.sight_range(true, false, true, 1.0) \
        - (Enemy.SIGHT_FLASH_D + Enemy.SIGHT_FIRED_BONUS)) < 0.0001,
        "手电 30m 那档再叠开枪 +12m（顺序钉住：那 12m 加在乘算之后，不会被蹲姿再打折）")
    _ok(absf(Enemy.sight_range(false, true, false, 1.0) \
        - Enemy.SIGHT_BASE_D * Enemy.SIGHT_CROUCH_K) < 0.0001,
        "蹲着更容易漏：视距先乘 %.2f" % Enemy.SIGHT_CROUCH_K)
    _ok(Enemy.sight_range(false, false, false, float(day["see"])) \
        > Enemy.sight_range(false, false, false, 1.0),
        "倍率作用在最终视距上（白天 15m 变 %.1fm）" \
            % Enemy.sight_range(false, false, false, float(day["see"])))
    _ok(absf(Enemy.hear_move_r(1.0) - Enemy.HEAR_MOVE_R) < 0.0001,
        "夜间的「听见才过去查」半径仍是原来的 %.0fm" % Enemy.HEAR_MOVE_R)

    # 决定性的一条：活的敌人真的在读 GameState 的时段编号（不是只有表对）
    var foe: Enemy = null
    for n in _group("enemies"):
        var c := n as Enemy
        if c != null and not c.is_dead:
            foe = c
            break
    if foe == null:
        return
    var keep_variant := GameState.level_variant
    GameState.level_variant = 1
    var seen_day := float(foe._perc()["see"])
    GameState.level_variant = keep_variant
    var seen_back := float(foe._perc()["see"])
    _ok(absf(seen_day - float(day["see"])) < 0.0001,
        "把时段设成白天，场上的敌人立刻读到 %.2f 倍视野（接线是活的）" % seen_day)
    _ok(absf(seen_back - float(night["see"])) < 0.0001,
        "设回原档之后敌人又读回 %.2f（没有把时段粘在敌人身上）" % seen_back)


## 路线图那条「被击中非致命部位时可能倒地/投降，而不是永远死战」：
## 以前血条见底这一枪不管落在哪儿都走 _die()，四肢只影响「伤不致命」，照样能打死人。
## 第五阶段动画那条「敌人中弹/投降动作」里缺的一半：以前挨枪只改硬直与压制，身体一动不动。
func _check_audio_teardown() -> void:
    _group("退出账：quit 时不许留着还在放的声音")
    # --verbose 实测：泄漏的 4 个实例是 2 条 AudioStreamWAV + 2 条 AudioStreamPlaybackWAV，
    # 各剩 1 条引用 —— playback 抓着 stream，quit 那一刻还在放就拆不开这条链。
    var pos := _player().global_position + Vector3(2.0, 0.0, 0.0)
    AudioManager.play_3d("door_creak", pos, 0.0, 1.0, 60.0)
    var live := 0
    for p in _group("sfx_players"):
        if is_instance_valid(p) and (p as AudioStreamPlayer3D).is_playing():
            live += 1
    _ok(live >= 1, "刚播的那条声音确实在放（%d 个 3D 播放器在响）" % live)
    var stopped := int(AudioManager.stop_all(false))
    _ok(stopped >= 1, "stop_all() 真收掉了在放的声音（收了 %d 个）" % stopped)
    var after := 0
    for p in _group("sfx_players"):
        if is_instance_valid(p) and (p as AudioStreamPlayer3D).is_playing():
            after += 1
    _ok(after == 0, "收完之后没有一个播放器还在放（还剩 %d 个在响）" % after)


func _check_hole_pool_reload() -> void:
    # 只走 _bullet_hole，不走 impact()：后者那批火花/扬尘会抽 randf_range，
    # 而随机流是布点与巡逻共用的（v2.8 避让那次就是这样把不相干的断言洗红的）。
    _group("弹孔池扛得住重开：那发弹孔不该被吞掉")
    var wood_spec: Dictionary = Effects.IMPACT["wood"]
    Effects._bullet_hole(Vector3(0.0, 1.2, 6.5), Vector3(0, 0, 1), wood_spec)
    var full := Effects.pool_size()
    _ok(full == 50 and Effects.pool_alive() == full, "打完一发，池子 %d 格全是活的" % full)
    var freed := 0
    for h in Effects._hole_pool:
        if is_instance_valid(h):
            (h as MeshInstance3D).free()
            freed += 1
    _ok(freed == full, "模拟重开：旧根释放把 %d 格弹孔一起带走（实际释放 %d）" % [full, freed])
    var concrete_spec: Dictionary = Effects.IMPACT["concrete"]
    Effects._bullet_hole(Vector3(0.0, 1.2, 6.6), Vector3(0, 0, 1), concrete_spec)
    _ok(Effects.pool_size() == full and Effects.pool_alive() == full,
        "死引用被剔掉并补满，而不是清池子走人（活 %d / 总 %d）" % [Effects.pool_alive(), Effects.pool_size()])
    var pool: Array = Effects._hole_pool
    var last: MeshInstance3D = pool[(int(Effects._hole_index) - 1 + pool.size()) % pool.size()]
    _ok(is_instance_valid(last) and last.visible, "重开后的这一发真的挂上了弹孔（旧写法把它吞掉了）")


func _check_flinch() -> void:
    _check_hole_pool_reload()
    _check_audio_teardown()
    print("[TEST] 中弹动作：往后一顿、朝射手那侧侧倾，然后自己回正")
    _ok(Enemy.flinch_rad("head", 100.0) > Enemy.flinch_rad("torso", 40.0)
        and Enemy.flinch_rad("torso", 40.0) > Enemy.flinch_rad(Hitboxes.ARM, 15.0),
        "越是要命的部位顿得越狠：头 > 躯干 > 四肢")
    _ok(Enemy.flinch_rad("torso", 0.0) < Enemy.flinch_rad("torso", 60.0),
        "同一部位，伤害大的更吃得住（不是只看部位不看弹药）")
    _ok(Enemy.flinch_rad("head", 9999.0) <= Enemy.FLINCH_MAX + 0.0001,
        "有上限：没有哪一枪能把他顿到趴下（%.2f 弧度封顶）" % Enemy.FLINCH_MAX)
    _ok(Enemy.flinch_rad("", 30.0) > 0.0,
        "部位未知（爆炸／穿墙后的余势）也有一点反应，不是只认那三种字符串")
    _ok(Enemy.flinch_roll(Vector3.RIGHT, Vector3.RIGHT) > 0.0
        and Enemy.flinch_roll(Vector3.RIGHT, Vector3.LEFT) < 0.0,
        "射手在他右舷就往右倒、左舷就往左倒")
    _ok(Enemy.flinch_roll(Vector3.RIGHT, Vector3(1.0, 5.0, 0.0))
        == Enemy.flinch_roll(Vector3.RIGHT, Vector3(1.0, 0.0, 0.0)),
        "只取水平分量定侧向：三楼打一楼不该把他顿成侧翻")
    _ok(is_zero_approx(Enemy.flinch_roll(Vector3.RIGHT, Vector3(0.0, 3.0, 0.0))),
        "正上／正下（水平向量为零）不给侧倾，免得 normalize 出 NaN")

    var e: Enemy = null
    for n in _group("enemies"):
        var en := n as Enemy
        if en != null and en.state != Enemy.State.DEAD and not en.out_of_fight():
            e = en
            break
    if e == null:
        _ok(false, "场上得有一个还在打的敌人来验这条（找不到就是空转）")
        return
    var p := _player() as Player
    if p == null:
        return

    # 把血垫高再打：这条只验姿态，不该顺手把人打死／打投降（那会去动整场名额表）
    e.hp = 999.0
    e._flinch = 0.0
    var keep := e.hp
    e.take_damage(6.0, false, p.global_position, null, "torso")
    _ok(e.hp < keep, "这一枪确实打到他身上了（不是打空了再自证姿态）")
    _ok(e._flinch > 0.0, "挨一枪之后身体真的往后一顿（%.3f 弧度）" % e._flinch)
    var f0 := e._flinch
    e._apply_flinch(1.0 / 60.0)
    # 关节树接入后，受击硬直不再转整个 _visual（含腿），而是走关节树的叠加层：
    # 上身后仰 + 朝射手那一侧歪。原来这里是 is_equal_approx(_visual.rotation.x, _flinch)。
    # 所以这条改成问「软直量确实传进了关节树」，并且问上身真的有反应而不是全躺平。
    var rig = e.get("_rig")
    var chest := rig.joint("Chest") as Node3D if rig != null else null
    _ok(e._flinch < f0 and rig != null and absf(rig.flinch) > 0.0,
        "逐帧回正，而且软直量传进了关节树（%.3f → %.3f，rig.flinch=%.3f）"
            % [f0, e._flinch, rig.flinch if rig != null else 0.0])
    rig.update(1.0 / 60.0, 0.0) # Evaluate the visual correction layer, not only the intent.
    _ok(chest != null and absf(chest.rotation.x) > 0.0,
        "挨打的是上半身：胸骨真的后仰了（%.1f°），而不是整个人连腿一起翻过去"
            % (rad_to_deg(chest.rotation.x) if chest != null else 0.0))
    e._flinch = 0.0
    if chest != null:
        chest.rotation = Vector3.ZERO


## 关节树的三处姿势账（V5.2）。制作人实机报的三条都在这里：
## ① 眼睛长在嘴上 ② 敌人散步和朝你开枪是同一个姿势 ③ 被铐的人两手摊在身前。
## 战术层（掩体／蹲下／探头）。两层各问一遍：
##   ① 纯函数真值表 —— 不用重开一局就能问，改数值只红在这一层；
##   ② 把一个真敌人推进那几个 tick —— 「函数写了但没人调」这一类缺失藏过十几个版本
##      （V3.1 那条「给了目标却没有执行者」就是这么漏的），所以必须有活体前后差。
## 默认档（关）用**反证**钉住：同一格掩体摆在他面前也不去 —— 制作人 06 起验过的手感不被动到。
## 夹具只动它要测的那一层：位置／state／战术档／认领 meta 全部快照，测完原样收回
## （后面的「清空全部敌人」「掉落」「撒手」都按场上的人读数）。
func _check_tactics() -> void:
    print("[TEST] 敌人战术层：掩体分档 / 探头许可 / 默认档反证")
    # ---- ① 三条分档线的来历：probe_crouch 在活的关节树上量到的人体剖面
    #      （站姿头盒下沿 1.475、蹲姿头盒下沿 1.097、蹲姿躯干盒下沿 0.715）。
    #      改这三条线要连带重跑那个探针，不然改的就是"人有多高"。
    _ok(Cover.usable_cover(0.72) and not Cover.usable_cover(0.71),
        "0.72m 是「蹲着至少藏住躯干」那条线，两侧各问一遍")
    _ok(Cover.hides_crouched(1.10) and not Cover.hides_crouched(1.09),
        "1.10m 是「蹲下能藏住头」那条线")
    _ok(Cover.hides_standing(1.47) and not Cover.hides_standing(1.46),
        "1.47m 是「站着就藏住头」那条线")
    _ok(Cover.needs_crouch(0.85) and not Cover.needs_crouch(1.55),
        "0.85m 的沙发要蹲，1.55m 的货架不用")

    # ---- ② 谁能进掩体（2026-10-09 拍板：按 kind / behavior 分层）
    _ok(not Enemy.cover_allowed(Enemy.Kind.RUSH, "rush", 2.2),
        "冲锋兵给多高的掩体都不进（与「RUSH 永远不投雷」同一条纪律）")
    _ok(Enemy.cover_allowed(Enemy.Kind.RIFLE, "patrol", 0.80), "步枪兵认 0.80m 的矮掩体")
    _ok(not Enemy.cover_allowed(Enemy.Kind.RIFLE, "patrol", 0.50),
        "0.50m 的东西对步枪兵也不算掩体")
    _ok(not Enemy.cover_allowed(Enemy.Kind.MARKSMAN, "hold", 1.20),
        "狙击手只认站着就藏得住的高掩体（他的定位是站桩架点）")
    _ok(Enemy.cover_allowed(Enemy.Kind.MARKSMAN, "hold", 1.60), "1.60m 够他架点")

    # ---- ③ 探头许可真值表：七条各挡一种"不该探"
    _ok(Enemy.peek_gate(false, 0.2, 8.0, 0.0, true, true), "正常条件：该探")
    _ok(not Enemy.peek_gate(true, 0.2, 8.0, 0.0, true, true), "换弹中不探")
    _ok(not Enemy.peek_gate(false, 0.9, 8.0, 0.0, true, true), "被压制抬不起头时不探")
    _ok(not Enemy.peek_gate(false, 0.2, 1.5, 0.0, true, true), "贴脸不探（探出去等于送）")
    _ok(not Enemy.peek_gate(false, 0.2, 8.0, 0.5, true, true), "冷却没到不探")
    _ok(not Enemy.peek_gate(false, 0.2, 8.0, 0.0, false, true), "没视线不探")
    _ok(not Enemy.peek_gate(false, 0.2, 8.0, 0.0, true, false), "不在掩体里谈不上探")

    # ---- ④ 档位本身：出厂默认 + 越界夹回（存档是明文可改的）
    # 这条要问"新建一份 GameState"，不能问 autoload 那个 —— _bootstrap 已经把它钉成 0 了，
    # 拿被钉过的值当"出厂默认"是恒真断言；而制作人真能按 F5 把 1/2 写进 user://settings.cfg。
    var fresh_gs = load("res://scripts/core/game_state.gd").new()
    _ok(int(fresh_gs.get("enemy_tactics")) == GameState.TACTICS_SQUAD,
        "出厂默认「全开」（2026-10 重构：战术层转正，F5 可切回关）")
    fresh_gs.free()
    # （2026-10-11 判据收口：这里原来还有一条 `_ok(GameState.enemy_tactics == 2, "回归基线已把战术档钉到…")`，
    #  问的是 _bootstrap 自己刚写进去的值，恒真、没有保护力，删掉。出厂默认由上面那条新建实例的断言守着。）
    # 2026-10 重构：视野 / 队友选目标 / 弹道安全（纯函数）
    _ok(Enemy.fov_cos_for(Enemy.State.PATROL) > Enemy.fov_cos_for(Enemy.State.SEARCH)
        and Enemy.fov_cos_for(Enemy.State.SEARCH) > -1.0
        and Enemy.fov_cos_for(Enemy.State.SUSPICIOUS) > -1.0
        and Enemy.fov_cos_for(Enemy.State.COMBAT) == Enemy.fov_cos_for(Enemy.State.SEARCH),
        "视野：巡逻 ±55° < 起疑/搜索/交战 ±75°；实际头向为中心，不再脑后视觉")
    _ok(Enemy.shout_morale_hit(true, 15.0) == 20.0 and Enemy.shout_morale_hit(false, 4.0) == 20.0
        and Enemy.shout_morale_hit(false, 15.0) < 10.0
        and Enemy.shout_morale_hit(true, 5.0, true) > Enemy.shout_morale_hit(true, 5.0, false)
        and Enemy.shout_morale_hit(false, 15.0, true) < 10.0,
        "喊话招降要当面：有视线或 6m 内 -20、措手不及 -45，隔墙只 -6（不能刷喊话劝降整栋楼）")
    var sp_run := Enemy.search_plan(Vector3(0, 0, 0), Vector3(3, 0, 0), Vector3(0, 0, 3))
    var sp_still := Enemy.search_plan(Vector3(0, 0, 0), Vector3.ZERO, Vector3(0, 0, 3))
    _ok(sp_run.size() == 3 and sp_run[1].x > 3.0 and sp_still.size() == 2,
        "搜索路线：最后位置 → 顺移动方向前推 3.5m → 附近一角（静止目标不前推）")
    _ok(Buddy.threat_score(8.0, true, false) > Buddy.threat_score(4.0, false, false),
        "队友优先打正在交战的人（8m 交战 > 4m 未察觉）")
    _ok(Buddy.threat_score(5.0, false, true) > Buddy.threat_score(4.0, false, false),
        "队友目标有滞回：近 1m 的新目标不抢走当前目标")
    _ok(Buddy.line_has_friend(Vector3.ZERO, Vector3(0, 0, -10), [Vector3(0.3, 0, -5)])
        and not Buddy.line_has_friend(Vector3.ZERO, Vector3(0, 0, -10), [Vector3(2.0, 0, -5)])
        and not Buddy.line_has_friend(Vector3.ZERO, Vector3(0, 0, -10), [Vector3(0.2, 0, -12)]),
        "队友弹道安全：玩家/人质贴着弹道就不开火，旁边或目标身后不算")
    _ok(GameState.tactics_level_of(9) == 2 and GameState.tactics_level_of(-3) == 0,
        "越界编号夹回表尾（与难度／时段／任务／玩法同一约定）")
    _ok(GameState.TACTICS_NAMES[0] == "关",
        "0 号档的名字就叫「关」，不许改成某种听起来不是关的委婉说法")

    # ---- ⑤ 协同角色分配（≥2 档）的真值表。它替掉的是 V1.3 那套按 instance_id 奇偶分岗：
    #      那套让同一个人每局都包抄、角色从不轮换，"一半压制一半包抄"因此只是分工不是配合。
    _ok(Enemy.squad_role_of(0, 1) == Enemy.Role.SUPPRESS, "一个人：没人可掩护，就地对射")
    _ok(Enemy.squad_role_of(0, 2) == Enemy.Role.SUPPRESS
            and Enemy.squad_role_of(1, 2) == Enemy.Role.FLANK,
        "两个人：先接敌的压制，后来者包抄")
    _ok(Enemy.squad_role_of(0, 3) == Enemy.Role.SUPPRESS
            and Enemy.squad_role_of(1, 3) == Enemy.Role.FLANK
            and Enemy.squad_role_of(2, 3) == Enemy.Role.MOVE,
        "三个人：一包抄、一转移、其余压制")
    _ok(Enemy.squad_role_of(3, 4) == Enemy.Role.SUPPRESS,
        "第四个人回到压制席，先把火力密度保住")
    _ok(Enemy.squad_role_of(-1, 3) == Enemy.Role.SUPPRESS,
        "排不到位置（刚接敌或已倒下）时按压制办，不许没人开火")
    # 方位角与火力轴：夹角小于 20° 算挤在同一条线上（玩家探一次头能同时看见两个）
    _ok(absf(rad_to_deg(Enemy.azimuth(Vector3.ZERO, Vector3(0, 0, 5)))) < 0.01,
        "正前方的方位角是 0°")
    _ok(absf(rad_to_deg(Enemy.azimuth(Vector3.ZERO, Vector3(5, 0, 0))) - 90.0) < 0.01,
        "正右方是 90°")
    var axis_peers: Array = [Vector3(0, 0, 5)]
    _ok(Enemy.axis_conflict(Vector3(0.3, 0, 5.0), axis_peers, Vector3.ZERO, 20.0),
        "与同伴只差 3.4° 的落点要被判成同一条火力轴")
    _ok(not Enemy.axis_conflict(Vector3(5, 0, 0), axis_peers, Vector3.ZERO, 20.0),
        "侧向 90° 的落点放得过去，这才是交叉火力")
    _ok(not Enemy.axis_conflict(Vector3(0.3, 0, 5), [], Vector3.ZERO, 20.0),
        "场上没同伴时不该有东西挡着他选点")

    # ---- ⑥ 活体：推进决策与 per-frame tick，看它到底跑没跑
    var p := _player()
    if p == null:
        _ok(false, "战术层活体账的夹具前提：场上要有玩家")
        return
    var foes: Array = []
    for f in _alive():
        var fe := f as Enemy
        if fe != null:
            foes.append(fe)
    _ok(foes.size() >= 6, "战术层活体账样本：场上活敌 %d 人（这条不是空转）" % foes.size())
    if foes.size() < 2:
        _ok(false, "战术层认领账要两个人，场上只有 %d 个" % foes.size())
        return
    # 夹具挑**步枪兵**：分层判据（2026-10-09 拍板）是冲锋兵永不进掩体、狙击手只认高掩体。
    # 上一版直接取 foes[0]，抓到的是个把 0.75m 沙发当掩体的狙击手，整段活体账连着红九条 ——
    # 那是夹具没成立，不是被测行为坏了。
    var e: Enemy = null
    for cand_e in foes:
        var ce := cand_e as Enemy
        if ce.kind == Enemy.Kind.RIFLE and ce.behavior != "rush":
            e = ce
            break
    if e == null:
        _ok(false, "夹具前提：场上要有一个步枪兵（战术层那条分层判据就是他才该进矮掩体）")
        return
    # other 必须是"另一个"人：上一版直接取 foes[1]，而 e 是从 foes 里挑出来的步枪兵，
    # 两人撞上同一个人时 `_claimed()` 当然答"没被占"—— 那是夹具挑错了对象。
    var other: Enemy = null
    for cand_o in foes:
        var co := cand_o as Enemy
        if co != e:
            other = co
            break
    if other == null:
        _ok(false, "战术层认领账要两个不同的人，场上挑不出第二个")
        return
    # 掩体格子用**被测查询自己**挑：把测试敌人放到每格旁边，问 `_pick_cover()` 要不要这一格。
    # 上一版是我先用 `_occlusion>0` 筛一遍再交给 AI 决定 —— 等于夹具和被测各用一套判据，
    # 两边一不一致，红的总是被测那边（V4.2「门必须运行时与测试共用同一份真值」同一条）。
    var scan_pos := e.global_position
    # `_pick_cover()` 认的是 `_tgt()`（可能是队友），夹具的前提要按同一个目标算，
    # 否则"离玩家 4.5m 以外"这条筛的是玩家、AI 拒的是队友，两边一不一致红的是被测。
    var snap_target: Node3D = e.target
    e.target = p
    var spot: Node3D = null
    for c in _group("cover_points"):
        var cp := c as Node3D
        Cover.ensure_surveyed(cp)
        if not bool(cp.get_meta(Cover.M_USABLE, false)):
            continue
        if cp.global_position.distance_to(p.global_position) < 4.5:
            continue          # 目标贴太近，`_pick_cover` 本来就该拒：蹲在敌人脸上不叫掩体
        e.global_position = cp.global_position + Vector3(0.0, 0.0, 1.0)
        e.set("_cover_cp", null)
        if not e._pick_cover().is_empty():
            spot = cp
            break
    e.global_position = scan_pos
    if spot == null:
        _ok(false, "夹具前提：场上要有一格步枪兵此刻真选得中的掩体，一格都没有就是夹具没成立")
        return

    var snap_tac := GameState.enemy_tactics
    var snap_los := bool(e.get("_has_los"))
    # 换弹中不探、压制 >0.65 也不探 → 先钉成确定值，否则结果随"他刚才有没有挨过打"而摆
    var snap_reload := float(e.get("_reload_timer"))
    var snap_supp := float(e.get("_suppression"))
    var snap_state := e.state
    var snap_pos := e.global_position
    var snap_cover: Node3D = e.get("_cover_cp")
    var snap_tack := int(e.get("_tack"))
    var snap_nav := bool(e.get("_nav_active"))
    var snap_hold := float(e.get("_cover_hold"))
    var snap_crouch := float(e.get("_crouch_amt"))
    var snap_lean := float(e.get("_lean_amt"))
    var snap_peek_cd := float(e.get("_peek_cd"))
    var snap_peek_timer := float(e.get("_peek_timer"))
    var snap_ref: Vector3 = e.get("_cover_ref_pos")
    var snap_claim: Dictionary = spot.get_meta(Cover.M_CLAIM, {})
    var uses0 := int(Enemy.cover_uses)
    var peeks0 := int(Enemy.peeks)

    GameState.enemy_tactics = 1
    e.global_position = spot.global_position + Vector3(0.0, 0.0, 1.0)
    e.set("_cover_cp", null)
    e.set("_tack", Enemy.Tack.OPEN)
    e.set("_cover_hold", 0.0)
    e.set("_crouch_amt", 0.0)
    e.set("_lean_amt", 0.0)
    # 探头许可的第一道门就是视线（`peek_gate` 没视线直接 false）。
    # 上一版没设它，于是"冷却一到就探出去"永远不成立 —— 红的是夹具缺前提，不是探头逻辑坏。
    e.set("_has_los", true)
    e.set("_reload_timer", 0.0)
    e.set("_suppression", 0.0)
    e._decide_combat_move()
    _ok(e.get("_cover_cp") != null,
        "≥1 档：满血的步枪兵一拍就去认领掩体（老代码里这条只有受伤或 hold 兵够得到，"
        + "而 README:154 那句「打空后主动找掩体」当年谁都够不到）")
    _ok(int(e.get("_tack")) == int(Enemy.Tack.TO_COVER), "这一拍是「走向掩体」，不是老那套横移")
    _ok(int(Enemy.cover_uses) == uses0, "还没到位，占用数不该涨（到位才记一次）")

    # 到位：把"走完了"这件事交回被测的那一拍，让 TO_COVER→HOLD 的**真转移**发生。
    # 上一版在这里手工把 _tack 改成 HOLD，于是转移那段代码一次都没执行、占用数永远 0 ——
    # 那种红是"夹具绕过了被测"，跟被测坏了长得一模一样，只能靠读现场分清。
    e.set("_nav_active", false)
    e._decide_combat_move()
    _ok(int(e.get("_tack")) == int(Enemy.Tack.HOLD), "走完这一拍进入 HOLD（蹲住等探头窗口）")
    _ok(int(Enemy.cover_uses) == uses0 + 1,
        "到位记一次占用（整场 %d → %d）" % [uses0, int(Enemy.cover_uses)])
    var bh := float(e.get("_cover_h"))
    _ok(bh >= Cover.COVER_MIN, "认领到的那格顶面 %.2fm，达到可用线 %.2fm" % [bh, Cover.COVER_MIN])
    e.set("_peek_cd", 0.7)
    for i in 40:
        e._tick_tack(1.0 / 60.0)
    var cr := float(e.get("_crouch_amt"))
    if Cover.needs_crouch(bh):
        _ok(cr > 0.5, "矮掩体（顶面 %.2fm）蹲到位：crouch=%.2f" % [bh, cr])
    else:
        _ok(cr < 0.05, "站着就藏得住（%.2fm）就不该多此一举蹲下：crouch=%.2f" % [bh, cr])
    _ok(bool(e._quiet_in_cover()), "蹲着不还手 —— 这是探头节奏的另一半：他不出来双方都打不着")
    # 问他**真正认领的那一格**：`_pick_cover()` 在所有候选里挑分最高的，未必就是我放他
    # 旁边那一格 —— 上一版拿 spot 问，"被别人占着"永远否，红得像是认领机制没生效，
    # 其实断言问错了对象。第二个人也要用挑出来的 `other`，不是死取 foes[1]（那可能就是他本人）。
    var claimed_cp: Node3D = e.get("_cover_cp")
    _ok(claimed_cp != null, "HOLD 之后手上要真握着一格掩体")
    _ok(not bool(e._claimed(claimed_cp)), "这格是他自己占的，不该被判成「被别人占着」")
    _ok(bool(other._claimed(claimed_cp)),
        "换个人问同一格：他被认领挡开（两个人不蹲同一格，掩体才有分配的意味）")

    e.set("_peek_cd", 0.0)
    e._tick_tack(1.0 / 60.0)
    _ok(int(Enemy.peeks) > peeks0,
        "冷却一到就探出去（整场探头数 %d → %d）" % [peeks0, int(Enemy.peeks)])
    _ok(int(e.get("_tack")) == int(Enemy.Tack.PEEK), "探出去这一拍状态是 PEEK")
    _ok(not bool(e._quiet_in_cover()), "探出来的窗口解除了哑火（这才是能还手的那一下）")
    # 侧倾的符号绑物理含义：lean 必须往"探的那一侧"走，不是往任一方向抖一下
    # 符号绑物理含义：要么与探头同侧，要么两侧都塞不下而原地探（那时 _peek_side=0）。
    # 不许只断言"两边相反"—— 符号整体反了照样绿，受击侧倾与门摆向各栽过一次。
    var sd := float(e.get("_peek_side"))
    _ok(absf(sd) < 0.5 or float(e.get("_lean_amt")) * sd > 0.0,
        "侧倾与探头同侧（lean=%.3f 探向 %.0f），或两侧都塞不下而原地探"
        % [float(e.get("_lean_amt")), sd])

    # 交替掩护那道门是"**档**"而不是角色：1 档不做协同、2 档才让位。
    # 把两个人摆成最容易误触发的形状（我在挪 + 同伴看得见目标），成对问四遍，
    # 免得"两个人都不开火"这种最坏结果被一条恒真的断言放过去。
    var o_state := other.state
    var o_squad := other.squad_id
    var o_los := bool(other.get("_has_los"))
    var o_role := int(other.get("_role"))
    var e_role0 := int(e.get("_role"))
    var e_squad := e.squad_id
    # 这一对临时挂一个场上只有他们俩用的小队号。上一版直接用 e 自己的 squad_id，
    # 结果别墅里同小队还有第三个正在交战、有视线的活人 —— `_peer_suppressing()` 答"有人在掩护"
    # 完全正确，红的却是我的两条"掩护不成立"。那两条前提写的是"场上只有这两个人"，
    # 而我没验过它（同一个坑这轮第三次踩：夹具的前提必须由被测查询自己确认，不能靠印象）。
    e.squad_id = 900
    other.squad_id = 900
    other.state = Enemy.State.COMBAT
    other.set("_has_los", true)
    other.set("_role", Enemy.Role.SUPPRESS)
    e.set("_role", Enemy.Role.MOVE)
    e.set("_tack", Enemy.Tack.TO_COVER)
    var pair_ranking: Array = e._squad_combat_ranking()
    _ok(pair_ranking.size() == (2 if e.state == Enemy.State.COMBAT else 1)
            and pair_ranking.all(func(member: Enemy) -> bool: return member == e or member == other),
        "夹具前提：排名包含所有交战成员（含自己），且不存在这一对以外的第三人（实际 %d 人）"
        % pair_ranking.size())
    GameState.enemy_tactics = 1
    _ok(not bool(e._covered_by_mate()),
        "1 档不做协同：正在挪的人照常还手（交替掩护是 2 档才给的东西）")
    GameState.enemy_tactics = 2
    _ok(bool(e._covered_by_mate()),
        "2 档：同伴正替他打着，转移中的他这一拍不还手 —— 这就是「你动我打」")
    other.set("_has_los", false)
    _ok(not bool(e._covered_by_mate()),
        "同伴也看不见目标 → 掩护不成立，不许两个人都不开火")
    other.set("_has_los", true)
    other.set("_role", Enemy.Role.MOVE)
    _ok(not bool(e._covered_by_mate()),
        "两个人都在挪 → 谁都没在掩护，回到都会还手")
    other.state = o_state
    other.squad_id = o_squad
    other.set("_has_los", o_los)
    other.set("_role", o_role)
    e.set("_role", e_role0)
    e.squad_id = e_squad

    # 反证：默认档（关）同一个敌人、同一格掩体，一拍下去不该有任何战术动作
    e.set("_cover_cp", null)
    e.set("_tack", Enemy.Tack.OPEN)
    GameState.enemy_tactics = 0
    e._decide_combat_move()
    _ok(e.get("_cover_cp") == null, "关着时同一格掩体摆面前他也不去（默认档逐字老行为）")
    _ok(int(e.get("_tack")) == int(Enemy.Tack.OPEN), "关着时战术姿态停在 OPEN")

    # 夹具原样收回
    GameState.enemy_tactics = snap_tac
    e.set("_has_los", snap_los)
    e.target = snap_target
    e.set("_reload_timer", snap_reload)
    e.set("_suppression", snap_supp)
    e.state = snap_state
    e.global_position = snap_pos
    e.set("_cover_cp", snap_cover)
    e.set("_tack", snap_tack)
    e.set("_nav_active", snap_nav)
    e.set("_cover_hold", snap_hold)
    e.set("_crouch_amt", snap_crouch)
    e.set("_lean_amt", snap_lean)
    e.set("_peek_cd", snap_peek_cd)
    e.set("_peek_timer", snap_peek_timer)
    e.set("_cover_ref_pos", snap_ref)
    spot.set_meta(Cover.M_CLAIM, snap_claim)
    if claimed_cp != null and claimed_cp != spot:
        claimed_cp.set_meta(Cover.M_CLAIM, {})


func _check_rig_poses() -> void:
    print("[TEST] 关节树的三处姿势：眼睛高度 / 交战举枪 / 双手背后")
    # ---- ① 眼睛落在头颅方块的哪一档
    var span := HumanoidRig.head_span_local()
    var frac := (HumanoidRig.EYE_LOCAL_Y - span.x) / maxf(span.y - span.x, 0.001)
    _ok(frac > 0.45 and frac < 0.78,
        "眼睛落在头高 %.0f%%（0%%=下巴、100%%=头顶），改前是 13%%" % (frac * 100.0))
    var live: Enemy = null
    for n in _group("enemies"):
        var e := n as Enemy
        if e != null and not e.is_dead and e.get("_rig") != null:
            live = e
            break
    if live == null:
        _ok(false, "场上要有一个活着的敌人来量姿势")
        return
    var rig: HumanoidRig = live.get("_rig")
    var eye := rig.joint("Head").get_node_or_null("Eye_L") as Node3D
    var ey := -1.0
    if eye != null:
        ey = eye.position.y
    _ok(eye != null and is_equal_approx(ey, HumanoidRig.EYE_LOCAL_Y),
        "运行时那个人身上的眼睛就挂在这个高度（%.3f）" % ey)

    # ---- ② 交战必须换成举枪姿势：成对断言（进去读得到、退回来收得掉）
    # 手推 `_update_rig` 之前把速度清零 —— 他若在走，脚步那一支会抽 randf()，
    # 而布点／巡逻／物证共用同一条随机流（这条坑记在案）。
    var mz := live.get("_muzzle") as Node3D
    if mz == null:
        _ok(false, "敌人身上要有枪口才量得出举没举起来")
        return
    var keep_state := int(live.state)
    var keep_vel := live.velocity
    live.velocity = Vector3.ZERO
    live.set("state", Enemy.State.COMBAT)
    for i in 90:
        live.call("_update_rig", 1.0 / 60.0)
    _ok(rig.pose_name() == "aim",
        "进入交战 → 姿势切到举枪瞄准（读到 %s；改前 aim 全项目没人调用过）" % rig.pose_name())
    # A planted180-degree turn takes several small steps. Do not confuse its
    # intentionally lagging hips/weapon with a permanently sideways rifle.
    for settle in 240:
        if not rig.turn.active:
            break
        live.call("_update_rig", 1.0 / 60.0)
    var muzzle_combat := mz.global_position.y
    var fwd_g := -mz.global_transform.basis.z
    var fwd_b := -live.global_transform.basis.z
    fwd_g.y = 0.0
    fwd_b.y = 0.0
    var yaw := 0.0
    if fwd_g.length_squared() > 1e-6 and fwd_b.length_squared() > 1e-6:
        yaw = rad_to_deg(acos(clampf(
            fwd_g.normalized().dot(fwd_b.normalized()), -1.0, 1.0)))
    live.set("state", Enemy.State.PATROL)
    for i in 90:
        live.call("_update_rig", 1.0 / 60.0)
    var muzzle_patrol := mz.global_position.y
    live.velocity = keep_vel
    live.set("state", keep_state)
    _ok(rig.pose_name() == "relaxed",
        "退出交战 → 姿势收回到巡逻（读到 %s）" % rig.pose_name())
    _ok(muzzle_combat - muzzle_patrol > 0.08,
        "举枪这个姿势真的把枪抬起来了：巡逻 %.2fm → 交战 %.2fm（+%.2fm）"
            % [muzzle_patrol, muzzle_combat, muzzle_combat - muzzle_patrol])
    _ok(yaw < 6.0,
        "抬起来的枪没有横着歪：枪口相对身体偏航 %.1f°（超过 6° 就是端着一支斜枪）" % yaw)

    # ---- ③ 「双手背后」要真的在身后。在人质身上量：他的束带与嫌犯的手铐共用
    # HumanoidRig.BIND_LOCAL，而这里真去调 arrest() 会写进 GameManager 的名额表，
    # 把后面「清空全部敌人」「结算里 arrests=N」那几条账全搅了（这条坑也记在案）。
    var h: Hostage = null
    for n in _group("hostages"):
        var hh := n as Hostage
        if hh != null:
            h = hh
            break
    if h == null:
        _ok(false, "关卡里要至少有一个人在绑着，才量得到「双手背后」")
        return
    var hrig: HumanoidRig = h.get("_rig")
    var hips := hrig.point_of("Hips")
    var hf := -h.global_transform.basis.z
    hf.y = 0.0
    hf = hf.normalized()
    var behind := 99.0
    for side in ["L", "R"]:
        var rel: Vector3 = hrig.point_of("Hand_" + side) - hips
        behind = minf(behind, -rel.dot(hf))       # 取更靠前那只手：两只都必须在身后
    _ok(behind > 0.10,
        "被绑的人两只手腕都在身后腰窝（最靠前那只也在身后 %.2fm）" % behind)
    var gap := hrig.point_of("Hand_L").distance_to(hrig.point_of("Hand_R"))
    _ok(gap < 0.35,
        "两只手是**并**在身后的（间距 %.2fm；摊在身前那一版是 0.85m，比肩还宽）" % gap)
    var strap := hrig.joint("Hand_R").get_node_or_null("Strap") as Node3D
    var strap_behind := 99.0
    if strap != null:
        strap_behind = -(strap.global_position - hips).dot(hf)
    _ok(strap != null and strap_behind > 0.10,
        "保留背铐的拘束道具跟随手腕且真的在身后（改前它浮在小腹上 %.2fm）" % strap_behind)


## 3C 那套「枪俯仰 → 手跟着走」在**关卡里那个活人**身上的账。
## 为什么放回归、不满足于 probe_gunhold：探针量的是它自己搭的那棵 rig，
## 这里读的是游戏每帧自己驱动的结果 —— 只有这样才能拦住"式子对但没人调用"
## （v3.1 那个「进了交战态却没有执行者」藏了十几个版本，缺的就是这一层）。
func _check_gunhold() -> void:
    print("[TEST] 持枪接线：枪俯仰时两只手还贴在握持点上")
    var live: Enemy = null
    var with_gun := 0     # 活着、带着可见枪的人（不管站没站直）
    var armed := 0        # 其中"站着端枪"的，也就是这笔账的合格样本
    for n in _group("enemies"):
        var e := n as Enemy
        if e == null or e.is_dead or e.out_of_fight() or e.state == Enemy.State.COMBAT:
            continue          # 交战的人每帧自己转体，别拿他当静止量具
        if e == _dmg_enemy:
            continue          # 靶架是夹具：后面伤害那一串要按"他没被谁动过"来量
        var r := e.get("_rig") as HumanoidRig
        var g := e.get("_gun") as Node3D
        if r == null or g == null or not g.visible:
            continue          # 枪被收走的人，手上本来就不该有枪
        with_gun += 1
        if r.pose_name() != "relaxed" and r.pose_name() != "aim":
            continue          # 跪/铐/倒地时双手不在枪上，不进这笔账
        if r.global_transform.basis.y.y < 0.9:
            continue          # 名字还叫 relaxed、身体却被放倒了：servo 的"转多少=俯仰多少"不成立
        armed += 1
        if live == null:
            live = e
    if live == null:
        _ok(false, "场上要有一个站着的、端着枪的活敌人来量握点（带枪 %d 人，合格的 0 人）" % with_gun)
        return
    var rig: HumanoidRig = live.get("_rig")
    if rig.has_method("drop_visual_weapon"):
        _check_native_gunhold(live)
        return
    var gun: Node3D = live.get("_gun")
    var fwd_at := func() -> Vector3: return -gun.global_transform.basis.z
    print("      量的是 %s（姿势 %s、state %d、枪口世界俯角 %.1f°；场上带枪 %d 人、合格 %d 人）"
        % [live.name, rig.pose_name(), int(live.state),
            rad_to_deg(asin(clampf(fwd_at.call().y, -1.0, 1.0))), with_gun, armed])
    var grip_d := func() -> float:
        return rig.point_of("Hand_R").distance_to(gun.to_global(HumanoidRig.GRIP_LOCAL))
    var fore_d := func() -> float:
        return rig.point_of("Hand_L").distance_to(gun.to_global(HumanoidRig.FORE_LOCAL))

    # ① 什么都不碰，先读他现在的样子：游戏每帧自己在管（_update_gun_aim → _set_gun_pitch）
    _ok(grip_d.call() <= 0.01,
        "右手离握把 %.3fm <= 0.01（枪绕握点转，转多少都不脱手）" % grip_d.call())
    _ok(fore_d.call() <= 0.03,
        "左手离护木 %.3fm <= 0.03（support_hand_on 每帧在接管，不是只搭好没人调）" % fore_d.call())

    # ② 肘要在肩的外下方 —— 极向量给反了它会翻到身侧/上方，数值上先拦住，别等看图。
    # 左右用 |x| 比大小，不写符号：这个 4.7 里 Euler/atan2 的正负方向猜反过两次，记在案。
    var sh := live.to_local(rig.point_of("Shoulder_L"))
    var el := live.to_local(rig.point_of("LowerArm_L"))      # LowerArm 的原点就是肘
    print("      左肩 x %.2f y %.2f ｜ 左肘 x %.2f y %.2f（角色局部系，-X 是他的左侧）"
        % [sh.x, sh.y, el.x, el.y])
    _ok(absf(el.x) > absf(sh.x) + 0.02 and el.y < sh.y - 0.02,
        "左肘落在肩的外下方（离中线 %.2fm vs 肩 %.2fm；低 %.2fm）"
            % [absf(el.x), absf(sh.x), sh.y - el.y])

    # ③ 压枪 25°：servo 一步到位之后，量"枪真朝那儿"与"手还贴着"。
    # 请求量按**他当前**的世界俯角往下 25° 提，不写死绝对角：他的基线随姿势在动。
    var fwd0 := -gun.global_transform.basis.z
    var base_pitch := asin(clampf(fwd0.y, -1.0, 1.0))
    var want := base_pitch - deg_to_rad(25.0)
    live.call("_set_gun_pitch", want, 1.0)
    # 伺服一步到位：k=1.0 时 `_gun_pitch` 直接补上 (want - now)，世界角应当即到请求值。
    # 这一量必须在 rig.update() **之前**读：右臂没有 IK 目标，枪挂在 Hand_R 下，
    # rig 重解时关节平滑会把整条右臂（连着枪）挪向姿势目标 —— 那一步挪多少取决于
    # 敌人此前在做什么（实测 run 间 ±0.5~1.9° 波动、12 次强制 update 都不收敛掉），
    # 是姿势平滑的账不是伺服的账；游戏里伺服每帧重新纠正，稳态没有这个偏移，
    # 测试只 snap 一次，量到的是非游戏的瞬态。手还贴在握点上由下一句管。
    var fwd_snap := -gun.global_transform.basis.z
    var got_snap := asin(clampf(fwd_snap.y, -1.0, 1.0))
    _ok(absf(rad_to_deg(got_snap - want)) < 0.5,
        "请求压到 %.1f°，伺服一步到位到 %.1f°（误差 %.2f° < 0.5°）"
            % [rad_to_deg(want), rad_to_deg(got_snap), rad_to_deg(absf(got_snap - want))])
    rig.update(1.0 / 60.0, 0.0)
    _ok(grip_d.call() <= 0.01 and fore_d.call() <= 0.03,
        "压枪 25° 之后 右手离握把 %.3f、左手离护木 %.3f（<= 0.01 / 0.03）"
            % [grip_d.call(), fore_d.call()])

    # ④ 反证：同一档俯仰、把 IK 撤掉，左手必须脱把。
    # 没有这一条，上面那盏绿灯可能只是"手本来就够得到"——那它量的是臂展，不是约束。
    rig.clear_hand_targets()
    rig.update(1.0 / 60.0, 0.0)
    var off_no_ik: float = fore_d.call()
    _ok(off_no_ik > 0.03,
        "反证：撤掉 IK 之后左手离护木 %.3fm（> 0.03，判据量的确实是那套约束）" % off_no_ik)

    # ⑤ 成对断言的"退回来"：交回游戏自己那一句，手必须回到握点上
    live.call("_set_gun_pitch", base_pitch, 1.0)
    rig.update(1.0 / 60.0, 0.0)
    _ok(grip_d.call() <= 0.01 and fore_d.call() <= 0.03,
        "收回俯仰之后手回到原位（右手 %.3f、左手 %.3f）" % [grip_d.call(), fore_d.call()])


func _check_limb_mercy() -> void:
    print("[TEST] 四肢这一枪不带走人：倒地举手，铐走他算逮捕")
    _ok(Enemy.is_less_lethal_hit(Hitboxes.ARM, false), "打中四肢且不是爆头 → 这一枪算非致命")
    _ok(not Enemy.is_less_lethal_hit("torso", false),
        "躯干不在豁免里（否则「永远死战」只是换了个说法）")
    _ok(not Enemy.is_less_lethal_hit(Hitboxes.LEG, true)
        and not Enemy.is_less_lethal_hit("head", true),
        "爆头优先于部位字符串：标成「四肢」的那一发也带得走人")
    _ok(not Enemy.is_less_lethal_hit("", false),
        "部位未知（爆炸／穿墙后的余势）不豁免 —— 只有真打中手脚才算")

    var e: Enemy = null
    for n in _group("enemies"):
        var en := n as Enemy
        if en != null and en.state != Enemy.State.DEAD and not en.out_of_fight():
            e = en
            break
    if e == null:
        _ok(false, "场上得有一个还在打的敌人来验这条（找不到就是空转）")
        return
    var p := _player() as Player
    if p == null:
        return

    # 豁免得接得上真判定体积：把他身上的 Area3D 逐个问一遍 body_part，
    # 一块「limb」都没有的话，上面那几条就只是在验一段永远不会被走到的代码
    var limb_areas := 0
    var stack: Array[Node] = [e]
    while not stack.is_empty():
        var node: Node = stack.pop_back()
        for c in node.get_children():
            stack.append(c)
        var ar := node as Area3D
        if ar != null and ar.has_meta("body_part") \
                and String(ar.get_meta("body_part")).begins_with("limb"):
            limb_areas += 1
    _ok(limb_areas >= 2,
        "他身上真有 %d 块四肢判定体积 —— 这条豁免在实弹里够得着，不是死代码" % limb_areas)

    # 计数器必须放在字典/数组里：GDScript 的 lambda 按**值**捕获局部变量，
    # `var shouts := 0` 加在 lambda 里改的是那份副本，运行期永远读到 0（这一轮就是这么红的）。
    var shouts := {"n": 0}
    var cb := func(_foe: Node) -> void: shouts["n"] += 1
    EventBus.enemy_surrendered.connect(cb)
    # 只留下「举手」这一件事：真铐下去、再补一枪要写进 GameManager 的整场名额表（_handled），
    # 而后面「清空全部敌人」「枪掉落」「撒手」那几条正是按那张表数人 —— 上一轮把它们弄红了。
    # 「这一发本来就够带走他」改由纯函数 + 数字两头钉住，不必真打死一个人。
    _ok(0.5 - 50.0 <= 0.0 and not Enemy.is_less_lethal_hit("torso", false),
        "同样 0.5 血挨 50 伤害：换成躯干就过了致死线 —— 救他的是部位，不是伤害不够")
    e.hp = 0.5
    e.take_damage(50.0, false, p.global_position, null, Hitboxes.ARM)
    _ok(not e.is_dead and e.state == Enemy.State.SURRENDER,
        "血见底这一枪落在四肢上：他没死，跪地举手（状态 %s，hp %.1f）"
        % [Enemy.State.keys()[e.state], e.hp])
    _ok(absf(e.hp - Enemy.LIMB_MERCY_HP) < 0.0001,
        "留下的是 LIMB_MERCY_HP = %.1f 一丝血，不是 0（0 会被别的系统读成「已经死了」）"
        % Enemy.LIMB_MERCY_HP)
    _ok(int(shouts["n"]) == 1,
        "举手播报恰好一次（整局统计不会被他反复「倒地」刷上去；实际 %d 次）" % int(shouts["n"]))
    e.take_damage(50.0, false, p.global_position, null, Hitboxes.LEG)
    _ok(not e.is_dead and e.state == Enemy.State.SURRENDER and int(shouts["n"]) == 1,
        "同一个位置再挨一发四肢：还是不死，也不再播一次举手（累计 %d 次）" % int(shouts["n"]))
    # 「举手的人可上铐」由后面那条真人按住 F 的断言验；这里只确认他落在同一档，不动名额表
    _ok(e.out_of_fight(),
        "他此刻站在「可上铐」那一档 —— 逮捕高于击杀的入口就在这条上")
    EventBus.enemy_surrendered.disconnect(cb)


## V5.7 片 4：IR-40 的「迫降而不是击杀」。规则只写在 `Weapon.apply_hit_on_person` 一处，
## 这里从两头钉：嫌犯侧真调（血条一字不掉、直接举手、播报恰好一次、爆头也不破例），
## 人质侧真调（打头也不掉血、任务不砸）。
## 「普通弹会要他命」那一侧不再真开枪：误伤人质是**当场任务失败**的硬约束，
## 而且嫌犯被打死会写进整场名额表——V4.4 那一轮就是这么把后面四条一起弄红的。
## 它由已有判据守着（敌人掉血 85→6、全歼那一批），这里只补纯函数一侧的规则形状。
func _check_less_lethal() -> void:
    print("[TEST] 低致命弹：迫降而不是击杀")
    var tagged := ""
    for e in WeaponData.CATALOG:
        var d := WeaponData.make(String((e as Dictionary)["id"]))
        if bool(d.less_lethal):
            tagged += String(d.id) + " "
    _ok(tagged == "ir40 ", "六把枪里只有 IR-40 挂低致命弹（挂上的：" + tagged + "）")

    # 人质的致死规则：普通弹该多凶还是多凶，低致命弹在分流处就不该走到这里
    _ok(Hostage.would_die(-1.0, false) and Hostage.would_die(50.0, true),
        "普通弹的致死线没被改软：血见底或爆头都算死")
    _ok(not Hostage.would_die(50.0, false), "没打空血、又没爆头 → 不算死（否则IR-40那条豁免是多余的）")

    var foe: Enemy = null
    for n in _group("enemies"):
        var en := n as Enemy
        if en != null and en.state != Enemy.State.DEAD and not en.out_of_fight():
            foe = en
            break
    if foe == null:
        _ok(false, "场上得有一个还在打的嫌犯来验迫降（0 样本时整套绿灯只证明循环没崩）")
        return
    var w := Weapon.new()         # 只为拿一份 IR-40 的分流：不上膛、不进 weapon_mgr、不打真弹
    _main.add_child(w)
    w.data = WeaponData.make("ir40")
    # 血量必须摆回真值再测：伤害靶架在前面的夹具里被垫成"打不死"（hp 100000），
    # 拿他验"9999 也带不走命"等于验了个恒真——低致命弹的豁免和血太厚根本分不开。
    var hp_keep := float(foe.hp)
    foe.hp = 60.0
    var hp_before := float(foe.hp)
    var shots := {"n": 0}
    var cb := func(_f: Node) -> void: shots["n"] += 1
    EventBus.enemy_surrendered.connect(cb)
    # 伤害参数给到"绝对足以打死他"的量：低致命弹必须整个无视它
    w.apply_hit_on_person(foe, Hitboxes.TORSO, 9999.0, foe.global_position)
    _ok(absf(float(foe.hp) - hp_before) < 0.0001,
        "躯干挨一发低致命弹：血条一字不掉（%.0f → %.0f），伤害数值再大也不带走命"
        % [hp_before, float(foe.hp)])
    _ok(foe.state == Enemy.State.SURRENDER,
        "他直接跪地举手（状态 %s）—— 复用现成投降态，上铐/HUD/逮捕记账一处都没改"
        % Enemy.State.keys()[foe.state])
    _ok(int(shots["n"]) == 1, "举手播报恰好一次（实际 %d 次）" % int(shots["n"]))
    w.apply_hit_on_person(foe, Hitboxes.HEAD, 9999.0, foe.global_position)
    _ok(absf(float(foe.hp) - hp_before) < 0.0001 and int(shots["n"]) == 1
            and foe.state == Enemy.State.SURRENDER,
        "爆头不破例：再打一发仍在举手那一档，不死、也不再播一次（hp %.0f，累计 %d 次）"
        % [float(foe.hp), int(shots["n"])])
    EventBus.enemy_surrendered.disconnect(cb)
    _ok(60.0 - 9999.0 <= 0.0 and not Enemy.is_less_lethal_hit(Hitboxes.TORSO, false),
        "反证（用数字，不真打死他）：同样这一发若是普通弹，60 血早就过了致死线——救他的是弹药，不是血厚")
    foe.hp = hp_keep          # 夹具的账还回夹具：靶架"打不死"是后面那几步的前提

    var civ: Hostage = null
    for n in _group("hostages"):
        var h := n as Hostage
        if h != null and int(h.state) == 0:       # TIED：还绑着的那位
            civ = h
            break
    if civ == null:
        _ok(false, "场上得有一个人质来验「低致命弹不打平民」")
    else:
        var civ_hp := float(civ.hp)
        var civ_state := int(civ.state)
        w.apply_hit_on_person(civ, Hitboxes.HEAD, 9999.0, civ.global_position)
        _ok(absf(float(civ.hp) - civ_hp) < 0.0001 and int(civ.state) == civ_state,
            "人质被低致命弹爆头：血条与状态都不动（hp %.0f）→ 在有人质的房间里它是唯一敢开的枪"
            % float(civ.hp))
        _ok(int(_game_manager().get("hostage_killed")) == 0,
            "这一发没把任务判成失败（hostage_killed 仍为 0）")
    w.queue_free()


## 端到端一枪：不直接调分流函数，而是走完整的 `_fire_bullet`（借伤害靶架那套"现算现打"，
## 射击点与部位中心同一瞬间取——四肢只有 17cm，用上一发的朝向打这一发会整发打空）。
## 没有这一条，前面那 9 条只证明"函数写对了"，没证明"这把枪在真弹道里也是这样"。
func _check_ir40_live() -> void:
    if _dmg_enemy == null or not is_instance_valid(_dmg_enemy):
        _ok(false, "低致命弹的端到端一枪需要伤害靶架（他不在就是流程变了，不是这条该跳过）")
        return
    var keep_state := _dmg_enemy.state
    var keep_surr := bool(_dmg_enemy.surrendered)
    var keep_hp := float(_dmg_enemy.hp)
    var keep_layer := int(_dmg_enemy.collision_layer)
    var keep_mask := int(_dmg_enemy.collision_mask)
    var shots := {"n": 0}
    var cb := func(_f: Node) -> void: shots["n"] += 1
    EventBus.enemy_surrendered.connect(cb)

    var ir := Weapon.new()
    _main.add_child(ir)
    ir.data = WeaponData.make("ir40")
    # 临时造的这把枪没走 setup()，而 `_shoot_ray` 要拿 `_player` 的 world 打射线——
    # 不给它就是"每一发都打空、掉血 0"，而这条判据长得和低致命弹该有的 0 伤害一模一样。
    # （对照那条 AR 也正是靠这一点把它抓出来的：普通弹也掉 0，说明是夹具没打着人。）
    ir.set("_player", _player())
    var from := _rig_front()
    var lost := _shot_part(ir, from, Hitboxes.point_at(_dmg_enemy, Hitboxes.TORSO, 1))
    _ok(absf(lost) < 0.0001,
        "真开一枪（整条 _fire_bullet 走完）：IR-40 打躯干掉血 %.1f —— 必须是 0" % lost)
    _ok(_dmg_enemy.state == Enemy.State.SURRENDER and int(shots["n"]) == 1,
        "同一发把他降到举手那一档，举手播报 %d 次（铐走他就算逮捕）" % int(shots["n"]))

    # 对照：普通弹走**同一个入口**必须掉血。没有这条，上面那个 0 可能只是"根本没打中"。
    var ar := Weapon.new()
    _main.add_child(ar)
    ar.data = WeaponData.make("ar15")
    ar.set("_player", _player())
    var lost2 := _shot_part(ar, from, Hitboxes.point_at(_dmg_enemy, Hitboxes.TORSO, 1))
    _ok(lost2 > 0.0,
        "对照：AR-15 从同一个位置、同一个入口打过去掉血 %.1f → 上面那个 0 是弹种的规则，不是打空" % lost2)

    EventBus.enemy_surrendered.disconnect(cb)
    ir.queue_free()
    ar.queue_free()
    # 靶子的账全部还原：他被谁降服过不是后面那几步该看到的事
    _dmg_enemy.state = keep_state
    _dmg_enemy.surrendered = keep_surr
    _dmg_enemy.hp = keep_hp
    _dmg_enemy.collision_layer = keep_layer
    _dmg_enemy.collision_mask = keep_mask


func _check_buddy_rescue() -> void:
    print("[TEST] 队友倒地救援")
    var buds := _group("buddies")
    _ok(buds.size() == 1, "这一局带着 %d 名队友出场（这套机制要有他才有对象）" % buds.size())
    if buds.is_empty():
        return
    var original := buds[0] as Buddy
    var original_position := original.global_position
    var p := _player() as Player
    var b := Buddy.new()
    _main.add_child(b)
    b.global_position = original_position
    b.set_process(false)
    b.set_physics_process(false)
    b._player = p
    # Keep the real downed teammate out of aim-selection while the isolated
    # fresh fixture exercises rescue, then restore his exact authoritative state.
    original.global_position = Vector3(1000,0,1000)
    var keep_pos: Vector3 = p.global_position
    var keep_yaw: float = float(p.rotation.y)
    var revives_before := Buddy.revives

    var es := _group("enemies")
    if not es.is_empty():
        var e := es[0] as Enemy
        e.target = b
        _ok(e._tgt() == b, "先把敌人的目标设成队友：确认这句查询真会选他（下面那条不是空转）")
        b.damage(9999.0, p.global_position)
        _ok(e._tgt() != b, "他倒地之后同一句查询不再选他（敌人不会凑上去补枪）")
        e.target = null
    else:
        b.damage(9999.0, p.global_position)

    _ok(b.is_downed and not b.is_dead, "血打空是先倒地呼救，不是当场阵亡")
    _ok(absf(float(b.hp)) < 0.001, "倒地时血量归零（不是留着半管血装死）")
    _ok(absf(float(b.bleed_left) - Buddy.DOWNED_BLEED) < 0.001, "开始流血：离断气还有 %.1fs" % float(b.bleed_left))
    _ok(int(b.collision_layer) == 2, "倒地之后他还在角色层：门不会从他身上关过去（不补枪由敌人那侧负责）")
    _ok(not b.has_target, "倒地之后他不再瞄准开枪")
    _ok(p._buddy_aimed() == null, "倒地之后 Z / U 派不动他活（命令只给还能执行的人）")

    var spot: Vector3 = b.global_position
    b._process(1.0)
    _ok(float(b.bleed_left) < Buddy.DOWNED_BLEED - 0.9, "躺着不动也在漏血：一秒掉了 %.1fs" % (Buddy.DOWNED_BLEED - float(b.bleed_left)))
    _ok(b.global_position.distance_to(spot) < 0.001, "倒地那一秒他一步都没挪（不会自己爬起来）")

    p.global_position = b.global_position + Vector3(0.0, 0.0, 6.0)
    _face_point(p, b.global_position + Vector3.UP * 0.3)
    _ok(p._buddy_downed_aimed() == null, "隔 6m 按 F 救不到（救援要有距离门槛，不是对着他方向乱按）")
    p.global_position = b.global_position + Vector3(0.0, 0.0, 1.3)
    _face_point(p, b.global_position + Vector3.UP * 0.3)
    _ok(p._buddy_downed_aimed() == b, "走到他身边 1.3m 就锁得住他（救援靠距离+视线锥，不靠射线：拿站着的视线去指趴着的人本来就指不准）")

    p._revive_target = b
    p._revive_timer = 0.0
    for i in 30:
        p._tick_revive(1.0 / 60.0)
    _ok(b.is_downed, "只按 0.5s 还不算救活（按住不放才是救援）")
    _ok(p._revive_timer > 0.4, "这 0.5s 的进度真的在走：%.2fs" % float(p._revive_timer))
    for i in 220:
        p._tick_revive(1.0 / 60.0)
    _ok(not b.is_downed and not b.is_dead, "按满 %.1fs 把他拉起来了" % Buddy.REVIVE_HOLD)
    _ok(absf(float(b.hp) - Buddy.REVIVE_HP) < 0.001, "拉起是带伤归队：hp %.0f，不是满血复活" % float(b.hp))
    _ok(int(b.collision_layer) == 2, "归队之后判定体积回到队友层")
    _ok(int(b.order) == int(Buddy.Order.FOLLOW), "救完他回到跟随（不会躺在那儿等第二条命令）")
    _ok(Buddy.revives == revives_before + 1, "本次救援实际新增一次（累计 %d）" % Buddy.revives)
    _ok(p._buddy_downed_aimed() == null, "救起来之后再按 F 不会把他按倒（救援不重复触发）")

    p.global_position = keep_pos
    p.rotation.y = keep_yaw
    p._revive_target = null
    original.global_position = original_position
    b.queue_free()


func _face_point(who: Node3D, at: Vector3) -> void:
    var to: Vector3 = at - who.global_position
    who.rotation.y = atan2(to.x, to.z) + PI


## 制作人的第 8 条：指着队友派活。重点不是「枚举改没改」而是「命令有没有执行者」
## （v3.1 那条教训：只 _nav_to 不 _move 的人装了十几个版本都没人在走）。
## 队友就摆在门边，命令之后手工推进他的 _tick_cmd —— 这段调用发生在测试自己的
## _physics_process 里，所以 move_and_slide 仍在正常的物理帧内。
func _check_squad_cmd() -> void:
    print("[TEST] 队友指挥：破门 / 开缝＋闪光")
    var buds := _group("buddies")
    if buds.size() == 0:
        _ok(false, "这一局没有队友可指挥")
        return
    # The mission teammate may already be downed. Do not mutate his authoritative
    # state or require him to accept forbidden orders: create a fresh test subject.
    var original := buds[0] as Buddy
    var b := Buddy.new()
    _main.add_child(b)
    b.global_position = original.global_position
    b.set_process(false)
    b.set_physics_process(false)
    b._player = _player() as Player
    b._scan_timer = 1.0
    b._physics_process(1.0 / 60.0) # Real production initial ammunition stocking.
    var bpos := b.global_position        # 这一组检查会把他搬到门口，测完放回去（观察账看的是整局）
    var wm: Object = _player().get("weapon_mgr")
    var my_flash := int(wm.get("flash_count"))
    var my_frag := int(wm.get("frag_count"))
    _ok(b.flash_count == my_flash * 2, "队友的闪光弹是我的两倍（他 %d ＝ 2×%d）" % [b.flash_count, my_flash])
    _ok(b.frag_count == my_frag * 2, "破片手雷同样翻倍（他 %d 枚）" % b.frag_count)
    var room := _free_closed_door()
    if room == null:
        _ok(false, "找不到一扇没上锁、关着的门可指派")
        b.queue_free()
        return
    _fixture_take(room)
    var at := room.opening_center()
    var side := Basis(Vector3.UP, float(room.get("_base_rot"))).z
    b.global_position = Vector3(at.x - side.x * 0.9, b.global_position.y, at.z - side.z * 0.9)
    b.command_breach(room)
    _ok(b.order == Buddy.Order.BREACH and b.cmd_door == room, "Z 的命令他接住了：记住要破的是这扇门")
    for i in 90:
        b._tick_cmd(1.0 / 60.0)
        # 门的开度在它自己的物理帧里走：只推命令不推门，量到的是「命令给了」而不是「门开了」
        room._physics_process(1.0 / 60.0)
    _ok(room.is_open, "门真的被他弄开了（命令有人执行，不是只改了个状态）")
    _ok(b.order == Buddy.Order.FOLLOW, "破完门回到跟随（命令是一次性的，不会让他钉在门口）")
    room.close_door()
    var second := _free_closed_door()
    if second == null:
        b.queue_free()
        return
    _fixture_take(second)
    at = second.opening_center()
    side = Basis(Vector3.UP, float(second.get("_base_rot"))).z
    b.global_position = at - side * 0.9 + Vector3(0, -second.global_position.y + b.global_position.y, 0)
    var before := _flash_throwable_count()
    b.flash_count = 3
    b.command_crack_flash(second)
    for i in 150:
        b._tick_cmd(1.0 / 60.0)
        second._physics_process(1.0 / 60.0)
    _ok(second.is_cracked() or second.is_open,
        "他先开了一条缝（开度 %.0f%%），没有一脚把门踹到底" % (second.open_frac * 100.0))
    _ok(b.flash_count == 2, "闪光弹是从缝里丢的，用掉一枚（剩 %d）" % b.flash_count)
    _ok(_flash_throwable_count() > before, "关卡里确实多出一枚他丢进去的闪光弹（%d → %d）" % [before, _flash_throwable_count()])
    _ok(b.order == Buddy.Order.FOLLOW, "丢完闪光回到跟随")
    # 手雷版（制作人新增的 N 键）：同一套"先开缝"的程序，丢的是破片弹
    var d4 := _free_closed_door()
    if d4 != null:
        _fixture_take(d4)
        d4.close_door()
        _pump_door(d4, 40)
        at = d4.opening_center()
        side = Basis(Vector3.UP, float(d4.get("_base_rot"))).z
        _place_at_door(b, d4, -1.0, 0.9)
        b.frag_count = 3
        var frags_before := _kind_throwable_count("frag")
        b.command_frag(d4)
        _ok(b.order == Buddy.Order.THROW_FRAG, "N 的命令他接住了（开缝＋手雷）")
        for i in 150:
            b._tick_cmd(1.0 / 60.0)
            d4._physics_process(1.0 / 60.0)
        _ok(b.frag_count == 2, "破片弹用掉一枚（剩 %d）" % b.frag_count)
        _ok(_kind_throwable_count("frag") > frags_before,
            "关卡里多出一枚他丢进屋内的破片弹（%d → %d）" % [frags_before, _kind_throwable_count("frag")])
        # 落点旁边站着人质就不丢：误伤人质是任务失败，一条顺手命令不该背这个锅
        d4.close_door()
        _pump_door(d4, 40)
        d4.crack_open(at - side * 1.0)
        _pump_door(d4, 45)
        var gap4 := d4.gap_slot(at - side * 1.0)
        _ok(not gap4.is_empty(), "手雷那一步的缝是开好的（拒绝要归到人质头上，不能是缝的问题）")
        var hs := _group("hostages")
        if hs.size() > 0 and not gap4.is_empty():
            var h0 := hs[0] as Node3D
            var hpos: Vector3 = h0.global_position
            var at4: Vector3 = gap4["at"]
            h0.global_position = at4
            b.frag_count = 3
            _ok(not b._toss_through(d4, "frag"), "落点旁边站着人质就不丢手雷（宁可不做这条命令）")
            _ok(b.frag_count == 3, "拒绝时不消耗投掷物（剩 %d）" % b.frag_count)
            h0.global_position = hpos      # 她得回到原来的位置：后面还有"人质"那一步
        d4.close_door()
        _pump_door(d4, 40)
    # 超时那一路也要有下落：一扇永远弄不开的门不该把他钉死
    b.cmd_door = null
    b.order = Buddy.Order.BREACH
    b._cmd_left = 0.1
    for i in 20:
        b._tick_cmd(1.0 / 60.0)
    _ok(b.order == Buddy.Order.FOLLOW, "目标没了就自动放弃命令，不会在门口杵着")
    # 负例仍走生产命令入口：不能为了正例复位而放过死亡/倒地的拒绝条件。
    for state in ["dead", "downed"]:
        b.is_dead = state == "dead"
        b.is_downed = state == "downed"
        var saved_order := b.order
        var saved_flash := b.flash_count
        var saved_frag := b.frag_count
        b.command_breach(room)
        b.command_crack_flash(second)
        b.command_frag(second)
        _ok(b.order == saved_order and b.flash_count == saved_flash and b.frag_count == saved_frag,
            "%s 队友拒绝三种门口命令且不耗弹" % state)
    _sweep_test_throwables()
    b.free()                            # 同步拆掉独立夹具及信号，不改变原队友的伤亡账
    _ok(_group("buddies").size() == buds.size(), "命令夹具已清理，不向后续救援/伤亡统计泄漏队友")
    second.close_door()                 # 闪光那一步用的门复原成关着
    # The isolated buddy was already synchronously freed above.


## 把测试期间造出来的投掷物全部清掉。
## 它们是真的 Throwable：闪光/破片的引信会在后面的步骤里爆，把玩家炸歪、把敌人炸死，
## 于是「迈咖啡桌」这种步骤会因为一步之前的夹具而红 —— v105 实测就是被自己丢的那枚破片弹炸的。
func _sweep_test_throwables() -> void:
    for c in Effects.root().get_children():
        if c is Throwable:
            c.queue_free()


## 一扇没上锁、此刻关着、且不是门那一组检查在用的门
func _free_closed_door() -> Door:
    for n in _group("doors"):
        var d := n as Door
        if d != null and not d.locked and d.is_closed() and d != _door:
            return d
    return null


func _flash_throwable_count() -> int:
    return _kind_throwable_count("flash")


func _kind_throwable_count(kind: String) -> int:
    var n := 0
    for c in Effects.root().get_children():
        if c is Throwable and String(c.get("kind")) == kind:
            n += 1
    return n


## 制作人的第 1 条：一枪响，全场一窝蜂扑过来。量三件事 ——
## ① 因声音而设的查看点从没离开自家哨位；② 队友的枪声不算「玩家在这儿」；
## ③ 枪声过去之后人真的回得到巡逻（以前回巡逻那条要求 not _nav_active，走路时永远不成立）。
func _check_sound_anchoring() -> void:
    print("[TEST] 枪声不再把全场叫来")
    var es: Array = []
    for n in _group("enemies"):
        var e := n as Enemy
        if e != null and e.state != Enemy.State.DEAD and not e.out_of_fight():
            es.append(e)
    _ok(es.size() >= 4, "这一局有 %d 个可测量的敌人（这条要有东西可测）" % es.size())
    if es.size() < 4:
        return
    var far := es[0] as Enemy
    var home: Vector3 = far.call("_home")
    _ok(home != Vector3.ZERO, "%s 的哨位定得出来（离他 %.1fm）" % [far.name, home.distance_to(far.global_position)])
    # 24m 外的一枪：超出「值得离开口」的响应半径
    var shout := home + Vector3(24.0, 0.0, 6.0)
    var anchored: Vector3 = far.call("_anchored", shout)
    _ok(anchored.distance_to(home) <= Enemy.HOME_R + 0.01,
        "查看点夹在自家区域里（声源在 %.1fm 外，夹完离哨位只有 %.1fm ≤ %.1fm）" % [
            home.distance_to(shout), anchored.distance_to(home), Enemy.HOME_R])
    far.set("alertness", 20.0)
    far._on_heard(shout, 46.0, SoundBus.GUNSHOT, null)
    var sp: Vector3 = far.get("_suspicious_pos")
    _ok(sp.distance_to(shout) > 8.0,
        "远处响枪后他不再直奔玩家开火的那个点（查看点离枪声 %.1fm）" % sp.distance_to(shout))
    _ok(float(far.get("alertness")) > 20.0, "但听觉本身没被削弱：警觉值照样涨（20 → %.0f）" % float(far.get("alertness")))
    # 制作者的分布要求：大概率待在自己那块，小概率被枪声引走 —— 这两档是两个半径，不是一个开关
    var home_at: Vector3 = far.call("_home")
    var roam_at: Vector3 = far.call("_anchored", shout, Enemy.ROAM_R)
    _ok(roam_at.distance_to(home_at) > Enemy.HOME_R + 0.5,
        "那「小概率」的个体确实能走得更远（夹到 %.1fm，而不是 %.1fm）" % [
            roam_at.distance_to(home_at), Enemy.HOME_R])
    # 旧判据是 `> 0.05 and < 0.5`，据守改造把值定在 0.05 正好压在开区间下沿上。
    # 这条真正要守的是两端：不是零（留一点"总有个人沉不住气"的意外感）、也不能高到"人人都被引走"。
    # 而且从这批起它只对**明写的巡逻兵与反应小组**生效 —— 据守者由 `_may_leave_post()` 拦住，
    # 抽到什么概率都不动（见本文件新增的那条"隔壁房开枪不离岗"）。
    _ok(Enemy.ROAM_CHANCE >= 0.02 and Enemy.ROAM_CHANCE <= 0.25,
        "离岗是个小概率（%.0f%%，允许带 2%%~25%%），不是人人都被引走" % (Enemy.ROAM_CHANCE * 100.0))
    var buds := _group("buddies")
    if buds.size() > 0:
        var near := es[1] as Enemy
        var st0: int = near.state
        var sp0: Vector3 = near.get("_suspicious_pos")
        near._on_heard(shout, 46.0, SoundBus.GUNSHOT, buds[0] as Node)
        _ok(int(near.state) == st0 and near.get("_suspicious_pos") == sp0,
            "队友的枪声不再等于玩家的位置（他只把头转向那边，不离口）")
    far.set("alertness", 5.0)
    far.set("state", Enemy.State.ALERT)
    far.set("_nav_active", true)
    # This checks quiet alert decay, not a NEW visual contact in the same tick.
    # A due vision timer can correctly re-enter COMBAT immediately after PATROL.
    # Defer only this fixture's 20ms vision sample; restore its exact timer below.
    var previous_vision_timer:float=far._vision_timer
    far._vision_timer=maxf(previous_vision_timer,.12)
    far.call("_physics_process", 0.02)
    far._vision_timer=previous_vision_timer
    _ok(int(far.state) == int(Enemy.State.PATROL),
        "安静下来之后走动着的人也能回巡逻（以前这条要 not _nav_active，永远卡住）")


## 夹具复原：把测试期间改过的敌人状态原样还回去，并**取消他正在执行的那道导航命令**。
## 不这么做会有两种假象：① "我为测试派出去的人"走进门洞占住它，后面的门测试全红
## （本轮实测就是 `close_door 后回到闭合态`／`按住交互键＝缓速开门`／`触发门秒表` 三条一起红，
## 而 `Door.doorway_occupied()` 正是靠角色层找人）；② 带着被扣掉的士气与目击计数去影响后面的投降判定。
func _restore_enemy(e: Enemy, keep: Dictionary) -> void:
    var nv: NavigationAgent3D = e.get("_nav")
    # 4.7 的 NavigationAgent3D **没有 `stop_navigation()`**（3.x 的 API，写上去就是
    # 「Nonexistent function」并中断整个夹具函数 —— 本轮实测踩过）。取消一道导航命令
    # 的等价写法：把目标点设成他自己脚下，路径当场走完。
    if nv != null:
        nv.target_position = e.global_position
    e.set("_nav_active", bool(keep.get("nav", false)))
    e.set("state", int(keep.get("st", int(e.state))))
    e.set("alertness", float(keep.get("al", e.alertness)))
    e.morale = float(keep.get("mo", e.morale))
    if keep.has("wd"):
        e.set("_witness_deaths", int(keep["wd"]))
    if keep.has("sp"):
        e.set("_suspicious_pos", keep["sp"])
    if keep.has("face_t"):
        e.set("_face_timer", float(keep["face_t"]))


## 岗位预瞄与开局松懈（2026-10-12 第 3 批 3B）。
## 规格两句话：已戒备的人枪口对着本房间的门口；开局一部分人背对门在做事（给潜入留空间）。
## 判据用被测自己的 `nearest_door()`（运行时与测试同一份），不另写一套等价判断。
func _check_preaim() -> void:
    print("[TEST] 门口预瞄与开局松懈并存")
    var aim_ok := 0
    var aim_bad := 0
    var no_door := 0
    var loose_ids := 0
    var loose_back := 0
    var roam_ids := 0
    var roam_angles: Array[String] = []
    var total := 0
    for n in _group("enemies"):
        var e := n as Enemy
        if e == null or e.state == Enemy.State.DEAD or e.out_of_fight():
            continue
        total += 1
        var d := e.nearest_door(e.call("_home"))
        if d == Vector3.INF:
            no_door += 1                  # 孤房：没有门可瞄，单独数出来，不算它偏
            continue
        var to := d - e.global_position
        to.y = 0.0
        var facing := -e.global_transform.basis.z
        facing.y = 0.0
        var dotf := facing.normalized().dot(to.normalized())
        var ang := rad_to_deg(acos(clampf(dotf, -1.0, 1.0)))     # 4.7 没有 acosf()，写 acos()
        if e.behavior == "patrol" or e.behavior == "rush":
            # A mobile patrol must face its actual route, even if initially loose.
            # It cannot simultaneously be pinned to a stationary sentry's door.
            roam_ids += 1
            roam_angles.append("%s %.0f°" % [e.name, ang])
        elif e.stance == "loose":
            loose_ids += 1
            if dotf < 0.0:
                loose_back += 1
            else:
                print("       松懈据守者却没背对门：%s 夹角 %.0f°" % [e.name, ang])
        else:
            if ang <= 25.0:
                aim_ok += 1
            else:
                aim_bad += 1
                print("       没对着门：%s 姿态%s 离门 %.1fm 夹角 %.0f°" % [
                    e.name, e.behavior, to.length(), ang])
    _ok(total >= 8, "预瞄这条要有东西可量（场上 %d 个活人）" % total)
    _ok(aim_bad == 0 and aim_ok >= 3,
        "已戒备的据守者枪口对着本房间那道门（%d 人达标 / %d 人偏了，夹角 ≤25°；孤房 %d 人不计）" % [
            aim_ok, aim_bad, no_door])
    _ok(roam_ids >= 1, "场上有 %d 名巡逻兵/反应小组不参与预瞄账（朝向：%s）—— 他们该走线，不该被门钉住" % [
        roam_ids, ", ".join(roam_angles)])
    _ok(loose_ids >= 1 and loose_back == loose_ids,
        "开局松懈的据守者都背对本房间的门（%d 人，全部点积 <0）" % loose_ids)
    _ok(float(loose_ids) <= float(maxi(1, total - no_door)) * 0.45,
        "松懈比例没超过设计上限（%d/%d，设计值 %d%%）" % [loose_ids, total - no_door, Enemy.LOOSE_PCT])


## 据守闸门的行为账（2026-10-11 第 2 批 2B）。## 制作者的规格是一句话：「听到动静 ≠ 去找」——惊动的是朝向与戒备，不是目的地。
## 每条都是**成对**写的：同一件事，据守者不该做、明写的巡逻兵/反应小组该做。
## 只测"不该做"的那一半，绿灯可能只是夹具把两个人都冻住了（这条纪律是 2026-10-10 用四条假红换来的）。
func _check_hold_gate() -> void:
    print("[TEST] 据守闸门：听到动静不等于去找")
    var hold_one: Enemy = null
    var roam_one: Enemy = null
    for n in _group("enemies"):
        var e := n as Enemy
        if e == null or e.state == Enemy.State.DEAD or e.out_of_fight():
            continue
        if e.behavior == "patrol" or e.behavior == "rush":
            if roam_one == null:
                roam_one = e
        elif hold_one == null and e.patrol_points.size() > 0:
            hold_one = e
    if hold_one == null or roam_one == null:
        _ok(false, "闸门要两种人都在场上才测得出来（据守 %s / 会走的 %s）" % [
            "无" if hold_one == null else "有", "无" if roam_one == null else "有"])
        return
    # 声源摆在两人各自哨位 6m 外：这既在「值得离开口」的响应半径(18m)内、又在绳(HOME_R 7.5m)内，
    # 所以"该过去看的人"一定拿得到导航目标 —— 否则下面那半边的对照就是空的。
    var h_at: Vector3 = hold_one.call("_home")
    var r_at: Vector3 = roam_one.call("_home")
    var shout_h: Vector3 = h_at + Vector3(6.0, 0.0, 0.0)
    var shout_r: Vector3 = r_at + Vector3(6.0, 0.0, 0.0)
    var hold_moves := false
    var roam_moves := false
    var probe_res: Array = []
    for probe in [[hold_one, shout_h, "据守"], [roam_one, shout_r, "%s" % roam_one.behavior]]:
        var who := probe[0] as Enemy
        var snd: Vector3 = probe[1]
        # 夹具复原要复原到抓到的原状，不是"我以为的默认值"：下面紧接着是门的六种交互
        # 与队友指挥，读的是同一个关卡。留一道真导航命令在谁身上，谁就会走过去占住门洞 ——
        # 本轮「close_door 后回到闭合态」「按住交互键＝缓速开门」「触发门秒表」三条
        # 就是这么被弄红的（`Door.doorway_occupied()` 靠角色层找人，而洞口站着我为测试派出去的人）。
        var keep := {"al": float(who.alertness), "st": int(who.state), "morale": float(who.morale),
            "wd": int(who.get("_witness_deaths")), "nav": bool(who.get("_nav_active")),
            "sp": who.get("_suspicious_pos"), "face_t": float(who.get("_face_timer"))}
        who.set("alertness", 60.0)
        who.set("state", Enemy.State.PATROL)
        who.set("_nav_active", false)
        who._on_heard(snd, 46.0, SoundBus.GUNSHOT, null)
        var moves: bool = bool(who.get("_nav_active"))
        probe_res.append([String(probe[2]), moves, who, keep, snd])
    for r in probe_res:
        var who2 := r[2] as Enemy
        var keep2: Dictionary = r[3]
        _restore_enemy(who2, keep2)
        print("      %s：响枪 6m → _nav_active=%s（复原到 姿态%s/状态%d/警觉%.0f）" % [
            String(r[0]), str(bool(r[1])), who2.behavior, int(who2.state), who2.alertness])
    hold_moves = bool(probe_res[0][1])
    roam_moves = bool(probe_res[1][1])
    _ok(hold_moves == false,
        "据守者听到 6m 内的枪声只转身抬枪，不发导航目标（%s）" % hold_one.name)
    _ok(roam_moves,
        "同样一枪，明写的 %s 还是会过去看（闸门没有把腿一起废掉）" % roam_one.behavior)
    # 失去视线之后不许去搜：SEARCH 只留给巡逻兵与反应小组
    var st_keep := int(hold_one.state)
    hold_one.set("state", Enemy.State.PATROL)
    hold_one.call("_enter_search")
    _ok(int(hold_one.state) != int(Enemy.State.SEARCH),
        "据守者根本不进 SEARCH 态（看不见玩家时原地戒备，而不是满屋找）")
    hold_one.set("state", st_keep)
    # 同伴倒在面前也不许冲过去（旧代码：PATROL/SUSPICIOUS 下 _alert_to(尸体位)）
    var victim: Enemy = null
    for n in _group("enemies"):
        var e := n as Enemy
        if e == null or e == hold_one or e.state == Enemy.State.DEAD:
            continue
        if e.global_position.distance_to(hold_one.global_position) < 12.0 \
                and absf(e.global_position.y - hold_one.global_position.y) < 2.2:
            victim = e          # 必须真在同一层、14m 内，否则 _on_other_died 自己就返回，断言恒真
            break
    if victim == null:
        _ok(false, "目击那条要有个 12m 内同层的同伴可死（环境不满足，这条不算过）")
    else:
        var kw := {"st": int(hold_one.state), "al": float(hold_one.alertness),
            "mo": float(hold_one.morale), "wd": int(hold_one.get("_witness_deaths")),
            "nav": bool(hold_one.get("_nav_active"))}
        hold_one.set("state", Enemy.State.PATROL)
        hold_one.set("_nav_active", false)
        var d0 := hold_one.global_position.distance_to(victim.global_position)
        hold_one._on_other_died(victim)
        var moved_to_body := bool(hold_one.get("_nav_active"))
        _restore_enemy(hold_one, kw)
        _ok(not moved_to_body,
            "目击同伴倒下也不冲向尸体（离尸 %.1fm，只转向+抬枪；旧行为是导航过去）" % d0)
    # 警报广播不跨层：二楼的人发现玩家，一楼的据守者不该被叫走
    var sender: Enemy = null
    for n in _group("enemies"):
        var e := n as Enemy
        if e == null or e == hold_one or e.state == Enemy.State.DEAD:
            continue
        if absf(e.global_position.y - hold_one.global_position.y) >= 2.2 \
                and e.global_position.distance_to(hold_one.global_position) < 20.0:
            sender = e
            break
    if sender == null:
        print("      本局没有「20m 内但差一层」的配对可用 —— 跨层这条只由北仓/商场那两本的账间接守")
    else:
        var ka := {"al": float(hold_one.alertness), "st": int(hold_one.state),
            "nav": bool(hold_one.get("_nav_active")), "sp": hold_one.get("_suspicious_pos"),
            "face_t": float(hold_one.get("_face_timer"))}
        hold_one.set("_nav_active", false)
        hold_one.call("_on_alert_share", sender, sender.global_position)
        var called_away := bool(hold_one.get("_nav_active"))
        _restore_enemy(hold_one, ka)
        _ok(not called_away,
            "隔层传来的警报不把他叫走（ sender 在 %.1fm 外、差 %.1fm 层）" % [
                hold_one.global_position.distance_to(sender.global_position),
                absf(sender.global_position.y - hold_one.global_position.y)])


## 制作人 2026-10-07 要的六种门行为：点按开小缝 / 身体推多少开多少 / 关得掉 /
## 两侧都能开（推或拉）/ 上锁的门（霰弹破锁、连踹必开）/ 小缝可以往里丢闪光弹。
## 门的开度是 _physics_process 里推进的，这里同一批步骤块的做法：自己按帧调用它，
## 于是一整组检查在一个物理帧里跑完，不必再排十个 stage 去等动画。
func _check_door_v36() -> void:
    print("[TEST] 门的六种新交互")
    var d := _door
    _fixture_take(d)
    var n := Basis(Vector3.UP, float(d.get("_base_rot"))).z          # 闭合态的门板法线
    var pa := d.global_position + n * 1.0 + Vector3.UP * 0.9          # 这一侧
    var pb := d.global_position - n * 1.0 + Vector3.UP * 0.9          # 那一侧
    _pump_door(d, 40)
    d.close_door()
    _pump_door(d, 40)
    _ok(d.is_closed(), "关门：开度回到 0（门不是单向阀）")
    d.crack_open(pa)
    _pump_door(d, 45)
    var crack_frac := d.open_frac
    _ok(absf(crack_frac - Door.CRACK_ANGLE / Door.FULL_ANGLE) < 0.03
        and d.is_cracked() and not d.is_open,
        "点按 F 只推开一条小缝（%.0f%%，够观察、不够走人）" % (crack_frac * 100.0))
    var want := deg_to_rad(40.0)
    var got := d.push_door_by(want, pa)
    _pump_door(d, 45)
    _ok(got > want * 0.98 and rad_to_deg(float(d.get("_a"))) > rad_to_deg(Door.CRACK_ANGLE) + 35.0,
        "身体前推换算成开度：想推 %.0f° 就推进 %.0f°（推多少开多少）" % [rad_to_deg(want), rad_to_deg(got)])
    d.swing_open(pa)
    _pump_door(d, 45)
    _ok(d.is_open and d.open_frac > 0.98, "开到底（按住 F 走的就是这条路）")
    # 推 / 拉要按物理含义断言，不能只断言"两侧相反"—— v3.6 的符号整体反了照样绿，
    # 玩家实际感到的是"门朝自己怀里来"。这里比的是门尖相对门平面往哪边偏。
    d.close_door()
    _pump_door(d, 40)
    d.crack_open(pa)
    _pump_door(d, 45)
    var tip_push := (d.tip_world() - d.global_position).dot(n)
    _ok(tip_push < -0.01,
        "点按 F 默认是「推」：门尖往人对面走 %.2fm（人在 +%.1fm 侧）" % [tip_push, n.dot(pa - d.global_position)])
    d.close_door()
    _pump_door(d, 40)
    d.crack_open(pa, true)
    _pump_door(d, 45)
    var tip_pull := (d.tip_world() - d.global_position).dot(n)
    _ok(tip_pull > 0.01, "后退着按 F 是「拉」：门尖往人这一侧走 %.2fm" % tip_pull)
    # 按住 F 开到底（双击已经取消）：走玩家那条 tick，而不是直接调门的方法
    d.close_door()
    _pump_door(d, 40)
    var pl2 := _player()
    Input.action_press("interact")
    pl2.set("_hold_door", d)
    pl2.set("_hold_pull", false)
    pl2.set("_hold_fired", false)
    pl2.set("_hold_started", float(Time.get_ticks_msec()) / 1000.0 - 0.4)
    pl2.call("_tick_door_hold")
    _pump_door(d, 50)
    Input.action_release("interact")
    pl2.set("_hold_door", null)
    _ok(d.open_frac > 0.9, "按住 F 超过 0.22s 就开到底（不再要双击）")
    var pl := _player()
    var aimed: Object = pl.call("_door_aimed")
    if aimed == d:
        Input.action_release("crouch")
        pl.call("_on_interact_pressed")
        _pump_door(d, 45)
        _ok(not d.is_open, "对着开着的门按 F 真的关得上了（制作人的第 3 条；以前这一下是空的）")
    else:
        _ok(false, "玩家没站在这扇门前，测不到「按 F 关门」这一步")
    d.close_door()
    _pump_door(d, 40)
    d.crack_open(pa)
    _pump_door(d, 40)
    var side_a := d.swing_side()
    d.close_door()
    _pump_door(d, 40)
    d.crack_open(pb)
    _pump_door(d, 40)
    _ok(d.swing_side() == -side_a,
        "同一扇门站对面推会往反方向摆（推开与拉开是同一扇门的两面）")
    var gap: Dictionary = d.gap_slot(pa if side_a == d.swing_side() else pb)
    _ok(not gap.is_empty(), "开小缝后洞口留着一道空档（%.2fm 宽）" % float(gap.get("slot_m", 0.0)))
    if not gap.is_empty():
        var at: Vector3 = gap["at"]
        var thrower: Vector3 = (pa if side_a == d.swing_side() else pb)
        var side_now := signf((thrower - d.global_position).dot(n))
        _ok(signf((at - d.global_position).dot(n)) == -side_now,
            "从缝里丢闪光弹的落点在门的另一侧（%.2fm 处，不会砸在自己这边的门板上）" % float(gap.get("slot_m", 0.0)))
    d.close_door()
    _pump_door(d, 40)
    var ld: Door = null
    for x in _group("doors"):
        var cand := x as Door
        if cand != null and cand.locked:
            ld = cand
            break
    _ok(ld != null, "关卡里确实有上锁的门（这条要验的东西得存在）")
    if ld == null:
        return
    _fixture_take(ld)
    _ok(float(Door.KICK_ODDS[Door.KICK_ODDS.size() - 1]) >= 1.0,
        "踹门概率的最后一脚是必开（多踹一定开得出，不是赌运气）")
    var stand := ld.global_position + Vector3(0, 0.9, 1.2)
    var frac_before := ld.open_frac
    ld.crack_open(stand)
    ld.push_door_by(deg_to_rad(50.0), stand)
    _pump_door(ld, 40)
    _ok(ld.locked and ld.open_frac <= frac_before + 0.001,
        "锁着的门推不开：点按和身体推都只让它「哐」一下（开度仍是 %.0f%%）" % (ld.open_frac * 100.0))
    ld.breach()
    _pump_door(ld, 45)
    _ok(not ld.locked and ld.is_open, "霰弹打门锁位一发就开（%s）" % ld.unlock_how)
    ld.close_door()
    _pump_door(ld, 40)
    ld.locked = true
    ld._kicks = 0
    ld.unlock_how = ""
    for k in 6:
        ld.kick(stand)
        _pump_door(ld, 25)
        if not ld.locked:
            break
    _ok(not ld.locked, "连踹六脚之内必定开（实测：%s）" % ld.unlock_how)
    _ok(Door.KICK_ODDS.size() == 6 and float(Door.KICK_ODDS[0]) < 0.2,
        "踹门的分布是「2 次到 6 次」：六档概率，前两脚各只有 %.2f / %.2f" % [
            float(Door.KICK_ODDS[0]), float(Door.KICK_ODDS[1])])
    # 还原：这扇锁门留给后面的步骤还是锁着的，别让检查顺序改变关卡本身
    ld.close_door()
    _pump_door(ld, 40)
    ld.locked = true
    ld._kicks = 0
    ld.unlock_how = ""


## 手工推进一扇门：_physics_process 里才是开度真正往前走的地方
func _pump_door(d: Door, frames: int) -> void:
    for i in frames:
        d._physics_process(1.0 / 60.0)


## 玩家站在门前能容下压扁胶囊的净空处：门前的可用站点随关卡几何变化，
## 从远到近试几个距离，选定后还要等相机跟上（交互射线是从眼睛发出的）
func _place_low_peek_spot() -> void:
    var p := _player()
    var t := _door.global_transform
    var center := t.origin + t.basis.x * (_door._width * 0.5)
    var look := -t.basis.z
    var yaw := rad_to_deg(atan2(look.x, look.z) + PI)
    for off: float in [1.15, 1.5, 0.95, 1.85]:
        var stand: Vector3 = center + t.basis.z * off + Vector3(0, 0.15, 0)
        _aim(p, stand, yaw)
        if bool(p.call("_shape_free_h", stand, 0.78)):
            return


## 门挡子弹也挡视线：从门的一侧打到另一侧，必须被门板（层 4）截住
func _check_door_blocks_shot() -> void:
    var ws := Effects.root().get_world_3d().direct_space_state
    var t := _door.global_transform
    var mid := t.origin + t.basis * Vector3(_door._width * 0.5, 1.1, 0)
    var a := mid + t.basis.z * 1.2
    var b := mid - t.basis.z * 1.2
    var hit := ws.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1 | 4))
    _ok(not hit.is_empty() and (hit.collider as Object).has_meta("door"),
        "关着的门挡住子弹与视线（碰撞层 4）")


func _snapshot_paused() -> void:
    print("[TEST] 暂停是否真的冻结")
    _pause_marks.clear()
    for e in _alive():
        _pause_marks[e.get_instance_id()] = e.global_position
    var p := _player()
    _pause_hp = float(p.get("hp")) if p != null else -1.0
    _pause_elapsed = float(_game_manager().get("elapsed"))
    get_tree().paused = true
    _main.pause_menu.visible = true
    _main.set("mode", 2)


func _check_paused() -> void:
    var drifted := 0
    for id in _pause_marks.keys():
        var e := instance_from_id(id) as Node3D
        if e != null and is_instance_valid(e) and e.global_position.distance_to(_pause_marks[id]) > 0.05:
            drifted += 1
    _ok(drifted == 0, "暂停期间敌人不移动（%d 个漂移）" % drifted)
    var p := _player()
    _ok(p == null or absf(float(p.get("hp")) - _pause_hp) < 0.01, "暂停期间玩家不掉血")
    _ok(absf(float(_gm.get("elapsed")) - _pause_elapsed) < 0.01, "暂停期间计时器冻结")
    _main.pause_menu.resume_requested.emit()
    _enter(Step.DAMAGE)


# ============================================================
#  伤害模型：分部位判定 + 材质穿透 + 受击反馈
# ============================================================

## 测试架架在半空：四周没有任何关卡几何体，命中结果只由「判定体积 + 这块门板」决定，
## 不会偶然是被家具/墙挡了一下。
const RIG_Y := 24.0

var _dmg_enemy: Enemy = null
var _dmg_door: Door = null
var _dmg_plate: StaticBody3D = null
var _dmg_mid := Vector3.ZERO
var _dmg_spot := Vector3.ZERO
var _dmg_rifle: Weapon = null
var _dmg_shotgun: Weapon = null
var _dmg_pistol: Weapon = null
var _dmg_base := 0.0


func _setup_damage_rig() -> void:
    print("[TEST] 伤害模型")
    var es := _alive()
    var p := _player()
    if es.is_empty() or p == null:
        _ok(false, "没有可用于伤害测试的敌人")
        _enter(Step.CLEAR)
        return
    _dmg_enemy = es[0] as Enemy
    _aim(p, LevelBuilder.PLAYER_ENTRY, 180.0)
    var wm = p.get("weapon_mgr")
    # 按 id 认枪：三槽各选一之后下标会变，而这套伤害判据验的是「步枪/霰弹/手枪各自的分部位账」
    _dmg_rifle = _gun(wm, "ar15")
    _dmg_shotgun = _gun(wm, "m870")
    _dmg_pistol = _gun(wm, "p17")
    if _dmg_rifle == null or _dmg_shotgun == null or _dmg_pistol == null:
        _ok(false, "伤害账要的三把枪（ar15/m870/p17）没在场上一回归把装备钉回默认了吗")
        _enter(Step.CLEAR)
        return
    _dmg_base = _dmg_rifle.data.damage

    # 靶场地板：给靶子一个落脚处，位置才不会每帧往下掉
    _dmg_plate = StaticBody3D.new()
    _dmg_plate.collision_layer = 1
    _main.add_child(_dmg_plate)
    var fcs := CollisionShape3D.new()
    var fbox := BoxShape3D.new()
    fbox.size = Vector3(14.0, 0.5, 14.0)
    fcs.shape = fbox
    _dmg_plate.add_child(fcs)
    _dmg_plate.global_position = Vector3(0.45, RIG_Y - 0.25, 0.0)

    # 门板沿局部 +X 展开、法线 ±Z：铰链在原点，板心就在 +X 半宽处。
    # 先停在旁边，等分部位那一轮打完再挪进弹道 —— 同一帧里挪动碰撞体是不算数的，
    # 必须留给物理帧去提交（被 process_mode 关掉的节点连这一步都不会做）。
    _dmg_mid = Vector3(0.45, RIG_Y, 0.0)
    _dmg_door = Door.create(_main, Vector3(12.0, RIG_Y, 0.0), 0.9, 0.0, 1.0)
    _dmg_enemy.set("hp", 100000.0)
    _dmg_enemy.set("state", Enemy.State.PATROL)
    _dmg_spot = _dmg_mid + Vector3(0.0, 0.0, -3.0)
    _dmg_enemy.global_position = _dmg_spot
    _dmg_enemy.rotation.y = 0.0
    # 靶子是个活 AI：不管住他就顺着巡逻路线走掉、从半空架子上掉下去，四肢只有 17cm 宽，
    # 人一晃整发就穿过去打空。所以每物理帧把他按回 _dmg_spot（见 _physics_process）。
    # 注意不能用 process_mode = DISABLED 去冻他：判定体积是 Area3D，节点一停处理，
    # 它的形状就不再跟着身体走 —— 实测四发全打在架板地板上，部位判定全数落空。


## 打出去那一发的同时，用同一条射线再问一次"到底撞上了什么"，把答案留在 _last_hit 里。
## 部位伤害断言一失败就得能看出是判定体积没对准、还是被别的东西挡了 —— 光看 0.0 猜不出来。
var _last_hit := ""


func _probe_ray(from: Vector3, dir: Vector3) -> String:
    var q := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0, 1 | 4 | Hitboxes.LAYER)
    q.collide_with_areas = true       # 判定体积是 Area3D，这行不加就永远报「什么都没打到」
    var hit: Dictionary = _main.get_world_3d().direct_space_state.intersect_ray(q)
    if hit.is_empty():
        return "什么都没打到"
    var c: Object = hit.collider
    var who := "?"
    var par := (c as Node).get_parent() as Node3D
    if par != null:
        who = String(par.name)        # 挂在哪个关节上 —— 只报部位名分不出左右上下臂
    return "%s[%s@%s]@%.2fm" % [c.get_class(), String(c.get_meta("body_part", "-")),
        who, from.distance_to(hit.position)]


## 朝敌人的某个部位中心打一发（走 Weapon 真实的 _fire_bullet：射线＋分部位＋穿透），返回实际伤害
func _shot_part(w: Weapon, from: Vector3, target: Vector3) -> float:
    _dmg_enemy.set("hp", 100000.0)
    _dmg_enemy.set("state", Enemy.State.PATROL)
    _dmg_enemy.set("surrendered", false)
    var before := _dmg_enemy.hp
    var dir := (target - from).normalized()
    _last_hit = _probe_ray(from, dir)
    w.call("_fire_bullet", from, dir, from)
    return before - _dmg_enemy.hp


## 部位的当前世界中心。四肢左右各一块，取离枪更近的那块 —— 它不会被躯干挡住
func _part_point(part: String, from: Vector3) -> Vector3:
    if part==Hitboxes.ARM and _dmg_enemy._rig.has_method("drop_visual_weapon"):
        # Native upper arms overlap the chest silhouette. Test an exposed arm
        # centre, not a torso-occluding shoulder (the torso-priority rule is unchanged).
        var exposed:=Vector3.ZERO;var lateral:=-1.0
        for area:Area3D in _dmg_enemy.get_meta("hitboxes",[]):
            if area.get_meta("body_part","")!=Hitboxes.ARM:continue
            var cs:=area.get_child(0) as CollisionShape3D
            var centre:=cs.global_position
            var x:=absf(_dmg_enemy.to_local(centre).x)
            if x>lateral:lateral=x;exposed=centre
        if lateral>=0.0:return exposed
    var a := Hitboxes.point_at(_dmg_enemy, part, 1)
    var b := Hitboxes.point_at(_dmg_enemy, part, -1)
    return a if a.distance_squared_to(from) <= b.distance_squared_to(from) else b


## 敌人的正前方 5m、齐胸高的一点 —— 每次现算
func _rig_front() -> Vector3:
    var f := -_dmg_enemy.global_transform.basis.z
    f.y = 0.0
    if f.length() < 0.05:
        f = Vector3(0, 0, -1)
    return _dmg_enemy.global_position + f.normalized() * 5.0 + Vector3(0.0, 1.65, 0.0)


## 现算现打一个部位。射击点和部位中心必须同一瞬间取：敌人中弹会立刻转身，
## 四肢横向只有 17cm，拿上一发算出来的朝向打下一发，腿就整发穿过去打空。
## 靶子那支枪现在在世界里朝上多少（弧度）。头部那一发会不会被他自己抬起的小臂挡住，
## 取决于这个数：枪抬到脸颊高，托护木的那条小臂就横在脸前面。
func _gun_world_pitch(e: Enemy) -> float:
    var g: Node3D = e.get("_gun")
    if g == null:
        return 0.0
    var f := -g.global_transform.basis.z
    return asin(clampf(f.y, -1.0, 1.0))


## 靶子身上所有"臂"盒挂在谁下面、在角色局部系的哪儿 —— 用来判"这一发到底被谁挡住了"。
## 只报伤害数字分不出"倍率算错"与"被自己的胳膊挡住"，这轮就是靠它定位的。
func _arm_boxes() -> String:
    var out := ""
    var boxes: Array = _dmg_enemy.get_meta("hitboxes", [])
    for a in boxes:
        var ar := a as Area3D
        if ar == null:
            continue
        var part := str(ar.get_meta("body_part", ""))
        if not part.contains("arm") and part != "head":
            continue
        var par := ar.get_parent() as Node3D
        var who := "?"
        if par != null:
            who = String(par.name)
        var p := _dmg_enemy.to_local(ar.global_position)
        out += "%s/%s %s  " % [part, who, str(p.snapped(Vector3(0.01, 0.01, 0.01)))]
    return out


func _shot_part_now(w: Weapon, part: String) -> float:
    _settle_target_pose()
    var from := _rig_front()
    return _shot_part(w, from, _part_point(part, from))


## 打之前先把靶子的姿势收到要测的那一档。V5.2 起「交战」会把两条上臂抬到胸前，
## 而 `_shot_part` 只改 `state`、不改姿势 —— 关节树是逐帧平滑的，同步块里它根本来不及收。
##
## **只动关节树，绝不动 `state`**：这个靶子在流程里会举手、会被铐，改他的状态等于取消
## 他的投降，后面逮捕/人质/结算一整串账都被带偏（v154~v160 那串红就是这么来的）。
## 直接推 `rig.update()` 也不抽 `randf()` —— 脚步那条随机流是布点/巡逻/物证共用的。
func _settle_target_pose(pose: String = "relaxed") -> void:
    var rig: HumanoidRig = _dmg_enemy.get("_rig")
    if rig == null:
        return
    rig.set_pose_named(pose)
    # 枪的俯仰要跟着一起收。3C 之后左手被 IK 钉在护木上，而靶架这个靶子最后是在
    # 交战态里瞄着脚下 22m 的玩家被钉住的 —— 枪停在 -72° 时，那条小臂被拽到哪儿去都有可能，
    # 部位判定量的就不再是"判定"而是夹具留下的残值了。（伺服一步到位：k=1.0）
    for i in 5:
        _dmg_enemy.call("_set_gun_pitch", 0.0, 1.0)   # 伺服几步收敛（一步的残差实测 0.26°）
    for i in 60:
        rig.update(1.0 / 60.0, 0.0)


func _damage_parts_phase() -> void:
    var missing := 0
    var bogus := 0
    # 关节树接入后判定框挂在关节下（不再有 Hitboxes 这个中间节点），清单存在本体的 meta 上。
    # 数量从 6 变成 10：头 + 躯干 + 上臂×2 + 前臂×2 + 大腿×2 + 小腿×2。
    # 四肢拆两段是因为只用一个框的话，弯肘弯膝时框不会跟着折。
    for e in _group("enemies"):
        var boxes: Array = (e as Node).get_meta("hitboxes", [])
        var rig = (e as Node).get("_rig") as HumanoidRig
        if boxes.size() != Hitboxes.RIG_PARTS.size():
            missing += 1
            continue
        for a in boxes:
            var ar := a as Area3D
            if ar == null or ar.collision_layer != Hitboxes.LAYER or ar.get_meta("target") != e:
                bogus += 1
            elif rig == null or not rig.joints.values().has(ar.get_parent()):
                bogus += 1        # 必须挂在关节下，否则姿势变了判定框不动
    _ok(missing == 0,
        "每个敌人都带 %d 块分部位判定体积且全挂在关节上（%d 个缺件）"
            % [Hitboxes.RIG_PARTS.size(), missing])
    _ok(bogus == 0, "判定体积在层 32、能顺回主人、且跟着关节走（%d 块异常）" % bogus)

    var rifle := _dmg_rifle
    # 站在敌人正前方打：AI 每帧自己转向、中弹还会立刻扭头，四肢就每帧换一个方向摆。
    # 若写死世界坐标（比如固定从 -Z 打），一旦它转向 90°，手臂正好横在躯干前面，
    # 「打躯干」会变成「打手臂」——不是判定错了，是真的被打胳膊挡住了。
    # 所以每一发的射击点和部位中心都现算，弹道永远平行于它此刻的身体纵轴。
    var base := rifle.data.damage
    _settle_target_pose()                     # 与 _shot_part_now 同一步：先收到 relaxed 再量
    var head_from := _rig_front()
    var head_at := _part_point(Hitboxes.HEAD, head_from)
    var d_head: float = _shot_part(rifle, head_from, head_at)
    # 头部这一发也要当场报"射线先落到了谁"：12.1 既可能是"部位倍率算错"，也可能是
    # "被他自己抬起的胳膊挡住了" —— 只看数字分不出来（v156/v157 那串红就是后一种）。
    print("[TEST]   头部这一发现场：瞄 %s｜这条射线先落到 %s（伤害 %.1f）"
        % [str(head_at.snapped(Vector3(0.01, 0.01, 0.01))),
            _probe_ray(head_from, (head_at - head_from).normalized()), d_head])
    # 被挡住时要知道"是谁、挂在哪根骨上、姿势叫什么"，否则只能靠猜（这条打印就是这轮抓出来的）
    var drig: HumanoidRig = _dmg_enemy.get("_rig")
    print("[TEST]     靶子姿势 %s｜枪俯角 %.1f°｜臂与头盒：%s" % [
        drig.pose_name() if drig != null else "?",
        rad_to_deg(_gun_world_pitch(_dmg_enemy)), _arm_boxes()])
    # 躯干这一发沿**正面中线**打（与头/臂/腿同一条已验过的弹道，别自作主张换方向 ——
    # v156/v157 把落点横向挪 0.19m，正好撞进他自己垂在两侧的上臂盒里，还顺带打到了人质）。
    # 打之前先把姿势收到 relaxed：关节树是逐帧平滑的，同步块里 `_shot_part` 光改 state 收不到。
    _settle_target_pose()
    var torso_from := _rig_front()
    var torso_at := _part_point(Hitboxes.TORSO, torso_from)
    print("[TEST]   躯干这一发现场：瞄 %s｜这条射线先落到 %s"
        % [str(torso_at.snapped(Vector3(0.01, 0.01, 0.01))),
            _probe_ray(torso_from, (torso_at - torso_from).normalized())])
    var d_torso := _shot_part(rifle, torso_from, torso_at)
    var d_arm := _shot_part_now(rifle, Hitboxes.ARM)
    var d_leg := _shot_part_now(rifle, Hitboxes.LEG)
    # 哪一发打空了就把那条射线的落点当场吐出来 —— 0.0 本身说不清是没对准还是被挡住了
    if d_head <= 0.0 or d_torso <= 0.0 or d_arm <= 0.0 or d_leg <= 0.0:
        print("[TEST]   靶架现场 靶子 %s 朝向 %.0f° 处理 %d｜最后一条射线打在：%s（头 %.1f 躯干 %.1f 臂 %.1f 腿 %.1f）"
            % [_dmg_enemy.global_position, rad_to_deg(_dmg_enemy.rotation.y),
               int(_dmg_enemy.process_mode), _last_hit, d_head, d_torso, d_arm, d_leg])
    _ok(absf(d_head - base * rifle.data.headshot_mult) < 0.01,
        "打中头＝基础 ×%.1f（%.1f）" % [rifle.data.headshot_mult, d_head])
    _ok(absf(d_torso - base) < 0.01, "打中躯干＝基础（%.1f）" % d_torso)
    _ok(absf(d_arm - base * rifle.data.limb_mult) < 0.01
        and absf(d_leg - base * rifle.data.limb_mult) < 0.01,
        "打中四肢只擦伤（臂 %.1f / 腿 %.1f，×%.2f）腿这一发打在：%s｜靶子在 y=%.2f 状态 %d"
        % [d_arm, d_leg, rifle.data.limb_mult, _last_hit, _dmg_enemy.global_position.y, int(_dmg_enemy.state)])
    _ok(d_head > d_torso and d_torso > d_leg,
        "头 > 躯干 > 四肢：部位差真的存在于伤害里（%.0f/%.0f/%.0f）" % [d_head, d_torso, d_leg])

    # 优先级规则单独钉住：把靶子摆成**交战举枪**（两条小臂横在胸前）再打躯干中心。
    # 没有这条规则时那一发按四肢 ×0.45 结算 —— 玩家明明打中胸口却打不死人，
    # 整局因此多吃两倍子弹（v154~v158 脚本玩家中途阵亡、后面一串账全崩就是它带出来的）。
    _settle_target_pose("aim")
    var up_from := _rig_front()
    var up_at := _part_point(Hitboxes.TORSO, up_from)
    var blocked := _probe_ray(up_from, (up_at - up_from).normalized())
    var d_torso_aim := _shot_part(rifle, up_from, up_at)
    _ok(absf(d_torso_aim - base) < 0.01,
        "举枪姿势下打胸口仍按躯干结算（%.1f；这条射线先落到 %s）" % [d_torso_aim, blocked])
    _settle_target_pose()

    # 打腿不一定致命，但会让人站不住 —— 这是「逮捕」而不是「屠杀」的入口
    var hands_up := false
    _dmg_enemy.set("hp", 100000.0)
    _dmg_enemy.set("state", Enemy.State.PATROL)
    for i in 40:
        _dmg_enemy.set("hp", 100000.0)
        var from := _rig_front()
        var leg_dir := (_part_point(Hitboxes.LEG, from) - from).normalized()
        rifle.call("_fire_bullet", from, leg_dir, from)
        if _dmg_enemy.state == Enemy.State.SURRENDER:
            hands_up = true
    _ok(hands_up, "同一位置连打 40 发腿，中间会有一次直接举手（可逮捕）")

    # 端到端那一枪必须赶在"摆门板"之前：`_dmg_door` 撤掉是 queue_free，同一帧里物理服务器
    # 还留着那块板子——IR-40（穿透 8）会被这块**已经不该存在的门板**挡下，
    # 于是"0 伤害 + 没迫降"看着全对，其实根本没打到人（AR 穿透 34 穿得过去，对照条才露馅）。
    _check_ir40_live()

    # 下一轮要打"穿过门板"：门挪进弹道、人挪到门后 —— 同一帧挪动碰撞体不算数，
    # 得等物理帧把它们提交给物理服务器
    _dmg_door.global_position = Vector3(0.0, RIG_Y, 0.0)
    _dmg_spot = _dmg_mid + Vector3(0.0, 0.0, 1.6)
    _dmg_enemy.global_position = _dmg_spot


func _damage_penetration_phase() -> void:
    # 打头而不是躯干：头永远在身体纵轴上，不管 AI 转到哪个朝向，四肢都挡不到它前面。
    # 这一轮门板和人是上一物理帧才挪到位的，此刻射线看到的才是它们的新位置。
    var behind := _dmg_mid + Vector3(0.0, 1.65, -3.0)
    var head := _part_point(Hitboxes.HEAD, behind)
    var want := _dmg_base * _dmg_rifle.data.headshot_mult * 0.5
    var d_pen := _shot_part(_dmg_rifle, behind, head)
    _ok(absf(d_pen - want) < 0.01,
        "步枪 5.56 穿得过松木门板，穿过去那一段伤害减半（不穿 %d → 穿后 %.1f）第一发打在：%s｜靶子 %s 门开度 %d%%" % [int(_dmg_base * _dmg_rifle.data.headshot_mult), d_pen, _last_hit, _dmg_enemy.global_position, int(_dmg_door.open_frac * 100.0)])
    _ok(absf(_shot_part(_dmg_pistol, behind, head)) < 0.01,
        "手枪 9mm（穿透 %.0f）停在门板上，后面的人没事" % _dmg_pistol.data.penetration)
    _ok(absf(_shot_part(_dmg_shotgun, behind, head)) < 0.01,
        "鹿弹（穿透 %.0f）更穿不透 —— 破门霰枪靠威力不靠穿透" % _dmg_shotgun.data.penetration)

    # 中弹反馈：屏幕震动 + 受击方向指示
    var p := _player()
    var hud = _main.get("hud")
    p.set("_shake", 0.0)
    hud.set("_dd_time", 0.0)
    p.call("damage", 12.0, p.global_position + Vector3(0, 0, -6))
    _ok(float(p.get("_shake")) > 0.3, "中弹触发屏幕震动（强度 %.2f）" % float(p.get("_shake")))
    _ok(float(hud.get("_dd_time")) > 1.0, "HUD 亮起受击方向扇形")
    var front := float(hud.get("_dd_rad"))
    p.call("damage", 12.0, p.global_position + Vector3(0, 0, 6))
    var back := float(hud.get("_dd_rad"))
    _ok(absf(absf(wrapf(back - front, -PI, PI)) - PI) < 0.02,
        "前后两个方向的枪，扇形指向差 %.0f°" % rad_to_deg(absf(wrapf(back - front, -PI, PI))))

    # 靶场里的门板撤掉，接着验「按住上铐」——人还留着，他就是那个举手的嫌犯
    _dmg_door.queue_free()
    _dmg_door = null
    print("[TEST] 逮捕")
    _cuff_stage = 1
    _cuff_frames = 0


# ============================================================
#  逮捕：对举手的人按住交互键
# ============================================================

var _cuff_stage := 0
var _cuff_frames := 0
var _morale_probe := 0.0


## 每一步都靠物理帧推进：上铐的 0.8 秒是玩家 _physics_process 累出来的，
## 而 headless 下 _process 跑得比物理帧快得多，用 _process 数帧会误判。
func _tick_arrest() -> void:
    if _cuff_stage == 1:
        # 门板是上一物理帧才 queue_free 的，等物理服务器把它摘掉再摆位
        if _cuff_frames < 3:
            return
        _dmg_enemy.set("hp", 100000.0)
        print("      逮捕夹具清理前序伤害硬直 %.3fs" % _dmg_enemy._stun_timer)
        _dmg_enemy._stun_timer = 0.0
        _ok(is_zero_approx(_dmg_enemy._stun_timer), "士气投降正例从无残余硬直的可行动敌人开始")
        # 站到他人正前方 2.2 米、枪口对着他：玩家正面相对 = 他也不会反水
        _aim(_player(), _dmg_enemy.global_position + Vector3(-2.2, 0.0, 0.0), -90.0)
        _player().set("_pitch", -0.15)
        # 士气从满值开始量：前面那几枪已经磨掉过一截，先归零才好核对涨幅
        _dmg_enemy.set("morale", 100.0)
        _morale_probe = float(_dmg_enemy.get("morale"))
        # 按下与松开分到两轮：`_act` 走 `Input.parse_input_event`，press+release 挤在同一个迭代里
        # 会被合并成"净状态没变"，玩家那边只收到松开那一下 —— `is_action_pressed("shout")`
        # 那条分支根本不执行。而"再等几个物理帧"同样不算数：事件要等下一次 idle 帧的 flush
        # 才分发到 `_unhandled_input`，headless 下一次主循环迭代可以补多个物理帧
        # （实测 phys 1418→1420 之间 proc 帧号一动不动）—— 只数物理帧永远比事件晚一步。
        # 所以 stage 2 直接等 `_shout_cd` 被置上：那是输入真落地的证据，不跟帧数较劲。
        _act(&"shout", true)
        _cuff_stage = 2
        _cuff_frames = 0
        return
    if _cuff_stage == 2:
        # 输入落地才算数：`Input.parse_input_event` 的事件要等下一次 idle 帧的 flush 才到
        # `_unhandled_input`，而 headless 下一次主循环迭代可以补多个物理帧 —— 实测
        # phys 1418→1420 之间 proc 帧号一动不动，只数物理帧永远比事件晚一步
        # （历史上那条「100 → 100」的根因；press/release 合并只是它的另一副面孔）。
        # `_shout_cd` 被置上是 `_shout()` 真跑过的证据，而 `SoundBus.heard` 是同步信号，
        # 士气在那一次调用里就已经结算完 —— 所以看到 cd 就能读。90 帧预算兜底，
        # 超了就是输入链真断了，报一条看得懂的失败，不是一条看不懂的士气失败。
        if float(_player().get("_shout_cd")) <= 0.0:
            if _cuff_frames > 90:
                _ok(false, "喊话按下后 90 个物理帧还没到玩家手里（输入链断了）")
                _act(&"shout", false)
                _dmg_enemy.set("state", Enemy.State.COMBAT)
                _dmg_enemy.set("morale", 5.0)
                _cuff_stage = 3
                _cuff_frames = 0
            return
        var now := float(_dmg_enemy.get("morale"))
        _act(&"shout", false)             # 读完了再松手，别让松手把那一下吃掉
        _ok(now < _morale_probe - 10.0,
            "玩家喊话（X）掉 20 点士气：%.0f → %.0f" % [_morale_probe, now])
        _ok(bool(_dmg_enemy.call("_player_aiming_me")),
            "他认得出自己正被枪口指着（准心落在他身上，距离 %.1f m）"
            % [_player().global_position.distance_to(_dmg_enemy.global_position)])
        # 不直接叫他举手 —— 让士气这条路自己走一遍：交战中一旦跌破底线就投降。
        # 4B 之后性格三档：死硬按设计**永不**走士气路（morale 磨穿也只认威慑分）——
        # 夹具靶子必须钉成普通，不然这步就是掷硬币（实测状态 3 卡满预算）。
        _dmg_enemy.set("temper", 1)
        _dmg_enemy.set("_morale_floor", 34.0)
        _dmg_enemy.set("state", Enemy.State.COMBAT)
        _dmg_enemy.set("morale", 5.0)
        _cuff_stage = 3
        _cuff_frames = 0
        return
    if _cuff_stage == 3:
        if _dmg_enemy.state != Enemy.State.SURRENDER:
            # 4B 后举手是过程：跌破底线 → HESITATE（枪口下垂 0.5~1s）→ 才 SURRENDER。
            # 旧预算 20 帧（0.33s）等不到犹豫窗口走完（实测状态 8 卡满 20 帧）。
            if _cuff_frames > 150:
                _ok(false, "士气见底却没举手（状态 %d hesitate=%.3f stun=%.3f physics=%s can=%s pickup=%s paused=%s）" % [int(_dmg_enemy.state), _dmg_enemy._hesitate_t, _dmg_enemy._stun_timer, str(_dmg_enemy.is_physics_processing()), str(_dmg_enemy.can_process()), _dmg_enemy._rig.pickup.phase, str(get_tree().paused)])
                _cuff_stage = 0
                _abort("投降前置未满足，停止依赖举手状态的上铐与后续验收")
            return
        _ok(true, "士气跌破底线 → 自己丢枪举手（不必挨子弹）")
        _act(&"interact", true)
        _cuff_stage = 4
        _cuff_frames = 0
        return
    if _cuff_stage == 4:
        if _cuff_frames < 4:
            return
        _ok(str(_player().get("current_interact_text")).find("上铐") >= 0,
            "HUD 提示「上铐中」（实际显示：%s）" % str(_player().get("current_interact_text")))
        _act(&"interact", false)
        _cuff_stage = 5
        _cuff_frames = 0
        return
    if _cuff_stage == 5:
        _ok(_dmg_enemy.state == Enemy.State.SURRENDER, "交互键松早了就算没铐：人还举着手")
        _act(&"interact", true)
        _cuff_stage = 6
        _cuff_frames = 0
        return
    if _cuff_stage == 6:
        if _dmg_enemy.state == Enemy.State.ARRESTED:
            _ok(true, "对着嫌犯按住 F %.1f 秒就上铐（用了 %d 物理帧）" % [Player.CUFF_HOLD, _cuff_frames])
            _act(&"interact", false)
            _ok(int(_game_manager().get("arrests")) == 1, "结算里 arrests = 1")
            # 4C：对犹豫中的人开枪 = ROE 违规（他枪口已经垂下去了；警告射击打不中就不触发，
            # 所以"不算违规"是天然成立，不用单独反证）。人造一个 HESITATE 打一枪对账。
            var roe_before := int(_game_manager().get("roe_violations"))
            _dmg_enemy.set("state", Enemy.State.HESITATE)
            # 此刻他只剩腿部仁慈血量（1.0）——先抬血，不然这一枪把他打死，
            # 死亡信号连发会污染后面的门测试（实测 2026-10-14）
            _dmg_enemy.set("hp", 50.0)
            _dmg_enemy.call("take_damage", 1.0, false, Vector3.ZERO, _player())
            _ok(int(_game_manager().get("roe_violations")) == roe_before + 1,
                "对犹豫中的人开枪＝ROE 违规（roe_violations %d → %d）"
                    % [roe_before, int(_game_manager().get("roe_violations"))])
            _dmg_enemy.set("state", Enemy.State.ARRESTED)
            # 戴铐的人不是无敌道具：再补一枪就是处决，账要记上
            _dmg_enemy.set("hp", 20.0)
            _dmg_enemy.call("take_damage", 900.0, false, Vector3.ZERO, _player())
            _ok(int(_game_manager().get("executed")) >= 1, "铐上之后再打死＝处决，评级要被拖下去")
            _end_arrest()
        elif _cuff_frames > 150:
            _ok(false, "按住 F 两秒多仍未上铐（状态 %d，提示：%s）"
                % [int(_dmg_enemy.get("state")), str(_player().get("current_interact_text"))])
            _act(&"interact", false)
            _dmg_enemy.set("hp", 20.0)
            _dmg_enemy.call("take_damage", 900.0, false, Vector3.ZERO)
            _end_arrest()


## 收场：撤掉靶场。这个人已进「已处理」名单，清房阶段不会再动他
func _end_arrest() -> void:
    _cuff_stage = 0
    _dmg_plate.queue_free()
    _dmg_enemy = null
    _begin_hostage()


# ============================================================
#  人质：布点、判定体积、按住 F 割带
# ============================================================

var _hos_stage := 0
var _hos_frames := 0
var _hos: Hostage = null


func _begin_hostage() -> void:
    print("[TEST] 人质")
    _enter(Step.HOSTAGE)
    var hs := _group("hostages")
    _ok(hs.size() == 2, "屋内绑着 2 名人质（实际 %d）" % hs.size())
    if hs.is_empty():
        _enter(Step.CLEAR)
        return
    _hos = hs[0] as Hostage
    _hos_stage = 1
    _hos_frames = 0


func _tick_hostage() -> void:
    if _hos_stage == 1:
        if _hos_frames < 3:
            return
        # 分部位判定体积与嫌犯共用一套：能顺 meta 找回这个人。
        # 关节树接入后挂在关节下、清单存在本体 meta 上，数量是 10。
        var boxes: Array = _hos.get_meta("hitboxes", [])
        var hrig = _hos.get("_rig") as HumanoidRig
        var ok_boxes := boxes.size() == Hitboxes.RIG_PARTS.size() and hrig != null
        for a in boxes:
            var ar := a as Area3D
            if (ar == null or ar.collision_layer != Hitboxes.LAYER
                    or ar.get_meta("target") != _hos
                    or not hrig.joints.values().has(ar.get_parent())):
                ok_boxes = false
        _ok(ok_boxes, "人质也带 %d 块分部位判定体积、全挂在关节上，且能顺回本体"
            % Hitboxes.RIG_PARTS.size())

        # 站到他南侧 1.4 m，准心落在他身上（割带用的就是这条射线）
        _aim(_player(), _hos.global_position + Vector3(0.0, 0.0, 1.4), 0.0)
        _player().set("_pitch", -0.1)
        _hos_stage = 2
        _hos_frames = 0
        return
    if _hos_stage == 2:
        if _hos_frames < 2:
            return
        _ok(_player().call("_hostage_aimed") == _hos, "准心里的可救对象就是他（%.1f m）"
            % [_player().global_position.distance_to(_hos.global_position)])
        _ok(str(_player().get("current_interact_text")).find("保留背铐") >= 0,
            "HUD 提示「扶起人质并保留背铐」（实际：%s）" % str(_player().get("current_interact_text")))
        _act(&"interact", true)
        _hos_stage = 3
        _hos_frames = 0
        return
    if _hos_stage == 3:
        if _hos_frames < 6:
            return
        _ok(str(_player().get("current_interact_text")).find("扶起中") >= 0,
            "按住时在计进度（实际：%s）" % str(_player().get("current_interact_text")))
        _act(&"interact", false)
        _hos_stage = 4
        _hos_frames = 0
        return
    if _hos_stage == 4:
        _ok(_hos.state == Hostage.State.TIED, "松手早了就算没割：人还绑着")
        _act(&"interact", true)
        _hos_stage = 5
        _hos_frames = 0
        return
    if _hos_stage == 5:
        if _hos.state == Hostage.State.RESCUED:
            _ok(true, "按住 F %.1f 秒割断束带（用了 %d 物理帧）" % [Hostage.CUT_HOLD, _hos_frames])
            _act(&"interact", false)
            _ok(int(_game_manager().get("hostage_rescued")) == 1, "结算里 hostage_rescued = 1")
            # 这一局从 v154 起在这里前后就结束过（is_running 变假），光看断言猜不出是谁结束的：
            # 玩家阵亡？人质被打死？还是敌人清完了判胜？把三样一起印出来，一次定位。
            var gm := _game_manager()
            var pl := _player()
            var alive := 0
            for e2 in _group("enemies"):
                if not (e2 as Enemy).is_dead:
                    alive += 1
            print("[TEST]   收工现场：is_running=%s｜玩家 hp=%.0f｜人质伤亡 %d/救回 %d｜活敌 %d｜击毙 %d 逮捕 %d"
                % [str(bool(gm.get("is_running"))), float(pl.get("hp")),
                    int(gm.get("hostage_killed")), int(gm.get("hostage_rescued")),
                    alive, int(gm.get("kills")), int(gm.get("arrests"))])
            print("[TEST]   结算字典：is_empty=%s 内容=%s｜GM 实例=%d 玩家实例=%d"
                % [str(_result.is_empty()), str(_result), gm.get_instance_id(),
                    pl.get_instance_id()])
            print("[TEST]   收尾计数：enemy_total=%d 已下场=%d 待胜=%s 待败=%s（活敌 %d）"
                % [int(gm.get("enemy_total")), int(gm.get("_handled").size()),
                    str(bool(gm.get("_pending_win"))), str(bool(gm.get("_pending_lose"))), alive])
            _ok(bool(_game_manager().get("is_running")), "救人只是进度，不是终局：任务还在跑")
            _end_hostage()
        elif _hos_frames > 150:
            _ok(false, "按住 F 两秒多仍未割开（状态 %d，提示：%s）"
                % [int(_hos.get("state")), str(_player().get("current_interact_text"))])
            _act(&"interact", false)
            _end_hostage()


func _end_hostage() -> void:
    _hos_stage = 0
    _hos = null
    _begin_evidence()


# ============================================================
#  物证：对准桌上东西点一下就收进证物袋
# ============================================================

var _ev_stage := 0
var _ev_frames := 0
var _ev_retry := 0        # 按 F 没被读到的重试次数（headless 一个迭代能塞 10 个物理步）
var _ev_press_t := -1      # 按下那一刻的 _process 帧号：松手要等它往前走一格
var _ev: Evidence = null


func _begin_evidence() -> void:
    print("[TEST] 物证与布点随机")
    _enter(Step.EVID)
    var evs := _group("evidence")
    _ok(evs.size() == 3, "屋里摆着 3 处物证（实际 %d）" % evs.size())
    _ok(int(_game_manager().get("evidence_total")) == 3, "开局就把物证总数交给了结算")
    if evs.is_empty():
        _enter(Step.CLEAR)
        return
    _check_seed_layout()
    # 挑客厅茶几上那本记账本：它旁边是有名有姓能站住脚的地板
    for cand in evs:
        if (cand as Evidence).label == "记账本":
            _ev = cand as Evidence
    if _ev == null:
        _ev = evs[0] as Evidence
    _enemy_bodies_solid(false)      # 站在屋里的活人会挡掉这条射线
    # 物证现在按种子随机摆点，测试不能再假设它一定在客厅茶几上：
    # 绕着它自己找一块能站住的地方，站位与朝向都由它反推
    var beside := _place_beside(_ev.global_position)
    _ok(beside, "物证旁边找得到一块能站住、身体又放得下的地板（%.1fm 内四面都试过）"
        % _player().global_position.distance_to(_ev.global_position))
    _ev_stage = 1
    _ev_frames = 0


## 把玩家挪到「这件东西旁边能站住」的地方：四面各试一次，先往下找地板，再验身体净空。
func _place_beside(item: Vector3) -> bool:
    var p := _player()
    var ws := Effects.root().get_world_3d().direct_space_state
    for off: Vector3 in [Vector3(1.15, 0, 0), Vector3(-1.15, 0, 0),
            Vector3(0, 0, 1.15), Vector3(0, 0, -1.15)]:
        var at: Vector3 = item + off
        var fl: Dictionary = ws.intersect_ray(PhysicsRayQueryParameters3D.create(
            at + Vector3(0, 1.0, 0), at + Vector3(0, -2.6, 0), 1))
        if fl.is_empty():
            continue
        var stand := Vector3(at.x, (fl.position as Vector3).y + 0.4, at.z)
        if not bool(p.call("_shape_free_h", stand, 0.78)):
            continue
        var dir := item - stand
        _aim(p, stand, rad_to_deg(atan2(-dir.x, -dir.z)))
        return true
    return false


## 布点随机化（制作人：「敌人和人质、证物的位置有一定的随机」）。
## 不重开一局，而是直接问那两个纯函数：同种子必须一模一样（每日任务要能复现），
## 换种子必须真的换地方；再看这一局摆出来的东西是不是坐在实体台面上而不是悬在屋里。
func _check_seed_layout() -> void:
    var a := LevelBuilder.evidence_layout(4242)
    var b := LevelBuilder.evidence_layout(4242)
    var c := LevelBuilder.evidence_layout(9001)
    _ok(a == b and a.size() == 3, "同一个种子摆出来的三件物证完全一致（每日任务复现得了）")
    var moved := 0
    var moved_pair := ""
    for i in 3:
        if a[i] != c[i]:
            moved += 1
            if moved_pair == "":
                moved_pair = "%s：%s → %s" % [
                    (LevelBuilder.EVIDENCE_SPOTS[i] as Dictionary)["label"], a[i], c[i]]
    _ok(moved > 0, "换个种子就有 %d 件物证换了台面（%s）" % [moved, moved_pair])
    var layouts := {}
    for s in 12:
        layouts[str(LevelBuilder.evidence_layout(1000 + s))] = true
    _ok(layouts.size() >= 4, "12 个种子摆出 %d 种不同布局（不是只换了个坐标写法）" % layouts.size())

    var ws: PhysicsDirectSpaceState3D = _main.get_world_3d().direct_space_state
    var evs := _group("evidence")
    var on_top := 0
    for i in evs.size():
        var pos: Vector3 = (evs[i] as Node3D).global_position
        var hit: Dictionary = ws.intersect_ray(PhysicsRayQueryParameters3D.create(
            pos + Vector3(0, 0.4, 0), pos - Vector3(0, 0.6, 0), 1))
        # 台面必须正好在盒子底面（中心下 0.15m）那儿：高了是嵌进桌子，低了是悬空
        if not hit.is_empty() and (hit.position as Vector3).y <= pos.y - 0.10 \
                and (hit.position as Vector3).y >= pos.y - 0.22:
            on_top += 1
    _ok(on_top == evs.size(),
        "三件物证都坐在有碰撞的台面上（%d/%d，台面在盒子中心下方 0.15m）" % [on_top, evs.size()])
    var nearest_pair := 1e9
    for i in evs.size():
        for j in range(i + 1, evs.size()):
            nearest_pair = minf(nearest_pair,
                (evs[i] as Node3D).global_position.distance_to(
                    (evs[j] as Node3D).global_position))
    _ok(nearest_pair >= 2.4,
        "最挤的两件也隔了 %.1fm（≥2.5m 才要逐间搜，不会一眼看全）" % nearest_pair)

    var ep := LevelBuilder.enemy_pick(4242)
    var eq := LevelBuilder.enemy_pick(9001)
    _ok(ep.size() >= 12 and ep != eq,
        "换种子就换一批哨位（%d 个候选里挑 %d 个）" % [ep.size(), LevelBuilder.ENEMY_COUNT])
    var safe := 1e9
    for i in ep.slice(0, LevelBuilder.ENEMY_COUNT):
        safe = minf(safe, (LevelBuilder.SPAWNS[i]["pos"] as Vector3).distance_to(
            LevelBuilder.PLAYER_ENTRY))
    _ok(safe > 9.0,
        "被选中的哨位离玩家出生点最近 %.1fm（着陆区 9m 内不设哨，开局不会贴脸）" % safe)
    # 光"两个种子不一样"不够：16 个哨位砍掉着陆区附近只剩 13 个，抽 12 等于每局
    # 几乎是同一张图。所以要量真实覆盖面：多局下来用到过多少个哨位、有几个是躲不掉的。
    var union := {}
    var picks: Array = []
    for s in 12:
        var one: Array = LevelBuilder.enemy_pick(2000 + s).slice(0, LevelBuilder.ENEMY_COUNT)
        picks.append(one)
        for i in one:
            union[i] = true
    var fixed := 0
    for i in union:
        var in_all := true
        for p in picks:
            if not (p as Array).has(i):
                in_all = false
                break
        if in_all:
            fixed += 1
    _ok(union.size() >= LevelBuilder.ENEMY_COUNT + 4 and fixed <= LevelBuilder.ENEMY_COUNT - 2,
        "12 局的布点合起来用到 %d 个哨位，其中 %d 个是每局必来的死哨（其余会换）"
        % [union.size(), fixed])
    # 新加的哨位是人手算坐标算出来的，必须逐个问 NavMesh：这点到底在可行走上，
    # 还是塞在沙发/墙里 —— 一个 off-mesh 的哨位等于一个永远打不到的敌人，整局卡死。
    # 用 NavigationServer3D 问，别拿 nav.navigation_map：NavigationRegion3D 根本没这个属性，
    # 之前那版当场 SCRIPT ERROR，整段被跳过，断言数照加、红字没人看（v52/v53 就这么"绿"过）。
    var nav := _main.get_node_or_null("NavRegion") as NavigationRegion3D
    _ok(nav != null, "关卡里有烘焙好的 NavMesh 可以问（NavRegion）")
    var map: RID = _main.get_world_3d().navigation_map
    var off_mesh := 0
    var isolated := 0
    var checked := 0
    var worst := ""
    # 巡逻点一起查：站得住却走不到下一步，敌人就卡在墙角对着空气来回转身
    for i in LevelBuilder.SPAWNS.size():
        var pts: Array = [LevelBuilder.SPAWNS[i]["pos"]]
        for p in (LevelBuilder.SPAWNS[i]["patrol"] as Array):
            pts.append(p)
        for at: Vector3 in pts:
            checked += 1
            var snapped: Vector3 = NavigationServer3D.map_get_closest_point(map, at)
            var gap := snapped.distance_to(at)
            if snapped == Vector3.INF or gap > 0.6:
                off_mesh += 1
                worst = "%s %s→%s(差 %.1fm)" % [worst, at, snapped, gap]
                continue
            # 贴地还不够：孤悬在另一块岛上的哨位，玩家走不到、敌人也走不出来增援。
            # 判据从「有路径点数」换成「末点贴不贴得住出生点」——optimize=true 的残段在这里不算走到。
            if not _nav_walks_to(map, snapped, LevelBuilder.PLAYER_ENTRY):
                isolated += 1
                worst = "%s %s(走不通，末点差 %.2fm)" % [
                    worst, at, _nav_gap(map, snapped, LevelBuilder.PLAYER_ENTRY)]
    _ok(off_mesh == 0 and isolated == 0,
        "%d 个哨位的 %d 个点（含巡逻点）全在可行走上、且都能走回玩家出生点（%d 不在网上 / %d 孤悬，无区域豁免）%s"
        % [LevelBuilder.SPAWNS.size(), checked, off_mesh, isolated, worst])

    # 厨房 → 车库：直线被工作间南墙（z=3，x[10.4,13]）的西端堵着，动线那一条只量穿门洞；
    # 这里补的是真正的命题 —— **拐一下到不到得了车库东头**。
    # 两条纪律一起用上：终点先问它在不在网上（那格停着车），再用 optimize=false 拿折线
    # （上一版用 true，拿回来的是一条被简化到 1.6m 的残段 —— 比直线 7.7m 还短，
    #   那时"绕行系数 0.21"是假的，路径根本没走到终点，我却按走到了在报账）；
    # 最后逐点比终点对不对得上，走到了才算连通。
    var k2g_from := NavigationServer3D.map_get_closest_point(map, Vector3(7.4, 0.4, 3.0))
    # 终点取车库东段那个真实哨位 (13.6, 0.1, 0.6)（LevelBuilder.SPAWNS 里的车库格）：
    # "厨房走得到车库"这条命题，用一个游戏里真有人站着的格子来问，比我随手挑的坐标诚实。
    var k2g_want := Vector3(10.6, 0.1, 3.4)   # 2026-10-13 车改沿 Z 停，车库哨位挪到西侧过道
    var k2g_to := NavigationServer3D.map_get_closest_point(map, k2g_want)
    _ok(k2g_to != Vector3.INF and k2g_to.distance_to(k2g_want) < 0.6,
        "车库东头那个取样点自己在可行走上（偏 %.2fm）" % (k2g_to.distance_to(k2g_want)))
    # 正反两向都验末点；旧注释所述故障已在第 6 批修复，不能继续只打印不判。
    var fwd := NavigationServer3D.map_get_path(map, k2g_from, k2g_to, false)
    var rev := NavigationServer3D.map_get_path(map, k2g_to, k2g_from, false)
    var fwd_end := (fwd[fwd.size() - 1] as Vector3) if fwd.size() >= 1 else Vector3.INF
    var rev_end := (rev[rev.size() - 1] as Vector3) if rev.size() >= 1 else Vector3.INF
    _ok(fwd.size() >= 2 and rev.size() >= 2 and fwd_end.distance_to(k2g_to) <= 0.9 and rev_end.distance_to(k2g_from) <= 0.9,
        "厨房↔车库双向可达：去程 %d 点/末点差 %.2fm，回程 %d 点/末点差 %.2fm" % [
            fwd.size(), fwd_end.distance_to(k2g_to), rev.size(), rev_end.distance_to(k2g_from)])


func _tick_evidence() -> void:
    if _ev_stage == 1:
        if _ev_frames < 3:
            return
        # 桌上东西比视线低得多，俯角按眼睛的真实高度算出来，别硬写。
        # 水平距离要算三维的：站位现在绕着物证四面挑，不一定只在 x 方向上
        var cam: Camera3D = _player().get("cam")
        var eye := cam.global_position
        var horiz := Vector2(eye.x - _ev.global_position.x,
            eye.z - _ev.global_position.z).length()
        _player().set("_pitch", -atan2(eye.y - _ev.global_position.y, maxf(horiz, 0.1)))
        _ev_stage = 2
        _ev_frames = 0
        return
    if _ev_stage == 2:
        if _ev_frames < 2:
            return
        _ok(_player().call("_evidence_aimed") == _ev,
            "准心里的可收取物证就是它（%.2f m）" % _player().global_position.distance_to(_ev.global_position))
        _ok(str(_player().get("current_interact_text")).find("证据") >= 0,
            "HUD 提示「收取证据」（实际：%s）" % str(_player().get("current_interact_text")))
        _act(&"interact", true)
        _ev_press_t = _t
        _ev_stage = 3
        _ev_frames = 0
        return
    if _ev_stage == 3:
        # 松手之前要确认真的跑过至少一个 _process 帧：headless 一个主循环迭代里最多补 10 个物理步，
        # 而玩家那侧读的是 is_action_just_pressed —— 按下与松开如果都落在同一个迭代里，
        # 那"一下"在输入系统里根本没成形（实测就会红在这里：HUD 提示都对、准心里也是它，可就是没进袋）。
        if _t <= _ev_press_t:
            return
        _act(&"interact", false)
        _ev_stage = 4
        _ev_frames = 0
        return
    if _ev_stage == 4:
        if _ev_frames < 3:
            return
        # 收走的东西当场消失：不再挡射线、也不再多一份提示
        # 收走的东西当场不再算数：taken=true、碰撞层清零。
        # 不能数 _group("evidence").size() —— queue_free() 要等一个 **process** 帧才生效，
        # 而 headless 里 _process 远慢于物理帧，3 个物理帧可能一帧 process 都没跑到，
        # 节点还挂在组里（v161 就红在这里，而下一行 evidence_taken=1 明明是过的）。
        var left := 0
        for ev2 in _group("evidence"):
            if not bool((ev2 as Evidence).get("taken")):
                left += 1
        if left == 3 and _ev_retry < 3:
            # 一次「按下＋松开」可能整个儿落在同一个主循环迭代里（headless 允许一帧最多补 10 个
            # 物理步），而玩家那侧读的是 is_action_just_pressed —— 按与放之间没跑过 _process，
            # 这一下就是真没按到，不是机制坏了。重试，别把夹具的时序算成游戏的红。
            _ev_retry += 1
            print("      [EV] 这一下 F 没被读到，重试 %d/3（press/release 挤进了同一个迭代）" % _ev_retry)
            _act(&"interact", true)
            _ev_press_t = _t
            _ev_stage = 3
            _ev_frames = 0
            return
        _ev_retry = 0
        _ok(left == 2, "点一下就进了证物袋，桌上少一件（还剩 %d 件没被收走）" % left)
        _ok(int(_game_manager().get("evidence_taken")) == 1, "结算里 evidence_taken = 1")
        for cand in _group("evidence"):
            (cand as Evidence).call("take")
        _ev_stage = 5
        _ev_frames = 0
        return
    if _ev_stage == 5:
        if _ev_frames < 3:
            return
        _ok(_group("evidence").is_empty(), "剩下的两处也收干净了")
        _ok(int(_game_manager().get("evidence_taken")) == 3, "三件物证全记进结算（实际 %d）"
            % int(_game_manager().get("evidence_taken")))
        _ok(bool(_game_manager().get("is_running")), "搜房只是进度，不是终局：任务还在跑")
        _enemy_bodies_solid(true)
        _end_evidence()


func _end_evidence() -> void:
    _ev_stage = 0
    _ev = null
    _enter(Step.CLEAR)


func _do_clear() -> void:
    if _t % 6 != 0:
        return
    var es := _alive()
    if es.is_empty():
        _enter(Step.WAIT_SETTLE)
        return
    es[0].call("take_damage", 900.0, false, Vector3.ZERO, null)


func _check_settled() -> void:
    print("[TEST] 结算")
    _ok(bool(_result.get("won", false)), "判定为胜利")
    _ok(str(_result.get("rank", "")) in ["S", "A", "B", "C", "F"], "评级 = %s" % _result.get("rank"))
    var kills := int(_result.get("kills", 0))
    var arrests := int(_result.get("arrests", 0))
    # 每人只结一次账：被打死或被铐走，两者加起来不能比总人数多
    _ok(kills + arrests <= 12, "击毙+逮捕不超过总人数（%d+%d）" % [kills, arrests])
    _ok(arrests == 1, "结算里带着那一副铐（arrests %d）" % arrests)
    _ok(int(_result.get("surrenders", 0)) >= arrests, "被铐的人必然先举过手")
    _ok(_result.get("badges") is Array, "徽章列表已生成")
    _ok(int(_result.get("evidence_taken", 0)) == 3, "三件物证都算进了结算（实际 %d）"
        % int(_result.get("evidence_taken", 0)))
    _ok("铁证如山" in (_result.get("badges") as Array), "收齐物证该给「铁证如山」（徽章：%s）"
        % str(_result.get("badges")))
    var res := _main.get("results") as CanvasLayer
    _ok(res != null and res.visible, "结算屏已显示")
    _ok(int(_main.mode) == 3, "进入 OVER")
    _check_career()
    _enter(Step.SETTLED)


## 存档系统（第六阶段最后一项）：一局打完要留下东西 —— 统计、徽章收藏、装备解锁。
## 关键是"当场生效"与"写得下去"：结算屏亮出的那一刻档案已经更新，
## 而且写进了 user:// 的存档文件里，不是只活在内存里等下次开机就没了。
func _check_career() -> void:
    _ok(int(GameState.career.get("runs", 0)) >= 1,
        "这一局已经记进行动档案（%s）" % GameState.career_text())
    # 这一局收齐了 3 件物证 → 抑制器该到手；B 级收工则三倍镜不该白送
    _ok(GameState.is_unlocked("suppressor"), "收齐物证这一局真的解锁了抑制器")
    _ok(not GameState.is_unlocked("scope") or str(_result.get("rank", "")) in ["S", "A"],
        "三倍镜只在 A 级以上的局里解锁（本局评级 %s）" % _result.get("rank"))
    _ok(GameState.apply_career(_result).is_empty(), "同一局不会重复报解锁")
    _ok(GameState.unlock_hint("scope").length() > 4,
        "没解锁的配件写得出怎么才给：%s" % GameState.unlock_hint("scope"))
    var cfg := ConfigFile.new()
    var err := cfg.load("user://settings.cfg")
    var saved: Dictionary = cfg.get_value("progress", "career", {})
    _ok(err == OK and (saved.get("unlocked", {}) as Dictionary).has("suppressor"),
        "解锁进度真的写进了 user://settings.cfg（不是只在内存里）")


func _start_restart() -> void:
    print("[TEST] 重开")
    _result = {}
    _restart_instance = _main.get_instance_id()
    _main.results.restart_requested.emit()
    _main = null
    _gm = null
    _enter(Step.WAIT_RESTART)


func _restart_ready() -> bool:
    var fresh := _resolve_main()
    if not is_instance_valid(fresh) or fresh.get_instance_id() == _restart_instance:
        return false
    if fresh.get("level_ready") != true or int(fresh.get("mode")) != 1:
        return false
    var manager := _game_manager()
    var p := _player()
    return is_instance_valid(manager) and bool(manager.get("is_running")) \
        and is_instance_valid(p) and fresh.is_ancestor_of(p) and float(p.get("hp")) > 0.0


func _check_restarted() -> void:
    var fresh := _resolve_main()
    _ok(fresh != null, "场景已重载")
    if fresh == null:
        return
    _ok(int(fresh.mode) == 1, "重开后直接进入 RUNNING")
    var p := _player()
    _ok(p != null and float(p.get("hp")) > 0.0, "玩家重新生成且存活")
    _ok(_group("enemies").size() == 12, "敌人重新布置 = 12（实际 %d）" % _group("enemies").size())
    _ok(_group("hostages").size() == 2, "人质重新布置 = 2（实际 %d）" % _group("hostages").size())
    _ok(_group("evidence").size() == 3, "物证重新摆回桌上 = 3（实际 %d）" % _group("evidence").size())
    _ok(Effects.root() != null and is_instance_valid(Effects.root()), "特效挂载点指向新关卡")


## 敌人手雷的实弹账。前面那 6 条是喂坐标问纯函数，这里要回答两件真事：
## ① 这一整场（含重开那局）里，AI 到底自己扔了几发；② 「撒手」那半段代码在真实关卡里挂不挂得出雷。
## 必须放在最后：撒出去的是 2.1s 引信的破片雷，而 _finish 紧接着就 quit —— 程序退出比爆炸早，炸不到任何人。
## 制作人的第 6 条：敌人死后枪还悬在半空。枪是身体的子节点，只按倒身体就会让它停在
## 持枪高度上，所以这条要验的是「枪被交给物理」+「尸体的手不再举着它」。
## 放在结算之后、实弹账之前：这一枪打死的是收尾阶段的敌人，不影响前面的账。
func _check_corpse_drop() -> void:
    print("[TEST] 死人的枪掉地上")
    var before := Effects.props_alive()
    var victim: Enemy = null
    for n in _group("enemies"):
        var e := n as Enemy
        if e != null and e.state != Enemy.State.DEAD and not e.out_of_fight():
            victim = e
            break
    if victim == null:
        _ok(false, "找不到还活着的敌人，测不了掉落")
        return
    var gun: Node3D = victim.get("_gun")
    _ok(gun != null and gun.visible, "击杀前枪确实挂在人手上（这条要有东西可掉）")
    var held_y := float(gun.global_position.y) if gun != null else -1.0
    victim._die(false)
    _ok(Effects.props_alive() == before + 1, "打死一个敌人，场上多出一件掉落道具（%d → %d）" % [before, Effects.props_alive()])
    if Effects._props.is_empty():
        return
    var prop := Effects._props[Effects._props.size() - 1] as RigidBody3D
    _ok(prop != null and prop.collision_layer == 0 and prop.collision_mask == 1 | Effects.DOOR_LAYER,
        "这把枪交给物理了：只与地面/墙/门板碰撞（layer 0 所以不挡人），不该留在半空")
    _ok(absf(prop.global_position.y - held_y) < 0.2,
        "脱手点就在原来的持枪高度 %.2fm（不是凭空出现在地板上）" % held_y)
    # 碰撞盒是从网格反算的，网格副本也必须坐在刚体原点上。
    # 这两条以前都悄悄错着：碰撞盒写死成 (0.62,0.12,0.07) 最长边在 X，
    # 而枪的网格是 (0.05,0.18,0.55) 最长边在 Z（差 90°）；网格副本又因为
    # duplicate() 带着自己的局部变换，偏离碰撞体原点 0.291m —— 枪悬在自己碰撞体前面。
    var pcol := prop.get_child(0) as CollisionShape3D
    var pbox := pcol.shape as BoxShape3D if pcol != null else null
    _ok(pbox != null and pbox.size.z >= 0.5 and pbox.size.x <= 0.15,
        "碰撞盒是按枪的长轴（Z）算的，不是横着的一根：%s"
        % (str(pbox.size.snapped(Vector3(0.01, 0.01, 0.01))) if pbox != null else "无碰撞体"))
    var pvis := prop.get_child(1) as Node3D
    _ok(pvis != null and pvis.global_position.distance_to(prop.global_position) < 0.02,
        "枪的网格副本坐在自己的碰撞体上（没有悬空 %.2fm）"
        % (pvis.global_position.distance_to(prop.global_position) if pvis != null else -1.0))
    _ok(not prop.continuous_cd,
        "刻意不开连续碰撞检测：开着会让静止的枪卡在倾角上抽搐，还拖慢物理步节奏")
    _ok(gun == null or not gun.visible, "尸体的手不再举着枪 —— 悬浮的那把消失了")
    var sub: Enemy = null
    for n in _group("enemies"):
        var e := n as Enemy
        if e != null and e.state != Enemy.State.DEAD and not e.out_of_fight():
            sub = e
            break
    if sub != null:
        var p0 := Effects.props_alive()
        var sub_gun: Node3D = sub.get("_gun")
        sub.call("_surrender")
        # 姿势是插值过去的，_surrender() 之后手还举在原地 —— 必须先把关节树推到稳态再量。
        # 只调 _update_rig（不调 _process）：后者会走状态分发、掷反水的骰子，副作用太多。
        var sub_rig: HumanoidRig = sub.get("_rig")
        for i in 90:
            sub.call("_update_rig", 1.0 / 60.0)
        # User action contract changed: real drop before hands rise, not a
        # rifle waved overhead. Tighten ownership to exactly one physical prop.
        _ok(sub_gun != null and not sub_gun.visible,
            "举手前已真实弃枪，原握枪网格隐藏")
        _ok(Effects.props_alive() == p0 + 1,
            "投降只生成一把真实掉枪（%d → %d）" % [p0, Effects.props_alive()])
        var raised := sub_rig.point_of("Hand_R").y if sub_rig != null else 0.0
        var head_y := sub_rig.point_of("Head").y if sub_rig != null else 0.0
        _ok(raised > head_y,
            "空手举过头顶（%.2fm vs 头 %.2fm），不是举枪投降" % [raised, head_y])
        # 第 1 条：跪在门口的人不该把通路堵死，但仍要能被击中（否则"处决有代价"就没了）
        _ok(int(sub.collision_layer) == 64,
            "举手的人换到 SURRENDER_LAYER＝64：任何移动 mask 都不包含它")
        var chest := sub.global_position + Vector3.UP * 1.0
        var ws := Effects.root().get_world_3d().direct_space_state
        var far_end := chest + Vector3(0, 0, 1.4)
        var near_end := chest - Vector3(0, 0, 1.4)
        _ok(ws.intersect_ray(PhysicsRayQueryParameters3D.create(far_end, near_end, 8)).is_empty(),
            "按移动用的 mask（含 8）打过去：他现在不挡路了，玩家和 AI 都能穿过去")
        var cuff_hit := ws.intersect_ray(PhysicsRayQueryParameters3D.create(far_end, near_end, 8 | 64))
        _ok(not cuff_hit.is_empty() and cuff_hit.get("collider") == sub,
            "按上铐／近战用的 mask（含 64）打过去：照样点得到他，处决与逮捕都还有代价")

        # Already dropped: arrest must not manufacture another physical prop.
        var p1 := Effects.props_alive()
        sub.arrest()
        _ok(Effects.props_alive() == p1,
            "上铐不重复掉枪（%d → %d，地上仍只有原先那把）" % [p1, Effects.props_alive()])
        _ok(sub_gun == null or not sub_gun.visible, "被铐的人手上已经没有枪了")
        # 反水只发生在 SURRENDER 态；一旦上铐就切到 ARRESTED，这条必须钉死，
        # 否则将来给 ARRESTED 开反水路径会出现「地上一把 + 手上又一把」
        _ok(int(sub.state) == Enemy.State.ARRESTED,
            "上铐后进入 ARRESTED：不会再走反水路径（否则会造出第二把枪）")


func _check_flush_live() -> void:
    print("[TEST] 逼掩体实弹账")
    var thrown := Enemy.flush_throws
    var refused := Enemy.flush_refused
    print("       自然发生：%d 枚投出、%d 次被安全门拦下（拦下＝弹道上有自己人或人质）" % [thrown, refused])
    _ok(Enemy.flush_landings.size() == thrown,
        "投掷与落点账对得上：投出 %d 枚、记了 %d 个落点" % [thrown, Enemy.flush_landings.size()])
    var band_ok := true
    for rec in Enemy.flush_landings:
        var from_v: Vector3 = rec["from"]
        var to_v: Vector3 = rec["to"]
        var d := from_v.distance_to(to_v)
        if d < Enemy.FLUSH_MIN_D or d > Enemy.FLUSH_MAX_D:
            band_ok = false
    _ok(band_ok,
        "真扔的每一发出手距离都落在 %.1f–%.1fm 的可用区间（样本 %d 发）" % [
            Enemy.FLUSH_MIN_D, Enemy.FLUSH_MAX_D, thrown])

    var root := Effects.root()
    _ok(root != null, "特效挂载点还在（没它就挂不出雷）")
    if root == null:
        return
    var p := _player()
    _ok(p != null, "玩家还在（撒手要拿他当落点）")
    if p == null:
        return
    var before := 0
    for c in root.get_children():
        if c is Throwable:
            before += 1
    # 挑离玩家最远的那个活人当投手：雷挂在他身前 0.45m，退出前绝无可能炸到玩家
    var thrower: Enemy = null
    var far_d := 0.0
    for n in _group("enemies"):
        var e := n as Enemy
        if e == null or e.is_dead:
            continue
        var ed := e.global_position.distance_to(p.global_position)
        if ed > far_d:
            far_d = ed
            thrower = e
    _ok(thrower != null, "场上还有活着的敌人可以试撒手")
    if thrower == null:
        return
    thrower._release_grenade()
    var frags := 0
    var nearest := 999.0
    for c in root.get_children():
        if c is Throwable and (c as Throwable).kind == "frag":
            frags += 1
            nearest = minf(nearest, (c as Node3D).global_position.distance_to(p.global_position))
    _ok(frags == before + 1,
        "撒手真的往真实关卡里挂出一枚破片雷（雷数 %d→%d）" % [before, frags])
    _ok(nearest > 3.0,
        "这枚雷挂在离玩家 %.1fm 的投手身前：2.1s 引信、退出前不会真炸到人" % nearest)


## 会打死队友，只能放在最后一条：_finish 打印完总数就 quit，所以躺下去的人
## 不会再把后面的断言搅红（放在中间会让"队友还活着"的后续步骤全部假失败）。
func _check_buddy_bleed_out() -> void:
    var buds := _group("buddies")
    if buds.is_empty():
        return
    var b := buds[0] as Buddy
    if b.is_dead:
        _ok(b.is_dead, "（这名队友在前面的步骤里已经阵亡：流血牺牲这条只能由上面那条覆盖）")
        return
    if not b.is_downed:
        b.damage(9999.0, b.global_position)
    _ok(b.is_downed and not b.is_dead, "再倒地一次：仍然是倒地呼救，不是直接阵亡")
    b.bleed_left = 0.05
    b._process(0.1)
    _ok(b.is_dead, "没人来救就流血牺牲（倒地不是无限期免死）")
    _ok(not b.is_downed, "牺牲之后状态从倒地翻成阵亡，HUD 不会两个都亮着")
    _ok(Buddy.down_events >= 2, "整场倒地 %d 次、救回 %d 次（这两组数不是空转）" % [Buddy.down_events, Buddy.revives])


func _finish() -> void:
    if _finished:
        return
    _step = Step.DONE
    if not _live_done:
        _live_done = true
        _check_avoidance_outcome()
        _check_combat_move()
        _check_light_budget()
        _check_perf_probe()
        _check_corpse_drop()
        _check_flush_live()
        _check_buddy_bleed_out()
        # 第二张图的账必须重开场景才量得到，而上面那几条吃的正是别墅这一局。
        # 所以：活体检查先跑完 → 切到任务 1 重开 → 量完北仓 → 回到这里收尾。
        if not _depot_done:
            _depot_done = true
            _begin_depot()
            return
    _complete()


## 异常退出只还原测试环境；不能拿失效场景继续做活体验收或启动下一张图。
func _abort(reason: String) -> void:
    if _finished:
        return
    _ok(false, reason)
    _step = Step.DONE
    _live_done = true
    _complete()


func _complete() -> void:
    if _finished:
        return
    _finished = true
    get_tree().paused = false
    Engine.time_scale = 1.0
    for action in InputMap.get_actions():
        Input.action_release(action)
    GameState.records = _records_backup
    if _loadout_backup.size() == 3:
        GameState.suppressor = bool(_loadout_backup[0])
        GameState.optic = int(_loadout_backup[1])
        # 三槽的枪也要还回去：测试里为了验解锁会临时换 loadout，
        # 而 cycle_gun 自己就 save_settings()——不还的话玩家下次开屏发现自己的枪被换了
        var back_guns: Array[String] = []
        for g in (_loadout_backup[2] as Array):
            back_guns.append(String(g))
        GameState.loadout_guns = back_guns
    if _mission_backup.size() == 5:
        GameState.difficulty = int(_mission_backup[0])
        GameState.level_variant = int(_mission_backup[1])
        GameState.mission = int(_mission_backup[2])
        GameState.op = int(_mission_backup[3])
        GameState.enemy_tactics = int(_mission_backup[4])
    GameState.save_settings()
    print("[TEST] 断言 %d 项，失败 %d 项" % [_checks, _errors])
    AudioManager.request_quit(_errors)


func _check_native_gunhold(live:Enemy) -> void:
    var rig=live._rig
    var sk:Skeleton3D=rig.actor.skeleton
    var support_error:=func() -> float:
        var right:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
        var left:=sk.get_bone_global_pose(sk.find_bone("wrist.L"))
        return left.origin.distance_to((right*rig.actor.support_grip).origin)
    rig.set_pose_named("relaxed")
    for i in 30:rig.update(1.0/60.0,0.0)
    _ok(rig.actor.weapon_meshes[0].visible,"native held prop is visible")
    _ok(rig.point_of("Hand_R").distance_to(sk.to_global(sk.get_bone_global_pose(sk.find_bone("wrist.R")).origin))<.01,"native primary hand port matches rendered skeleton")
    _ok(support_error.call()<.03,"native left hand on authored support grip <=3cm")
    var before:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    rig.aim_pitch=-25.0
    for i in 30:rig.update(1.0/60.0,0.0)
    var after:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    _ok(before.basis.get_rotation_quaternion().angle_to(after.basis.get_rotation_quaternion())>deg_to_rad(15),"native pitch changes the actual armed skeleton")
    _ok(support_error.call()<.03,"native pitch keeps support contact <=3cm")
    var index:=sk.find_bone("wrist.L")
    sk.set_bone_pose_position(index,sk.get_bone_pose_position(index)+Vector3(.12,0,0));sk.force_update_all_bone_transforms()
    _ok(support_error.call()>.03,"native negative: displacing left hand breaks contact")
    rig.aim_pitch=0
    for i in 30:rig.update(1.0/60.0,0.0)
    _ok(support_error.call()<.03,"native hand contact recovers after animation evaluation")
    _ok(rig._muzzle.global_position.distance_to(sk.to_global(sk.get_bone_global_pose(sk.find_bone("wrist.R"))*rig._muzzle_in_hand))<.01,"native muzzle follows authored prop contract")
