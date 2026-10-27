extends Enemy
## 噩梦档人质看守（vigilant 专属，由 HostageGuards 布点生成）。
## 钉在人质身后：人质挡枪线，玩家必须绕角度或冒误伤风险打头。
## 处决流程（开门对视起）：0.5s 前摇（抬枪喊话）→ 1.0s 倒计时 → 人质死 → 任务失败。
## 公平窗口三件：
##   ① 前摇有声音（喊话），听得见就来得及反应；
##   ② 倒计时只在互相可见时推进 —— 缩回墙后暂时安全，但人质还在他手里；
##   ③ 处决全程不向玩家开火（双手抓着人质腾不出枪），这就是反杀窗口。
## 闪光是标准解法：致盲期间计时冻结并整轮作废，恢复视力重见玩家才重新走前摇。
## 免疫招降（_maybe_hesitate 钉死）：喊话劝降一个拿人质挡枪的人没有意义；
## 不扔任何雷：他自己的雷和人质的安全半径互相矛盾，干脆短路。
const EXEC_WINDUP := 0.5       # 前摇：抬枪对人质 + 喊话警告
const EXEC_WINDOW := 1.0       # 处决倒计时
const EXEC_SEE_PERIOD := 0.12  # "互相可见"的判定节流（与 _vision_timer 同拍）

var hostage: Node = null        # 绑定的人质（builder 设置；人质侧 guard 字段指回这里）
var _exec_phase := 0            # 0 待命 / 1 前摇 / 2 倒计时
var _exec_t := 0.0
var _exec_see_cd := 0.0
var _exec_visible := false      # 倒计时里的"此刻互相可见"缓存（节流刷新）


## 处决流程的纯函数骨架：回归直接喂参数推进，不必真开一局。
## 返回 [phase, t, executed]： blindness 中断任何相位 → 回 0；
## 前摇走完进倒计时；倒计时只在 visible 时走表，走穿才算 executed。
static func exec_step(phase: int, t: float, dt: float, visible: bool, blind: bool) -> Array:
    if blind:
        return [0, 0.0, false]
    if phase == 1:
        t -= dt
        if t <= 0.0:
            return [2, EXEC_WINDOW, false]
        return [1, t, false]
    if phase == 2:
        if visible:
            t -= dt
        if t <= 0.0:
            return [0, 0.0, true]
        return [2, t, false]
    return [phase, t, false]


func _maybe_hesitate(_close_shout: bool) -> void:
    return                  # 免疫招降：枪口永远不会因喊话下垂


func _vigilant_cover(_pos: Vector3) -> bool:
    return false            # 人盾位就是他的掩体：被惊动也不去找别的格子，钉在人质身后


func _tick_flush(_delta: float) -> void:
    return                  # 不扔破片：落点安全门与人质 5m 半径永远冲突


func _tick_stun(_delta: float) -> void:
    return                  # 不扔闪光：看守自己被闪 = 白送玩家 1.5s 处决窗口


func _tick_firing(delta: float) -> void:
    if _exec_phase > 0:
        return              # 处决流程中腾不出枪（抓着人质）—— 这是玩家的反杀窗口
    super(delta)


func _physics_process(delta: float) -> void:
    if not is_dead and hostage != null and is_instance_valid(hostage) \
            and (hostage as Hostage).state == Hostage.State.TIED \
            and (hostage as Hostage).guard == self:
        _tick_exec(delta)
    else:
        _exec_phase = 0     # 人质已救走/已死/看守被解除绑定：回归普通敌人
    super._physics_process(delta)


func _tick_exec(delta: float) -> void:
    _exec_see_cd -= delta
    match _exec_phase:
        0:
            # 待命：门后举枪瞄门，看见玩家（LOS 成立，通常就是开门那一帧）就进前摇
            if _exec_see_cd <= 0.0:
                _exec_see_cd = EXEC_SEE_PERIOD
                if _blind_timer <= 0.0 and _player != null and is_instance_valid(_player) \
                        and not _player.is_dead and _can_see_node(_player):
                    _exec_phase = 1
                    _exec_t = EXEC_WINDUP
                    # 前摇面向玩家（威慑演出），喊一声 —— 声音就是给玩家的公平窗口
                    _face_pos = _player.global_position
                    _face_timer = EXEC_WINDUP + 0.3
                    # 威胁语义：RIFLE 嗓子喊的是「站住！别动！」（语音包 enemy_threat）。
                    # 兜底必须留声音：这一声是处决前摇的公平窗口，缺了就等于偷偷处决。
                    # 优先级 3（立即播）：普通敌人的「威胁」是排队的重要级，
                    # 但看守这一声是**唯一**的处决预告 —— 别的 chatter 不许把它挤掉。
                    _say("threat", global_position, -5.0, 30.0, "voice_contact", 3)
                    SoundBus.ping(global_position, SoundBus.SHOUT, 1.0, self)
        1, 2:
            # 前摇/倒计时共用推进骨架（纯函数），中断/走穿的处理在这里落地
            var step := exec_step(_exec_phase, _exec_t, delta, _exec_blind_ok(), _blind_timer > 0.0)
            var prev_phase := _exec_phase
            _exec_phase = int(step[0])
            _exec_t = float(step[1])
            if bool(step[2]):
                (hostage as Hostage).execute_by(self)
                _exec_phase = 0
                # 得手之后放开手脚：处决流程结束，回归正常交战
                if _player != null and is_instance_valid(_player) and not _player.is_dead:
                    _enter_combat(true)
                return
            if prev_phase == 1 and _exec_phase == 2:
                # 倒计时阶段枪口转向人质（处决姿势），玩家读到的就是"他要动手了"
                _face_pos = (hostage as Node3D).global_position
                _face_timer = EXEC_WINDOW + 0.3
            if _exec_phase == 0 and prev_phase > 0:
                # 被闪打断：整轮作废（闪光的解法就是给玩家这个重置）
                _exec_t = 0.0


## 倒计时推进用的"互相可见"：节流判定并缓存。
## 玩家自己有 LOS 判定（_can_see_node），"互相"由玩家能看见他保证 ——
## 玩家背对也能被他看见（这不算公平问题：玩家看不见他时听到喊声就该动）。
func _exec_blind_ok() -> bool:
    if _exec_see_cd <= 0.0:
        _exec_see_cd = EXEC_SEE_PERIOD
        _exec_visible = _player != null and is_instance_valid(_player) and _can_see_node(_player)
    return _exec_visible
