class_name Weapon
extends Node3D
## 单件武器：弹道（hitscan）、散布、换弹、viewmodel 组装与动画。
## 挂在 WeaponManager（相机子节点）下。
##
## 视图模型长什么样不在本文件里——零件、挂点、锚点全部登记在 `gun_kit.gd`（V5.7 片 A）。
## 以前这里是"每把枪各写六行 `_box()`"外加三张手工对齐的表（抛壳口／瞄具基座／枪口 z），
## 加一把枪要同时改四处、还随时可能对不齐；现在本文件只管弹道与动画，几何问表。

## 不写 class_name（headless 的全局类表可能没更新），跨文件一律 preload
const GunKit = preload("res://scripts/weapons/gun_kit.gd")
## Bot 学习 P0 遥测（只记账不参与判定）
const Telemetry = preload("res://scripts/telemetry/telemetry_recorder.gd")
const M870Model = preload("res://scripts/weapons/m870_model.gd")
const RealismM870Model = preload("res://scripts/weapons/realism_m870_model.gd")
## m490 折转铰链的进度→角度纯函数（scripts/fps/shotgun/m490_break_present.gd）
const M490BreakPresent = preload("res://scripts/fps/shotgun/m490_break_present.gd")
## ir40 转轮推进的进度→角度纯函数（scripts/fps/launcher/ir40_drum_present.gd）
const Ir40DrumPresent = preload("res://scripts/fps/launcher/ir40_drum_present.gd")
var _m870: Node3D
## m490 折转枢轴（_build_model 里重挂两管+护木），换弹时由 m490_break_present 驱动
var _break_pivot: Node3D
var _break_spent := 0          ## 换弹开始时已击发的壳数（开铰时一次抛出）
var _break_ejected := false
## D3 战术手电侧挂的光体（挂 _muzzle 下，光束跟枪走）；阴影关（影子预算纪律）
var _weapon_light: SpotLight3D
## ir40 转轮：drum_ir40 件引用 + 已推进巢数 + 本次推进进度（0→1）
var _drum: Node3D
var _drum_index := 0
var _drum_spin := 1.0
## Dedicated M870 director owns action time only. Inventory/readiness stay here.
var m870_managed := false
## FPS 管线接管步枪槽时由 director 置位：弹道/弹药/音效仍走这里，
## 但旧 rig 的视图后坐不再叠加（P4 清单「旧 rig 抖动叠加」项，2026-10-31 处理）。
var fps_managed := false
## Nonempty while the new pistol view supplies its own near-field smoke and report.
var fps_shot_fx := ""
## 压枪弹道状态（P0）：连发序号 + 距上一发时长（停火 0.35s 归零重启弹道）。
var spray_index := 0
var _since_shot := 99.0
var _hit_sfx_clock := 0.0
var m870_reload_request := Callable()
var m870_needs_pump := false
var m870_spent_pending := false
var _shell_commits: Dictionary = {}

func m870_insert_shell(token: String) -> bool:
    if not m870_managed or _shell_commits.has(token) or ammo_in_mag>=data.mag_size or reserve_rounds()<=0:
        return false
    _shell_commits[token]=true
    for i in mags.size():
        if mags[i]<=0:continue
        mags[i]-=1
        if mags[i]==0:mags.remove_at(i)
        ammo_in_mag+=1
        return true
    return false

func m870_finish_pump() -> void:
    m870_needs_pump=false

func m870_eject_once() -> void:
    if not m870_spent_pending:return
    m870_spent_pending=false
    _eject_m870_casing()


const KnifeStrike = preload("res://scripts/weapons/knife_strike.gd")
var knife_strike = KnifeStrike.new()

## 成就第 2 波的三本玩家账（跨局累计，结算时由 achievements.gd 取快照差值）：
## dry_reloads  空匣才换弹的次数（「永远留一手」= 0 次）
## pierce_hits  穿透门/薄墙之后仍命中人体的次数（「隔山打牛」）
## melee_kills  近战击杀（枪托 jab 与匕首 commit_knife_hit 两条路径共用一本账）
static var dry_reloads := 0
static var pierce_hits := 0
static var melee_kills := 0

var data: WeaponData
var ammo_in_mag := 0
var mags: Array[int] = []      # 备用弹匣：每个元素是这一匣现有的子弹数（满匣优先取）
var is_reloading := false
## TDM 技能特长乘数锚点：默认 1.0＝主线与旧存档行为逐字不变。
## 只由 TDM 按 perks 在开局设置；武器重建（gun game 热换）后由 TdmPlayer 重挂。
var reload_time_scale := 1.0
var spread_scale := 1.0

var _player: Player
var _cam: Camera3D
var _rig: ViewModelRig
var _model: Node3D
var _muzzle: Node3D
var last_hit_head := false        # 最近一次命中嫌犯是不是爆头（命中标记读；与 hit_confirmed 同帧写入）
var _sight: Node3D                # 瞄具参考点：机瞄姿态由它反推
var _port: Node3D                 # 抛壳口：弹壳从这里甩出去
var _blood_shot_id := -1
var _fire_cd := 0.0
var _reload_timer := 0.0
var _slide_sound_done := false
var _kick := 0.0                  # viewmodel 后坐偏移
var _kick_rot := 0.0
var _optic_lens: MeshInstance3D = null    # 瞄具镜片（只在举起瞄具时显形）
var _optic_mat: StandardMaterial3D = null
var _lens_alpha := 0.14                    # 表里配好的满 ADS 透明度

## 每种枪的抛壳口/瞄具基座/枪口锚点、零件与材质：都在 `gun_kit.gd` 的表里（V5.7 片 A）。
## 这三样以前是本文件的 const，散成三张表、必须与几何手工对齐，加一把枪就多处漏改一处。


func setup(p: Player, cam: Camera3D, d: WeaponData, rig: ViewModelRig) -> void:
    _player = p
    _cam = cam
    _rig = rig
    data = d
    if d.model_kind == "knife":
        ammo_in_mag = 0
        # No gun kit, bullets, optic, muzzle/port or zero-capacity magazine loop.
        return
    ammo_in_mag = d.mag_size
    _build_mags(d)
    _build_model()


## 备弹拆成整匣：reserve 只是出发前的规格数，进了战场就只有「匣」这个单位。
## 除不尽的那一截单独成一匣，一颗子弹都不会凭空多、也不会凭空少。
func _build_mags(d: WeaponData) -> void:
    mags.clear()
    var left := d.reserve
    while left >= d.mag_size:
        mags.append(d.mag_size)
        left -= d.mag_size
    if left > 0:
        mags.append(left)


func mags_remaining() -> int:
    return mags.size()


func reserve_rounds() -> int:
    var total := 0
    for m in mags:
        total += int(m)
    return total


## 机瞄该把枪放在哪：x/y 由瞄具位置反推，瞄具就正好压在屏幕中心准心上，
## 不用拿肉眼一点点挪 ads_pos。z 仍用数据里那支枪的贴脸距离。
func ads_pose() -> Vector3:
    if data.model_kind == "knife":
        return data.hip_pos
    var depth := data.ads_pos.z
    if _m870 != null:
        depth = float(_m870.contract["view"]["ads_origin_z"])
    return Vector3(-_sight.position.x, -_sight.position.y, depth)


# ============================================================
#  viewmodel（几何拼装：枪身/护木/弹匣/瞄具/枪口）
# ============================================================

func _build_model() -> void:
    _model = Node3D.new()
    add_child(_model)

    # 零件 / 材质 / 挂点全在 gun_kit 的表里；本文件只管把三个锚点节点放上去。
    if data.id in ["m870", "m870_realism"]:
        _m870 = RealismM870Model.new() if data.id == "m870_realism" else M870Model.new()
        _m870.name = "M870_UserModel"
        _model.add_child(_m870)
        if not _m870.build():
            # Missing production assets must fail visibly, never masquerade as a placeholder.
            push_error("M870 model setup failed: " + _m870.failure)
            return
        _m870.eject_requested.connect(_eject_m870_casing)
        var reset_motion := Callable(_m870, "reset_motion")
        _m870.visibility_changed.connect(reset_motion)
        EventBus.player_died.connect(reset_motion)
        _muzzle = _m870.anchor("WPN_Muzzle")
        _port = _m870.anchor("WPN_EjectionPort")
        _sight = Node3D.new()
        _sight.name = "M870_AimReference"
        _model.add_child(_sight)
        if data.optic == WeaponData.OPTIC_DOT:
            if not _m870.install_dot():
                push_error("M870 optic setup failed: " + _m870.failure)
                return
            _m870.optic.camera = _rig.vm_cam if _rig != null else _cam
            var aperture: Node3D = _m870.optic.find_child("OPTIC_Aperture", true, false)
            _sight.position = _model.to_local(aperture.global_position)
        else:
            # Preserve the shipped scope choice; no shared magnified optic exists yet.
            _sight.position = _model.to_local(_m870.anchor("WPN_LegacyScopeCenter").global_position)
            _build_optic()
            _m870.add_legacy_scope_mount()
            # Legacy zero-thickness tubes otherwise disappear when viewed from inside.
            # Duplicate only this gun's material; do not modify GunKit's shared cache.
            for label in ["optic_tube", "optic_ring_a", "optic_ring_b"]:
                var tube := _model.get_node(String(label)) as MeshInstance3D
                var material := tube.material_override.duplicate() as StandardMaterial3D
                material.cull_mode = BaseMaterial3D.CULL_DISABLED
                tube.material_override = material
        GunKit.adopt(_m870)
        visible = false
        return
    GunKit.build(data.model_kind, _model)
    # 配件件在锚点之前挂：装了抑制器之后，"看得见的那截前端"就是抑制器口
    GunKit.build_accessories(bool(data.suppressed), _model, data.model_kind)
    # D2 折转双管（m490）：把两根管与前护木重挂到铰链枢轴下（reparent 保全局变换，
    # 位置差全保留）—— 换弹时枢轴按 m490_break_present 开合，折转语义的结构件
    # gun_kit 早已登记（hinge_m490 / tube_m490_l / tube_m490_r / forewood_m490）。
    # 弹药与时机权威不动（_finish_reload），机只管动作与抛壳时刻。
    if data.id == "m490":
        var hinge_block := _model.get_node_or_null("hinge_m490") as Node3D
        if hinge_block != null:
            _break_pivot = Node3D.new()
            _break_pivot.name = "M490_HingePivot"
            _model.add_child(_break_pivot)
            _break_pivot.global_transform = hinge_block.global_transform
            for part in ["tube_m490_l", "tube_m490_r", "forewood_m490"]:
                var barrel := _model.get_node_or_null(part) as Node3D
                if barrel != null:
                    barrel.reparent(_break_pivot)
        else:
            push_warning("GunKit: m490 缺 hinge_m490 零件，折转呈现退化为通用低头")

    # 枪口节点（火光/曳光起点）：必须贴在看得见的那截枪管末端上，
    # 火光浮在枪口前面十几厘米，玩家一眼就觉得那是贴上去的特效而不是枪在响。
    _muzzle = Node3D.new()
    _model.add_child(_muzzle)
    _muzzle.position = GunKit.muzzle_anchor(data.model_kind, bool(data.suppressed))

    _sight = Node3D.new()
    _sight.position = GunKit.anchor(data.model_kind, "sight")
    _model.add_child(_sight)
    _build_optic()

    _port = Node3D.new()
    _port.position = GunKit.anchor(data.model_kind, "port")
    _model.add_child(_port)

    # ir40 转轮：击发后逐发 72° 推进（drum_ir40 件绕管轴 z），弹药结算不动。
    if data.id == "ir40":
        _drum = _model.get_node_or_null("drum_ir40") as Node3D

    # D3 战术侧挂（手电）：座是管下几何；光体挂 _muzzle 下让光束跟枪走。
    # 开关每帧镜像玩家的 flashlight_on（update），T 键心智模型不变；阴影关。
    # 必须在 _muzzle 创建之后（光体是它的子节点）。
    if data.flash_mounted:
        GunKit.build_flash_mount(_model, data.model_kind)
        _weapon_light = SpotLight3D.new()
        _weapon_light.name = "WeaponFlashlight"
        _weapon_light.light_color = Color(1.0, 0.96, 0.86)
        _weapon_light.light_energy = 1.8
        _weapon_light.spot_range = 18.0
        _weapon_light.spot_angle = 24.0
        _weapon_light.shadow_enabled = false
        _weapon_light.visible = false
        _muzzle.add_child(_weapon_light)

    visible = false


## 红点镜：镜筒两端开口，看出去就是房间本身 —— 白膜机瞄那两根立柱正好压在屏幕正中，
## 右键一按等于拿枪把自己的目标挡住。真正的「点」是 HUD 上那颗 2D 红点（永远钉在弹道起点），
## 3D 镜筒只负责跟着 sway 微摆的那点枪感。
## 尺寸与材质从 V5.7 起登记在 `gun_kit.OPTICS`：一个瞄具就是一行表，
## 换 GLB 时瞄具要能跟着换件，"另做新瞄具"（制作人的口径）也只是往表里加一行。
func _build_optic() -> void:
    var built: Dictionary = GunKit.build_optic(
        data.optic == WeaponData.OPTIC_SCOPE, _model, _sight.position)
    _optic_lens = built["lens"] as MeshInstance3D
    _optic_mat = built["mat"] as StandardMaterial3D
    _lens_alpha = float(built["alpha"])


## 镜片只在举起瞄具的过程中显形（制作人的第 9 条：腰射时那片玻璃看着不对）。
## 它是一块 CULL_DISABLED 的透明方片，从正后方看是「镜面上的镀膜」，
## 而从腰射那个斜后角度看就成了一张贴在镜筒里的纸 —— 越不该看见的时候越该收起。
## 也正因为这里要**每帧改 alpha**，镜片材质必须是这把枪自己的实例，
## 不能走 `Effects.mat` 的共享缓存：共享的话一把枪淡入会把别的枪一起点亮。
func _update_optic(ads_amount: float) -> void:
    if _optic_lens == null:
        return
    var t := smoothstep(0.30, 0.85, ads_amount)
    _optic_lens.visible = t > 0.02
    _optic_mat.albedo_color.a = _lens_alpha * t


# ============================================================
#  开火
# ============================================================

func _eject_m870_casing() -> void:
    Effects.eject_casing(_port.global_position, _port.global_basis.x, true)


func can_fire() -> bool:
    return not is_reloading and _fire_cd <= 0.0 and ammo_in_mag > 0 and not (m870_managed and m870_needs_pump)


signal attack_started


func try_fire(spread_deg: float) -> bool:
    if data.model_kind == "knife":
        return false
    if not can_fire():
        if ammo_in_mag <= 0 and not is_reloading and _fire_cd <= 0.0:
            AudioManager.play_2d("dry_fire", -10.0)
            _fire_cd = 0.25
        return false

    _fire_cd = 60.0 / data.rpm
    ammo_in_mag -= 1
    attack_started.emit()
    if m870_managed:
        m870_needs_pump=true
        m870_spent_pending=true
    if data.id == "ir40":
        # 转轮推进：巢数 +1，呈现层在 update 里缓出转到位（弹药结算已在此完成）
        _drum_index += 1
        _drum_spin = 0.0

    spread_deg = _player.fire_spread(data, spread_deg)
    var from := _player.eye_position()
    var base_dir := _player.eye_forward()
    var muzzle_world := _muzzle.global_position
    var any_hit := false

    # 压枪弹道：同表确定性爬升（首发零偏），再叠原有随机锥。
    # TDM 机动风格关掉这张图（Player.spray_pattern_enabled）：子弹严格沿准星走，
    # 上抬全部由相机后坐表达，弹着不再偷偷偏离准星。
    _since_shot = 0.0
    var pattern := Vector2.ZERO
    if _player.spray_pattern_enabled():
        pattern = Ballistics.pattern_offset(String(data.id), spray_index)
    var shot_base := Ballistics.bias_dir(base_dir, pattern)
    spray_index += 1

    _blood_shot_id = Effects.next_blood_shot()
    for i in data.pellets:
        var dir := Ballistics.cone_dir(shot_base, spread_deg * spread_scale)
        if _fire_bullet(from, dir, muzzle_world):
            any_hit = true

    # 压制：子弹从活着的敌人身边 1.3m 内掠过 → 惊惧缩头
    _suppress_near_misses(muzzle_world, from + base_dir * 60.0)

    var shot_sound: String = data.sound_key
    var custom_fx := fps_managed and not fps_shot_fx.is_empty()
    if custom_fx:
        shot_sound = fps_shot_fx + ("_last" if ammo_in_mag == 0 else "")
    AudioManager.play_3d(shot_sound, muzzle_world, -4.0, randf_range(0.97, 1.03), 70.0)
    # 枪声按半径广播：装了抑制器就只剩 9m，隔壁房间听不见
    SoundBus.ping(muzzle_world,
        SoundBus.GUNSHOT_SUPPRESSED if data.suppressed else SoundBus.GUNSHOT,
        data.loudness, _player)
    EventBus.stats_shot_fired.emit()
    Telemetry.evt("shot", {"shooter": Telemetry.actor_id(_player), "shooter_role": "player", "weapon": String(data.id), "pos": Telemetry.v3(muzzle_world), "pellets": int(data.pellets), "hit": any_hit})
    if any_hit:
        EventBus.stats_shot_hit.emit()

    # viewmodel 后坐：托管期（fps_managed）姿态管线已给过后坐，旧 rig 的 kick 不再叠加。
    # USE_FPS_PIPELINE=false 回退时 fps_managed 恒 false，这里照旧全给。
    _kick = 1.0
    _kick_rot = data.recoil_vert * 0.8
    if _rig != null and not fps_managed:
        _rig.on_shot_fired(0.012 + data.recoil_vert * 0.012, data.recoil_vert * 0.5)
    _player.add_recoil(data.recoil_vert * randf_range(0.85, 1.15),
            data.recoil_horiz * (1.0 if randf() > 0.5 else -1.0) * randf_range(0.5, 1.3))
    if not bool(data.suppressed):   # 消音器：不出枪口火光、不亮焰光灯
        Effects.muzzle_flash(muzzle_world)
    # P4 枪口余烟：焰光之后一小口灰烟；抑制器口径小、烟也小
    if not custom_fx:
        Effects.muzzle_smoke(muzzle_world, base_dir, 0.5 if bool(data.suppressed) else 1.0)
    if _m870 != null:
        if not m870_managed:_m870.begin_cycle()
    else:
        Effects.eject_casing(_port.global_position, _port.global_basis.x,
                GunKit.big_casing(data.model_kind))
    return true


## 枪口火光复用 Effects 的世界灯池，ViewModelRig 共享它的可见层。
## 原来另造一盏 VM 灯依赖“世界灯照不到枪”的错误前提；删除重复灯光，
## 避免修复可见层后世界灯 + VM 灯叠出双倍亮度，也减少瞬时灯成本。

## 材质需要的穿透力：低于此值就打不过去。混凝土/承重墙不在表里＝永远打不穿。
const MATERIAL_PEN := {"wood_door": 20.0, "wood": 22.0, "drywall": 26.0, "glass": 5.0}

## 一发的完整弹道：木门、薄隔墙能被打穿，穿过去那一段伤害减半；
## 命中人体则这发结束。分部位判定让爆头与擦腿拉开差距。
func _fire_bullet(from: Vector3, dir: Vector3, muzzle: Vector3) -> bool:
    var pos := from
    var dmg := data.damage
    var rest := from + dir * 60.0
    var rest_normal := -dir        # 脱靶/命中人体时没有面法线：用射向反向量贴层
    var hit_any := false
    var penetrated := false        # 这发在此之前穿透过门/薄墙（成就「隔山打牛」只认穿透后的命中）
    for seg in 2:
        var hit := _shoot_ray(pos, dir)
        if hit.is_empty():
            break
        rest = hit.position
        rest_normal = hit.normal
        var part := String(hit.collider.get_meta("body_part", "")) if (hit.collider as Object) != null else ""
        var person := _hit_target(hit.collider)
        if person != null:
            # 嫌犯与人质走同一套部位判定与同一个结算入口——差别只在"倒下之后任务砸不砸"，
            # 那是 Hostage 自己的事，不该在弹道里分两条路写
            part = _torso_behind_limb(hit, part, dir, person)
            var context := {"position": hit.position, "direction": dir, "shot_id": _blood_shot_id,
                "anchor": (hit.collider as Node).get_parent(), "penetrated": penetrated}
            var foe := person as Enemy
            var alive_before := foe != null and not foe.is_dead
            var receipt := apply_hit_on_person(person, part, dmg * _part_mult(part), muzzle, context)
            hit_any = bool(receipt.get("accepted", true))
            var confirmed := false
            var confirmed_kill := false
            if receipt.get("accepted", false):
                last_hit_head = part == Hitboxes.HEAD
                confirmed = true
                confirmed_kill = bool(receipt.get("killed", false))
                EventBus.hit_confirmed.emit(confirmed_kill)
            rest_normal = -dir
            if penetrated:
                pierce_hits += 1
            if alive_before:          # 命中反馈：准星命中标记（击杀变红）；人质、尸体不给
                last_hit_head = part == Hitboxes.HEAD
                confirmed = true
                confirmed_kill = foe.is_dead
                EventBus.hit_confirmed.emit(foe.is_dead)
            if confirmed and not fps_managed:
                # 命中音分层（P0）：爆头更高、四肢更钝，距离拉远压音量；击杀另叠确认音。
                # 接管中的枪由 fps_director._on_hit_confirmed 播自己的命中音（去重）；
                # 0.09s 节流兜底霰弹多丸同帧连响。
                var hit_dist := from.distance_to(hit.position)
                var pitch := 1.32 if part == Hitboxes.HEAD else 0.88 if part.begins_with("limb") else 1.0
                if penetrated:
                    pitch *= 0.94
                if _hit_sfx_clock <= 0.0:
                    _hit_sfx_clock = 0.09
                    AudioManager.play_2d("hit_marker", clampf(-4.0 - hit_dist * 0.12, -18.0, -4.0), pitch)
                if confirmed_kill:
                    AudioManager.play_2d("kill_confirm", clampf(-6.0 - hit_dist * 0.10, -18.0, -6.0))
            break
        var prop := hit.collider as RigidBody3D
        if prop != null and prop.has_meta("pickup_grip"):
            # 掉落枪械吃弹道冲量后这发即止；命中声走金属弹着（不留悬空弹孔）。
            _kick_dropped_weapon(prop, dir, hit.position)
            Effects.prop_impact(hit.position, hit.normal)
            break
        if prop != null and prop.has_meta("breakable"):
            # 桌上的碗碟水壶：冲量打转 + 扣血，见底整件碎（不留弹孔——它已经没了）
            (prop as BreakableProp).hit_by_bullet(dmg, dir, hit.position)
            Effects.prop_impact(hit.position, hit.normal)
            break
        var hit_obj := hit.collider as Object
        if hit_obj != null and hit_obj.has_meta("glass_fx"):
            # 玻璃（2026-12-08 制作人第 5 条）：这一发把它打碎，并**继续往前飞**——
            # 玻璃在 MATERIAL_PEN 里（阈值 5），穿透段照旧打对折；穿透力不够的枪这发
            # 停在玻璃上，但玻璃照样碎。GlassFx.shatter 自己把碰撞层清零，
            # 所以第二段射线不会又撞回同一块玻璃。玻璃不留弹孔（它已经没了）。
            var fx: Object = hit_obj.get_meta("glass_fx")
            if fx != null and fx.has_method("shatter"):
                fx.shatter(hit.position, dir)
            if not _penetrates(hit.collider, hit.normal):
                break
            penetrated = true
            dmg *= 0.5
            pos = hit.position + dir * 0.08
            continue
        Effects.impact(hit.position, hit.normal, Effects.surf_of(hit))
        _try_breach_lock(hit)
        _try_breach_panel(hit, dir)
        if not _penetrates(hit.collider, hit.normal):
            break
        penetrated = true
        dmg *= 0.5
        pos = hit.position + dir * 0.08
    Effects.tracer(muzzle, rest)
    # 最终落点广播：训练靶场的幽灵弹着层（上一轮弹着重放）订阅这条。
    # 只在玩家武器这条路径发；敌人/搭档的开火走各自实现，不进训练账。
    EventBus.shot_landed.emit(rest, rest_normal)
    return hit_any


## 命中一个"人"之后的结算分流。抽成一个入口有两个理由：
## ① 「低致命弹不碰任何人的血条」这条边界只写一处，嫌犯与人质共用，不会一头硬一头漏；
## ② 回归可以直接对它调（拿真实 Enemy／Hostage），不必先把一发子弹打到那具身体上——
##    这个取舍是有代价的：真打中人质会当场把任务判失败（硬约束），
##    夹具不该为了验一条弹药规则去砸掉后面一整串断言。
func apply_hit_on_person(person: Node, part: String, dmg: float, muzzle: Vector3, impact: Dictionary = {}) -> Dictionary:
    var is_head := part == Hitboxes.HEAD
    if person.has_method("receive_weapon_hit"):
        return person.receive_weapon_hit(dmg, is_head, muzzle, _player, part, impact)
    var foe := person as Enemy
    if foe != null:
        if data.less_lethal:
            # 传过去的 `data.damage` 只决定"顿得多狠"，带不走命（Enemy.submit 不扣血）
            foe.submit(muzzle, _player, data.damage, part)
        else:
            foe.take_damage(dmg, is_head, muzzle, _player, part, impact)
        return {}
    var civ := person as Hostage
    if civ != null:
        if data.less_lethal:
            return {}                # 人质吃低致命弹：不掉血、不判死，误伤失败那条硬约束也就不会被触发
        civ.take_damage(dmg, is_head, muzzle, _player, part, impact)
    return {}


## 上锁的门：霰弹打在门锁位（±Door.BREACH_RANGE）一发就开。
## 别的枪不做这件事是有意的 —— 步枪穿得过去门板却开不了锁，逼玩家要么踹、要么把破门枪端出来。
func _try_breach_lock(hit: Dictionary) -> void:
    var collider: Object = hit.get("collider")
    if collider == null or not collider.has_meta("door") or data.pellets <= 1:
        return
    var door: Door = collider.get_meta("door") as Door
    if door == null or not door.locked:
        return
    if hit.position.distance_to(door.latch_world()) <= Door.BREACH_RANGE:
        door.breach()


## 墙体破坏丰富化（玩法维度）：霰弹/大口径近距离破坏面板墙。
## 与破门枪同一设计观——步枪穿得过去却炸不开墙，逼玩家把破门枪端出来或用炸药。
## 命中面板皮肤（destructible_panel meta）且 pellets>1（霰弹）或高伤害时，
## 在命中点小半径爆破；多次射击逐步扩大缺口（观察缝→射击孔→突入口）。
func _try_breach_panel(hit: Dictionary, dir: Vector3) -> void:
    var collider: Object = hit.get("collider")
    if collider == null or not collider.has_meta("destructible_panel"):
        return
    var panel: Node3D = collider.get_meta("destructible_panel") as Node3D
    if panel == null or not panel.has_method("apply_blast"):
        return
    var is_shotgun := data.pellets > 1
    var is_heavy := data.damage >= 40.0
    if not (is_shotgun or is_heavy):
        return
    # 近距离才有效（霰弹扩散随距离衰减）；半径小，逐发扩缺口。
    var dist: float = (hit.position as Vector3).distance_to(_cam.global_position)
    if dist > 6.0:
        return
    var radius := 0.7 if is_shotgun else 0.5
    panel.apply_blast(hit.position, {"radius": radius, "in_dir": dir.normalized(),
        "source": "weapon_breach"})


## 打飞掉落的枪械：冲量沿弹道方向、在命中点上施加（偏心命中自带自旋）。
## 伤害越大的枪 kick 越狠；霰弹按丸均摊（×0.55）但一次齐射 8-9 丸叠加，总量仍然最大。
## 枪被击中移位，会让正在捡它的反水敌人以 prop_moved 中断——两条系统天然咬合。
func _kick_dropped_weapon(prop: RigidBody3D, dir: Vector3, point: Vector3) -> void:
    prop.sleeping = false
    var kick := clampf(data.damage * 0.16, 2.2, 6.5)
    if data.pellets > 1:
        kick *= 0.55
    prop.apply_impulse(dir.normalized() * kick, point - prop.global_position)


func _shoot_ray(from: Vector3, dir: Vector3) -> Dictionary:
    # 位 128＝掉落枪械层：只有弹道射线查询它，所以子弹能打飞地上的枪，
    # 而玩家的移动/交互射线与任何人的避让都不受它影响。
    var query := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1 | 4 | Hitboxes.LAYER | 128)
    query.collide_with_areas = true       # 判定体积是 Area3D，不开这个就打不到分部位
    # 不含敌人身体胶囊（层 8）：那颗胶囊比画出来的身体粗一圈，
    # 留着它的话射线永远先撞胶囊，分部位判定形同虚设。
    return _player.get_world_3d().direct_space_state.intersect_ray(query)


## 分部位判定的优先级：**瞄的是胸口就该算胸口**（制作人 2026-10-08 拍的口径）。
## 关节树把四肢拆到关节上之后，端枪与举枪的两条小臂横在胸口正前方，
## 射线于是先撞到手臂 —— 按四肢（×0.45 且不致死）结算等于玩家明明打中了躯干却没打中。
## 做法：先撞到四肢时，往同一具身体里再问一句「紧接着是不是这个人的躯干」，是就按躯干算。
## 三条边界：① 只认**同一个主人**（两个人前后站时不能把后面那位的胸口算进来）；
## ② 头不参与（头在身体纵轴上，本来就挡不到）；③ 探针只有 0.45m，
## 出了这具身体就停 —— 打胳膊外侧那种真正只擦到四肢的一发，仍然是四肢。
func _torso_behind_limb(hit: Dictionary, part: String, dir: Vector3, owner_node: Object) -> String:
    if not part.begins_with("limb") or owner_node == null:
        return part
    var p: Vector3 = hit.position + dir * 0.02
    var q := PhysicsRayQueryParameters3D.create(p, p + dir * 0.45, Hitboxes.LAYER)
    q.collide_with_areas = true
    var second := _player.get_world_3d().direct_space_state.intersect_ray(q)
    if second.is_empty():
        return part
    var c: Object = second.collider
    if c != null and c.get_meta("target") == owner_node \
            and String(c.get_meta("body_part", "")) == Hitboxes.TORSO:
        return Hitboxes.TORSO
    return part


## 命中的是判定体积，顺着 meta 找回这个人（嫌犯与人质共用一条：分流在 `apply_hit_on_person`）
static func _hit_target(collider: Object) -> Node:
    if collider == null or not collider.has_meta("target"):
        return null
    return collider.get_meta("target") as Node


func _part_mult(part: String) -> float:
    if part == Hitboxes.HEAD:
        return data.headshot_mult
    if part.begins_with("limb"):
        return data.limb_mult
    return 1.0


## 纯函数：这把穿透力能不能打过这一层材质。运行时与回归共用同一份真值——
## 判据原来埋在 `_penetrates` 里，要问"VK-9 打不打得穿木门"只能在关卡里摆一块真门板再开一枪，
## 那是物理测试而不是规则测试；抽出来之后"穿不过门板所以必须把门打开"这句话可以直接被断言。
## 不在表里的材质（砖、混凝土、什么标记都没有）一律打不穿。
static func can_penetrate(penetration: float, mat_key: String) -> bool:
    if not MATERIAL_PEN.has(mat_key):
        return false
    return penetration >= float(MATERIAL_PEN[mat_key])


func _penetrates(collider: Object, normal: Vector3) -> bool:
    if collider == null or absf(normal.y) > 0.4:
        return false                      # 地面/天花板绝不穿透，否则二楼一枪打掉楼下的人
    var key := ""
    if collider.has_meta("pen_mat"):
        key = String(collider.get_meta("pen_mat"))
    elif bool(collider.get_meta("thin_wall", false)):
        key = "drywall"                   # 薄内隔墙／家具板：以前这里直接写 26.0，与表里同一格
    if key == "":
        return false
    return can_penetrate(data.penetration, key)


## 点到线段最近距离
static func _seg_dist(a: Vector3, b: Vector3, p: Vector3) -> float:
    var ab := b - a
    var denom := maxf(ab.length_squared(), 0.0001)
    var t := clampf((p - a).dot(ab) / denom, 0.0, 1.0)
    return (a + ab * t).distance_to(p)


## 子弹掠过压制：对未命中的敌人施加压制值
func _suppress_near_misses(a: Vector3, b: Vector3) -> void:
    for e in get_tree().get_nodes_in_group("enemies"):
        var enemy := e as Enemy
        if enemy == null or enemy.state == enemy.State.DEAD:
            continue
        var d := _seg_dist(a, b, enemy.global_position + Vector3.UP * 1.2)
        if d < 1.3:
            enemy.add_suppression(0.34, a)





# ============================================================
#  换弹
# ============================================================

func start_reload() -> void:
    if data.model_kind == "knife":
        return
    if m870_managed:
        # 成就「永远留一手」在 M870 系也要同口径计数（原先分流在计数之前，
        # 用霰弹打空再装永远不计）：空管且不在装填中才算一次，与通用路径对齐。
        if ammo_in_mag <= 0 and not is_reloading:
            dry_reloads += 1
        if m870_reload_request.is_valid():m870_reload_request.call()
        return
    if is_reloading or ammo_in_mag >= data.mag_size or mags.is_empty():
        return
    # 成就「永远留一手」：空着匣子才换弹的次数（打空匣再换 = 暴露空档的坏习惯）
    if ammo_in_mag <= 0:
        dry_reloads += 1
    is_reloading = true
    _reload_timer = data.reload_time * reload_time_scale
    _slide_sound_done = false
    if data.id == "m490":
        _break_spent = data.mag_size - ammo_in_mag
        _break_ejected = false
    AudioManager.play_2d("reload_click", -12.0)


## 弹匣制（不是弹药池）：整匣换整匣，换下的半匣不销毁、回到池子里，
## 取的时候满匣优先、其次挑最满的那一匣 —— 急着换弹不该摸到空匣。
## 所以「打了几发就换」不会凭空多出子弹，也不会把那半匣扔掉。
func _finish_reload() -> void:
    if m870_managed:return # Tube rounds can only commit at shell_insert.
    var was_empty := ammo_in_mag == 0   # 空仓换弹：上膛那一下要走拉机柄通道（P4e）
    if ammo_in_mag < data.mag_size and not mags.is_empty():
        var i := _pick_mag()
        var fresh := int(mags[i])
        mags.remove_at(i)
        if ammo_in_mag > 0:
            mags.append(ammo_in_mag)
        ammo_in_mag = fresh
    is_reloading = false
    # P4e：空仓换弹完成 → 拉机柄加性通道拽一下（legacy 视图；FPS 托管视图由
    # P5 的动作时间线接手，托管下 _rig 后坐已门控、本通道不参与）。
    if was_empty and _rig != null and not fps_managed:
        _rig.bolt_tug()


func _pick_mag() -> int:
    var best := 0
    for i in mags.size():
        if int(mags[i]) >= data.mag_size:
            return i
        if int(mags[i]) > int(mags[best]):
            best = i
    return best


# ============================================================
#  帧更新（动画）
# ============================================================

## 弹道时钟：停火 0.35s 后弹道表归零。从 update 拆出，回归直接调它（不拉视图内脏）。
func advance_spray(delta: float) -> void:
    _since_shot += delta
    _hit_sfx_clock = maxf(0.0, _hit_sfx_clock - delta)
    if spray_index > 0 and _since_shot > 0.35:
        spray_index = 0


func update(delta: float, ads_amount: float, is_current: bool) -> void:
    advance_spray(delta)
    if data.model_kind == "knife":
        return
    if _m870 != null and not m870_managed:
        _m870.tick(delta)
    if _fire_cd > 0.0:
        _fire_cd -= delta
    _kick = lerpf(_kick, 0.0, delta * 12.0)
    _kick_rot = lerpf(_kick_rot, 0.0, delta * 10.0)

    # 换弹推进（状态机，避免 await 悬挂在场景重载时）
    if is_reloading and not m870_managed:
        _reload_timer -= delta
        if not _slide_sound_done and _reload_timer < data.reload_time * reload_time_scale * 0.45:
            _slide_sound_done = true
            AudioManager.play_2d("reload_slide", -12.0)
        if _break_pivot != null:
            # D2 折转呈现：铰链开（25%）→ 抛空壳一次 → 保持 → 合拢（75%→100%）。
            # 开铰时枪口上翘是折转的真实几何；弹药结算仍走下面的 _finish_reload。
            var progress: float = 1.0 - maxf(_reload_timer, 0.0) / maxf(data.reload_time, 0.001)
            _break_pivot.rotation.x = M490BreakPresent.angle(progress)
            if M490BreakPresent.should_eject(progress, _break_ejected):
                _break_ejected = true
                for i in _break_spent:
                    Effects.eject_casing(_port.global_position, -_port.global_basis.y, true)
        if _reload_timer <= 0.0:
            _finish_reload()
            if _break_pivot != null:
                _break_pivot.rotation.x = 0.0   # 合拢归位不欠帧（finish 当帧就封口）

    if not is_current or m870_managed:
        return

    var target_pos: Vector3 = data.hip_pos.lerp(ads_pose(), ads_amount)
    if is_reloading:
        # 枪口下垂靠俯角，不靠把整把枪挪出画面：原来 -0.09 的下移配上 -0.5 的俯角，
        # 弹匣一掉下去玩家就看不见自己的枪了 —— 枪永远得留在屏幕里。
        # 实测 -0.045 + 俯角 0.32 仍把手枪枪口从 528px 顶到 696px（视口高 720），
        # 瞄具压到底边上 19px：等于整把枪坐在屏幕下沿。这里再收到俯角 0.16 / 下移 0.018，
        # 枪口仍低约一截（约 80px），但瞄具与机匣留在框内。
        target_pos += Vector3(0.01, -0.018, 0.02)
    position = position.lerp(target_pos, delta * 14.0)
    rotation.x = lerpf(rotation.x, _kick_rot * 0.15 + (-0.16 if is_reloading else 0.0), delta * 12.0)
    _model.position.z = _kick * 0.05
    _update_optic(ads_amount)
    # 战术手电侧挂：光束开关镜像玩家的 flashlight_on（T 键一套心智模型）。
    # 每帧同步免挂切枪钩子；_player 为空（呈现层测试）时保持当前态。
    if _weapon_light != null and _player != null:
        _weapon_light.visible = _player.flashlight_on
    # ir40 转轮：击发后缓出推进到目标角（纯呈现，结算在 try_fire 已完成）
    if _drum != null and _drum_spin < 1.0:
        _drum_spin = minf(1.0, _drum_spin + delta / Ir40DrumPresent.SPIN_TIME)
        _drum.rotation.z = Ir40DrumPresent.target_angle(_drum_index) * Ir40DrumPresent.eased(_drum_spin)


## Called only by the director's knife_hit marker, never by Player's instant gun jab.
func commit_knife_hit(stage: int, token: String) -> bool:
    if data.model_kind != "knife" or not is_instance_valid(_player) or _player.is_dead:
        return false
    attack_started.emit()
    var hit: Dictionary = knife_strike.resolve(_player.get_world_3d().direct_space_state,
        _cam.global_transform, [_player.get_rid()], stage, token)
    if hit.is_empty():
        return false
    var person: Node = hit.target
    # 潜行片 B（制作人拍板：刀＝致命，只吃背后条件）：背刺一击致命，不造第二套伤害
    # 路径——走同一条 apply_hit_on_person，只是伤害给足。目击/听见由 enemy_died 的
    # 既有链（_on_other_died 的 A1 口径）接管，刀本身不再额外喊话。
    var dmg := float(hit.damage)
    if person is Enemy:
        var e := person as Enemy
        var to_a := _cam.global_position - e.global_position
        if Enemy.is_blind_side(to_a.length(), (-e.global_transform.basis.z).dot(to_a.normalized())):
            dmg = 250.0
    # Keep the existing shared Enemy/Hostage policy; no headshot multiplier for a slash.
    var receipt := apply_hit_on_person(person, "torso", dmg, _cam.global_position)
    if receipt.has("accepted"):
        if not receipt.accepted:
            return false
        EventBus.hit_confirmed.emit(bool(receipt.get("killed", false)))
    AudioManager.play_2d("melee_hit", -8.0)
    if person is Enemy:
        last_hit_head = false
        if (person as Enemy).is_dead:
            melee_kills += 1        # 近战击杀账（与玩家枪托 jab 共用一本，见 statics 注释）
        EventBus.hit_confirmed.emit((person as Enemy).is_dead)
    return true
