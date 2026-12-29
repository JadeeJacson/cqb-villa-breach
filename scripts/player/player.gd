class_name Player
extends CharacterBody3D
## 第一人称玩家：战术移动（走/跑/蹲）、Q/E 侧倾、交互（开门/踹门）、
## 手电、生命管理、后坐力相机通道、脚步声（供 AI 听觉感知）。
## 碰撞：layer=2（玩家），mask=1|4|8（世界/门/敌人）。

const WALK_SPEED := 3.6
const SPRINT_SPEED := 5.6
const CROUCH_SPEED := 1.9
const EYE_STAND := 1.62
const EYE_CROUCH := 0.98
const LOW_PEEK_EYE := 0.45         # 低姿门缝观察：镜头压到地面，从门下/门缝看出去
const LOW_PEEK_CAPSULE := 0.78
const GRAVITY := ActorKit.GRAVITY   # 单一真值在 ActorKit（P4-3 S1）
const JUMP_SPEED := 5.5          # 起跳高度约 0.84m
const STEP_UP := 0.5             # 走路时自动迈过的矮障碍
const MANTLE_UP := 1.45          # 跳+向前时可翻越到的台面（箱子/沙发/窗台）
const LEAN_OFFSET := 0.34
const LEAN_ANGLE := deg_to_rad(11.0)
## 门交互口径（2026-10-31 制作人重做）：第一级操作只有"开小缝"——F 向内推缝、
## Ctrl+F 拉向自己；长按 F 直接推开已废除。开大靠贴住门按住 F 前后走（身体推门），
## 任意角度松手门就固定；再点按 F 关门。
const PUSH_RAD_PER_M := deg_to_rad(120.0)   # 身体往门里挤 1m ≈ 门转 120°（从缝推到底约 0.7m）
const PUSH_REACH := 1.9          # 离铰链这么远以内才算「我在推这扇门」
const CUFF_HOLD := 0.8           # 对着投降者按住交互键这么久 = 上铐逮捕
const BREAKER_REACH := 2.1       # 停电模式总配电箱的操作距离（黑地下室里不用精确对准）

var hp := 100.0
var is_dead := false
var flashlight_on := true
var night_vision_on := false

## 成就第 2 波的两本玩家账（跨局累计，achievements.gd 结算时取快照差值）：
## flash_on_frames 手电亮着的物理帧数（出生默认开着，所以「夜行者」要求真的把它关掉）
## melee_kills     枪托 jab 近战击杀（匕首那本在 weapon.gd，结算并成同一条）
static var flash_on_frames := 0
static var melee_kills := 0

const EffectCover = preload("res://scripts/tactics/effect_occlusion.gd")
## Bot 学习 P0 遥测（只记账不参与判定）
const Telemetry = preload("res://scripts/telemetry/telemetry_recorder.gd")
var current_interact_text := ""
## 交互提示的结构化四件套（HUD 排版用）。整句仍由它们拼出来写进 current_interact_text，
## 所以回归里那几条「提示里得出现上铐 / 保留背铐 / 扶起中 / 证据 / F / 关」一个字不用改。
var interact_prefix := ""          # 「按住」/「点按」；主行不是按键时为空
var interact_key := ""             # 主行动按的键：F / V / C+F / G …
var interact_verb := ""            # 主行动动词
var interact_hints: Array = []     # 其余按法，整段文字；主行下面那行灰字
var interact_progress := -1.0      # 长按进度 0..1；<0 = 这条提示没有进度条

## 本帧鼠标位移，由视图模型弹簧消费后清零（枪口滞后于视线的来源）
var look_delta := Vector2.ZERO

var rig: Node3D
var cam: Camera3D
var flashlight: SpotLight3D
var weapon_mgr: WeaponManager

var _yaw := 0.0
var _pitch := 0.0
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var long_gun_clearance := 0.0
var _lean := 0.0                 # -1 左 .. +1 右
var _crouch_amt := 0.0           # 0 站 .. 1 蹲
var _crouch_latched := false     # 切换模式下的蹲伏锁
var _lean_latched := 0.0         # 切换模式下的侧倾锁
var _eye_y := EYE_STAND
var _bob_time := 0.0
var _bob_offset := 0.0
var _step_accum := 0.0
var _sprinting := false
## TDM 技能特长锚点：默认 1.0＝主线行为不变（速度轻装 / 脚步静步）。
var tdm_speed_scale := 1.0
var tdm_step_gain_scale := 1.0
var _capsule: CollisionShape3D
var _capsule_shape: CapsuleShape3D
var _shake := 0.0                # 屏幕震动强度（受击/近爆）
var _low_peek := false           # 低姿门缝观察中
var _peek_amt := 0.0             # 0..1 压低过渡
var _push_door: Door = null      # 贴住门按住 F 前后走：推多少开多少（拉同一条换算）
var _pushed_m := 0.0             # 这扇门已经被我推进了多少米（回归与提示都用它）
## 抓门（2026-10-31 口径）：开着的门按 F = 抓住；按住期间前后走 180° 自由推拉，
## 松手时若一次都没驱动过 = 视作点按 → 关门；驱动过 = 门固定在当前角度。
## 判定只认 drive() 的返回（门自己的开缝动画不算"推动过"——上一版拿开度差
## 判定，被门自身的收拢动画污染，制作人实测"又关不了门"）。
var _door_pushed := false
var _cuff_target: Enemy = null   # 正在「按住上铐」的投降者
var _cuff_timer := 0.0
var _rescue_target: Hostage = null   # 正在「按住割带」的人质
var _rescue_timer := 0.0
var _revive_target: Buddy = null     # 正在「按住救援」的倒地队友
var _revive_timer := 0.0
var _loot_cd := 0.0                  # 掉落枪械补弹的低频扫描节流


func _ready() -> void:
    collision_layer = 2
    collision_mask = 1 | 4 | 8
    add_to_group("player")

    _capsule = CollisionShape3D.new()
    _capsule_shape = CapsuleShape3D.new()
    _capsule_shape.radius = 0.34
    _capsule_shape.height = 1.8
    _capsule.shape = _capsule_shape
    add_child(_capsule)
    _capsule.position.y = 0.9

    rig = Node3D.new()
    rig.position.y = EYE_STAND
    add_child(rig)

    cam = Camera3D.new()
    cam.near = 0.03
    cam.far = 90.0
    cam.fov = 75.0
    cam.cull_mask &= ~(1 << 9)    # 渲染层 10 = 视图模型：主相机不画枪，贴墙永不穿模
    rig.add_child(cam)

    flashlight = SpotLight3D.new()
    flashlight.light_color = Color(1.0, 0.95, 0.82)
    flashlight.light_energy = 2.4
    flashlight.spot_range = 24.0
    flashlight.spot_angle = 33.0
    flashlight.shadow_enabled = true
    cam.add_child(flashlight)
    flashlight.position = Vector3(0.22, -0.18, 0.0)

    weapon_mgr = WeaponManager.new()
    add_child(weapon_mgr)
    weapon_mgr.setup(self, cam)

    cam.make_current()
    EventBus.explosion.connect(_on_explosion)
    EventBus.breach_opened.connect(_on_breach_opened)
    EventBus.stats_shot_fired.connect(_on_stats_shot_fired)


## 装备来源钩子：weapon_manager.setup 建三槽枪时问这里，不直接问 GameState。
## 主线逐字返回 GameState.gun_id（解锁闸/存档回落都在那一个入口里）；
## 独立模式（团队死斗）子类覆写成自己的配置表——TDM 的自由选配不许碰主游戏存档。
## 不能用 grant_weapon 事后顶替：换步枪槽不重装配 FpsDirector，导演会指着旧枪。
func loadout_gun_id(slot: int) -> String:
    return GameState.gun_id(slot)


## 近爆/近处闪光：屏幕震动按距离衰减
func _on_explosion(pos: Vector3, is_flash: bool) -> void:
    var r := 6.0 if is_flash else 11.0
    var d := global_position.distance_to(pos)
    if d < r:
        shake((1.0 - d / r) * (0.35 if is_flash else 0.95))


## 墙体破坏丰富化（效果）：附近墙体破洞成型 → 相机中等震动（"轰然后墙塌开"）。
## 与爆炸的瞬时震语义不同（爆炸即点 vs 洞成型），freight 两者叠加读成先炸后塌。
## 距离衰减，比爆炸震略弱（0.6 < 0.95）。
func _on_breach_opened(pos: Vector3) -> void:
    var r := 10.0
    var d := global_position.distance_to(pos)
    if d < r:
        shake((1.0 - d / r) * 0.6)


# ============================================================
#  输入
# ============================================================

func aim_requested() -> bool:
    return Input.is_action_pressed("aim")


func sprint_requested() -> bool:
    return Input.is_action_pressed("sprint")


func movement_speed(crouched: bool, sprinting: bool, ads: bool, peek: float, ads_factor: float) -> float:
    return locomotion_speed(crouched, sprinting, ads, peek, ads_factor)


func movement_acceleration() -> float:
    return 10.0 if is_on_floor() else 3.0


func head_bob_scale() -> float:
    return 1.0


func fire_spread(data: WeaponData, requested: float) -> float:
    return requested


## 弹道是否叠加确定性压枪图（Ballistics.pattern_offset）。关掉它 = 子弹严格沿准星走，
## 上抬只由相机后坐表达（TDM 机动风格用）。主线保持 true：那张弹道图是已验收手感的一部分。
func spray_pattern_enabled() -> bool:
    return true


## 开火屏幕抖动的风格倍率，与 fps_feel 三档相乘（关闭档仍是零抖动）。
func fire_shake_scale() -> float:
    return 1.0


# ---- 滑铲（钩子默认全关：主线对局行为逐字不变；TDM 机动风格覆盖开启）----
## 真实碰撞口径：滑铲复用蹲下那套碰撞胶囊（1.8→1.25 真缩），镜头高度跟随
## _crouch_amt，不做"压镜头冒充滑铲"。触发＝上一帧在冲刺、这一帧按下蹲；
## 方向锁死、速度线性衰减到蹲速、允许少量摇杆修向；跳跃＝取消滑铲并保留水平动量。
var _slide_t := 0.0
var _slide_dir := Vector3.ZERO
var _slide_speed0 := 0.0
var _prev_sprinting := false


func slide_enabled() -> bool:
    return false


func slide_duration() -> float:
    return 0.85


func slide_burst(sprint_speed: float) -> float:
    return maxf(sprint_speed * 1.3, 6.0)


func slide_steering() -> float:
    return 0.0


func is_sliding() -> bool:
    return _slide_t > 0.0


func throw_allowed() -> bool:
    return true


func _unhandled_input(event: InputEvent) -> void:
    if is_dead:
        return
    if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
        var sens: float = GameState.sensitivity
        if weapon_mgr != null and weapon_mgr.ads_active:
            sens *= 0.65
        _yaw -= event.relative.x * sens
        _pitch -= event.relative.y * sens
        _pitch = clampf(_pitch, -1.45, 1.45)
        look_delta += event.relative
    elif event.is_action_pressed("interact"):
        _on_interact_pressed()
    elif event.is_action_released("interact"):
        _on_interact_released()
    elif event.is_action_pressed("night_vision"):
        night_vision_on = not night_vision_on
        AudioManager.play_2d("reload_click", -18.0, 1.15 if night_vision_on else 0.85)
    elif event.is_action_pressed("flashlight"):
        flashlight_on = not flashlight_on
        flashlight.visible = flashlight_on
        AudioManager.play_2d("ui_click", -14.0, 1.6)
    elif event.is_action_pressed("melee"):
        _melee()
    elif event.is_action_pressed("shout"):
        _shout()
    elif event.is_action_pressed("squad_breach"):
        _command_buddy(1)
    elif event.is_action_pressed("squad_flash"):
        _command_buddy(2)
    elif event.is_action_pressed("squad_frag"):
        _command_buddy(3)
    elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_J:
        _throw_noise_lure()


# ============================================================
#  近战：枪托击打（近距离高伤 + 硬直，还能砸门）
# ============================================================

var _melee_cd := 0.0

func _melee() -> void:
    if is_dead:
        return
    if weapon_mgr != null and weapon_mgr.is_knife_equipped():
        weapon_mgr.knife_attack()
        return # Contact comes from the knife marker; do not also apply instant gun-jab damage.
    if _melee_cd > 0.0 or is_dead:
        return
    # 潜行片 B：挥击不再是完全无声（4m 内 AI 听见有人挥了东西）——原先这条是白送的漏洞
    SoundBus.ping(global_position, SoundBus.MELEE_SWING, 1.0, self)
    # Managed M870 commits the existing Player ray at its action hit marker.
    # Rejected actions may not deal invisible damage or consume the cooldown.
    var shotgun=weapon_mgr.m870_director if weapon_mgr!=null else null
    if shotgun!=null and shotgun.is_managed():
        if not shotgun.on_melee():return
        _melee_cd=0.62
        AudioManager.play_2d("melee_swing",-8.0,randf_range(0.95,1.08))
        return
    _melee_cd = 0.62
    AudioManager.play_2d("melee_swing", -8.0, randf_range(0.95, 1.08))
    if weapon_mgr != null:
        weapon_mgr.melee_jab()
    _commit_melee_hit()


func _commit_melee_hit() -> void:
    if is_dead:return
    var from := cam.global_position
    var fwd := -cam.global_transform.basis.z
    # 128 = 掉落枪与可破坏小件（弹道互认那一层）：枪托也该能把桌上的碗扫下去
    var query := PhysicsRayQueryParameters3D.create(from, from + fwd * 2.3, 1 | 4 | 8 | 64 | 128)
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return
    var collider: Object = hit.collider
    if collider is Enemy:
        var enemy := collider as Enemy
        enemy.add_suppression(0.8, from)
        enemy.apply_stun(0.9)
        enemy.take_damage(55.0, false, from, self)
        if enemy.is_dead:
            melee_kills += 1        # 近战击杀账（与匕首 commit_knife_hit 共用一本，见 statics 注释）
        AudioManager.play_2d("melee_hit", -4.0)
        EventBus.hit_confirmed.emit(false)
    elif collider is BreakableProp:
        # 一枪托砸碎（近战 55 伤害，脆件直接见底；结实件先飞再碎）
        (collider as BreakableProp).hit_by_bullet(55.0, fwd, hit.position)
    elif collider != null and collider.has_meta("door"):
        # 枪托砸门 = 踹门（上锁的门靠这个一脚一脚开）
        var door: Door = collider.get_meta("door")
        if door.is_closed():
            door.kick(cam.global_position)
    elif collider != null and collider.has_meta("destructible_panel"):
        # 墙体破坏丰富化（玩法）：枪托砸墙——小半径、单下只抠一小块，
        # 要连着砸才扩得出缺口（石膏板几下就穿、混凝土几乎砸不动，材质手感在此体现）。
        # 比霰弹（0.7）更小的半径，近战是"没带破门枪时的笨办法"。
        var panel: Node3D = collider.get_meta("destructible_panel") as Node3D
        if panel != null and panel.has_method("apply_blast"):
            panel.apply_blast(hit.position, {"radius": 0.45, "in_dir": fwd,
                "source": "melee_breach"})
            Effects.impact(hit.position, hit.normal, "concrete")


# ============================================================
#  喊话：「警察！放下武器！」
#  它同时是士气压力和一次暴露位置 —— 20m 内的敌人都会听见并警觉
# ============================================================

var _shout_cd := 0.0
## 主角报点的冷却：挨一梭子 5 发不能喊 5 遍报点。
const REPORT_CD := 4.0
var _report_cd := 0.0

# ============================================================
#  诱饵罐（潜行片 C）：J 手抛的噪音道具，落地四连响把人从哨位上引开。
#  数量 3，刻意不进装备面板（那两路的 UI 领地不碰）——按一下就知道还剩几个没意义，
#  听到四声响之后敌人来没来才是反馈。
# ============================================================
const NoisePropScript = preload("res://scripts/world/noise_prop.gd")
var noise_lures := 3

func _throw_noise_lure() -> void:
    if is_dead or noise_lures <= 0:
        return
    noise_lures -= 1
    var can: RigidBody3D = NoisePropScript.new()
    get_tree().current_scene.add_child(can)
    var fwd := -cam.global_transform.basis.z
    can.global_position = cam.global_position + fwd * 0.5
    can.linear_velocity = fwd * 8.0 + Vector3.UP * 2.5
    AudioManager.play_2d("reload_click", -12.0, 1.3)

func _shout() -> void:
    if _shout_cd > 0.0 or is_dead:
        return
    _shout_cd = 2.5
    # 主角喝止：语音包 player_threat（"站住！手放开！""放下枪！"）。
    # 合成兜底仍是原来的 voice_contact —— 电台哔声。
    # 优先级 3：喊话是玩家的主动动作，键按下就得有回应，不能被别人的 chatter 挤掉。
    AudioManager.play_voice_2d("player_threat", -6.0, "voice_contact",
        {"priority": 3, "source": get_instance_id()})
    SoundBus.ping(global_position, SoundBus.SHOUT, 1.0, self)


# ============================================================
#  交互：门的开法 + 给投降者上铐
#    点按 F    → 推开一条小缝（几乎无声）
#    双击 F    → 直接开到底
#    身体往前挤 → 推多少开多少（门的开度跟着位移走）
#    对着已开的门按 F → 关门
#    蹲(C)+F   → 低姿门缝观察：门只开一条缝，镜头压到地面从门下看出去
#    V / 冲刺撞 → 踹门（巨响，25m 内 AI 全部警觉；上锁的门多踹几脚会开）
#    对着举手的人按住 F → 上铐逮捕（评分比一枪打死他高得多）
#    门摆向哪一侧由「来人在哪一侧」现场决定，所以两侧都能开：站对面再推一次就是拉开
# ============================================================

func _on_interact_pressed() -> void:
    if weapon_mgr!=null:weapon_mgr.notify_interact()
    # 倒地呼救的队友优先级最高：他就在这脚边，晚一秒就多一分救不回来的风险
    var fallen := _buddy_downed_aimed()
    if fallen != null:
        _revive_target = fallen
        _revive_timer = 0.0
        return
    var door := _door_aimed()
    if door == null:
        # 停电模式的总配电箱：门优先于闸，门射不到才轮到它（黑地下室里面板就在脚边）
        var breaker: Variant = _breaker_in_reach()
        if breaker != null:
            breaker.toggle()
            return
        # 可交互家具（抽屉/柜门/暗格 stash）：与门同一条交互射线，门语义优先于家具
        var furniture: Variant = _interactive_aimed()
        if furniture != null:
            furniture.interact(self)
            return
        var suspect := _suspect_aimed()
        if suspect != null:
            _cuff_target = suspect
            _cuff_timer = 0.0
            return
        var hostage := _hostage_aimed()
        if hostage != null:
            _rescue_target = hostage
            _rescue_timer = 0.0
            return
        var ev := _evidence_aimed()
        if ev != null:
            ev.take()
        return
    if _low_peek:
        _exit_low_peek()
        return
    if Input.is_action_pressed("crouch"):
        # 蹲着按交互 = 低姿门缝观察：只要门没大开就能趴下去看门下/门缝
        if not door.is_open:
            _enter_low_peek(door)
        return
    if not door.is_closed():
        # 开着/开缝：按 F = 抓住门。按住期间前后走推拉；松手时没推动过才算"点按关门"。
        # （旧实现这里立刻 close_door，按住 F 想推拉永远先触发关门——制作人实测报的正是这个。）
        _pushed_m = 0.0
        _push_door = door
        _door_pushed = false
        return
    if door.locked:
        door.locked_refuse()
        return
    # 第一级操作只有开缝：默认向内推，Ctrl 按着才是拉向自己
    _pushed_m = 0.0
    _push_door = door
    door.crack_open(cam.global_position, Input.is_physical_key_pressed(KEY_CTRL))


func _on_interact_released() -> void:
    # 手一松，铐到一半也算没铐上
    _cuff_target = null
    _rescue_target = null
    _revive_target = null
    _release_door_grab()

## 抓门松手结算：期间推动过 = 门固定在当前角度；一次没动 = 视作点按 → 关门。
## 开度阈值 0.02（≈4.6°）：走路时手抖带来的微小摆动不算"推过"。
func _release_door_grab() -> void:
    if _push_door == null or not is_instance_valid(_push_door):
        return
    if _push_door.is_closed():
        _push_door = null
        return
    if not _door_pushed:
        _push_door.close_door()          # 没驱动过 = 这就是一次点按
    _push_door = null


## 身体推门：把「这一帧想往门里挤多少米」换算成开度。用的是 move_and_slide **之前**的意图位移，
## 不是碰撞后的速度 —— 门板此刻还顶着人，碰撞后的速度朝着门的方向已经被削成 0 了，
## 拿它算就永远推不开（这正是"推多少开多少"最容易写错的地方）。
## 不要求 _door_aimed() == _push_door：点 F 开一条 28° 缝之后门板已经偏出视线，
## 玩家再走近时准心 ray 打不到门板 —— 但身体朝铰链挤还是该把门推开。距离 + 移动
## 朝向才是「我在推门」的真正依据。
func _tick_door_push(wanted: Vector3) -> void:
    # 2026-10-31 新口径：推/拉必须**按住 F**（贴住门前后走），松了手门就固定在当前角度
    if not Input.is_action_pressed("interact"):
        return
    if _push_door == null or not is_instance_valid(_push_door) or _push_door.locked:
        return
    # 全开不清 _push_door：180° 自由推拉下，全开的门正是要能往回拉的
    # （drive 对 FULL 再往开驱动会返回 false，往回驱动照常收拢）。
    var to_hinge := _push_door.global_position - global_position
    to_hinge.y = 0.0
    var dist := to_hinge.length()
    # PUSH_REACH 是「能推」的边界；越过 1.4× 才算离开。hysteresis 防抖：玩家走到
    # 边界附近来回晃不会反复 enable/disable 推门状态。
    if dist > PUSH_REACH * 1.4:
        _push_door = null
        return
    if dist > PUSH_REACH or dist < 0.05:
        return
    var metres := wanted.dot(to_hinge / dist)
    if absf(metres) <= 0.004:
        return
    # 往前挤＝推，往后退＝拉：同一条换算，方向由位移符号决定（拉也是"退多少开多少"）
    # 2026-10-31 自由推拉：向前 = 门板远离玩家；向后 = 门板朝玩家来（可过闭合面翻侧）。
    if _push_door.drive(PUSH_RAD_PER_M * absf(metres), cam.global_position, metres > 0.0):
        _pushed_m += absf(metres)
        _door_pushed = true              # 抓着期间真的驱动过 → 松手门固定在当前角度


## 上铐得按住不放：准心移开、他反水或倒下、自己阵亡，这副铐就白忙
func _tick_cuff(delta: float) -> void:
    if is_dead or _suspect_aimed() != _cuff_target:
        _cuff_target = null
        return
    _cuff_timer += delta
    if _cuff_timer >= CUFF_HOLD:
        _cuff_target.arrest()
        _cuff_target = null


## 割束带同理：中途松手就从头再来
func _tick_rescue(delta: float) -> void:
    if is_dead or _hostage_aimed() != _rescue_target:
        _rescue_target = null
        return
    _rescue_timer += delta
    if _rescue_timer >= Hostage.CUT_HOLD:
        _rescue_target.rescue()
        _rescue_target = null


## 按住救援：走开、他断气、自己阵亡，这口气就白抢了
func _tick_revive(delta: float) -> void:
    var fallen := _revive_target
    if fallen == null or is_dead or _buddy_downed_aimed() != fallen:
        _revive_target = null
        return
    _revive_timer += delta
    if _revive_timer >= Buddy.REVIVE_HOLD:
        fallen.revive()
        _revive_target = null


## 身前蹲伏着等救援的队友。不能像上铐那样打射线：倒地的人碰撞层已经关了
## （躺平的身体不该再挡子弹），射线根本够不到他 —— 改用「距离＋视线锥」
func _buddy_downed_aimed() -> Buddy:
    var fallen: Array[Node] = []
    for n in get_tree().get_nodes_in_group("buddies"):
        var b := n as Buddy
        if b != null and b.is_downed:
            fallen.append(b)
    return _best_in_range(fallen, 2.2, 0.60, _body_of) as Buddy


static func _body_of(node: Object) -> Vector3:
    return (node as Buddy).global_position + Vector3.UP * 0.3


func _door_aimed() -> Door:
    return _door_from_hit(_interact_ray())


func _door_from_hit(hit: Dictionary) -> Door:
    if hit.is_empty():
        return null
    var collider: Object = hit.collider
    if collider != null and collider.has_meta("door"):
        return collider.get_meta("door") as Door
    return null


## HUD 近门提示（door-interaction 3.4）用：准心里的那扇门，无则 null。
## 与交互键同一条射线；低姿门缝观察中返回 null —— 那时 F 被「退出观察」占用，
## 再挂开/关提示就是教人按一个没有的键（player.gd 的老注释吃过这个亏）。
func aimed_door() -> Door:
    if _low_peek:
        return null
    return _door_aimed()


## 准心里「已经开了一条缝、而且没上锁」的门 —— 投掷物要从缝里走时问这个。
## 不能只用交互射线：那条射线打的是**门板**，而玩家对着门缝看时看到的是缝另一头的房间，
## 于是"最该丢进去的那一刻"反而测不到门。改成取身前 2.2m 内、朝向大致一致的那道缝。
func cracked_door_aimed() -> Door:
    var slots: Array[Node] = []
    for n in get_tree().get_nodes_in_group("doors"):
        var door := n as Door
        if door != null and not door.locked and door.is_cracked():
            slots.append(door)
    return _best_in_range(slots, 2.2, 0.55, _latch_of) as Door


# ============================================================
#  指挥队友（制作人的第 8 条）：指着他按 Z / U
#    Z ＝ 破开他面前那扇门（锁着就踹）
#    U ＝ 先开一条缝，再把闪光弹从缝里丢进去，然后才进人
#  命令完成后他自己回到身后。
# ============================================================

## 指挥对象与门都取「视线锥里最近的一个」，不要求准心真的点到人 ——
## 交火中还要精确指着队友的胸口，命令就变成惩罚操作了。
func _buddy_aimed() -> Buddy:
    var living: Array[Node] = []
    for n in get_tree().get_nodes_in_group("buddies"):
        var b := n as Buddy
        if b != null and not b.is_dead and not b.is_downed:
            living.append(b)
    return _best_in_range(living, 6.5, 0.82, _chest_of) as Buddy


## 他要破的门：准心里的门优先，没有就取视线方向 9m 内还关着的那扇
func _door_ordered() -> Door:
    var direct := _door_aimed()
    if direct != null:
        return direct
    var closed: Array[Node] = []
    for n in get_tree().get_nodes_in_group("doors"):
        var door := n as Door
        if door != null and not door.is_open:
            closed.append(door)
    return _best_in_range(closed, 9.0, 0.55, _latch_of) as Door


func _command_buddy(what: int) -> void:
    var buddy := _buddy_aimed()
    var door := _door_ordered()
    if buddy == null or door == null:
        return
    if what == 1:
        buddy.command_breach(door)
    elif what == 2:
        buddy.command_crack_flash(door)
    else:
        buddy.command_frag(door)
    # 主角协同：语音包 player_order（"掩护我！我进去了！""跟上！三秒到位！"）
    AudioManager.play_voice_2d("player_order", -6.0, "voice_contact",
        {"priority": 2, "source": get_instance_id()})


## 「视线锥里最近的一个」：投掷找缝、指挥找人、指派门都是这条规则
func _best_in_range(nodes: Array, max_d: float, min_align: float, at: Callable) -> Object:
    var eye := cam.global_position
    var fwd := -cam.global_transform.basis.z
    var best: Object = null
    var best_align := min_align
    for n in nodes:
        var p: Vector3 = at.call(n)
        var to := p - eye
        var d := to.length()
        if d > max_d or d < 0.2:
            continue
        var align := to.normalized().dot(fwd)
        if align > best_align:
            best_align = align
            best = n as Object
    return best


static func _latch_of(node: Object) -> Vector3:
    return (node as Door).latch_world()


static func _chest_of(node: Object) -> Vector3:
    return (node as Buddy).global_position + Vector3.UP * 1.2


## 准心里的可上铐对象：只有举手投降的人能被铐，中间隔了墙、门板或家具就不算
func _suspect_aimed() -> Enemy:
    var from := cam.global_position
    var to := from + -cam.global_transform.basis.z * 2.4
    var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8 | 64)
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return null
    var collider: Object = hit.collider
    if collider is Enemy and (collider as Enemy).state == Enemy.State.SURRENDER:
        return collider as Enemy
    return null


## 准心里被绑着的人：他站着不动也不会挡枪口，但一梭子下去任务就砸了
func _hostage_aimed() -> Hostage:
    var from := cam.global_position
    var to := from + -cam.global_transform.basis.z * 2.4
    var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8)
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return null
    var collider: Object = hit.collider
    if collider is Hostage and (collider as Hostage).state == Hostage.State.TIED:
        return collider as Hostage
    return null


## 准心里的物证：桌面、床头柜上的证物。物证层不在任何人的移动 mask 里，靠射线才够得到
func _evidence_aimed() -> Evidence:
    var from := cam.global_position
    var to := from + -cam.global_transform.basis.z * 2.4
    var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8 | 16)
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return null
    var collider: Object = hit.collider
    if collider is Evidence:
        return collider as Evidence
    return null


## 低姿门缝观察：只有当前位置能容下压扁的胶囊才允许趴下去，否则会卡进门板
func _enter_low_peek(door: Door) -> void:
    if not _shape_free_h(global_position, LOW_PEEK_CAPSULE):
        return
    _low_peek = true
    door.peek_open()
    AudioManager.play_2d("ui_click", -18.0, 0.8)


func _exit_low_peek() -> void:
    _low_peek = false


## 停电模式的总配电箱（组 villa_breaker，仅别墅停电局存在）：2.1m 内按距离取最近一台。
## 返回 Variant——box 脚本不注册 class_name（headless 全局类表契约），动态调 toggle()/powered。
func _breaker_in_reach() -> Variant:
    var best: Variant = null
    var best_d := BREAKER_REACH
    for n in get_tree().get_nodes_in_group("villa_breaker"):
        var b := n as Node3D
        if b == null:
            continue
        var d := global_position.distance_to(b.global_position)
        if d < best_d:
            best_d = d
            best = b
    return best


func _interact_ray() -> Dictionary:
    var from := cam.global_position
    var to := from + -cam.global_transform.basis.z * 2.4
    var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8 | 64 | 16)
    return get_world_3d().direct_space_state.intersect_ray(query)


## 可交互家具（抽屉/柜门）：与门同一条交互射线命中层 1——识别标记见 interactive_prop.gd
func _interactive_aimed() -> Variant:
    return _prop_from_hit(_interact_ray())


func _prop_from_hit(hit: Dictionary) -> Variant:
    if hit.is_empty():
        return null
    var c: Object = hit.collider
    if c != null and c.has_meta("interactive_prop"):
        return c
    return null


## 抽屉/暗格 stash：当前武器补一整匣备用（与掉落枪补弹同一条 mags 账；声音由交互件那边放）
func grant_stash_ammo(mags_n: int = 1) -> void:
    if weapon_mgr == null or is_dead:
        return
    var w := weapon_mgr.current()
    if w == null or w.data == null or w.data.model_kind == "knife":
        return
    for i in maxi(1, mags_n):
        w.mags.append(int(w.data.mag_size))


## 交互提示文本（HUD 直接用）
func _update_interact_text() -> void:
    long_gun_clearance = 0.0
    if _low_peek:
        _set_prompt("", "", "低姿门缝观察", ["松开 C 或按 F 起身"])
        return
    if _revive_target != null:
        # 动词跟 HUD 那句「按住 F 救起」对上：同一件事全场只叫一个名
        _set_prompt("", "", "救起中 %.0f%%" % (clampf(_revive_timer / Buddy.REVIVE_HOLD, 0.0, 1.0) * 100.0),
            ["按住别松手", "他还差 %ds 就断气" % int(ceil(_revive_target.bleed_left))],
            clampf(_revive_timer / Buddy.REVIVE_HOLD, 0.0, 1.0))
        return
    if _cuff_target != null:
        _set_prompt("", "", "上铐中 %.0f%%" % (clampf(_cuff_timer / CUFF_HOLD, 0.0, 1.0) * 100.0),
            ["按住别松手"], clampf(_cuff_timer / CUFF_HOLD, 0.0, 1.0))
        return
    if _rescue_target != null:
        _set_prompt("", "", "扶起中 %.0f%%" % (clampf(_rescue_timer / Hostage.CUT_HOLD, 0.0, 1.0) * 100.0),
            ["按住别松手"], clampf(_rescue_timer / Hostage.CUT_HOLD, 0.0, 1.0))
        return
    var fallen := _buddy_downed_aimed()
    if fallen != null:
        _set_prompt("按住", "F", "救起 %s" % fallen.call_sign,
            ["他还在流血，剩 %ds" % int(ceil(fallen.bleed_left))])
        return
    # One query from the current (including lean) eye position for both prompts and the viewmodel.
    var hit := _interact_ray()
    if not hit.is_empty() and hit.collider is CollisionObject3D and (hit.collider.collision_layer & 5) != 0:
        long_gun_clearance = 1.0 - smoothstep(.31,.84,cam.global_position.distance_to(hit.position))
    var door := _door_from_hit(hit)
    if door != null:
        if door.locked:
            _set_prompt("", "", "锁着的门", ["V 多踹几脚会开", "霰弹打门锁一发即开"])
        elif door.is_closed():
            _set_prompt("点按", "F", "开一条缝",
                ["Ctrl+F 拉向自己", "贴门按住 F 前后走推拉", "点按 F 关门", "V 踹门", "C+F 低姿观察"])
        elif door.is_cracked():
            _set_prompt("按", "G", "从缝里丢闪光弹", ["贴门按住 F 前后走推拉", "点按 F 关上"])
        else:
            _set_prompt("点按", "F", "关门")
        return
    var breaker: Variant = _breaker_in_reach()
    if breaker != null:
        _set_prompt("点按", "F", "拉闸断电" if breaker.powered else "合闸送电", ["总配电箱"])
        return
    var furniture: Variant = _prop_from_hit(hit)
    if furniture != null:
        # 家具自己的提示里已经写了键（"按 F 收好"）；没写的（"开门"/"门锁着"）交互键一样是 F。
        var verb: String = furniture.prompt()
        if verb.begins_with("按 F "):
            verb = verb.substr(5)
        _set_prompt("按", "F", verb)
        return
    if _buddy_aimed() != null:
        # 指着队友就能派活（制作人的第 8 条）。没有门可指派时这两条键什么都不做，
        # 所以提示只在真有门的时候出现，不教玩家去按一个当下无意义的键。
        if _door_ordered() != null:
            _set_prompt("", "", "指着队友", ["Z 破门", "U 开缝 + 闪光", "N 开缝 + 手雷"])
        else:
            _set_prompt("", "", "")
        return
    if _suspect_aimed() != null:
        _set_prompt("按住", "F", "上铐", ["打死他就是处决，S/A 别想拿"])
        return
    if _hostage_aimed() != null:
        _set_prompt("按住", "F", "扶起人质（保留背铐）", ["人质死亡 = 任务失败"])
        return
    var ev := _evidence_aimed()
    if ev != null:
        _set_prompt("按", "F", "收取证据：%s" % ev.label, ["桌上还有线索没带走"])
        return
    _set_prompt("", "", "")


## 一处写死「键怎么读」：整句 = 前缀 + 键 + 动词，其余按法用「 · 」接在后面。
func _set_prompt(prefix: String, key: String, verb: String, hints: Array = [],
        progress := -1.0) -> void:
    interact_prefix = prefix
    interact_key = key
    interact_verb = verb
    interact_hints = hints
    interact_progress = progress
    if verb == "" and hints.is_empty():
        current_interact_text = ""
        return
    var head := verb
    if key != "":
        head = (prefix + " " if prefix != "" else "") + key + " " + verb
    elif prefix != "":
        head = prefix + " " + verb
    var parts: Array = [head]
    for h in hints:
        parts.append(String(h))
    current_interact_text = " · ".join(parts)


# ============================================================
#  移动
# ============================================================

## 纯函数：这一帧该走多快（走 / 跑 / 蹲 / 举枪 / 低姿观察五个开关的优先级都在这一处）。
## 抽出来的理由与 `Enemy.sight_range`、`Enemy.flush_gate` 同一条：运行时与回归共用一份真值，
## 回归才能直接问"举着 0.90 的短管霰走多快、0.66 的发射器走多快"，
## 而不是去读 `WeaponData.ads_speed_factor` 那个字段填没填——填了没人读过才是这个项目的老毛病。
## 顺序是设计的一部分：低姿观察（`peek > 0.4`）最后压成 0，
## 所以"趴着从门缝看"永远站着不动，哪怕这把手再轻。
static func locomotion_speed(want_crouch: bool, sprinting: bool, ads: bool,
        peek: float, ads_factor: float) -> float:
    var speed := CROUCH_SPEED
    if sprinting:
        speed = SPRINT_SPEED
    elif not want_crouch:
        speed = WALK_SPEED
    if ads:
        speed *= ads_factor
    if peek > 0.4:
        speed = 0.0                     # 低姿观察时站不住脚：原地盯
    return speed


func _physics_process(delta: float) -> void:
    if flashlight_on:
        flash_on_frames += 1
    if _melee_cd > 0.0:
        _melee_cd -= delta
    if _shout_cd > 0.0:
        _shout_cd -= delta
    if _report_cd > 0.0:
        _report_cd -= delta
    if _cuff_target != null:
        _tick_cuff(delta)
    if _rescue_target != null:
        _tick_rescue(delta)
    if _revive_target != null:
        _tick_revive(delta)
    if _shake > 0.0:
        _shake = maxf(0.0, _shake - delta * 2.4)
    if is_dead:
        velocity.x = move_toward(velocity.x, 0.0, delta * 8.0)
        velocity.z = move_toward(velocity.z, 0.0, delta * 8.0)
        move_and_slide()
        return

    # 蹲 / 低姿门缝观察（镜头压到地面）；滑铲期间强制按蹲姿算（真缩胶囊）
    var want_crouch := _wants_crouch() or is_sliding()
    if _low_peek and not Input.is_action_pressed("crouch"):
        _low_peek = false
    _peek_amt = lerpf(_peek_amt, 1.0 if _low_peek else 0.0, delta * 10.0)
    _crouch_amt = lerpf(_crouch_amt, 1.0 if want_crouch else 0.0, delta * 9.0)
    var target_capsule := lerpf(lerpf(1.8, 1.25, _crouch_amt), LOW_PEEK_CAPSULE, _peek_amt)
    _capsule_shape.height = target_capsule
    _capsule.position.y = target_capsule * 0.5
    _eye_y = lerpf(lerpf(EYE_STAND, EYE_CROUCH, _crouch_amt), LOW_PEEK_EYE, _peek_amt)

    # 速度
    _sprinting = sprint_requested() and not want_crouch \
        and Input.get_vector("move_left", "move_right", "move_forward", "move_back").y < -0.1 \
        and is_on_floor()
    # 速度整段抽成 `locomotion_speed` 纯函数（运行时与回归共用一份）。
    # V5.4 起 ADS 那条不再写死 0.72，而是读手里这把枪的 `ads_speed_factor`——
    # 默认三把（AR / M870 / P-17）都填 0.72，所以接线的一瞬间手感一个字没变；
    # 有了执行者之后，"短管霰 0.90 能边走边举、发射器 0.66 端着最沉"才是可断言的事。
    var ads_on := weapon_mgr != null and weapon_mgr.ads_active
    var ads_factor := 0.72
    if weapon_mgr != null:
        ads_factor = weapon_mgr.current_ads_speed()
    var speed := movement_speed(want_crouch, _sprinting, ads_on, _peek_amt, ads_factor)
    speed *= tdm_speed_scale   # TDM 轻装特长；默认 1.0，主线行为不变

    # 滑铲触发：上一帧在冲刺、这一帧按下蹲。want_crouch 已含 is_sliding，
    # 本帧 _sprinting 必为假，所以用上一帧的 _prev_sprinting 判定"冲刺中按蹲"。
    if slide_enabled() and _slide_t <= 0.0 and is_on_floor() and _prev_sprinting \
            and Input.is_action_just_pressed("crouch"):
        _slide_speed0 = slide_burst(movement_speed(false, true, ads_on, _peek_amt, ads_factor) * tdm_speed_scale)
        var flat := Vector3(velocity.x, 0.0, velocity.z)
        _slide_dir = flat.normalized() if flat.length() > 0.5 else -global_basis.z
        _slide_dir.y = 0.0
        _slide_t = slide_duration()
        var surf := LevelBuilder.surface_at(get_world_3d().direct_space_state, global_position)
        AudioManager.play_2d("step_" + surf, -13.0, 0.72)
    _prev_sprinting = _sprinting

    var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
    var dir := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

    if _slide_t > 0.0:
        # 滑铲接管水平速度：锁方向 + 线性衰减到蹲速（speed 已是蹲速档）；摇杆小幅修向。
        _slide_t -= delta
        _slide_dir = _slide_dir.rotated(Vector3.UP, -input_dir.x * slide_steering() * delta).normalized()
        var k := clampf(_slide_t / maxf(slide_duration(), 0.001), 0.0, 1.0)
        var slide_speed := maxf(speed, _slide_speed0 * k)
        velocity.x = _slide_dir.x * slide_speed
        velocity.z = _slide_dir.z * slide_speed
        if Input.is_action_just_pressed("jump"):
            _slide_t = 0.0          # 跳跃取消滑铲：保留水平动量，交给正常跳跃
            velocity.y = JUMP_SPEED
        elif not is_on_floor():
            _slide_t = 0.0          # 滑出崖边：滑铲结束，动量交给抛物线
    else:
        var accel := movement_acceleration()
        velocity.x = lerpf(velocity.x, dir.x * speed, delta * accel)
        velocity.z = lerpf(velocity.z, dir.z * speed, delta * accel)

    if is_on_floor():
        if Input.is_action_just_pressed("jump") and not want_crouch:
            velocity.y = JUMP_SPEED
    else:
        velocity.y -= GRAVITY * delta

    var was_on_floor := is_on_floor()
    var before := global_position
    var wanted := velocity * delta
    wanted.y = 0.0
    move_and_slide()
    _try_mantle(was_on_floor, before, wanted, Input.is_action_pressed("jump"))
    _tick_door_push(wanted)
    if is_on_wall() and _sprinting:
        _try_ram_door()
    _loot_cd -= delta
    if _loot_cd <= 0.0:
        _loot_cd = 0.2
        _tick_ammo_loot()

    # 侧倾
    var lean_input := _lean_input()
    _lean = lerpf(_lean, lean_input, delta * 10.0)

    # 头部晃动 + 脚步（滑铲是滑行：没有步点，落地才恢复）
    var h_speed := Vector2(velocity.x, velocity.z).length()
    if was_on_floor and h_speed > 0.6 and not is_sliding():
        _bob_time += delta * (6.0 + h_speed * 1.6)
        _bob_offset = sin(_bob_time) * 0.022 * clampf(h_speed / WALK_SPEED, 0.0, 1.2) * head_bob_scale()
        _step_accum += h_speed * delta
        var step_interval := 1.85
        if want_crouch:
            step_interval = 3.2
        if _step_accum >= step_interval:
            _step_accum = 0.0
            # 脚步是最主要的"你有多吵"来源：冲刺 16m、走路 8.5m、蹲走 3.2m
            var kind: StringName = SoundBus.FOOTWALK
            var gain := 1.0
            var vol := -17.0
            var pitch := 1.0
            if _sprinting:
                kind = SoundBus.FOOTSPRINT
                vol = -9.0
                pitch = 1.1
            elif want_crouch:
                kind = SoundBus.FOOTCROUCH
                gain = 0.85
                vol = -25.0
                pitch = 0.88
            # 踩在什么地面上：音色换一套，传播半径也按材质缩放（草地吸音、铁皮最响）
            var surf := LevelBuilder.surface_at(get_world_3d().direct_space_state, global_position)
            gain *= SoundBus.step_gain(surf) * tdm_step_gain_scale
            SoundBus.ping(global_position, kind, gain, self)
            AudioManager.play_2d("step_" + surf, vol, pitch)
    else:
        _bob_offset = lerpf(_bob_offset, 0.0, delta * 8.0)

    # 后坐力衰减
    var decay := 1.0 - exp(-9.0 * delta)
    _recoil_pitch = lerpf(_recoil_pitch, 0.0, decay)
    _recoil_yaw = lerpf(_recoil_yaw, 0.0, decay)

    # 应用相机
    # Only attenuate the cosmetic walk offset: retain authored posture, step timing and style.
    rig.position.y = _eye_y + _bob_offset * (0.5 * GameState.walk_camera_bob)
    rig.position.x = _lean * LEAN_OFFSET
    rotation.y = _yaw + _recoil_yaw
    cam.rotation.x = clampf(_pitch + _recoil_pitch, -1.45, 1.45)
    cam.rotation.z = -_lean * LEAN_ANGLE
    if _shake > 0.001:
        var t := float(Time.get_ticks_msec()) * 0.001
        rig.position.x += sin(t * 74.0) * _shake * 0.06
        rig.position.y += sin(t * 61.0) * _shake * 0.05
        cam.rotation.z += sin(t * 83.0) * _shake * 0.03
        cam.rotation.x = clampf(cam.rotation.x + sin(t * 57.0) * _shake * 0.02, -1.5, 1.5)

    _update_interact_text()


## 走过掉落的枪械顺手摸一个弹匣：每件道具只补一次（ammo_looted 钉死），
## 给当前武器追加一匣「凑数的散弹匣」——与 _build_mags 的除不尽尾匣同一语义，
## 弹药总量账目守恒：多出来的子弹来自敌人的枪，不是凭空刷的。
## 正被反水敌人认领（pickup_owner）的道具不抢；扫描 0.2s 一次，道具也就几件，代价可忽略。
func _tick_ammo_loot() -> void:
    if weapon_mgr == null or is_dead:
        return
    var w := weapon_mgr.current()
    if w == null or w.data == null or w.data.model_kind == "knife":
        return
    for n in get_tree().get_nodes_in_group("dropped_weapons"):
        var prop := n as RigidBody3D
        if prop == null or prop.has_meta("ammo_looted") or prop.has_meta("pickup_owner"):
            continue
        var flat: Vector3 = prop.global_position - global_position
        if absf(flat.y) > 1.2 or Vector3(flat.x, 0.0, flat.z).length() > 1.15:
            continue
        prop.set_meta("ammo_looted", true)
        w.mags.append(int(ceil(w.data.mag_size * 0.5)))
        AudioManager.play_2d("reload_click", -8.0, 1.25)
        return


## 冲刺撞门：整个人砸在关着的门板上 = 踹开（巨响，AI 全警觉）
func _try_ram_door() -> void:
    var fwd := -global_transform.basis.z
    var from := global_position + Vector3.UP * 1.0
    var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 0.9, 4)
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    if hit.is_empty():
        return
    var c: Object = hit.collider
    if c != null and c.has_meta("door"):
        var d: Door = c.get_meta("door")
        if d.is_closed():
            d.kick(global_position)


# ============================================================
#  生命
# ============================================================

## 统一受击协议（P4-3 F1）：四类角色同一签名 take_damage(amount, is_head,
## from_pos, attacker, part, impact)。玩家没有分部位判定体积（身体即相机），
## is_head/part/impact 在本类接受但不使用——环境伤害（爆炸等）从此只对接一种
## 调用形态，不必再为玩家单开一路。damage() 是本协议的两参简写，老调用点保留。
func take_damage(amount: float, _is_head: bool, from_pos: Vector3,
        _attacker: Node3D = null, _part: String = "", _impact: Dictionary = {}) -> void:
    Telemetry.evt("hit", {"victim": Telemetry.actor_id(self), "victim_role": "player", "attacker": Telemetry.actor_id(_attacker), "attacker_role": Telemetry.role_of(_attacker), "amount": snappedf(amount, 0.1), "part": _part, "head": _is_head, "hp_after": snappedf(hp - amount, 0.1), "pos": Telemetry.v3(global_position), "from_pos": Telemetry.v3(from_pos), "dist": snappedf(global_position.distance_to(from_pos), 0.01), "shot_id": int(_impact.get("shot_id", -1))})
    damage(amount, from_pos)


func damage(amount: float, from_pos: Vector3) -> void:
    if is_dead:
        return
    hp -= amount
    _shake = clampf(_shake + 0.3 + amount / 80.0, 0.0, 1.0)
    EventBus.player_damaged.emit(hp, from_pos)
    AudioManager.play_2d("player_hurt", -6.0)
    # 主角报点：挨了打就把敌人在哪喊出来（语音包 player_report）。
    # 带冷却：一梭子 5 发不能喊 5 遍报点。
    if _report_cd <= 0.0:
        _report_cd = REPORT_CD
        AudioManager.play_voice_2d("player_report", -6.0, "voice_contact",
            {"priority": 2, "source": get_instance_id()})
    if hp <= 0.0:
        Telemetry.evt("kill", {"victim": Telemetry.actor_id(self), "victim_role": "player", "attacker": "", "attacker_role": "", "part": "", "head": false, "pos": Telemetry.v3(global_position), "from_pos": Telemetry.v3(from_pos), "dist": snappedf(global_position.distance_to(from_pos), 0.01), "shot_id": -1})
        _die()


## 外部震动入口（近处爆炸 / 踹门）
func shake(amount: float) -> void:
    _shake = clampf(_shake + amount, 0.0, 1.0)


# --- 开火相机抖动（P4 开火表现；fps_feel 三档同尺：0 关 / 1 减弱 / 2 标准）---
## 每种枪一发的抖动幅度，与受击/近爆共用 _shake 管线（0~1 叠加、2.4/s 衰减）。
## 抑制器 ×0.6——连枪口焰都不出的枪不该把画面抖得最凶。
const FIRE_SHAKE := {
    "rifle": 0.10, "smg": 0.07, "shotgun": 0.17, "pistol": 0.08, "m490": 0.15, "ir40": 0.12,
}
const FIRE_SHAKE_DEFAULT := 0.09

static func fire_shake_for(kind: String, suppressed: bool, feel: int) -> float:
    var amt: float = FIRE_SHAKE.get(kind, FIRE_SHAKE_DEFAULT)
    if suppressed:
        amt *= 0.6
    return amt * (float(feel) * 0.5)

func _on_stats_shot_fired() -> void:
    if is_dead or weapon_mgr == null:
        return
    var w = weapon_mgr.current()
    if w == null:
        return
    var amt := fire_shake_for(String(w.data.model_kind), bool(w.data.suppressed),
        GameState.fps_feel) * fire_shake_scale()
    if amt > 0.001:
        shake(amt)


func _die() -> void:
    is_dead = true
    night_vision_on = false
    hp = 0.0
    EventBus.player_died.emit()
    flashlight.visible = false
    # 倒地
    var tw := create_tween()
    tw.set_parallel(true)
    tw.tween_property(rig, "position:y", 0.35, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
    tw.tween_property(cam, "rotation:z", 1.25, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# ============================================================
#  武器接口
# ============================================================

func add_recoil(vert_deg: float, horiz_deg: float) -> void:
    _recoil_pitch += deg_to_rad(vert_deg)
    _recoil_yaw += deg_to_rad(horiz_deg)


func eye_position() -> Vector3:
    return cam.global_position


func is_crouched() -> bool:
    return _crouch_amt > 0.5


## 面前有矮障碍时自动抬一步；按住跳跃则升级为翻越（mantle），
## 让 1.1m 的木箱、0.75m 的沙发、窗台都能"跳+向前"踩上去，而不是撞脸停下。
func _try_mantle(was_on_floor: bool, before: Vector3, wanted: Vector3, jumping: bool) -> void:
    if wanted.length() < 0.004:
        return
    if not was_on_floor and not jumping:
        return
    # Opt-in map-boundary fences are not climbable surfaces; existing props unchanged.
    for i in get_slide_collision_count():
        var obstacle := get_slide_collision(i).get_collider()
        if obstacle != null and bool(obstacle.get_meta("blocks_mantle", false)):
            return
    var gained := global_position - before
    gained.y = 0.0
    if gained.length() > wanted.length() * 0.6:
        return                         # 没被挡住，正常走
    # 刚碰到的是可走坡面（楼梯）时不要翻越，否则上楼会一路一蹦
    for i in get_slide_collision_count():
        if get_slide_collision(i).get_normal().dot(Vector3.UP) > cos(floor_max_angle):
            return
    var limit := MANTLE_UP if jumping else STEP_UP
    var fwd := wanted.normalized() * 0.4
    var h := 0.25
    while h <= limit + 0.001:
        var raised := before + Vector3(0, h, 0)
        if _shape_free(raised) and _shape_free(raised + fwd):
            global_position = raised
            velocity.y = maxf(velocity.y, 1.4)
            move_and_slide()
            return
        h += 0.125


## 玩家胶囊在该位置是否不与墙体/门重叠
func _shape_free(at: Vector3) -> bool:
    return _shape_free_h(at, _capsule_shape.height)


## 指定胶囊高度时的净空检查（低姿观察要压到 0.78m，得先确认身下没门板）
func _shape_free_h(at: Vector3, height: float) -> bool:
    var q := PhysicsShapeQueryParameters3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = _capsule_shape.radius
    cap.height = height
    q.shape = cap
    q.collision_mask = 1 | 4
    q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, height * 0.5, 0))
    return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## 蹲伏意图：长按模式读按键状态，切换模式按一次锁存
func _wants_crouch() -> bool:
    if not GameState.crouch_toggle:
        return Input.is_action_pressed("crouch")
    if Input.is_action_just_pressed("crouch"):
        _crouch_latched = not _crouch_latched
    return _crouch_latched


## 侧倾意图：切换模式下同侧再按一次归位，换向直接翻到另一侧
func _lean_input() -> float:
    if not GameState.lean_toggle:
        if Input.is_action_pressed("lean_left"):
            return -1.0
        if Input.is_action_pressed("lean_right"):
            return 1.0
        return 0.0
    if Input.is_action_just_pressed("lean_left"):
        _lean_latched = 0.0 if _lean_latched < 0.0 else -1.0
    if Input.is_action_just_pressed("lean_right"):
        _lean_latched = 0.0 if _lean_latched > 0.0 else 1.0
    return _lean_latched


## 当前侧倾量（-1 左 .. +1 右）。视图模型靠它算「枪比头慢半拍」的那段滞后。
func lean_amount() -> float:
    return _lean


func eye_forward() -> Vector3:
    return -cam.global_transform.basis.z


func flashlight_exposure_at(point: Vector3) -> float:
    # The same actual SpotLight origin/cone/range as rendered light, with real solid cover.
    # Night vision is passive: enabling it is not an AI-visible illuminator.
    if is_dead or not flashlight_on or not is_instance_valid(flashlight) or not flashlight.is_visible_in_tree():
        return 0.0
    if not point.is_finite() or flashlight.light_energy <= 0.0:
        return 0.0
    var origin := flashlight.global_position
    var to := point - origin
    var distance := to.length()
    if distance < 0.01 or distance >= flashlight.spot_range:
        return 0.0
    var cosine := (-flashlight.global_basis.z).dot(to / distance)
    var outer := cos(deg_to_rad(flashlight.spot_angle))
    if cosine <= outer:
        return 0.0
    var query := EffectCover.sample(get_world_3d().direct_space_state, origin,
        PackedVector3Array([point]), [], EffectCover.SOLID_MASK, true)
    if not query.ok or float(query.exposure) <= 0.0:
        return 0.0
    var cone := smoothstep(outer, lerpf(outer, 1.0, 0.35), cosine)
    return cone * clampf(flashlight.light_energy / 2.4, 0.0, 1.0) * (1.0 - distance / flashlight.spot_range)
