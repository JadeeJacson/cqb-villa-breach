class_name Buddy
extends CharacterBody3D
## AI 队友：跟随/待命/占区 + 四条命令（破开面前那扇门 / 开缝后闪光压制 / 开缝后破片弹 /
## **去铐我指着的那个举手者**）+ 自主交战。会被击杀（不导致失败）。
## 碰撞：layer=2（玩家层，敌人的射线能打到），玩家子弹 mask 不含 2 → 无友伤。
## 指令：F1 跟随 / F2 待命 / F4 就地占区 / Z 破门 / U 开缝＋闪光 / N 开缝＋手雷 / H 收俘
## （Z/U/N/H 都要指着队友下达；F4 不用指——占的就是他脚下那一格。）
## 收俘**必须玩家先下令**（制作人 2026-10-10 定的口径）：按一次 H 他去把 leash 内举手的挨个铐完，
## 没下令就一个都不碰 —— 探针里有一条专门钉这件事。
## 看与打用 SIGHT_MASK（含 64 层，反水的人才不会在他眼里隐形），
## 走位用 MOVE_MASK（不含 64：跪在门口的人不该把通路堵死）—— 这两个口径是刻意分开的。

const GRAVITY := ActorKit.GRAVITY   # 单一真值在 ActorKit（P4-3 S1）
## 搭档火力口径（P4-2 S1 同源化）：绑枪表 vk9，伤害带 = 其枪表伤害 × 比例
## （[11,15] 按 vk9 当前 19 点伤害校准，枪表调了同比传导）；原先两处写死
## 的 randf_range(11, 15) 已删。连发/换弹节奏是行为参数，仍在本文件常数里。
const BUDDY_GUN := "vk9"
## BotProfile 搭档段（P2 参数收口）：出生时载入一次；基线值与本人现行
## 字面量逐字相等（burst 3~5 / 间隔 0.12 / 视锥 cos70° / 感知 26m）。
var _prof: Dictionary = {}

func _pf(key: String, default: float) -> float:
    return float(_prof.get(key, default)) if _prof.has(key) else default
const BUDDY_DMG_FRAC := [11.0 / 19.0, 15.0 / 19.0]
const FOLLOW_SPEED := 3.4
const FOLLOW_BACK := 1.8         # 跟随站位：玩家身后（原先裸写在 FOLLOW 分支，P4-3 M2）
const FOLLOW_SIDE := 0.9         # 跟随站位：侧偏
const FOLLOW_ARRIVE := 1.6       # 离站位近于此算到位、停步
const STAND_DECEL := 12.0        # 站立待命时的水平减速率（原先裸写两处）
const CMD_TIMEOUT := 7.0              # 一道命令最多执行这么久，超时自动放弃回到跟随（锁门踹不开时不会永远杵在门口）
const CMD_WAIT_FLASH := 0.55          # 开缝之后等多久丢闪光（等门真的开出一道缝）
const CMD_STANDOFF := 1.5             # 离门锁这么近才算"到位"
const KICK_AGAIN := 1.0               # 上锁的门隔这么久再踹一脚

const DOWNED_BLEED := 40.0            # 倒地之后没人来拉，撑到这里才算牺牲
const REVIVE_HOLD := 3.2              # 玩家要按住交互键这么久才拉得起来
const REVIVE_HP := 70.0               # 拉起来不是满血：他还带着伤
const DOWNED_BLEED_PER_DMG := 0.06    # 躺着还在挨枪，每点伤害多漏这么多秒血
const DOWNED_SHOUT := 4.5             # 倒地呼救的间隔
const EYE_OFFSET := Vector3(0, 1.55, 0)
const SIGHT_FOV_COS := cos(deg_to_rad(70.0))    # 队友视野比敌人宽
const SIGHT_RANGE := 26.0        # 队友感知半径（原先裸写在 _can_see 里）

## 视线与弹道要读 64 层（`Enemy.SURRENDER_LAYER`）：**以前队友的子弹是直接穿过跪着的人的**
## （mask 1|4|8 里没有 64），他可以一发从举手者胸前打过去、落到背后那个人身上。
## 加上 64 之后跪着的人第一次成为"能挡枪线的人体"，配套的安全门在 `_tick_firing()` 里
## （目标在两次扫描之间举了手 → 这一枪不打）。
## 附带一条历史记录：审查遗留 #1（反水者留在 64 层、队友看不见他）**已由 enemy 那路修掉**
## （`enemy.gd:1265` 的 `_rebel()` 里 `collision_layer = 8`），所以这一层不是为了"看得见反水者"，
## 别再按那个理由去改它；探针里那两条断言验的是**结果**（看得见、打得到），不是这个机制。
const SIGHT_MASK := 1 | 4 | 8 | 64
## 移动口径：跪在门口的人不该把整条通路堵死（制作人的第 1 条），所以 64 层不进这里。
## `_clear_at()`（自救探位）用这一条 —— 挡在他前面的人形确实是要侧身让开的对象。
const MOVE_MASK := 1 | 2 | 4 | 8
const Ai = preload("res://scripts/ai/ai_common.gd")
const BotProf = preload("res://scripts/ai/bot_profile.gd")
## Bot 学习 P0 遥测（只记账不参与判定）
const Telemetry = preload("res://scripts/telemetry/telemetry_recorder.gd")
var _stair_hop := preload("res://scripts/ai/stair_stall_hop.gd").new()
## 净空口径又和这两个不同：选点位问的是"这块地有没有墙/家具/门板"，**不含任何角色层**。
## 含了 2 的话，玩家站在哪儿哪儿就"不净空"——实测过这条：占区永远选不出点位，只会退回到站圆心。
## （1 = 墙/楼板/家具，4 = 门板；见 `level_builder.gd:209` 与 `door.gd:104`）
const SOLID_MASK := 1 | 4
const CLEAR_PROBE := 0.4      # 点位净空探针长度：必须 ≥ 胶囊半径 0.32，否则"站得住"是假的
## 同 enemy.gd：避让半径与安全速度下限。两个人挤在玩家身后同一格是最丑的画面。
const AVOID_RADIUS := 0.34
## 同 enemy.gd：安全速度太弱就不采纳，顶住走不动这么久就侧身让开半边，
## 并且让路要持续 AVOID_GIVE 这么久 —— 只侧一帧等于没让，实测两个人能这样耗六七秒。
## AVOID_* / UNSTUCK_* 常量已收编进 ai_common.gd（5.1 公共件第一批，数值逐字保留）。
## 同 enemy.gd：让过路还走不动＝挡在前面的是矮家具/贴墙路径，探一个真空位挪过去
static var unstuck_runs := 0
## 待命的扫视范围：以**接到命令那一刻的朝向**为中心，左右各摆这么多。
## 原来这里是 `rotation.y += delta * 0.35` 匀速转整圈 —— 那是展台上的电风扇，不是持枪警戒。
## 用 sin 相位，所以摆到端点时角速度自然归零（"到头顿一下"是这么来的，不用额外计时器）。
const HOLD_SWEEP_DEG := 55.0
const HOLD_SWEEP_RATE := 0.5    # 相位 rad/s：一个来回约 12.6s，比玩家换弹（2.0s）慢得多，看着是"守着"不是"张望"

## 队友的台词（语音包分组，名字与 assets/voice/manifest.json 的 group 一致）。
## 合成兜底键与分组同名，只有 buddy_contact 例外 —— 它原来的合成键是 voice_contact。
const VOICE_CONTACT := "buddy_contact"

## 队友说一句话：走语音包真人台词，没装语音包就退回合成音。
## source 传自己的 instance_id：他不会在冷却期内一句接一句地聒噪。
func _say(group: String, vol_db: float, fallback: String = "") -> void:
    AudioManager.play_voice_2d(group, vol_db, fallback if fallback != "" else group,
        {"priority": 1, "source": get_instance_id()})

## 待命/占区时"看见但不打"的那条半径（原来是写在 HOLD 分支里的字面量 18.0，
## 现在占区要共用同一个数，就得起个名字并把口径写清楚）。
const ENGAGE_R_STANDOFF := 18.0

enum Order { FOLLOW, HOLD, BREACH, CRACK_FLASH, THROW_FRAG, SECTOR, CUFF }

## 收俘（制作人 2026-10-10 的口径：**对着队友按一下，他自己出去把举手的挨个铐掉**）。
## 指派方式与 Z/U/N 同一条：准心里得是他本人（`Player._buddy_aimed()`，6.5m + 视线锥 0.82），
## **不是指着俘虏** —— 玩家要说的是"你去收尾"，不是"你够得着才去"。
## 所以一条命令＝**一轮清扫**：目标由他自己按"离他最近"挑，铐完一个再挑下一个；
## leash 内再没有举手的人、或整轮预算用完，就回跟随。
## `arrest()` 以前只有玩家按住 F 这一个执行者（`player.gd:_tick_cuff`），举手的人就一直跪到本局结束 ——
## 而 `game_manager.gd:75` 的收尾条件写得很明白：每个人都得有个下场，要么死要么被铐走。
const CUFF_LEASH := 12.0        # 只铐离玩家这么远以内的举手者：越过这条线等于把玩家一个人丢在屋里
const CUFF_SWEEP_BUDGET := 26.0 # 一轮清扫的总预算（单个人另有 CUFF_TRIP_TIMEOUT 那层封顶）
const CUFF_STANDOFF := 0.85     # nav 落点离俘虏这么远（站进人的体积里，靠角色层找人的系统会跟着错位）
## 到位判定。这个数不是拍出来的，是**两个半径之和**：
## 落点偏移 0.85 + `NavigationAgent3D.target_desired_distance`(1.0) —— 导航自己会在离目标
## 1m 处宣布"到了"，所以按 1.15m 判到位的话，他会停在 1.5m 处永远够不着（实测卡死一整趟）。
const CUFF_REACH := 1.9
const CUFF_HOLD_TIME := 0.9     # 攒够这么久算上一副铐：玩家手工是 0.8s，同一量级才读得出是同一件事
const CUFF_TRIP_TIMEOUT := 6.0  # 单个人最多花这么久（与 CMD_TIMEOUT 同一口径：走不通的路不该把他钉在一格上）
static var cuff_runs := 0       # 整局他亲手铐走几个（静态＝跨重开累计，与 down_events/revives 同口径）
var _cuffee: Enemy = null       # 这一轮当前要去铐的那个人
var _cuff_hold := 0.0
var _cuff_left := 0.0           # 当前这一个人的预算
var _sweep_left := 0.0          # 整轮清扫的预算

## 就地占区（F4）：以**下令那一刻他所站的位置**为圆心，半径之内是他的地盘。
## 为什么是"就地"而不是"指着门拿下门后那间"：后者要依赖导航能不能穿过那扇门、
## 以及每张图自己的门口净空，而北仓/商场/旅舍的门口贴压问题这会儿还没收口。
const SECTOR_R := 6.0            # 区域半径：他不出这个圈，玩家走远也不跟（这条命令的全部意义）
const SECTOR_RESCAN := 1.5       # 多久重评一次观察点：门被推开了、洞口换了，他要挪半米重新看着
const SECTOR_POST_NEAR := 1.6    # 候选站位离洞口最近这么近（再近就被门板扫到）
const SECTOR_POST_FAR := 2.8     # 以及最远那一档（远一点看得宽，但视线容易被门框切掉）
const SECTOR_NONE := Vector3.INF     # "没有区域"就用 INF 表示，跟 `_nav` 的未设目标同一个口径
var sector_at := SECTOR_NONE     # INF = 没占区
var _sector_post := SECTOR_NONE  # 当前选出来的观察点
var _sector_door: Door = null    # 那个点位看着的是哪扇门（诊断与断言用）
var _sector_scan := 0.0

# Observable command lifecycle; movement and collision remain in the existing controllers.
var command_id := 0
var _command_sequence := 0
var command_action := Order.FOLLOW
var command_phase := "idle"
var command_reason := ""
signal projectile_released(projectile: Throwable)

var _toss_reason := ""
var _cuff_skipped: Array[int] = []

func _command_active() -> bool:
    return command_phase in ["accepted", "executing"]

func _command_event(phase: String, reason := "") -> void:
    command_phase = phase
    command_reason = reason
    EventBus.buddy_command_changed.emit(self, command_id, int(command_action), phase, reason)

func _begin_command(action: int) -> void:
    if _command_active():
        _command_event("cancelled", "reassigned")
    _command_sequence += 1
    command_id = _command_sequence
    command_action = action as Order
    _command_event("accepted")

func _reject_command(action: int, reason: String) -> void:
    # A rejected request never cancels an already valid running order.
    _command_sequence += 1
    EventBus.buddy_command_changed.emit(self, _command_sequence, action, "rejected", reason)

func _execute_command() -> void:
    if command_phase == "accepted":
        _command_event("executing")

func _command_end(phase: String, reason := "") -> void:
    if _command_active():
        _command_event(phase, reason)

func _can_command(action: int) -> bool:
    if is_dead or is_downed:
        _reject_command(action, "buddy_dead" if is_dead else "buddy_downed")
        return false
    return true

var order := Order.FOLLOW
const REJOIN_DIST := 3.5            # 跟随模式下最多离开玩家多远还允许停下开火
var is_dead := false
var _body_pose_tween: Tween
var hp := 120.0
var is_downed := false            # 血打空了先躺在地上，来得及救就还活着
var bleed_left := 0.0             # 倒地之后还剩多少时间
static var down_events := 0       # 整局倒地几次（静态＝跨重开累计）
static var revives := 0           # 被拉起来几次
var call_sign := "VIPER-2"
## 投掷物：出发前按玩家的携带量的两倍配（制作人的第 8 条），HUD 上看得见
var flash_count := 0
var frag_count := 0
var cmd_door: Door = null           # 当前命令指向的那扇门
var _cmd_left := 0.0
var _cmd_wait := 0.0
var _kick_cd := 0.0
var _stocked := false               # 投掷物只按玩家携带量配一次（用完不会自己又长出来）
var _door_in_hand: Door = null      # 刚弄开的那扇门，穿过去之后随手带上
var _hand_side := 0

var _player: Player
var _nav: NavigationAgent3D
## 引擎避让给的安全速度（回调比本帧晚一拍）
var _avoid_vel := Vector3.ZERO
var _avoid_fresh := false
var _avoid_side := 1.0
var _avoid_stall := 0.0
var _unstuck := 0.0
var _unstuck_dir := Vector3.ZERO
var _stuck_total := 0.0
var _door_retreat_left := 0.0
var _door_retreat_dir := Vector3.ZERO
var _door_retreat_origin := Vector3.ZERO
## 让路还剩多少秒（>0 就继续侧着走）、这一轮固定往哪一侧
var _avoid_give := 0.0
var _avoid_side_now := 1.0
var _visual: Node3D
var _rig: HumanoidRig          # 关节树（和敌人同一套，所以配色不同、姿势一致）
var _gun: Node3D
var _muzzle: Node3D
var _gun_pitch := 0.0          # 枪在「手链基底」之上的额外俯仰（弧度）

var _target: Enemy = null
var _fire_cooldown := 1.2
var _burst_left := 0
var _mag := 30
var _reload_timer := 0.0
var _scan_timer := 0.0
var _last_seen: Vector3
var _has_los := false
var _engaged := false       ## 这一帧有没有正盯着某个目标开枪 —— 决定关节树用 relaxed 还是 aim
var _stuck_time := 0.0
var _shouted_engage := false
var _help_timer := 0.0
## 待命扫视的中心朝向与相位（`_hold_face` 在 `set_order(HOLD)` 那一刻锁定）
var _hold_face := 0.0
var _hold_phase := 0.0


var has_target: bool:
    get:
        return _target != null and is_instance_valid(_target) and not _target.is_dead and _has_los


## 他手上是不是正按着一副铐（HUD 与探针都读这个，不去私摸 `_cuffee`）
var cuffing: bool:
    get:
        return order == Order.CUFF and _cuffee != null and is_instance_valid(_cuffee)


## 放弃当前目标。必须**视线一起清**：只写 `_target = null` 而留着 `_has_los`，
## 下一帧 `_update_gun_aim` 会因为 `_target == null` 放下枪，但 `_tick_firing` 之前的
## 那些判断走的是 `_has_los`，等于"他认为还有人可打"。
func _drop_target() -> void:
    _target = null
    _has_los = false
    _burst_left = 0


## 已存在就跳过 + 用 physical_keycode —— 与 `GameState._action()` 同一份语义，两处别写歪。
func _register_key(action_name: String, keycode: int) -> void:
    if InputMap.has_action(action_name):
        return
    InputMap.add_action(action_name)
    var ev := InputEventKey.new()
    ev.physical_keycode = keycode
    InputMap.action_add_event(action_name, ev)


func _unhandled_input(event: InputEvent) -> void:
    if is_dead or is_downed:
        return
    if event.is_action_pressed("squad_follow"):
        set_order(Order.FOLLOW)
        get_viewport().set_input_as_handled()
    elif event.is_action_pressed("squad_hold"):
        set_order(Order.HOLD)
        get_viewport().set_input_as_handled()
    elif event.is_action_pressed("squad_area"):
        # 与 Z / U / N 不同，这一条**不要求准心指着队友**：那三条要挑一扇门出来，
        # 而"就地占区"挑的就是他脚下这一格，没有第二个候选可指。
        command_hold_area()
        get_viewport().set_input_as_handled()
    elif event.is_action_pressed("squad_cuff"):
        # H = 「你去把眼前这些举手的一一铐掉」。**指派方式与 Z/U/N 同一条**：准心里得是他本人，
        # 而不是指着某个俘虏 —— 玩家说的是"你去收尾"，够不够得着由他自己判断。
        # 没指着他就不算下令（与那三条一样静默拒绝，不假装接到了空命令）。
        if _player != null and is_instance_valid(_player) and _player.call("_buddy_aimed") == self:
            command_cuff_sweep()
            get_viewport().set_input_as_handled()


func _ready() -> void:
    _prof = BotProf.segment("buddy")
    EventBus.enemy_arrested.connect(_acknowledge_success)
    EventBus.hostage_rescued.connect(_acknowledge_success)
    # 小队命令的键位注册在这里，而不是 `game_state.gd:_register_input()`：
    # 那张表现在有另外几路在改（在制品），往同一个函数里插行属于"谁后写谁覆盖"。
    # 语义逐字照 `GameState._action()`：已存在就跳过、用 physical_keycode（避开 project.godot
    # 序列化的版本差异），所以它们照样进得了既有的重绑定通路（`rebind()` 只看 `InputMap.has_action`）。
    # 等那张表空下来应该把这两条搬回去 —— 键位散在角色脚本里不是长期形态。
    _register_key("squad_area", KEY_F4)     # 就地占区
    _register_key("squad_cuff", KEY_H)      # 对着队友按：他出去把 leash 内举手的挨个铐完
    collision_layer = 2
    collision_mask = 1 | 4 | 8
    add_to_group("buddies")

    var shape := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.height = 1.75
    cap.radius = 0.32
    shape.shape = cap
    shape.position.y = 0.875
    add_child(shape)

    _nav = NavigationAgent3D.new()
    # Fixed route points must be followed more closely than the body clearance.
    # M0's real stair/corner fixture reproduced a 0.6m early waypoint skip:
    # it aimed upstairs before clearing the separating wall (left yield failed).
    # Recast's quantized floor sits above the physical FOOT origin. A shorter
    # waypoint distance alone stalls on slopes (the point stays above our feet).
    # Current baked maps use the same 1..2 voxel lift band; center that band in
    # the agent's returned path frame. Raw NavMesh/query geometry is unchanged.
    # Regression exercises actual door/corner/stair motion in both yield sides.
    _nav.path_height_offset = NavigationServer3D.map_get_cell_height(get_world_3d().navigation_map) * 1.5
    _nav.path_desired_distance = 0.2
    # Arrival policy is separate, intentionally unchanged.
    _nav.target_desired_distance = 1.0
    _nav.avoidance_enabled = true
    _nav.radius = AVOID_RADIUS
    _nav.height = 1.75
    _nav.use_3d_avoidance = false
    # 一侧固定，但不占全局 randf()：布点与巡逻路线用同一条随机流，抽它等于重洗整局布点
    _avoid_side = 1.0 if (absi(hash(get_instance_id())) & 1) == 0 else -1.0
    _nav.avoidance_priority = 0.85
    _nav.velocity_computed.connect(_on_avoidance_velocity)
    add_child(_nav)

    _build_body()
    _update_order_label()


func _build_body() -> void:
    var cloth := CharacterMaterials.fabric(Color(0.1, 0.16, 0.12))   # 军绿
    var vest := CharacterMaterials.fabric(Color(0.05, 0.08, 0.07), true)
    var skin := Effects.mat(Color(0.5, 0.38, 0.3), Color.BLACK, 0.8)
    var gun_mat := Effects.mat(Color(0.12, 0.12, 0.15), Color.BLACK, 0.5, 0.5)
    var eye_mat := Effects.mat(Color(0.1, 0.5, 0.15), Color(0.5, 3.0, 0.8), 0.3)   # 绿眼=友军

    # 和敌人共用同一套关节树，只换配色 —— 队友和敌人必须是同一个人形，
    # 不然玩家分不清哪个是人、哪个是块板子。
    _visual = preload("res://scripts/characters/locomotion/gameplay_rig.gd").new()
    _visual.name = "Rig"
    add_child(_visual)
    _rig = _visual
    _rig.build({
        "cloth": cloth, "skin": skin, "vest": vest,
        "helmet": CharacterMaterials.rigid(Color(0.14, 0.2, 0.16)),
        "boots": CharacterMaterials.rigid(Color(0.09, 0.09, 0.1), true),
    })

    var head := _rig.joint("Head")
    for side in [-1.0, 1.0]:
        var eye := _part(eye_mat, HumanoidRig.EYE_SIZE, Vector3(
            HumanoidRig.EYE_LOCAL_X * side, HumanoidRig.EYE_LOCAL_Y, HumanoidRig.EYE_LOCAL_Z))
        eye.name = "Eye_L" if side < 0 else "Eye_R"
        head.add_child(eye)

    # 枪挂在**右手**上（和敌人同一套挂法），手怎么动枪就怎么动
    _gun = Node3D.new()
    _gun.name = "WeaponMount"
    _gun.transform = HumanoidRig.weapon_hand_local()
    _rig.joint("Hand_R").add_child(_gun)
    _gun_pitch = 0.0
    _muzzle = Node3D.new()
    _gun.add_child(_muzzle)
    # 与敌人同一条管线按配枪（BUDDY_GUN）上正式枪模；资产不可用回落方块枪。
    var visual := NpcWeaponVisual.held_instance(BUDDY_GUN)
    if visual != null:
        _gun.add_child(visual)
        _muzzle.position = Vector3(0.0, 0.0, NpcWeaponVisual.muzzle_z(BUDDY_GUN))
    else:
        var gun_len := 0.55
        var gun_body := _part(gun_mat, Vector3(0.05, 0.08, gun_len), HumanoidRig.WEAPON_BODY_OFFSET)
        _gun.add_child(gun_body)
        _muzzle.position = HumanoidRig.WEAPON_BODY_OFFSET + Vector3(0, 0, -gun_len * 0.5)


func _part(mat: StandardMaterial3D, size: Vector3, pos: Vector3) -> MeshInstance3D:
    return HumanoidRig.box_part(mat, size, pos)


# ============================================================
#  主循环
# ============================================================

func _process(delta: float) -> void:
    # 关节树每帧都要走，放在**所有提前返回之前**（与 enemy.gd 同一口径）：
    # 倒地之后 `_fall()` 设的 downed 姿势原本永远平滑不进去 —— 下面两个 return
    # 会跳过 `_update_rig`，人直挺挺地躺着，手脚没收拢。
    if is_dead:
        return
    if is_downed:
        # 躺在地上：不开火、不寻路、不听键位，只剩流血与呼救在走
        _tick_downed(delta)
        return
    if _player == null or not is_instance_valid(_player):
        _player = get_tree().get_first_node_in_group("player") as Player
        if _player == null:
            return
    _update_order_label()


## 逻辑层（固定物理帧）：扫敌、命令、走位、开火 —— move_and_slide 只该在这里调。
## 倒地流血仍在 _process（那是计时器，不涉及移动；回归也是直接驱动它的）。
func _physics_process(delta: float) -> void:
    if not is_dead and not is_downed:
        _update_gun_aim(delta)
    _update_rig(delta) # fixed-step skin, hitboxes and actual visual sight direction
    if is_dead:
        return
    if is_downed:
        # A hit during stair recovery must not pin the living capsule in air.
        # No navigation/forward drive while downed; keep real gravity/contact.
        if not is_on_floor():
            velocity.x = 0.0
            velocity.z = 0.0
            velocity.y -= GRAVITY * delta
            move_and_slide()
        return
    if _player == null or not is_instance_valid(_player):
        return
    if not _stocked and _player.weapon_mgr != null:
        # 投掷物按玩家携带量的两倍配（制作人的第 8 条）：他是前锋，闪光是主要工具。
        # 在这里现取而不是写死数字，以后改玩家的携带量不用记得同步第二处。
        flash_count = _player.weapon_mgr.flash_count * 2
        frag_count = _player.weapon_mgr.frag_count * 2
        _stocked = true

    _scan_timer -= delta
    if _scan_timer <= 0.0:
        _scan_timer = 0.15
        _scan_enemies()

    if _reload_timer > 0.0:
        _reload_timer -= delta
        if _reload_timer <= 0.0:
            _mag = 30

    _tick_behavior(delta)
    _tick_firing(delta)


func _scan_enemies() -> void:
    # 选目标按「威胁分」而不是单纯最近：正在交战/正对着我们的人优先，
    # 当前目标有滞回加成（别每 0.15s 在两个人之间来回甩枪口）。
    # 感知口径（P4-3 F2 对齐后的成文差异，别当漏接）：队友是「扫描即锁定」——
    # 0.15s 扫描节拍是他唯一的延迟，**不设敌人那套 see_rate 确认计量**：
    # 队友是玩家的第二双眼睛，慢半拍的代价由玩家买单，且 foundation/buddy 的
    # 可见性探针把「看得见即选中」钉成了契约。命中判定也不同：队友要求射线
    # 命中体就是目标本人（_can_see），敌人看点走 Ai.ray_clear 的容差口径。
    var best: Enemy = null
    var best_s := -INF
    for e in get_tree().get_nodes_in_group("enemies"):
        var o := e as Enemy
        if o == null or not o.can_be_engaged():
            continue
        if not _can_see(o):
            continue
        var d := global_position.distance_to(o.global_position)
        var sc := threat_score(d, o.state == o.State.COMBAT, o == _target)
        if sc > best_s:
            best_s = sc
            best = o
    _target = best
    _has_los = best != null
    if _has_los:
        _last_seen = best.global_position


## 威胁分（纯函数，回归直接问）：近的高；已经在交战的人 +6m 当量；当前目标 +3m 当量滞回。
static func threat_score(dist: float, in_combat: bool, is_current: bool) -> float:
    var sc := -dist
    if in_combat:
        sc += 6.0
    if is_current:
        sc += 3.0
    return sc


## 这一枪的弹道上有没有自己人：玩家或人质离"枪口→目标"线段不到 0.55m 就不开火。
## 以前队友的射线 mask 不含玩家层、命中人质也只是什么都不发生 —— 看上去就是隔着玩家/人质开枪。
static func line_has_friend(from: Vector3, to: Vector3, friends: Array, r: float = 0.55) -> bool:
    var seg := to - from
    var L2 := seg.length_squared()
    if L2 < 0.01:
        return false
    for f in friends:
        var p: Vector3 = f
        var t := clampf((p - from).dot(seg) / L2, 0.0, 1.0)
        if t <= 0.02 or t >= 0.98:
            continue
        if (from + seg * t).distance_to(p) < r:
            return true
    return false


func _friend_points() -> Array:
    var pts: Array = []
    if _player != null and is_instance_valid(_player) and not _player.is_dead:
        pts.append(_player.global_position + Vector3.UP * 0.6)
        pts.append(_player.global_position + Vector3.UP * 1.3)
    for h in get_tree().get_nodes_in_group("hostages"):
        var hn := h as Node3D
        if hn != null:
            pts.append(hn.global_position + Vector3.UP * 0.5)
            pts.append(hn.global_position + Vector3.UP * 1.1)
    # 犹豫/举手者虽不是己方，也不能隔着他朝后方的武装目标扫射。
    for n in get_tree().get_nodes_in_group("enemies"):
        var e := n as Enemy
        if e != null and e.is_protected_target():
            pts.append(e.global_position + Vector3.UP * 0.5)
            pts.append(e.global_position + Vector3.UP * 1.1)
    return pts


func _can_see(e: Enemy) -> bool:
    var eye: Vector3 = _rig.gaze_origin() if _rig != null else global_position + EYE_OFFSET
    var to := e.global_position + Vector3.UP * 1.2 - eye
    var dist := to.length()
    if dist > _pf("vision_range_m", SIGHT_RANGE):
        return false
    var dir := to / dist
    var facing: Vector3 = _rig.gaze_forward() if _rig != null else -global_transform.basis.z
    if facing.dot(dir) < _pf("vision_cone_cos", SIGHT_FOV_COS):
        return false
    var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * dist, SIGHT_MASK)
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    return not hit.is_empty() and hit.collider == e


func _tick_behavior(delta: float) -> void:
    if _player.is_dead:
        return
    # 四条命令都优先于交战：他这会儿是在执行你刚下的令，不是当狙击手 ——
    # 停在走廊口朝远处开枪的话，玩家那条命令就等于没下。
    # （开火本身不受影响：`_tick_firing` 在 `_process` 里独立跑，所以他**边走边打**，
    #   与 Z/U/N 那三条现在的行为一致。）
    if order == Order.BREACH or order == Order.CRACK_FLASH or order == Order.THROW_FRAG:
        _tick_cmd(delta)
        return
    if order == Order.CUFF:
        _tick_cuff_sweep(delta)
        return
    # 占区的点位每帧都要重评一次（只算不走路）：这一支必须排在 `match order` 之前，
    # 因为门被推开、洞口换了都得在 1.5s 内跟上新状态，而 `match` 里他可能正在别的事上。
    if order == Order.SECTOR:
        _sector_think(delta)
    # 看见敌人就原地开火；但跟随模式下离玩家太远就先归队，
    # 否则它会钉在走廊口朝远处射击，把玩家一个人丢在屋里。
    if _has_los and _target != null:
        var d := global_position.distance_to(_target.global_position)
        var strayed := global_position.distance_to(_player.global_position) > REJOIN_DIST
        # 「看见了但这一帧不打」的两种情况：待命/占区时目标在交战半径外（远处那个不归他管）、
        # 跟随时自己离玩家太远（先归队，别把玩家一个人丢在屋里）。
        var standoff := d > ENGAGE_R_STANDOFF and (order == Order.HOLD or order == Order.SECTOR)
        var must_rejoin := order == Order.FOLLOW and strayed
        if not standoff and not must_rejoin:
            # 站住开火时**不能**把避让关掉（审查遗留 #3）：这句以前写在这里，而重新打开
            # 只在 `revive()` 一处 —— 结果他开第一枪之后就永久退出避让图，同伴既不会绕他、
            # 他也不再绕同伴，正好是「满地跑着收俘」最不能带的毛病。
            # 关掉它的原始担心（站着的人被安全速度推着走）不成立：期望速度已经是 0，
            # RVO 给他的安全速度也是 0，他不会漂；留在图里才是对的——别人该绕着他走。
            _nav.velocity = Vector3.ZERO
            velocity.x = move_toward(velocity.x, 0.0, delta * STAND_DECEL)
            velocity.z = move_toward(velocity.z, 0.0, delta * STAND_DECEL)
            velocity.y -= GRAVITY * delta
            move_and_slide()
            return

    match order:
        Order.FOLLOW:
            var behind := _player.global_position - _player.global_transform.basis.z * FOLLOW_BACK + _player.global_transform.basis.x * FOLLOW_SIDE
            var dist := global_position.distance_to(behind)
            if dist > FOLLOW_ARRIVE:
                _nav.target_position = behind
                _move_nav(FOLLOW_SPEED if dist > 4.0 else FOLLOW_SPEED * 0.55, delta)
            else:
                _decelerate(delta)
                # 玩家朝向哪我望哪
                var look := atan2(-_player.global_transform.basis.z.x, -_player.global_transform.basis.z.z)
                rotation.y = lerp_angle(rotation.y, look, delta * 5.0)
        Order.HOLD:
            _decelerate(delta)
            # 原地有界扫视：绕着"下令那一刻他已经在望的方向"来回摆，
            # 而不是从当前朝向重新起算——否则每次他被打断回来都会把中心挪一格，慢慢转成一圈。
            _hold_phase += delta * HOLD_SWEEP_RATE
            var sweep := _hold_face + deg_to_rad(HOLD_SWEEP_DEG) * sin(_hold_phase)
            rotation.y = lerp_angle(rotation.y, sweep, delta * 4.0)
        Order.SECTOR:
            _sector_hold(delta)


# ============================================================
#  收俘（H 命令）：对着队友下令，他把眼前举手的挨个铐掉
# ============================================================

## 一条命令 = 一轮清扫。制作人 2026-10-10 的口径：**对着队友按，他自己去**，
## 所以下令时不需要指着俘虏 —— 挑谁由他按"离我最近"决定，铐完一个接着挑下一个。
## 但**没有这条命令他就一个都不碰**（探针里有一条专门钉这个）。
func command_cuff_sweep() -> void:
    if not _can_command(Order.CUFF):
        return
    if not is_instance_valid(_player):
        _player = get_tree().get_first_node_in_group("player") as Player
    if not is_instance_valid(_player):
        _reject_command(Order.CUFF, "no_player")
        return
    _cuff_skipped.clear()
    var candidate := _next_prisoner()
    if candidate == null:
        _reject_command(Order.CUFF, "no_prisoner")
        return
    _begin_command(Order.CUFF)
    _end_trip()               # 上一轮没扫完也算作废（F1/F2 之外，玩家重新下令就是"按现在场上的情况再来一轮"）
    cmd_door = null
    _sweep_left = CUFF_SWEEP_BUDGET
    _cuffee = candidate
    if _cuffee == null:
        # 场上没有可铐的人：命令不成立，别让他"接了一个空活"站在原地显得坏了
        _say("buddy_hold", -10.0)
        return
    _cuff_left = CUFF_TRIP_TIMEOUT
    _cuff_hold = 0.0
    order = Order.CUFF
    _acknowledge_player(false)
    _say("buddy_ack", -8.0)


## 这一轮里的下一个目标：还在举手的、离玩家 ≤ leash 的、玩家自己没在按的，按离他最近挑。
## `skip` 用来处理"这一个走不通"——不跳过的话他会永远挑中同一个够不着的人，整轮预算全耗在他身上。
func _next_prisoner(skip: Enemy = null) -> Enemy:
    var busy: Object = _player.get("_cuff_target")   # 玩家正在亲手铐着的那个人（get() 返回 Variant，用 Object 接）
    var best: Enemy = null
    var best_d := INF
    for n in get_tree().get_nodes_in_group("enemies"):
        var e := n as Enemy
        if e == null or e == skip or e.get_instance_id() in _cuff_skipped or e.state != Enemy.State.SURRENDER:
            continue
        if e == busy:
            continue            # 两个人围着同一个跪着的人各按各的 0.8s，很难看也不省时间
        if e.global_position.distance_to(_player.global_position) > CUFF_LEASH:
            continue            # 按**离玩家**算：越过这条线等于把玩家一个人丢在屋里
        var d := global_position.distance_squared_to(e.global_position)
        if d < best_d:
            best_d = d
            best = e
    return best


## 真正的每帧账：先验目标，再走路或按铐；铐完一个就接着挑下一个，整轮预算用完或没人了就收工。
func _tick_cuff_sweep(delta: float) -> void:
    _execute_command()
    _sweep_left -= delta
    if _sweep_left <= 0.0:
        _command_end("failed", "sweep_timeout")
        _end_trip()             # 整轮的顶：他不能替玩家把这一局活成收尸队
        return
    # 三种失效收在同一处：被玩家铐走了 / 死了 / 反水了（`_rebel()` 就发生在他走过来的这几秒里，
    # 反水之后他 state 离开 SURRENDER，下一帧就会被 `_scan_enemies` 认成目标，路上该还手还手）。
    # 失效不等于整轮结束 —— 换下一个。
    if _cuffee == null or not is_instance_valid(_cuffee) \
            or _cuffee.state != Enemy.State.SURRENDER \
            or _player.get("_cuff_target") == _cuffee:
        _cuffee = _next_prisoner()
        _cuff_left = CUFF_TRIP_TIMEOUT
        _cuff_hold = 0.0
        if _cuffee == null:
            _command_end("completed" if _cuff_skipped.is_empty() else "failed",
                "" if _cuff_skipped.is_empty() else "prisoner_unreachable")
            _end_trip()         # 清干净了：回跟随，等下一条命令
            return
    _cuff_left -= delta
    if _cuff_left <= 0.0:
        # 这一个走不通（被家具/门板/导航钉住），跳过他换下一个 —— 别在一个人身上磨完整轮
        var skipped := _cuffee
        _cuff_skipped.append(skipped.get_instance_id())
        _cuffee = _next_prisoner(skipped)
        _cuff_left = CUFF_TRIP_TIMEOUT
        _cuff_hold = 0.0
        if _cuffee == null:
            _command_end("failed", "prisoner_unreachable")
            _end_trip()
        return
    var at := _cuffee.global_position
    if global_position.distance_to(at) > CUFF_REACH:
        _nav.target_position = at + _approach_dir(at) * CUFF_STANDOFF
        _move_nav(FOLLOW_SPEED, delta)
        return
    # 到位：站定、面向他、把手上的活攒够时间
    _nav.velocity = Vector3.ZERO
    velocity.x = move_toward(velocity.x, 0.0, delta * 14.0)
    velocity.z = move_toward(velocity.z, 0.0, delta * 14.0)
    velocity.y -= GRAVITY * delta
    move_and_slide()
    rotation.y = lerp_angle(rotation.y, atan2(at.x - global_position.x, at.z - global_position.z) + PI, delta * 8.0)
    _cuff_hold += delta
    if _cuff_hold >= CUFF_HOLD_TIME:
        _cuffee.arrest()
        cuff_runs += 1
        _cuffee = null
        # 不立刻回 FOLLOW：下一帧 `_next_prisoner()` 接着挑，直到场上没有举手的人为止


## 落点在俘虏"我方这一侧"：nav 到他的身体中心会站进人的体积里，
## 而 `Door.doorway_occupied()` 这类靠角色层找人的系统会跟着错位。
func _approach_dir(at: Vector3) -> Vector3:
    var to := global_position - at
    to.y = 0.0
    if to.length_squared() < 0.01:
        return -global_transform.basis.z
    return to.normalized()


func _end_trip() -> void:
    _cuffee = null
    _cuff_hold = 0.0
    _cuff_left = 0.0
    # 命令是一次性的（V3.6 那条纪律）：完成、目标失效、超时、被改派，都得回跟随，
    # 否则他会替一个跪着的人站完整局岗。调用方若要把他派去别处，在这句**之后**再改 order。
    if order == Order.CUFF:
        order = Order.FOLLOW


# ============================================================
#  就地占区（F4）
# ============================================================

## 下令那一刻他站在哪儿，哪儿就是圆心。
func command_hold_area() -> void:
    command_hold_at(global_position)


## P3 计划-突袭：规划阶段预置搭档站位——走到指定点占区（而非当前位置）。
## 与 command_hold_area 同一套占区逻辑，只是 sector_at 由规划给定。
func command_hold_at(pos: Vector3) -> void:
    if not _can_command(Order.SECTOR):
        return
    _begin_command(Order.SECTOR)
    _execute_command()
    sector_at = pos
    _sector_scan = 0.0
    _sector_post = SECTOR_NONE
    _sector_door = null
    _end_trip()
    cmd_door = null
    order = Order.SECTOR
    _acknowledge_player(false)
    _hold_phase = 0.0
    _say("buddy_hold", -6.0)


## 每帧的时间账：到点就重评观察点。**只算不走路** —— 走路在 `_sector_hold()` 里，
## 因为这一支必须每帧都跑得到，而收俘会插到 `match order` 前面去。
func _sector_think(delta: float) -> void:
    _sector_scan -= delta
    if _sector_scan > 0.0:
        return
    _sector_scan = SECTOR_RESCAN
    var post := pick_post(global_position, sector_at,
            get_tree().get_nodes_in_group("doors"), get_world_3d().direct_space_state)
    if post.is_empty():
        _sector_post = SECTOR_NONE
        _sector_door = null
    else:
        _sector_post = post["at"]
        _sector_door = post["door"]


## 占区的走位与朝向：走到点位上，然后面向他守着的那个洞口来回扫。
## "不出这个圈"是这条命令的全部意义，所以这里**没有任何归队引力**：玩家走远他也不跟。
func _sector_hold(delta: float) -> void:
    # 选不出点位就站圆心本身 —— 宁可"他就站在那儿"，也不要假装"他占住了什么"
    # （和遮挡剔除那条「拿不准就一定不剔」是同一条设计观）
    var goal := sector_at if _sector_post == SECTOR_NONE else _sector_post
    var d := global_position.distance_to(goal)
    if d > 0.35:
        _nav.target_position = goal
        _move_nav(FOLLOW_SPEED if d > 2.0 else FOLLOW_SPEED * 0.5, delta)
        return
    _decelerate(delta)
    var base := rotation.y
    if _sector_door != null:
        var at := _sector_door.opening_center()
        base = atan2(at.x - global_position.x, at.z - global_position.z) + PI
    _hold_phase += delta * HOLD_SWEEP_RATE
    var sweep := base + deg_to_rad(HOLD_SWEEP_DEG) * sin(_hold_phase)
    rotation.y = lerp_angle(rotation.y, sweep, delta * 4.0)


## 选一个「站得住、又守着这一侧洞口」的点位。**纯函数、只读**：不许改任何状态
## （照 `Enemy.flush_gate()` 的先例 —— 运行时与回归共用同一份真值，分两处写就不是同一道门了）。
## 写成静态是故意的：回归可以拿任意坐标在整张图上按 1m 网格扫成密度图，
## 而不必"演一局给队友看"，那正是 headless 唯一量得动这类几何的办法。
## 选不出来返回空字典，由调用方退回 anchor 本身。
static func pick_post(from: Vector3, anchor: Vector3, doors: Array,
        space: PhysicsDirectSpaceState3D, radius: float = SECTOR_R) -> Dictionary:
    if space == null:
        return {}
    # 先把"这一层、这个圈内"的门筛出来：楼层判据必须带，否则二楼的人会守一楼的门
    var near: Array = []
    for dr in doors:
        var d0 := dr as Door
        if d0 == null:
            continue
        if absf(anchor.y - d0.global_position.y) > 2.0:
            continue
        if anchor.distance_to(d0.opening_center()) > radius:
            continue
        near.append(d0)
    if near.is_empty():
        return {}
    var best: Dictionary = {}
    var best_score := -1.0
    for dw in near:
        var d3 := dw as Door
        var at := d3.opening_center()
        var n := Basis(Vector3.UP, float(d3.get("_base_rot"))).z
        n.y = 0.0
        if n.length_squared() < 0.01:
            continue
        n = n.normalized()
        var side := d3.side_of(anchor)             # 守方在哪一侧，由门自己的法线现算（不另抄表）
        if side == 0:
            continue                              # 正好站在门平面上：两侧都不算，跳过这扇门
        var ground := d3.global_position.y
        for dv in [SECTOR_POST_NEAR, SECTOR_POST_FAR]:
            var dist := float(dv)
            var c := Vector3(at.x, ground, at.z) + n * float(side) * dist
            if c.distance_to(anchor) > radius:
                continue
            if not _spot_clear(space, c):
                continue
            # 自己守的这个洞口**不要求"看得见"**：门关着的时候他守的正是这道门，
            # 门一开就撞在枪口上。要求视线通透等于把门关着的房间全部判成"无处可守"。
            var score := 1.0
            for ow in near:
                if ow == dw:
                    continue
                if _sees(space, c, (ow as Door).opening_center()):
                    score += 1.0                  # 一个点位看着两个洞口，才叫"控制这一块"
            score += (radius - c.distance_to(anchor)) / radius    # 同样看得宽时，离圆心近的优先
            # `from` 是他现在站在哪儿：覆盖率相同的两个点位，别为了"更靠墙"横穿整个房间，
            # 多走那三步在玩家眼里就是"他突然自己走开了"。
            score -= minf(1.0, c.distance_to(from) / radius) * 0.2
            if score > best_score:
                best_score = score
                best = {"at": c, "door": d3, "score": score}
    return best


## 这个点位站不站得住：胯 0.35 与胸 1.0 两个高度各探四向（V2.9 那条 —— 只看胸口会漏掉矮家具）。
## 用的是 SOLID_MASK（只问墙/家具/门板），不是 MOVE_MASK：**含了角色层就永远选不出点位**——
## 玩家站着的那一格本身会把自己算成障碍物（这条是实测踩出来的，见上面的注释）。
static func _spot_clear(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
    for hv in [0.35, 1.0]:
        var origin := at + Vector3.UP * float(hv)
        for k in 4:
            var dir := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(90.0 * float(k)))
            var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * CLEAR_PROBE, SOLID_MASK)
            if not space.intersect_ray(q).is_empty():
                return false
    return true


static func _sees(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
    var eye := from + Vector3.UP * 1.2
    var q := PhysicsRayQueryParameters3D.create(eye, to, SIGHT_MASK)
    return space.intersect_ray(q).is_empty()


# ============================================================
#  破门命令（制作人的第 8 条）
# ============================================================

## 破开那扇门：锁着就一脚一脚踹，没锁就推开。完事回到跟随。
func command_breach(d: Door) -> void:
    if not _can_command(Order.BREACH):
        return
    if not is_instance_valid(d):
        _reject_command(Order.BREACH, "invalid_door")
        return
    _begin_command(Order.BREACH)
    cmd_door = d
    _end_trip()               # 玩家改派他干别的了：先前那副铐不能挂着，等他回来接着按
    _cmd_left = CMD_TIMEOUT
    _kick_cd = 0.0
    order = Order.BREACH
    _acknowledge_player(false)
    _say("buddy_ack", -8.0)


## 标准程序：先开一条缝，等缝到位再把闪光弹从缝里丢进去，然后才进人。
func command_crack_flash(d: Door) -> void:
    if not _can_command(Order.CRACK_FLASH):
        return
    if not is_instance_valid(d):
        _reject_command(Order.CRACK_FLASH, "invalid_door")
        return
    if flash_count <= 0:
        _reject_command(Order.CRACK_FLASH, "no_ammo")
        return
    _begin_command(Order.CRACK_FLASH)
    cmd_door = d
    _end_trip()               # 玩家改派他干别的了：先前那副铐不能挂着，等他回来接着按
    _cmd_left = CMD_TIMEOUT
    _cmd_wait = CMD_WAIT_FLASH
    order = Order.CRACK_FLASH
    _acknowledge_player(false)
    _say("buddy_ack", -8.0)


## 朝门后扔手雷：同样先开缝，丢的是破片弹。破片弹会杀人，所以人质离落点太近就拒绝
## （宁可不做这一下，也不能让玩家因为一条命令而任务失败）。
func command_frag(d: Door) -> void:
    if not _can_command(Order.THROW_FRAG):
        return
    if not is_instance_valid(d):
        _reject_command(Order.THROW_FRAG, "invalid_door")
        return
    if frag_count <= 0:
        _reject_command(Order.THROW_FRAG, "no_ammo")
        return
    _begin_command(Order.THROW_FRAG)
    cmd_door = d
    _end_trip()               # 玩家改派他干别的了：先前那副铐不能挂着，等他回来接着按
    _cmd_left = CMD_TIMEOUT
    _cmd_wait = CMD_WAIT_FLASH
    order = Order.THROW_FRAG
    _acknowledge_player(false)
    _say("buddy_ack", -8.0)


func _finish_cmd(phase := "completed", reason := "") -> void:
    _command_end(phase, reason)
    cmd_door = null
    order = Order.FOLLOW


## 命令的执行者：没有这一段，「给了命令」就只是改了个枚举 ——
## 这正是 v3.1 那条「给了目标不等于有人在走」的同一个坑。
func _tick_cmd(delta: float) -> void:
    _execute_command()
    if cmd_door == null or not is_instance_valid(cmd_door):
        _finish_cmd("failed", "invalid_door")
        return
    _cmd_left -= delta
    _kick_cd -= delta
    if _cmd_left <= 0.0:
        _finish_cmd("failed", "navigation_or_door_timeout") # 超时放弃：别为了踹不开的门杵在门口一整局
        return
    var at := cmd_door.opening_center()
    if global_position.distance_to(at) > CMD_STANDOFF:
        _nav.target_position = at
        _move_nav(FOLLOW_SPEED, delta)
        return
    _decelerate(delta)
    var face := atan2(at.x - global_position.x, at.z - global_position.z) + PI
    rotation.y = lerp_angle(rotation.y, face, delta * 8.0)
    if order == Order.BREACH:
        if cmd_door.locked:
            if _kick_cd <= 0.0:
                cmd_door.kick(global_position)
                _kick_cd = KICK_AGAIN
        elif not cmd_door.is_open:
            cmd_door.ai_open(global_position)
        if cmd_door.is_open:
            if _rig!=null and _rig.has_method("begin_door_transition"):
                _rig.call("begin_door_transition",cmd_door.side_of(global_position))
            _finish_cmd()
        return
    # 开缝＋投掷（闪光 / 破片）：缝没到位就继续推，到位了等一会儿再丢
    if not cmd_door.is_cracked() and not cmd_door.is_open:
        cmd_door.crack_open(global_position)
    _cmd_wait -= delta
    if _cmd_wait <= 0.0:
        if _toss_through(cmd_door, "frag" if order == Order.THROW_FRAG else "flash"):
            _finish_cmd()
        elif _toss_reason in ["no_ammo", "hostage_nearby", "missing_effect_root"]:
            _finish_cmd("failed", _toss_reason)
        else:
            _cmd_wait = 0.4


## 把投掷物从门缝里丢进去：复用玩家那套 Throwable 与门自己的 gap_slot，不写第二套弹道。
func _toss_through(d: Door, kind: String) -> bool:
    _toss_reason = ""
    if not is_instance_valid(Effects.root()):
        _toss_reason = "missing_effect_root"
        return false
    var left := flash_count if kind == "flash" else frag_count
    if left <= 0:
        _toss_reason = "no_ammo"
        return false
    var gap := d.gap_slot(global_position)
    if gap.is_empty():
        _toss_reason = "door_not_ready"
        return false
    var at: Vector3 = gap["at"]
    var into: Vector3 = gap["dir"]
    # 破片弹会杀人：落点附近有人质就不丢。宁可不执行这条命令，
    # 也不能让玩家因为一次顺手的指挥而背上「误伤人质＝任务失败」
    if kind == "frag" and _hostage_near(at, float(ThrowableData.spec("frag")["hostage_safe_radius"])):
        _toss_reason = "hostage_nearby"
        return false
    if kind == "flash":
        flash_count -= 1
    else:
        frag_count -= 1
    var ts := ThrowableData.spec(kind)
    var t := Throwable.new()
    t.kind = kind
    t.instigator = self
    t.launch_dir = into.normalized() * float(ts["gap_speed"]) + Vector3.UP * float(ts["gap_up"])
    Effects.root().add_child(t)
    t.global_position = at + Vector3.DOWN * 0.25
    # Identity-bearing notification after inventory and physical entity exist.
    projectile_released.emit(t)
    AudioManager.play_3d("reload_click", global_position, -12.0, 1.3, 12.0)
    # 撒手前先喊一声：队友、玩家、敌人都该有这个反应窗
    AudioManager.play_voice_3d(VOICE_CONTACT, global_position, -6.0, 22.0, "voice_contact",
        {"priority": 2, "source": get_instance_id()})
    SoundBus.ping(global_position, SoundBus.SHOUT, 0.7, self)
    return true


func _hostage_near(at: Vector3, r: float) -> bool:
    for h in get_tree().get_nodes_in_group("hostages"):
        var hostage := h as Hostage
        if hostage != null and hostage.global_position.distance_to(at) < r:
            return true
    return false


func _on_avoidance_velocity(v: Vector3) -> void:
    _avoid_vel = v
    _avoid_fresh = true


## 顶住之后往哪一侧让：优先顺着避让系统那条安全速度的横向分量走（弱到不能整条采纳时，
## 它指的方向通常还是唯一走得通的缝）；它什么都没说才退回各自随机定的一侧。
func _yield_side(dir: Vector3) -> float:
    return Ai.yield_side(dir, _avoid_vel, _avoid_side)


func _move_nav(speed: float, delta: float) -> void:
    if _door_retreat_left > 0.0:
        _stair_hop.pause()
        _door_retreat_left = maxf(0.0,_door_retreat_left-delta)
        if not Ai.step_door_retreat(self,_door_retreat_dir,_door_retreat_origin,speed,delta):
            _door_retreat_left = 0.0
        return

    if _nav.is_navigation_finished():
        _decelerate(delta)
        return
    var next := _nav.get_next_path_position()
    var dir := next - global_position
    dir.y = 0.0
    if dir.length() < 0.05:
        # No lateral step still needs gravity/floor motion; never freeze physics
        # while waiting for the agent to advance a near-vertical path point.
        _decelerate(delta)
        return
    dir = dir.normalized()
    # 想走的方向交给避让系统换一条「不撞同伴」的安全速度；它没解出解就照原样走
    var want := dir * speed
    _nav.velocity = want
    # 同 enemy.gd 的避让/让路/自救：策略本体在 ai_common（5.1 公共件第一批）；
    # buddy 没有"放弃路径"分支（giveup_at 传 DISABLE）。
    var st := Ai.steer(dir, speed, delta, want, _avoid_fresh, _avoid_vel,
            _avoid_stall, _avoid_give, _avoid_side_now, _nav.avoidance_priority,
            velocity, _yield_side(dir))
    _avoid_fresh = false
    _avoid_stall = st["stall"]
    # Only trigger on the leading edge of the sidestep, never restart every frame.
    if _avoid_give<=0.0 and st["give"]>0.0 and not _engaged and _reload_timer<=0.0:
        if _rig!=null and _rig.has_method("begin_supported_yield"):
            _rig.call("begin_supported_yield",st["side_now"],.75)
    _avoid_give = st["give"]
    _avoid_side_now = st["side_now"]
    want = st["want"]

    var us := Ai.unstuck_step(dir, speed, delta, velocity, _stuck_total, _unstuck,
            _unstuck_dir, Callable(self, "_clear_side"), Ai.GIVEUP_AT_DISABLE)
    _stuck_total = us["stuck_total"]
    _unstuck = us["unstuck"]
    _unstuck_dir = us["unstuck_dir"]
    if us["fired"]:
        unstuck_runs += 1
    if us["has_override"]:
        want = us["want_override"]

    var hop: Dictionary = _stair_hop.step(self, dir, speed, delta, not is_dead and not is_downed)
    if hop.active:
        want = hop.want
    if hop.launch:
        velocity.y = _stair_hop.JUMP_SPEED
        _unstuck = 0.0
        _stuck_total = 0.0
        _avoid_stall = 0.0

    velocity.x = want.x
    velocity.z = want.z
    velocity.y -= GRAVITY * delta
    var target_yaw := atan2(want.x, want.z) + PI
    rotation.y = lerp_angle(rotation.y, target_yaw, delta * 8.0)
    var was_on_wall := move_and_slide()
    # 卡门 → 开门
    if is_on_wall():
        _stuck_time += delta
        if _stuck_time > 0.4:
            _stuck_time = 0.0
            _try_open_door(dir)
    else:
        _stuck_time = 0.0
    _tick_door_in_hand()


## 同 enemy.gd._clear_side：左右斜前和身后各探一遍，挑最空的（斜前方加分，别一卡住就倒退）
func _clear_side(dir: Vector3) -> Vector3:
    return Ai.clear_side(global_position, dir, Callable(self, "_gap"))


## 胯部＋胸口两个高度都探：只看胸口会漏掉把 AI 顶住的那些矮东西
func _gap(side: Vector3) -> float:
    return Ai.gap_h2(get_world_3d().direct_space_state, global_position, side, get_rid())


func _clear_at(from: Vector3, side: Vector3) -> float:
    # Ai.gap_at 的掩码 1|2|4|8 == MOVE_MASK（逐字核对过）， buddy 侧不再单独留一份
    return Ai.gap_at(get_world_3d().direct_space_state, from, side, get_rid())


func _decelerate(delta: float) -> void:
    _stair_hop.pause()
    # 不往哪走了就把「想去」一起清掉：nav.velocity 留着上一帧的方向，
    # 站着等玩家的队友会在观察账里被读成「想走却走不动」的冻住（实测 2.63s 就是这么来的）
    _nav.velocity = Vector3.ZERO
    velocity.x = move_toward(velocity.x, 0.0, delta * 14.0)
    velocity.z = move_toward(velocity.z, 0.0, delta * 14.0)
    velocity.y -= GRAVITY * delta
    move_and_slide()


func _try_open_door(walk_dir: Vector3 = Vector3.ZERO) -> void:
    var result := Ai.resolve_blocking_door(self, walk_dir)
    var door: Door = result.door
    if door == null: return
    if result.action == &"open" or result.action == &"kick":
        _door_in_hand = door
        _hand_side = door.side_of(global_position)
    var retreat: Vector3 = result.retreat
    if retreat.length_squared() > .01:
        if _door_retreat_left <= 0.0:
            _door_retreat_dir = retreat
            _door_retreat_origin = global_position
            _door_retreat_left = 1.2


## 穿过门口把门带上：他跟在你身后时顺手清掉你们进过的那间房的视线。
func _tick_door_in_hand() -> void:
    if _door_in_hand == null:
        return
    if not is_instance_valid(_door_in_hand):
        _door_in_hand = null
        return
    if _hand_side != 0 and _door_in_hand.is_open and _door_in_hand.side_of(global_position) == -_hand_side:
        _door_in_hand.ai_close()
        _door_in_hand = null
        _hand_side = 0


# ============================================================
#  开火
# ============================================================

func _tick_firing(_delta: float) -> void:
    if not _has_los or _target == null or _reload_timer > 0.0:
        return
    # 目标在两次扫描之间举了手：`_scan_enemies` 每 0.15s 才重选一次，这一帧的 `_target`
    # 可能已经是 SURRENDER 了。以前队友的子弹（mask 不含 64）会直接穿过跪着的人，
    # 加了 SIGHT_MASK 之后他**第一次会成为队友枪下的人** —— 这条守卫是配套的安全门，
    # 不是可选项：队友替玩家犯一次处决，评级就封顶 B，而玩家根本不知道是谁开的枪。
    if not is_instance_valid(_target) or not _target.can_be_engaged():
        _drop_target()
        return
    if _rig != null and not _rig.weapon_aligned(_target.global_position + Vector3.UP * 1.15):
        return # finish visible raise/turn before spending a shot
    _fire_cooldown -= _delta
    if _fire_cooldown > 0.0:
        return
    # 弹道上有玩家或人质 → 这一拍不打，等 0.25s 再看（他会继续瞄着，不丢目标）
    if line_has_friend(_muzzle.global_position, _target.global_position + Vector3.UP * 1.15, _friend_points()):
        _fire_cooldown = 0.25
        return
    if _burst_left <= 0:
        var bc := int(round(_pf("burst_len", 4.0)))
        _burst_left = randi_range(maxi(1, bc - 1), bc + 1)
        _fire_cooldown = 0.0
        if not _shouted_engage:
            _shouted_engage = true
            _say("buddy_engage", -6.0)
        return
    _fire_one_shot()
    _mag -= 1
    _burst_left -= 1
    if _mag <= 0:
        _reload_timer = 2.0
        _fire_cooldown = 2.0
    else:
        _fire_cooldown = _pf("burst_gap_ms", 120.0) / 1000.0 if _burst_left > 0 else randf_range(0.9, 1.5)


## 每一发的伤害：绑定枪（BUDDY_GUN）的枪表伤害 × 设计比例带，逐发掷点。
func _shot_damage() -> float:
    var d := WeaponData.make(BUDDY_GUN).damage
    return randf_range(d * BUDDY_DMG_FRAC[0], d * BUDDY_DMG_FRAC[1])


func _fire_one_shot() -> void:
    # 命中入口再守一次：直接调用或目标刚切态也不能绕过保护。
    if not is_instance_valid(_target) or not _target.can_be_engaged():
        _drop_target()
        return
    var muzzle := _muzzle.global_position
    var aim := (_target.global_position + Vector3.UP * 1.15 - muzzle).normalized()
    var dist := global_position.distance_to(_target.global_position)
    var spread := clampf(1.2 + dist * 0.28, 1.2, 6.0)
    var dir := Ballistics.cone_dir(aim, spread)
    var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * 50.0, SIGHT_MASK)
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    var end_pos := muzzle + dir * 50.0
    if not hit.is_empty():
        end_pos = hit.position
        var c: Object = hit.collider
        var context := {"position": hit.position, "direction": dir, "shot_id": Effects.next_blood_shot()}
        if c == _target:
            _target.take_damage(_shot_damage(), false, muzzle, self, "torso", context)
        elif c is Enemy:
            # 子弹是真的：挡在目标前面的另一个持枪嫌犯照样中弹；举手/戴铐的人不算（不替玩家犯处决）
            var other := c as Enemy
            if other.can_be_engaged():
                other.take_damage(_shot_damage(), false, muzzle, self, "torso", context)
        else:
            Effects.impact(hit.position, hit.normal, Effects.surf_of(hit))
    Telemetry.evt("shot", {"shooter": Telemetry.actor_id(self), "shooter_role": "buddy", "weapon": BUDDY_GUN, "pos": Telemetry.v3(muzzle), "target": Telemetry.actor_id(_target), "target_role": Telemetry.role_of(_target), "pellets": 1})
    AudioManager.play_3d("buddy_shot", muzzle, -7.0, randf_range(0.97, 1.03), 60.0)
    SoundBus.ping(muzzle, SoundBus.GUNSHOT, 0.55, self)
    Effects.tracer(muzzle, end_pos)
    Effects.muzzle_flash(muzzle)





# ============================================================
#  受击 / 指令 / 死亡
# ============================================================

## 统一受击协议（P4-3 F1）：签名与 Enemy/Hostage/Player 的 take_damage 一致。
## 本类**不挂 Hitboxes、不做部位判定**——这是当前设计口径（队友吃满额躯干伤、
## 爆头/断肢机制对他不适用），不是漏接：要给他部位判定先立项改这一条注释。
## is_head/part/impact 接受但不使用。damage() 是两参简写，老调用点保留。
func take_damage(amount: float, _is_head: bool, from_pos: Vector3,
        _attacker: Node3D = null, _part: String = "", _impact: Dictionary = {}) -> void:
    Telemetry.evt("hit", {"victim": Telemetry.actor_id(self), "victim_role": "buddy", "attacker": Telemetry.actor_id(_attacker), "attacker_role": Telemetry.role_of(_attacker), "amount": snappedf(amount, 0.1), "part": _part, "head": _is_head, "hp_after": snappedf(hp - amount, 0.1), "pos": Telemetry.v3(global_position), "from_pos": Telemetry.v3(from_pos), "dist": snappedf(global_position.distance_to(from_pos), 0.01), "shot_id": int(_impact.get("shot_id", -1))})
    damage(amount, from_pos)


func damage(amount: float, from_pos: Vector3) -> void:
    if is_dead:
        return
    if is_downed:
        # 躺在地上还在挨枪：血漏得更快，但不重置救援进度
        bleed_left -= amount * DOWNED_BLEED_PER_DMG
        if bleed_left <= 0.0:
            _die()
        return
    hp -= amount
    if hp <= 0.0:
        _go_down()
        return
    # 转身面向受击方向
    var to := from_pos - global_position
    rotation.y = atan2(to.x, to.z) + PI
    _say("buddy_hurt", -8.0)


## 血打空不是当场牺牲：先躺在地上呼救，来不来得及救看玩家
func _go_down() -> void:
    _stair_hop.pause()
    var falling_y := velocity.y if not is_on_floor() else 0.0
    _command_end("failed", "buddy_downed")
    is_downed = true
    hp = 0.0
    bleed_left = DOWNED_BLEED
    down_events += 1
    _help_timer = 0.0
    _target = null
    _has_los = false
    cmd_door = null
    _end_trip()
    order = Order.HOLD
    _nav.avoidance_enabled = false
    _nav.velocity = Vector3.ZERO
    # 判定层**留着**：躺在地上的他也得挡住门板（Door.doorway_occupied 靠这一层拒绝关门），
    # 不再被敌人当目标由 enemy.gd 的 _is_downed 负责；玩家打到他按流血加速惩罚
    velocity = Vector3(0.0, falling_y, 0.0)
    _say("buddy_down", -4.0)
    _fall()


func _tick_downed(delta: float) -> void:
    bleed_left -= delta
    _help_timer -= delta
    if _help_timer <= 0.0:
        _help_timer = DOWNED_SHOUT
        _say("buddy_hurt", -5.0)
    if bleed_left <= 0.0:
        _die()


## 拉起来：他带着伤归队，命令与交火状态全部清空回到身后
func revive() -> void:
    if is_dead:
        return
    _stair_hop.pause()
    is_downed = false
    bleed_left = 0.0
    hp = REVIVE_HP
    revives += 1
    order = Order.FOLLOW
    # `revive()` 直接写 order，不经过 `set_order()` —— 所以取消命令的那几行必须在这儿再来一遍，
    # 否则「他被拉起来归队」会残留上一轮的占区：玩家人在二楼，他还在一楼守着那个圈。
    cmd_door = null
    sector_at = SECTOR_NONE
    _sector_post = SECTOR_NONE
    _sector_door = null
    _end_trip()
    _target = null
    cmd_door = null
    _shouted_engage = false
    _nav.avoidance_enabled = true
    _nav.velocity = Vector3.ZERO
    collision_layer = 2
    collision_mask = 1 | 4 | 8
    _say("buddy_ack", -6.0)
    _rig.set_pose_named("relaxed")
    if is_instance_valid(_body_pose_tween):_body_pose_tween.kill()
    var tw := create_tween()
    _body_pose_tween=tw
    tw.set_parallel(true)
    tw.tween_property(_visual, "rotation:x", 0.0, 0.35)
    tw.tween_property(_visual, "position:y", 0.0, 0.35)


func _die() -> void:
    if is_dead:return
    Telemetry.evt("kill", {"victim": Telemetry.actor_id(self), "victim_role": "buddy", "attacker": "", "attacker_role": "", "part": "", "head": false, "pos": Telemetry.v3(global_position), "from_pos": [], "dist": -1.0, "shot_id": -1})
    _stair_hop.pause()
    _command_end("failed", "buddy_dead")
    if is_instance_valid(_body_pose_tween):_body_pose_tween.kill()
    var hit_position:=_rig.point_of("Chest")
    var presented:bool=_rig.present_death(hit_position,-global_basis.z,"torso",false,hash(str(get_path())+":bleedout"))
    is_dead = true
    is_downed = false
    _nav.avoidance_enabled = false
    collision_layer = 0
    collision_mask = 0
    velocity = Vector3.ZERO
    _say("buddy_down", -4.0)
    if not presented:_fall()


func _fall() -> void:
    # 先摆姿势再转根节点：手足收拢，倒下时不像一根棍子
    _rig.set_pose_named("downed")
    if is_instance_valid(_body_pose_tween):_body_pose_tween.kill()
    var tw := create_tween()
    _body_pose_tween=tw
    tw.set_parallel(true)
    tw.tween_property(_visual, "rotation:x", deg_to_rad(-90), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
    # 与 `enemy.gd._die()` 同口径抬半个身位（审查遗留 #4）：这里原来写 -0.72 往下压，
    # 而一层楼板只有 0.2 厚 —— 躺在一楼的他要从地下室天花板里露出来。
    # 敌人那侧早就改成 +0.12 了，队友这边漏掉了，两套人形用的是同一副关节树，不该有两个数。
    tw.tween_property(_visual, "position:y", 0.12, 0.4)
    _update_order_label()


func set_order(o: int) -> void:
    if o not in [Order.FOLLOW, Order.HOLD]:
        _reject_command(o, "use_dedicated_command")
        return
    if not _can_command(o):
        return
    _begin_command(o)
    _execute_command()
    _door_retreat_left = 0.0 # new human command wins over an old local recovery
    _acknowledge_player(o == Order.HOLD)
    order = o as Order
    if order == Order.FOLLOW or order == Order.HOLD:
        cmd_door = null          # F1/F2 是"取消命令"，别让他守着一扇已经不算数的门
        sector_at = SECTOR_NONE  # 占区同样是一次性的：F1 归队 / F2 待命 都把它解掉
        _sector_post = SECTOR_NONE
        _sector_door = null
    _end_trip()                  # 换了命令就重挑俘虏：leash 的参照系跟着变了，旧那一趟不作数
    if order == Order.HOLD:
        # 扫视中心＝下令这一刻他正在望的方向。放在这里而不是 HOLD 分支里，
        # 是因为分支每帧都跑，中心会被他自己每帧挪走。
        _hold_face = rotation.y
        _hold_phase = 0.0
    _shouted_engage = false
    # 跟随回一句「收到」，待命回一句「我守着」—— 合成兜底键与分组同名
    var grp := "buddy_ack" if order == Order.FOLLOW else "buddy_hold"
    _say(grp, -6.0)
    _update_order_label()


func _update_order_label() -> void:
    pass    # HUD 侧读取状态自行渲染


# ============================================================
#  视觉小动作
# ============================================================

func _update_gun_aim(delta: float) -> void:
    var engaged := _target != null and is_instance_valid(_target) and not _target.is_dead and _has_los
    _engaged = engaged
    var pitch := 0.0
    if engaged:
        var to := _target.global_position + Vector3.UP * 1.15 - _muzzle.global_position
        var target_yaw := atan2(to.x, to.z) + PI
        rotation.y = lerp_angle(rotation.y, target_yaw, delta * 9.0)
        var flat := Vector3(to.x, 0, to.z)
        pitch = atan2(-to.y, flat.length())
        _set_gun_pitch(pitch, delta * 9.0)
    else:
        _set_gun_pitch(0.0, delta * 6.0)
    # 交战时上半身压向目标，巡逻时不压
    if _rig != null:
        _rig.aim_weight = 0.6 if engaged else 0.15
        _rig.aim_pitch = rad_to_deg(pitch) if engaged else 0.0


## 枪挂在右手上，整条手链会被瞄准叠带着旋转。
## 注意不能把各关节的 rotation.x 加起来当「已累积俯仰」—— 那个近似只在链条里
## 每节都只有 X 旋转时成立，而手链里有肩关节的 Z 外展（±35°），实测会把 -10° 算成 -89°。
## 所以直接量枪口实际的世界仰角做伺服。
func _set_gun_pitch(world_pitch: float, k: float) -> void:
    if _gun == null or _rig == null:
        return
    var fwd := -_gun.global_transform.basis.z
    var now := asin(clampf(fwd.y, -1.0, 1.0))
    _gun_pitch += (world_pitch - now) * k
    # 与 enemy.gd 同一把式子：绕右手握点转 + 左手用两骨 IK 跟住护木。
    # 队友原来抄的是同一份"只掰枪不掰手"的代码，所以俯仰一变他也托着空气开枪。
    _gun.transform = HumanoidRig.weapon_pitch_transform(_gun_pitch)
    _rig.support_hand_on(_gun)


func _update_rig(delta: float) -> void:
    if _rig == null:
        return
    if not is_dead and not is_downed:
        # 与敌人同一口径：交战中把枪举起来，否则玩家读不出谁在瞄他
        var want := "aim" if _engaged else "relaxed"
        if _rig.pose_name() != want:
            _rig.set_pose_named(want)
    var speed := Vector2(velocity.x, velocity.z).length()
    if is_dead:
        speed = 0.0
    if _rig.has_method("set_gaze_target"):
        var live_visible := _target != null and is_instance_valid(_target) and not _target.is_dead and _has_los and not is_dead and not is_downed
        _rig.call("set_gaze_target", _target.global_position + Vector3.UP * 1.2 if live_visible else Vector3.ZERO, live_visible)
    _rig.ack_safe = not is_dead and not is_downed and not _engaged and not _has_los
    _rig.gesture_safe = _rig.ack_safe and _reload_timer <= 0 and order not in [Order.CUFF, Order.BREACH, Order.CRACK_FLASH, Order.THROW_FRAG]
    _rig.update(delta, speed)


func _acknowledge_player(with_gesture: bool = true) -> void:
    if _rig == null or is_dead or is_downed or _engaged or _has_los:
        return
    var p := get_tree().get_first_node_in_group("player") as Node3D
    if p == null or p.global_position.distance_to(global_position) > 8.0:
        return
    var eye: Vector3 = _rig.gaze_origin()
    var at := p.global_position + Vector3.UP * 1.5
    var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at, 1 | 2 | 4))
    if not hit.is_empty() and hit.collider != p:
        return # no acknowledgement aimed through a wall at an unseen player
    _rig.cue.request(at, with_gesture)

func _acknowledge_success(subject: Node3D) -> void:
    if subject == null or subject.global_position.distance_to(global_position) > 8.0:
        return
    _acknowledge_player(true)
