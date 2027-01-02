class_name WeaponManager
extends Node
## 武器管理器：三件套切换、开火输入、ADS、后坐散布、投掷物（闪光/破片）。
## 挂在 Player 下；viewmodel 挂相机下。
##
## 第一人称管线（2026-10-21）：步枪槽由 `FpsDirector` 接管（状态机 + 姿态管线 + V4 手臂视图），
## 弹道/弹药/音效仍在 Weapon 里；其它槽暂走旧路径。`USE_FPS_PIPELINE = false` 即完整回退。

## 不写 class_name：跨文件一律 preload
const FpsDirector = preload("res://scripts/fps/fps_director.gd")
## 第一人称管线总开关（回退用）
const USE_FPS_PIPELINE := true
const M870Director = preload("res://scripts/fps/shotgun/m870_fps_director.gd")
## 成就「缝里塞惊喜」的账：玩家从门缝塞进闪光弹的次数（跨局累计，结算取快照差值）
static var gap_throws := 0
## 整槽重建（军备竞赛热换枪）后广播：持有 Weapon 引用的订阅方（出生保护等）重连。
signal loadout_rebuilt
var rifle_director
var m870_director

var flash_count := ThrowableData.stock("flash")
var frag_count := ThrowableData.stock("frag")


## 补给入口（任务/目标系统用）：库存自此不必整局重置才能恢复。
func add_throwables(kind: String, n: int) -> void:
    if kind == "flash":
        flash_count += n
    elif kind == "frag":
        frag_count += n


## 授予入口（与 add_throwables 同形态的增量 API；《零号频道》主线协调，
## 方案见 docs/CHANNEL-ZERO-CLOSEOUT.md#channel-zero-m2）：把 id 对应槽位的枪按「满匣上膛 +
## mags 列出的备用匣」发到玩家手里，返回 weapons 下标；id 不在枪表
## （WeaponData.slot_of < 0）返回 -1 且不改任何现状。
## 同 id 已在槽：原地重发不换节点——M870/FPS 导演在 setup 时捕获了 Weapon
## 对象引用，换节点会让导演指着旧枪；异 id：新 Weapon 顶替该槽、旧节点释放
## （顶替步枪槽不重装配 FpsDirector，导演重装配不在本 API 职责内）。
func grant_weapon(id: String, mags: Array) -> int:
    var slot := WeaponData.slot_of(id)
    if slot < 0 or slot >= weapons.size() or _player == null or vm == null:
        return -1
    var existing := weapons[slot]
    if existing != null and existing.data != null and String(existing.data.id) == id:
        _issue_ammo(existing, mags)
        return slot
    var d := WeaponData.make(id)
    WeaponData.apply_loadout(d, false, WeaponData.OPTIC_DOT, false)  # 默认附件：无消音/红点/战术手电关
    var w := Weapon.new()
    vm.holder.add_child(w)
    w.setup(_player, _cam, d, vm)
    _issue_ammo(w, mags)
    w.visible = slot == current_index
    weapons[slot] = w
    if existing != null:
        existing.queue_free()
    return slot


## 整槽重建（军备竞赛热换枪，P2）：释放旧枪、按 ids 重建三槽、第一人称导演整体重挂。
## grant_weapon 只敢同 id 补弹——异 id 顶替步枪槽会让导演指着旧枪；这里补的就是那一步：
## 导演的 _slots 缓存持 Weapon 引用，拆掉重建（_attach_director 走生产验证过的挂载路）。
## ids 长度须满 SLOT_COUNT 且每个 id 在枪表内，否则整批不动。
func rebuild_loadout(ids: Array) -> bool:
    if _player == null or vm == null or ids.size() < WeaponData.SLOT_COUNT:
        return false
    for slot in WeaponData.SLOT_COUNT:
        if WeaponData.slot_of(String(ids[slot])) < 0:
            return false
    # Retire pending actions before replacing their Weapon/view references.
    if throwing:
        _end_throw("cancelled", "loadout_rebuilt")
    _cancel_swap_tween()
    _swap_target = -1
    _swap_timer = 0.0
    switching = false
    ads_amount = 0.0
    vm.ads_t = 0.0
    # 1) 拆导演：它们缓存着即将释放的 Weapon 引用，先脱钩。
    if rifle_director != null:
        rifle_director.dispose()
        rifle_director.queue_free()
        rifle_director = null
    if m870_director != null:
        m870_director.dispose()
        m870_director.queue_free()
        m870_director = null
    director = null
    # 2) 逐槽换枪（同 grant_weapon 的构建口径：满匣 + 3 备匣）。
    for slot in WeaponData.SLOT_COUNT:
        var existing: Weapon = weapons[slot]
        if is_instance_valid(existing):
            existing.queue_free()
        var d := WeaponData.make(String(ids[slot]))
        WeaponData.apply_loadout(d, false, WeaponData.OPTIC_DOT, false)
        var w := Weapon.new()
        vm.holder.add_child(w)
        w.setup(_player, _cam, d, vm)
        # Player/per-slot action policy survives replacement; rebuilt listeners may override it.
        if is_instance_valid(existing):
            w.reload_time_scale = existing.reload_time_scale
        _issue_ammo(w, [d.mag_size, d.mag_size, d.mag_size])
        w.visible = slot == current_index
        weapons[slot] = w
    # 3) 重挂导演（setup 自寻槽；枪表里没 m870 就自动放弃泵动管线）。
    _attach_director()
    loadout_rebuilt.emit()
    return true


## 发放弹药口径：上膛一满匣 + mags 逐匣入备弹（每匣钳到 mag_size）。
func _issue_ammo(w: Weapon, mags: Array) -> void:
    w.ammo_in_mag = w.data.mag_size
    w.mags.clear()
    for m in mags:
        w.mags.append(clampi(int(m), 0, w.data.mag_size))


## 槽位启用位：按 WeaponData.model_kind 分四类（pistol/rifle/shotgun/knife），
## 默认全开——主线对局从不写这个位，行为与旧版逐字一致（「全开时切枪不变」
## 由 horror 侧场景断言钉住，见 tests/horror/stalker_smoke.gd）。
## 禁用语义：切到禁用槽被拒（_switch_to）、持禁用类武器开不了火（_try_shoot）、
## knife 禁用时 is_knife_equipped() 恒 false——player.gd 的近战分流只认
## is_knife_equipped 这一个入口，所以 player.gd 不需要改。
## 未登记的 model_kind（smg/sawed/launcher 等）恒视为启用，不在四类管辖内。
var _slot_enabled := {"pistol": true, "rifle": true, "shotgun": true, "knife": true}


func set_slot_enabled(slot_kind: String, on: bool) -> void:
    if _slot_enabled.has(slot_kind):
        _slot_enabled[slot_kind] = on


func slot_enabled(slot_kind: String) -> bool:
    return bool(_slot_enabled.get(slot_kind, true))


func _kind_enabled(w: Weapon) -> bool:
    if w == null or w.data == null:
        return true
    return slot_enabled(String(w.data.model_kind))

var weapons: Array[Weapon] = []
var current_index := 0
var ads_amount := 0.0            # 0 腰射 .. 1 瞄准（平滑过渡）
var switching := false
## TDM 技能特长乘数锚点：默认 1.0＝主线行为不变，仅 TDM 开局按 perks 设置。
var swap_time_scale := 1.0
var ads_speed_scale := 1.0
var vm: ViewModelRig             # 视图模型骨架：枪由它下面那台同步相机画
var director = null              # FpsDirector（USE_FPS_PIPELINE 且有步枪槽时才有）

var _player: Player
var _cam: Camera3D
var _swap_timer := 0.0
var _swap_target := -1
var _swap_tween: Tween
var _swap_duration_scale := 1.0
const ThrowView = preload("res://scripts/tactics/throw_view.gd")
var throw_phase := "idle"
var throw_failure := ""
var _throw_kind := ""
var _throw_clock := 0.0
var _throw_view: Node3D
var _throw_arc: ThrowArc
var _throw_released := false
## 投掷前旧枪是否可见：FPS 导演接管时旧枪是藏着的（可见的是 V4 视图），
## 投完不能无条件 `visible = true`，否则旧枪会叠到 V4 手臂上。
var _throw_prev_visible := true
signal throw_changed(kind: String, phase: String, reason: String)
signal projectile_released(projectile: Throwable)
var throwing: bool:
    get: return throw_phase in ["prepare", "release", "recover"]


func setup(p: Player, cam: Camera3D) -> void:
    _player = p
    _cam = cam
    vm = ViewModelRig.new()
    cam.add_child(vm)
    vm.setup(p, cam)
    var kinds: Array[WeaponData] = []
    ## 三槽各选一：每槽装哪把由出发前的装备面板决定（`Player.loadout_gun_id(slot)`，
    ## 主线实现就是 `GameState.gun_id`——那条函数是唯一的闸，管"枪表里有没有这一号"
    ## 和"这把打出来了没有"，改存档多拿一把枪会被挡回去。没解锁时它逐字返回
    ## DEFAULT_LOADOUT，也就是制作人两轮实机验过的那三把，回归里有契约断言钉着。
    ## 独立模式（团队死斗）由 Player 子类覆写这个钩子换自己的装备表，不碰存档。
    for slot in WeaponData.SLOT_COUNT:
        kinds.append(WeaponData.make(_player.loadout_gun_id(slot)))
    # 出发前选的配件在这里落到枪上：D3 每枪配置（没配置的枪回落旧全局字段，
    # 战术手电默认不装）。固定瞄具看数据字段 fixed_optic（唯一真值在 WeaponData，
    # 原先这里有一张按 id 写死的名单，与数据表两处说法，2026-11-03 已删）。
    for d in kinds:
        var att: Dictionary = GameState.attachments_for(String(d.id))
        var optic_for: int = WeaponData.OPTIC_DOT if d.fixed_optic else int(att["optic"])
        WeaponData.apply_loadout(d, bool(att["suppressor"]), optic_for, bool(att["flashlight"]),
            String(att.get("mag", "std")), String(att.get("stock", "std")))
    for d in kinds:
        var w := Weapon.new()
        vm.holder.add_child(w)
        w.setup(p, cam, d, vm)
        weapons.append(w)
    if USE_FPS_PIPELINE:
        var knife := Weapon.new()
        vm.holder.add_child(knife)
        knife.setup(p, cam, WeaponData.make_knife(), vm)
        weapons.append(knife)
        if not InputMap.has_action("weapon_knife"):
            InputMap.add_action("weapon_knife")
            var key := InputEventKey.new()
            key.physical_keycode = KEY_4
            InputMap.action_add_event("weapon_knife", key)
        if not InputMap.has_action("inspect_weapon"):
            InputMap.add_action("inspect_weapon")
            var inspect_key := InputEventKey.new()
            inspect_key.physical_keycode = KEY_I
            InputMap.action_add_event("inspect_weapon", inspect_key)
    weapons[0].visible = true
    _attach_director()


## 装配第一人称导演；失败（没有步枪槽/视图资源缺失）就丢掉，旧路径照常工作
func _attach_director() -> void:
    if not USE_FPS_PIPELINE:
        return
    var d = FpsDirector.new()
    add_child(d)
    d.sfx = Callable(self, "_fps_sfx")
    if d.setup(self, _player, vm):
        director = d
        rifle_director = d
        d.on_weapon_changed()
    else:
        d.queue_free()
    # D2 精选武器推广（2026-10-25）：M870 泵动手部管线从「实验 opt-in」转生产默认——
    # 模块自带 id 自寻槽、无 m870 自动放弃（setup 返回 false），双导演共存已被
    # m870 套件与实验室流程长期验证（m870_action_machine 60/0、m870_fps_arms 1732/0）。
    # CQB_M870_FPS=0 保留为观感 A/B 逃生口（=1 旧语义视为多余但仍兼容）。
    if OS.get_environment("CQB_M870_FPS") != "0":
        var shotgun = M870Director.new()
        add_child(shotgun)
        if shotgun.setup(self,_player,vm):
            m870_director=shotgun
            m870_director.on_weapon_changed()
            _select_director()
        else:shotgun.queue_free()

func _select_director() -> void:
    director=m870_director if m870_director!=null and current_index==m870_director.slot else rifle_director
    # Active shotgun restores 72 only after rifle leaves (which restores legacy 50).
    if director==m870_director and m870_director!=null:vm.vm_cam.fov=72.0
    elif rifle_director != null and rifle_director.is_managed():
        vm.vm_cam.fov = rifle_director.active_view_fov()

func _fps_sfx(key: String, db: float, pitch: float) -> void:
    AudioManager.play_2d(key, db, pitch)


func current() -> Weapon:
    return weapons[current_index]


## HUD 准星动态散布（像素）：与 _try_shoot 的实际散布逻辑保持一致
func current_spread_px() -> float:
    if weapons.is_empty():
        return 8.0
    var w := weapons[current_index]
    var spread := lerpf(w.data.spread_hip_deg, w.data.spread_ads_deg, ads_amount)
    var speed := _player.velocity.length()
    spread += clampf(speed * 0.25, 0.0, 2.2)
    if not _player.is_on_floor():
        spread += 2.5
    # 与 _try_shoot 共用同一条玩家侧重映射（TDM 两种风格各自改写），准星不再报第二套口径
    spread = _player.fire_spread(w.data, spread)
    return spread * 9.0


## 举着枪时的移动倍率。以前 `player.gd` 里写死 0.72、`WeaponData.ads_speed_factor`
## 是「写了没人读」的死数据 —— V5.4 接上这条线，"端枪机动"才第一次成为能做差异的一维
## （短管霰 0.90 边走边举、40mm 发射器 0.66 端着最沉）。
## 默认那三把都填 0.72，所以接完线的一瞬间，已经验过的手感一个字没变。
func current_ads_speed() -> float:
    if weapons.is_empty():
        return 0.72
    return weapons[current_index].data.ads_speed_factor


var ads_active: bool:
    get:
        return ads_amount > 0.5


## 近战：当前武器快速前捅动画
func notify_interact() -> void:
    # Cosmetic bridge only; existing Player door/cuff/evidence rules remain authoritative.
    if director == rifle_director and rifle_director != null:
        rifle_director.on_interact()
    elif m870_director != null:
        m870_director.on_interact()

func melee_jab() -> void:
    if weapons.is_empty():
        return
    if director != null and director.on_melee():
        return                    # 接管期间近战动作由状态机/姿态管线演（伤害仍由 Player 结算）
    var w := weapons[current_index]
    if throwing or switching or _swap_target >= 0:
        return
    var base: Vector3 = w.data.hip_pos.lerp(w.ads_pose(), ads_amount)
    var tw := _player.create_tween()
    tw.tween_property(w, "position", base + Vector3(0.0, 0.02, -0.32), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    tw.tween_property(w, "position", base, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# ============================================================
#  输入
# ============================================================

func _unhandled_input(event: InputEvent) -> void:
    if _player.is_dead or throwing:
        return
    if director != null and director.handle_input(event):
        return
    if event.is_action_pressed("fire"):
        _try_shoot()
    elif event.is_action_pressed("reload"):
        weapons[current_index].start_reload()
    elif event.is_action_pressed("weapon_1"):
        _switch_to(0)
    elif event.is_action_pressed("weapon_2"):
        _switch_to(1)
    elif event.is_action_pressed("weapon_3"):
        _switch_to(2)
    elif InputMap.has_action("weapon_knife") and event.is_action_pressed("weapon_knife"):
        if weapons.size() > 3 and _knife_slot_live():
            _switch_to(3)
    elif event.is_action_pressed("weapon_next"):
        _cycle_slot(1)
    elif event.is_action_pressed("weapon_prev"):
        _cycle_slot(-1)
    elif event.is_action_pressed("throw_flash"):
        _throw("flash")
    elif event.is_action_pressed("throw_frag"):
        _throw("frag")


func _process(delta: float) -> void:
    if _player.is_dead:
        if throwing: _end_throw("cancelled", "player_dead")
        if rifle_director != null:rifle_director.set_dead(true)
        if m870_director != null:m870_director.set_dead(true)
        return
    _tick_throw(delta)
    if director != null:
        director.set_dead(false)
    var managed: bool = director != null and director.is_managed()

    if managed:
        # 接管：状态机给出 ADS/动作/开火，写回 ads_amount 与 vm.ads_t
        director.tick(delta)
    else:
        # ADS 平滑
        var want_ads := not throwing and _player.aim_requested() and not weapons[current_index].is_reloading
        ads_amount = move_toward(ads_amount, 1.0 if want_ads else 0.0, delta * 7.0 * ads_speed_scale)
        vm.ads_t = ads_amount         # 视图模型的摆动随机压低

    # FOV 过渡
    var target_fov := lerpf(GameState.fov, weapons[current_index].data.ads_fov, ads_amount)
    _cam.fov = lerpf(_cam.fov, target_fov, delta * 12.0)

    # 换枪动画（下收上抬；旧路径）
    if _swap_target >= 0:
        _swap_timer -= delta
        if _swap_timer <= 0.0:
            _apply_switch()
    elif switching:
        pass

    # 连发（旧路径；接管期间由状态机的开火节奏驱动）
    if not managed and Input.is_action_pressed("fire") and weapons[current_index].data.auto_fire:
        _try_shoot()

    # 更新所有武器动画（只有当前的做位置动画）
    for i in weapons.size():
        weapons[i].update(delta, ads_amount, i == current_index)


func _try_shoot() -> void:
    var w := weapons[current_index]
    if throwing or switching or _swap_target >= 0:
        return
    if not _kind_enabled(w):
        return # 持的是被禁用的槽类（如恐怖模式未授予的枪）：不开火。导演路径也经此入口（fps_director 调 _try_shoot）。
    var spread := lerpf(w.data.spread_hip_deg, w.data.spread_ads_deg, ads_amount)
    # 移动惩罚
    var speed := _player.velocity.length()
    spread += clampf(speed * 0.25, 0.0, 2.2)
    if not _player.is_on_floor():
        spread += 2.5
    w.try_fire(spread)


# ============================================================
#  切枪
# ============================================================

## 刀槽可用 = FPS 导演认领槽 3。M870Director 没有 has_slot 接口（泵动管线
## 只管霰弹槽）——对缺失方法直接调用会抛 SCRIPT ERROR（2026-11-14 horror_smoke
## 实证），必须先 has_method 探测；无接口一律视为「刀槽不在」，与旧版
## 「拒绝看不见的刀」同语义，只是把崩溃换成拒绝。
func _knife_slot_live() -> bool:
    var owner = rifle_director if rifle_director != null else director
    return owner != null and owner.has_method("has_slot") and owner.has_slot(3)


## 滚轮/换枪键的循环（weapon_next/weapon_prev）：只在启用槽位之间轮转——
## 恐怖模式未授予的枪不挡循环（否则从手枪滚滚轮被禁用的步枪槽卡死）。
## 旧口径逐字保留的部分：看不见的刀槽不进循环；全部槽位禁用（无枪期）
## 原地不动。主线全开时与旧版轮转结果一致。
func _cycle_slot(dir: int) -> void:
    if weapons.is_empty():
        return
    var count := weapons.size()
    for step in range(1, count + 1):
        var idx := wrapi(current_index + dir * step, 0, count)
        if idx == 3 and not _knife_slot_live():
            continue
        if _kind_enabled(weapons[idx]):
            _switch_to(idx)
            return


func _switch_to(index: int) -> void:
    if throwing or index == current_index or index < 0 or index >= weapons.size():
        return
    if not _kind_enabled(weapons[index]):
        return # 槽位被禁用：拒绝切换，且必须赶在导演 try_switch 之前——不惊动状态机。
    if weapons[index].data.model_kind == "knife" and not _knife_slot_live():
        return # Never select an invisible knife after a view import failure.
    if director != null and director.try_switch(index):
        return                    # 接管期间：状态机管收枪→生效→拔枪，生效那一刻回调 _commit_switch
    _cancel_swap_tween()
    _swap_target = index
    _swap_duration_scale = maxf(swap_time_scale, 0.01) if is_finite(swap_time_scale) else 1.0
    _swap_timer = 0.18 * _swap_duration_scale
    var w := weapons[current_index]
    _swap_tween = _player.create_tween()
    _swap_tween.tween_property(w, "position:y", w.position.y - 0.22, 0.16 * _swap_duration_scale)
    AudioManager.play_2d("reload_click", -18.0)


func _apply_switch() -> void:
    _commit_switch(_swap_target)


func _cancel_swap_tween() -> void:
    if _swap_tween != null and _swap_tween.is_valid():
        _swap_tween.kill()
    _swap_tween = null


## 切枪生效：旧路径在下收计时到点时调；接管期间由状态机的 swap 事件调
func _commit_switch(index: int) -> void:
    _cancel_swap_tween()
    var duration_scale := _swap_duration_scale if _swap_target >= 0 else (maxf(swap_time_scale, 0.01) if is_finite(swap_time_scale) else 1.0)
    weapons[current_index].visible = false
    current_index = index
    _swap_target = -1
    var w := weapons[current_index]
    w.visible = true
    w.position = w.data.hip_pos + Vector3(0, -0.2, 0)
    _swap_tween = _player.create_tween()
    _swap_tween.tween_property(w, "position", w.data.hip_pos, 0.14 * duration_scale)
    if rifle_director != null:rifle_director.on_weapon_changed()
    if m870_director != null:m870_director.on_weapon_changed()
    _select_director()


# ============================================================
#  投掷物
# ============================================================

func _throw(kind: String) -> void:
    if kind not in ["flash", "frag"] or throwing or _player.is_dead:
        return
    if not _player.throw_allowed():
        throw_changed.emit(kind, "rejected", "style")
        return
    if switching or _swap_target >= 0 or current().is_reloading:
        throw_changed.emit(kind, "rejected", "weapon_busy")
        return
    if (kind == "flash" and flash_count <= 0) or (kind == "frag" and frag_count <= 0):
        throw_changed.emit(kind, "rejected", "no_ammo")
        return
    if not is_instance_valid(Effects.root()):
        throw_changed.emit(kind, "rejected", "scene_not_ready")
        return
    _throw_kind = kind
    _throw_clock = 0.0
    _throw_released = false
    throw_failure = ""
    throw_phase = "prepare"
    _throw_view = ThrowView.new()
    vm.holder.add_child(_throw_view)
    _throw_view.setup(kind)
    if ThrowArc.enabled:
        _throw_arc = ThrowArc.new()
        Effects.root().add_child(_throw_arc)
    _throw_prev_visible = current().visible
    current().visible = false
    AudioManager.play_2d("throw_pin", -12.0)
    throw_changed.emit(kind, throw_phase, "")


func _release_throw(kind: String) -> bool:
    if not is_instance_valid(Effects.root()):
        throw_failure = "scene_not_ready"
        return false
    var from := _player.eye_position()
    var dir := _player.eye_forward()
    var t := Throwable.new()
    t.kind = kind
    t.instigator = _player
    ## 对着开了一条缝的门按 G：闪光弹从缝里进去（制作人的第 7 条）。
    ## 出手点直接落在门板另一侧的缝位中点，所以不必赌那颗球能不能穿过 15° 的空档。
    var through_crack := false
    if kind == "flash":
        var crack := _player.cracked_door_aimed()
        if crack != null and is_instance_valid(crack):
            var gap := crack.gap_slot(from)
            if not gap.is_empty():
                var at: Vector3 = gap["at"]
                var into: Vector3 = gap["dir"]
                from = at
                dir = into
                through_crack = true
    if through_crack:
        gap_throws += 1          # 成就「缝里塞惊喜」：从门缝塞进去一次（跨局累计，结算取差值）
    var ts := ThrowableData.spec(kind)
    t.launch_dir = dir.normalized() * (float(ts["gap_speed"]) if through_crack else float(ts["throw_speed"])) \
        + Vector3.UP * (float(ts["gap_up"]) if through_crack else float(ts["throw_up"]))
    var spawn := from + (Vector3.DOWN * 0.25 if through_crack else dir * 0.35 + Vector3.DOWN * 0.05)
    var space := _player.get_world_3d().direct_space_state
    if not through_crack:
        var ray := PhysicsRayQueryParameters3D.create(from, spawn, 1 | 4)
        ray.hit_from_inside = true
        var hit := space.intersect_ray(ray)
        if not hit.is_empty():
            spawn = hit.position + hit.normal * 0.085
    var shape := SphereShape3D.new()
    shape.radius = 0.075
    var clearance := PhysicsShapeQueryParameters3D.new()
    clearance.shape = shape
    clearance.collision_mask = 1 | 4
    clearance.transform.origin = spawn
    if not space.intersect_shape(clearance, 1).is_empty():
        t.free()
        throw_failure = "no_release_clearance"
        return false
    Effects.root().add_child(t)
    t.global_position = spawn
    if kind == "flash": flash_count -= 1
    else: frag_count -= 1
    projectile_released.emit(t)
    AudioManager.play_2d("reload_click", -14.0, 1.4)
    return true


func _tick_throw(delta: float) -> void:
    if not throwing:
        return
    _throw_clock += maxf(delta, 0.0)
    if is_instance_valid(_throw_view): _throw_view.pose(_throw_clock)
    # 预瞄弧线：只在撒手前（prepare）跟随当前瞄准方向重算；门缝塞投走缝位
    # 出手、弹道不成立，瞄到开缝门时不画。对照 _release_throw 的出口口径。
    if _throw_arc != null and is_instance_valid(_throw_arc):
        if _throw_released:
            _throw_arc.clear()
        else:
            var crack = _player.cracked_door_aimed() if _throw_kind == "flash" else null
            if crack != null and is_instance_valid(crack):
                _throw_arc.clear()
            else:
                var from := _player.eye_position()
                var dir := _player.eye_forward()
                var ts := ThrowableData.spec(_throw_kind)
                var vel := (dir.normalized() * float(ts["throw_speed"]) + Vector3.UP * float(ts["throw_up"])) / Throwable.MASS
                _throw_arc.update_arc(from + dir * 0.35 + Vector3.DOWN * 0.05, vel,
                    _player.get_world_3d().direct_space_state)
    if _throw_clock >= 0.42 and not _throw_released:
        _throw_released = true
        if not _release_throw(_throw_kind):
            _end_throw("failed", throw_failure)
            return
        throw_phase = "release"
        throw_changed.emit(_throw_kind, throw_phase, "")
    if _throw_clock >= 0.48 and throw_phase != "recover":
        throw_phase = "recover"
        throw_changed.emit(_throw_kind, throw_phase, "")
    if _throw_clock >= 0.85:
        _end_throw("completed")


func _end_throw(phase: String, reason := "") -> void:
    if is_instance_valid(_throw_view): _throw_view.queue_free()
    _throw_view = null
    if _throw_arc != null and is_instance_valid(_throw_arc): _throw_arc.queue_free()
    _throw_arc = null
    current().visible = _throw_prev_visible
    throw_phase = phase
    throw_failure = reason
    throw_changed.emit(_throw_kind, phase, reason)


func is_knife_equipped() -> bool:
    return slot_enabled("knife") and not weapons.is_empty() and current().data.model_kind == "knife"

func knife_attack() -> void:
    if is_knife_equipped() and director != null and director.is_managed():
        # 潜行片 B：挥刀也不无声（4m MELEE_SWING）——与枪托同一口径
        if _player != null and is_instance_valid(_player):
            SoundBus.ping(_player.global_position, SoundBus.MELEE_SWING, 1.0, _player)
        director.on_melee()
