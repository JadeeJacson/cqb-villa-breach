extends Node
## 第一人称导演：把状态机（动作的唯一时间源）、枪身姿态管线、V4 手臂视图和旧的 Weapon（弹道/弹药/音效）接成一条线。
##
## 谁管什么（单一来源）：
##   状态机 FpsStateMachine —— 现在在做什么、做到哪、哪一刻开枪/换弹提交/近战命中/投掷出手/切枪生效。
##   Weapon                 —— 弹药、弹匣、弹道、命中、枪声（沿用权威；抛壳方向改读真实口基）。导演只在状态机说“开火”时调 try_fire。
##   姿态管线               —— 枪身整体偏移（后坐/冲刺/拔收枪/近战/落地…），刚体偏移乘在视图上，手臂跟着枪走。
##   V4 视图                —— 手臂/手套/双袖/换弹的手与弹匣（时间轴在视图里，导演只设 rate 与读 reload_t）。
## 步枪与手枪共用唯一导演；每槽缓存视图，霰弹等未接入槽仍走旧路径。
## 回退：WeaponManager.USE_FPS_PIPELINE = false 即整条管线不挂，行为与改动前一致。
##
## 不写 class_name：WeaponManager 里用 preload 引用，避免 headless 全局类表没更新时解析失败；
## 对 WeaponManager/Player/视图一律鸭子类型调用，测试里用假对象即可。

const Machine := preload("res://scripts/fps/core/fps_state_machine.gd")
const Profiles := preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Pipe := preload("res://scripts/fps/core/fps_pose_pipeline.gd")
const HandAction := preload("res://scripts/fps/ak/fps_hand_action.gd")
const Recoil := preload("res://scripts/fps/core/fps_recoil.gd")
const BoltCycle := preload("res://scripts/fps/motion/fps_bolt_cycle.gd")
const MuzzleFx := preload("res://scripts/fps/fx/fps_muzzle_fx.gd")
const HurtFx := preload("res://scripts/fps/fx/fps_hurt_fx.gd")
const HitMarker := preload("res://scripts/fps/fx/fps_hit_marker.gd")

const MP5Profile = preload("res://scripts/fps/mp5/motion.gd")
const M4Profile = preload("res://scripts/fps/m4a1/motion.gd")
const ArProfile = preload("res://scripts/fps/ar/fps_ar_profile.gd")
const AR_VIEW_PATH := "res://scripts/fps/ar/fps_ar_view.gd"

const Cs01Profile = preload("res://scripts/fps/cs01/fps_cs01_profile.gd")
const CS01_VIEW_PATH := "res://scripts/fps/cs01/fps_cs01_view.gd"

const SmgProfile = preload("res://scripts/fps/smg/fps_smg_profile.gd")
const SMG_VIEW_PATH := "res://scripts/fps/smg/fps_smg_view.gd"
const SpecialProfile = preload("res://scripts/fps/special/fps_special_profile.gd")
const SPECIAL_VIEW_PATH := "res://scripts/fps/special/fps_special_view.gd"

const PISTOL_VIEW_PATH := "res://scripts/fps/pistol/fps_g17_view.gd"
const PISTOL_V4_PATH := "res://scripts/fps/pistol/fps_pistol_view.gd"
const PistolProfile := preload("res://scripts/fps/pistol/fps_pistol_profile.gd")
const WeaponSpecs = preload("res://scripts/weapons/weapon_data.gd")
const AK47_VIEW_PATH := "res://scripts/fps/ak/fps_ak47_view.gd"
const VIEW_PATH := "res://scripts/fps/ak/fps_ak_v4_view.gd"
const VIEW_FOV := 75.0               # V4 手臂是按 75° 标定的；旧视图相机固定 50°
const LEGACY_FOV := 50.0
const SEED := 20261021
const MOTION_STRENGTH := 0.7         # 视图自带的待机/换弹手部微动强度（COD 基调：收敛一点）
const RELOAD_REWIND := 2.2           # 提交前取消换弹：视图倒放速度 = 换弹倍速 × 2.2
const FALLBACK_PORT_POS := Vector3(0.03, 0.05, -0.09)   # 仅旧视图缺 WPN_EjectionPort 时使用；正式新枪不得依赖
const LEGACY_FLASH_SIZE := Vector3(0.06, 0.06, 0.12)   # Effects.muzzle_flash 的世界侧方块；视图侧焰光接管后把它藏掉
const EFFECTS_PATH := "res://scripts/world/effects.gd"
const SUPPRESSOR_LEN := 0.16         # 视图枪上的消音器长度（米）；火光/曳光起点前移到它的口上
const SUPPRESSOR_R := 0.019
const GdqLayers := preload("res://scripts/fps/exp/fps_gdq_layers.gd")
const GDQ_ENV := "CQB_FPS_GDQ"        # 手感增强层（GDQuest 参照，用户验收通过）默认开启；环境变量 CQB_FPS_GDQ=0 → 启动即关；游戏里按 F9 随时开关做 A/B 对比
const GDQ_RELOAD_MULT := 1.10          # 【实验】开启时换弹倍速再 ×1.10（战术换弹约 1.93s → 1.75s）；GDQuest 手枪换弹整段 1.0s，快出慢收
const BASE_RELOAD_TIME := 2.15       # AR 的 data.reload_time 基准；抑制器等惩罚按比例拉长动画

var wm                # WeaponManager（或测试假对象）
var player
var rig
var view              # 当前槽的 AK V4 或手枪 V4 视图
var weapon            # 被接管的 Weapon
var slot := -1
var sm                # FpsStateMachine
var pipe := Pipe.new()
## 音效出口：Callable(key: String, db: float, pitch: float)；WeaponManager 提供
var sfx := Callable()
## 输入出口：Callable(action: String) -> bool；测试里替换
var input_source := Callable()

var _managed := false
var _dead := false
var _profile: Dictionary = {}
var _reload_speed := Profiles.AK_RELOAD_SPEED
var _reload_action_rate := 1.0
var _serial := 0
var _throw_kind := "flash"
var _fire_latch := false
var _last_hp := 0.0
var _hud: Node = null
var _hud_t := 0.0
var _bus_connected := false
var _view_end_pending := false     # 状态机已结束换弹，等视图把最后一帧（reload_end）播完
var fx                              # 视图侧枪口效果（fps_muzzle_fx.gd）
var hurt                            # 受击画面层（fps_hurt_fx.gd）；不依赖是否接管，挨打就有画面
var hitmark                         # 命中标记（fps_hit_marker.gd）；接管期间替换 HUD 的旧 X
var hurt_intensity := 1.0           # 设置项：受击画面强度 0..1（0 = 全关）
var _was_dead := false
var gdq_on := false                 # 手感增强层（GDQuest 参照）是否开启（默认开，_ready 里按环境变量决定）（见 fps_gdq_layers.gd）
var _gdq                            # 实验层实例（关闭时仍保留，避免反复分配）
var _gdq_pending := false           # 开关切换时正在做动作 → 等动作结束再改换弹节奏
var _look_yaw := 0.0
var _look_pitch := 0.0
var _look_init := false
var hide_legacy_flash := true       # 藏掉旧的世界侧枪口焰方块（旧灯光保留）
var suppressor: Node3D              # 视图枪口的消音器模型（装了才显示）
var _bolt: Node3D                   # 视图枪上的拉机柄
var _bolt_rest := Vector3.ZERO
var _bolt_t := 1.0e9
var _slots := {} # Per-slot presentation cache; one active machine, pipe and feedback owner.
var _view_fov := VIEW_FOV
const KNIFE_VIEW_PATH := "res://scripts/fps/knife/fps_knife_view.gd"
const KnifeProfile = preload("res://scripts/fps/knife/fps_knife_profile.gd")

## 视图路由表：WeaponData.view_family → 视图脚本（P4-2 M2 显式化）。
## 原先是 id 名单 + model_kind 的嵌套三元兜底：ak/scar_l 靠「都不是」落进
## AK 视图，新步枪也会无声继承——现每把枪在数据表里显式声明视图族，
## 未知族回落 VIEW_PATH（与旧兜底同一落点）。m870 不经此表（专属导演）。
const VIEW_BY_FAMILY := {
    "mp5": "res://scripts/fps/mp5/view.gd",
    "m4a1": "res://scripts/fps/m4a1/view.gd",
    "ak": VIEW_PATH, "ar": AR_VIEW_PATH, "cs01": CS01_VIEW_PATH,
    "smg": SMG_VIEW_PATH, "special": SPECIAL_VIEW_PATH,
    "pistol": PISTOL_VIEW_PATH, "knife": KNIFE_VIEW_PATH,
}

static func _view_path(family: String) -> String:
    if family == "pistol" and OS.get_environment("CQB_PISTOL_V4") == "1":
        return PISTOL_V4_PATH
    return String(VIEW_BY_FAMILY.get(family, VIEW_PATH))

func has_slot(index: int) -> bool:
    return _slots.has(index)

func _is_cs01() -> bool:
    return weapon != null and "id" in weapon.data and String(weapon.data.id) == "cs01"

func _uses_internal_tracks() -> bool:
    return weapon != null and "id" in weapon.data and String(weapon.data.id) in ["m4a1", "mp5"]

func _is_ar() -> bool:
    return weapon != null and "id" in weapon.data and String(weapon.data.id) in ["ar15", "ar_longrail", "br01", "qbz", "m4a1"]

func _is_smg() -> bool:
    return weapon != null and not _is_cs01() and String(weapon.data.model_kind) == "smg"

func _is_special() -> bool:
    return weapon != null and String(weapon.data.model_kind) in ["sawed", "launcher"]


func _is_ak47() -> bool:
    # SCAR-L and the isolated V4 labs share the old AK family route.
    return view != null and view.has_method("ak47_profile")

func _snapshot_reload() -> bool:
    return _is_ak47() or _is_cs01() or _is_ar() or _is_smg() or _is_special()

func _snapshot_profile(feel_mult: float = 1.0) -> Dictionary:
    if _is_ak47():
        return view.ak47_profile(weapon.data, feel_mult)
    if _uses_internal_tracks():
        var track = MP5Profile if weapon.data.id == "mp5" else M4Profile
        return track.make(weapon.data, feel_mult)
    if _is_special():
        return SpecialProfile.make(weapon.data, feel_mult)
    if _is_smg():
        return SmgProfile.make(weapon.data, feel_mult)
    return ArProfile.make(weapon.data, feel_mult) if _is_ar() else Cs01Profile.make(weapon.data, feel_mult)

func _charge_key() -> String:
    if _is_ak47():
        return "ak47_needs_charge"
    if _is_special():
        return "special_needs_charge"
    if _is_smg():
        return "mp5_needs_charge" if "id" in weapon.data and weapon.data.id == "mp5" else "vk9_needs_charge"
    return "ar_needs_charge" if _is_ar() else "cs01_needs_charge"

func _is_knife() -> bool:
    return weapon != null and String(weapon.data.model_kind) == "knife"



func _init() -> void:
    process_priority = 300


## 装配步枪/手枪可用视图；其它槽保持旧路径。factory 参数仅供隔离测试。
func setup(p_wm, p_player, p_rig, view_factory: Callable = Callable(), pistol_factory: Callable = Callable()) -> bool:
    wm = p_wm
    player = p_player
    rig = p_rig
    slot = -1
    for i in wm.weapons.size():
        var d = wm.weapons[i].data
        if String(d.model_kind) in ["rifle", "smg", "sawed", "launcher"]:
            slot = i
            break
    if slot < 0:
        if not view_factory.is_valid():
            for i in wm.weapons.size():
                if String(wm.weapons[i].data.model_kind) in ["pistol", "knife"]:
                    slot = i
                    break
        if slot < 0:
            return false
    weapon = wm.weapons[slot]
    var v
    if view_factory.is_valid():
        v = view_factory.call()
    else:
        var path := _view_path(String(weapon.data.view_family))
        if "id" in weapon.data and WeaponSpecs.classic_ak(String(weapon.data.id)):
            path = AK47_VIEW_PATH
        var script = load(path)
        if script == null:
            return false
        v = script.new()
        if path == AK47_VIEW_PATH:
            if "optic" in weapon.data:
                v.optic_kind = weapon.data.optic
            v.flashlight = "flash_mounted" in weapon.data and weapon.data.flash_mounted
        if String(weapon.data.view_family) == "special" and "family" in v:
            v.family = String(weapon.data.id)
        if String(weapon.data.view_family) == "ar" and "family" in v:
            # 视图数据驱动：family 就是 realism_v1 下的素材目录名，
            # 只有真正另开了一套美术的 id 才需要离开默认的 "ar"。
            var art := String(weapon.data.id)
            v.family = art if art in ["br01", "qbz"] else "ar"
        if String(weapon.data.view_family) == "ar" and "gun_id" in v:
            # 逐枪演出数据按 id 选：视图据此开自己的专属时间轴（AR 家族四枪）。
            v.gun_id = String(weapon.data.id)
        if String(weapon.data.view_family) in ["cs01", "smg"] and "gun_id" in v:
            # 同 ar 口径：cs01 / vk9 视图据此开各自的专属时间轴。
            v.gun_id = String(weapon.data.id)
        if _is_ar() and "optic_id" in v and OS.get_environment("CQB_AR_OPTIC") != "":
            v.optic_id = OS.get_environment("CQB_AR_OPTIC")
        if _is_cs01() and OS.get_environment("CQB_CS01_OPTIC") != "":
            v.optic_id = OS.get_environment("CQB_CS01_OPTIC")
    if v == null:
        return false
    v.automatic = false              # 视图自己的“按键换弹/ADS”演示输入关掉，全部由导演驱动
    v.camera = rig.vm_cam
    if "motion_strength" in v:
        v.motion_strength = MOTION_STRENGTH
    if "frame_data" in v:
        # AK 家族画框数据（缩放/前移，画框契约）：须在 add_child 触发视图 _ready 前写入。
        v.frame_data = Profiles.ak().get("frame", {})
    rig.holder.add_child(v)
    if String(v.failure) != "":
        push_warning("FpsDirector: 视图装配失败，回退旧路径：%s" % String(v.failure))
        rig.holder.remove_child(v)
        v.queue_free()
        return false
    v.visible = false
    view = v
    _rebase_weapon_anchors()
    _build_fx()
    _cache_slot()
    # Additional presentations reuse the same state machine/feedback, never a second director.
    if not view_factory.is_valid() or pistol_factory.is_valid():
        var primary := slot
        for i in wm.weapons.size():
            var kind := String(wm.weapons[i].data.model_kind)
            if i == primary or kind not in ["pistol", "knife", "sawed", "launcher"]:
                continue
            var pv
            if kind in ["sawed", "launcher"]:
                pv = load(SPECIAL_VIEW_PATH).new()
                pv.family = String(wm.weapons[i].data.id)
            else:
                pv = load(KNIFE_VIEW_PATH).new() if kind == "knife" else (pistol_factory.call() if pistol_factory.is_valid() else load(_view_path("pistol")).new())
            pv.automatic = false
            pv.camera = rig.vm_cam
            rig.holder.add_child(pv)
            if not String(pv.failure).is_empty():
                push_warning("FpsDirector: pistol view rejected: " + String(pv.failure))
                rig.holder.remove_child(pv)
                pv.queue_free()
                continue
            pv.visible = false
            slot = i; weapon = wm.weapons[i]; view = pv
            fx = null; suppressor = null; _bolt = null
            _rebase_weapon_anchors(); _build_fx(); _cache_slot()
        _select_slot(primary)
    _build_hurt()
    _build_hit_marker()
    _build_profile()
    _sync_settings(true)
    if player != null and "hp" in player:
        _last_hp = float(player.hp)
    _connect_bus()
    return true


## 枪口火光/曳光起点挂到视图枪的枪口锚点上，抛壳口放到机匣右侧 —— 特效从看得见的那把枪上出来
func _rebase_weapon_anchors() -> void:
    if _is_knife():
        return
    var gun: Node3D = view.weapon
    var muzzle := gun.find_child("WPN_Muzzle", true, false) as Node3D
    if muzzle != null and weapon._muzzle != null:
        weapon._muzzle.reparent(muzzle, false)
        weapon._muzzle.transform = Transform3D.IDENTITY
    var port := gun.find_child("WPN_EjectionPort", true, false) as Node3D
    if port == null:
        port = Node3D.new()
        port.name = "FpsEjectPortFallback"
        gun.add_child(port)
        port.position = FALLBACK_PORT_POS
        push_warning("FpsDirector: view weapon has no WPN_EjectionPort; using legacy fallback")
    weapon._port = port


## 受击画面层：挨打/低血量/死亡的边缘血丝与耳鸣；不依赖是否接管
func _build_hurt() -> void:
    if hurt != null and is_instance_valid(hurt):
        return
    hurt = HurtFx.new()
    add_child(hurt)


func _build_hit_marker() -> void:
    if hitmark != null and is_instance_valid(hitmark):
        return
    hitmark = HitMarker.new()
    add_child(hitmark)


## 命中确认（EventBus.hit_confirmed）：只在接管期间由这里画（其它武器仍走 HUD 原来的 X）。
## 爆头读 Weapon.last_hit_head（同一帧里由弹道写入）；命中音轻、击杀音低一点更“实”。
func _on_hit_confirmed(killed: bool) -> void:
    if not is_managed() or hitmark == null:
        return
    var head := false
    if weapon != null:
        var h = weapon.get("last_hit_head")
        head = h != null and bool(h)
    hitmark.on_hit(killed, head)
    _sfx("hit_marker", -9.0 if killed else -13.0,
        (0.78 if killed else 1.0) * (1.24 if head else 1.0))


## 视图侧开火表现：枪口焰/暖光/余烟挂在视图枪的 WPN_Muzzle 上（与手枪同层），拉机柄找到就随开火往复
func _build_fx() -> void:
    if _is_knife():
        return
    var gun: Node3D = view.weapon
    var muzzle := gun.find_child("WPN_Muzzle", true, false) as Node3D
    if muzzle != null:
        fx = MuzzleFx.new()
        fx.name = "FpsMuzzleFx"
        muzzle.add_child(fx)
        fx.compact = view.has_method("configure_pistol")
        fx.setup(_vm_layers(gun))
    _apply_suppressor()
    _bolt = null if _snapshot_reload() or view.has_method("sync_state") else gun.find_child("WPN_ChargeHandle", true, false) as Node3D
    if _bolt != null:
        _bolt_rest = _bolt.position


## 消音器：weapon.data.suppressed 为真时在视图枪口套一根消音器（圆柱 + 端盖），
## 视图焰光切到“无火光只冒淡烟”，火光/曳光起点（weapon._muzzle）一起前移到消音器口。
func _apply_suppressor() -> void:
    if _is_knife():
        return
    var gun: Node3D = view.weapon
    var muzzle := gun.find_child("WPN_Muzzle", true, false) as Node3D
    if muzzle == null:
        return
    var on := _is_suppressed()
    var tip := Vector3.ZERO
    if view.has_method("configure_pistol"):
        # Authored devices own their mesh and provide the exit point in muzzle space.
        tip = view.configure_pistol(weapon.data, on)
        if "fps_shot_fx" in weapon:
            weapon.fps_shot_fx = "p17_sd" if on else "p17_fire"
    else:
        if on and suppressor == null:
            suppressor = make_suppressor(_vm_layers(gun))
            muzzle.add_child(suppressor)
        if suppressor != null:
            suppressor.visible = on
        tip = Vector3(0, 0, -SUPPRESSOR_LEN) if on else Vector3.ZERO
    if fx != null:
        fx.suppressed = on
        fx.position = tip
    if weapon._muzzle != null and weapon._muzzle.get_parent() == muzzle:
        weapon._muzzle.position = tip


func _is_suppressed() -> bool:
    var d = weapon.data if weapon != null else null
    if d == null:
        return false
    var v = d.get("suppressed")
    return v != null and bool(v)


static func make_suppressor(layers: int) -> Node3D:
    var root := Node3D.new()
    root.name = "FpsSuppressor"
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.075, 0.075, 0.08)
    mat.metallic = 0.55
    mat.roughness = 0.42
    var cap_mat := StandardMaterial3D.new()
    cap_mat.albedo_color = Color(0.02, 0.02, 0.022)
    cap_mat.roughness = 0.8
    # [长度, 半径, 中心 z, 材质]：主筒、后端收口（套在枪口上）、前端盖、口内黑洞
    var parts := [
        [SUPPRESSOR_LEN - 0.012, SUPPRESSOR_R, -(SUPPRESSOR_LEN + 0.012) * 0.5, mat],
        [0.018, SUPPRESSOR_R * 0.72, 0.004, mat],
        [0.006, SUPPRESSOR_R * 0.92, -SUPPRESSOR_LEN + 0.003, mat],
        [0.002, SUPPRESSOR_R * 0.35, -SUPPRESSOR_LEN - 0.0005, cap_mat],
    ]
    for p in parts:
        var c := CylinderMesh.new()
        c.height = float(p[0])
        c.top_radius = float(p[1])
        c.bottom_radius = float(p[1])
        c.radial_segments = 20
        c.rings = 1
        var mi := MeshInstance3D.new()
        mi.mesh = c
        mi.material_override = p[3]
        mi.layers = layers
        mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        mi.rotation.x = PI * 0.5
        mi.position = Vector3(0, 0, float(p[2]))
        root.add_child(mi)
    return root


## 视图枪网格所在的渲染层（取第一个网格；找不到用 1）
func _vm_layers(root: Node) -> int:
    for n in root.find_children("*", "VisualInstance3D", true, false):
        return int((n as VisualInstance3D).layers)
    return 1


func _build_profile() -> void:
    var d = weapon.data
    pipe.presentation_poses = {}
    pipe.handling = pipe.HANDLING.get(String(d.id) if "id" in d else "",Vector3.ZERO)
    if _snapshot_reload():
        _profile = _snapshot_profile(GDQ_RELOAD_MULT if _is_ak47() and gdq_on else 1.0)
        if _is_ak47():
            pipe.presentation_poses = {"authored_actions": true}
        elif _uses_internal_tracks():
            pipe.presentation_poses = {"internal_draw_inspect": true}
        view.profile = _profile
        _reload_speed = 1.0
        _view_fov = float(_profile.view_fov)
        return
    if _is_knife():
        _profile = KnifeProfile.make()
        pipe.presentation_poses = _profile.presentation_poses
        _reload_speed = 1.0
        _view_fov = float(_profile.view_fov)
        return
    if view.has_method("sync_state"):
        _profile = PistolProfile.make()
        if view.has_method("inspection_action"):
            _profile.presentation_poses["baked_pistol"] = true
            _profile.inspect = view.inspection_action(false)
        _profile["capacity"] = int(d.mag_size)
        _profile["fire_interval"] = maxf(0.11, 60.0 / maxf(float(d.rpm), 1.0))
        pipe.presentation_poses = _profile.get("presentation_poses", {})
        _reload_speed = 1.0
        _view_fov = float(_profile.view_fov)
        return
    _view_fov = VIEW_FOV
    _profile = Profiles.ak()
    _profile["capacity"] = int(d.mag_size)
    _profile["fire_interval"] = 60.0 / maxf(float(d.rpm), 1.0)
    _profile["auto"] = bool(d.auto_fire)
    _reload_speed = Profiles.AK_RELOAD_SPEED * BASE_RELOAD_TIME / maxf(float(d.reload_time), 0.3)
    var rd := Profiles.reload_def(_reload_speed)
    _profile["reload_tac"] = rd
    _profile["reload_empty"] = rd


## 【实验】开/关 GDQuest 参照层。关 = 与原来逐位一致（姿态管线 gdq=null、扳机手指 0、换弹倍速还原）。
func set_gdq(on: bool) -> void:
    gdq_on = on
    if _gdq == null:
        _gdq = GdqLayers.new()
    _gdq.reset()
    if pipe != null:
        pipe.gdq = _gdq if on else null
        pipe.feel = pipe.gdq_gain if on else 0.0
    if view != null and not on and "trigger_pull" in view:
        view.trigger_pull = 0.0
    _gdq_pending = true
    _apply_gdq_profile()
    print("FpsDirector: GDQuest 参照层 ", "开" if on else "关")


## 设置项（GameState.fps_feel / hurt_fx：0 关 / 1 减弱 / 2 标准）→ 增强层开关与强度、受击画面强度。
## 只在设置值变化时动作（F9 / 环境变量不被每帧覆盖）；没有 GameState（测试桩）时保持默认。
const LEVEL_GAIN := [0.0, 0.5, 1.0]
var _seen_feel := -1
var _seen_hurt := -1
func _sync_settings(first: bool = false) -> void:
    var gs := get_node_or_null("/root/GameState") if is_inside_tree() else null
    var fl := int(gs.fps_feel) if gs != null and "fps_feel" in gs else 2
    var hl := int(gs.hurt_fx) if gs != null and "hurt_fx" in gs else 2
    apply_levels(fl, hl, first and OS.get_environment(GDQ_ENV) == "0")


## 把设置档位落到管线：fl 手感 0/1/2、hl 受击画面 0/1/2；env_off = 环境变量要求启动即关。
func apply_levels(fl: int, hl: int, env_off: bool = false) -> void:
    fl = clampi(fl, 0, 2)
    hl = clampi(hl, 0, 2)
    if fl != _seen_feel:
        _seen_feel = fl
        pipe.gdq_gain = float(LEVEL_GAIN[fl])
        var want := fl > 0 and not env_off
        pipe.feel = pipe.gdq_gain if want else 0.0
        if want != gdq_on or _gdq == null:
            set_gdq(want)
    if hl != _seen_hurt:
        _seen_hurt = hl
        hurt_intensity = float(LEVEL_GAIN[hl])


func _apply_gdq_profile() -> void:
    if _profile.is_empty() or weapon == null or view.has_method("sync_state"):
        _gdq_pending = false
        return
    if sm != null and int(sm.snapshot().get("action", 0)) != 0:
        return                           # 动作中不改节奏，动作结束后在 tick 里补上
    _gdq_pending = false
    if _snapshot_reload():
        var fresh := _snapshot_profile(GDQ_RELOAD_MULT if gdq_on else 1.0)
        _profile["reload_tac"] = fresh.reload_tac
        _profile["reload_empty"] = fresh.reload_empty
        _profile["reload_charge"] = fresh.reload_charge
        view.profile = _profile
        return
    var d = weapon.data
    _reload_speed = Profiles.AK_RELOAD_SPEED * BASE_RELOAD_TIME / maxf(float(d.reload_time), 0.3)
    if gdq_on:
        _reload_speed *= GDQ_RELOAD_MULT
    var rd := Profiles.reload_def(_reload_speed)
    _profile["reload_tac"] = rd
    _profile["reload_empty"] = rd


func _connect_bus() -> void:
    if _bus_connected:
        return
    var tree := get_tree() if is_inside_tree() else null
    var bus: Node = tree.root.get_node_or_null("EventBus") if tree != null else null
    if bus != null and bus.has_signal("player_damaged"):
        bus.connect("player_damaged", _on_player_damaged)
        if bus.has_signal("hit_confirmed"):
            bus.connect("hit_confirmed", _on_hit_confirmed)
        _bus_connected = true


# ============================================================
#  对 WeaponManager 的入口
# ============================================================

func active_view_fov() -> float:
    return _view_fov


func is_managed() -> bool:
    return _managed and not _dead


## 当前武器变化后由 WeaponManager 调用：已缓存槽接管，未接入槽释放。
func on_weapon_changed() -> void:
    var target := int(wm.current_index)
    if target != slot:
        _leave()
        if _slots.has(target):
            _select_slot(target)
            _build_profile()
    if target == slot and not _dead:
        _enter()
    else:
        _leave()


func set_dead(v: bool) -> void:
    if v == _dead:
        return
    _dead = v
    if v:
        # A partially closed action survives a swap, never a fresh life/loadout.
        for cached in _slots.values():
            if cached.view.has_method("ak47_profile"):
                cached.weapon.remove_meta("ak47_needs_charge")
        if sm != null and not sm.dead:
            sm.die()
        _leave()
    else:
        on_weapon_changed()


## 输入：接管期间消费 开火/换弹/投掷；切枪与近战不在这里（见 try_switch / on_melee）。返回 true = 已消费
func handle_input(event: InputEvent) -> bool:
    if not is_managed():
        return false
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
        set_gdq(not gdq_on)
        return true
    # 检视对全部托管枪开放（原先只接匕首：状态机与各枪 profile 的 inspect
    # 时长早就定义好了，生产输入没接通，其余 10 把枪按 I 无反应——P4-2 F2）。
    # I also toggles night vision on default bindings. K is an alternate inspect key for these views.
    if _uses_internal_tracks() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_K:
        sm.request(&"inspect")
        return true
    if InputMap.has_action("inspect_weapon") and event.is_action_pressed("inspect_weapon"):
        if view.has_method("inspection_action") and sm.can_request(&"inspect") == "":
            var quick: bool = event is InputEventWithModifiers and event.alt_pressed
            sm.profile.inspect = view.inspection_action(quick)
        sm.request(&"inspect")
        return true
    if event.is_action_pressed("fire"):
        _fire_latch = true
        return true
    if event.is_action_pressed("reload"):
        sm.request(&"reload")
        return true
    if event.is_action_pressed("throw_flash"):
        _request_throw("flash")
        return true
    if event.is_action_pressed("throw_frag"):
        _request_throw("frag")
        return true
    return false


## 切枪请求交给状态机（收枪 → swap → 拔枪）。接管期间总是消费。
func try_switch(index: int) -> bool:
    if not is_managed():
        return false
    if index < 0 or index >= wm.weapons.size() or index == wm.current_index:
        return true
    sm.request(&"switch", index)
    return true


func on_interact() -> bool:
    # The player already resolved the world interaction. Don't queue a stale hand gesture.
    if not is_managed() or not pipe.presentation_poses.get("baked_pistol", false):
        return false
    return sm.can_request(&"interact") == "" and sm.request(&"interact")


func on_melee() -> bool:
    if not is_managed():
        return false
    sm.request(&"melee")
    return true


func _request_throw(kind: String) -> void:
    var left: int = int(wm.flash_count) if kind == "flash" else int(wm.frag_count)
    if left <= 0:
        return
    _throw_kind = kind
    sm.request(&"throw")


# ============================================================
#  接管 / 释放
# ============================================================

func _enter() -> void:
    _managed = true
    weapon.set("fps_managed", true)     # P4 复检：托管期旧 rig 后坐不再叠加；set 对桩武器静默 no-op
    weapon.visible = false
    view.visible = true
    if view.has_method("enter"):
        view.enter(int(weapon.ammo_in_mag))
    elif float(view.rate) != 0.0 or bool(view.pending_begin):
        view.reset_demo()
    rig.vm_cam.fov = _view_fov
    _apply_suppressor()
    if pipe.presentation_poses.get("baked_pistol", false):
        var sd := _is_suppressed()
        pipe.handling = PistolProfile.G17_HANDLING_SD if sd else PistolProfile.G17_HANDLING
        pipe.presentation_poses["tuck_scale"] = 0.84 if sd else 0.56
        pipe.presentation_poses["near_start"] = 0.24 if sd else 0.62
    pipe.reset(not pipe.presentation_poses.get("baked_pistol", false) and not _is_ak47() and not _uses_internal_tracks())
    _serial += 1
    _new_machine()
    sm.slot = slot
    sm.start_draw()
    view.transform = pipe.xf
    if pipe.presentation_poses.get("baked_pistol", false):
        view.sync_state(0.0, sm.snapshot(), int(weapon.ammo_in_mag))
    elif _is_ak47():
        view.sync_fps_snapshot(sm.snapshot(), 0.0)
    elif _uses_internal_tracks():
        # The internal draw track must start below frame even on the swap tick.
        view.locked = view.ammo == 0 or bool(weapon.get_meta(_charge_key(), false))
        view.sync_fps_snapshot(sm.snapshot(), 0.0)
    else:
        view.sample(0.0)


func _leave() -> void:
    if not _managed:
        return
    if sm != null and sm.action != Machine.Action.NONE:
        sm._cancel(&"leave")
    if view != null and view.has_method("cancel_action"):
        view.cancel_action(false)
    _managed = false
    weapon.set("fps_managed", false)
    if "fps_shot_fx" in weapon:
        weapon.fps_shot_fx = ""
    if fx != null:
        fx.reset()
    if hitmark != null:
        hitmark.reset()
    _bolt_t = 1.0e9
    if _bolt != null and is_instance_valid(_bolt):
        _bolt.position = _bolt_rest
    if view != null:
        if _snapshot_reload():
            weapon.is_reloading = false
            view.reset_demo()
        view.visible = false
    if rig != null and rig.vm_cam != null:
        rig.vm_cam.fov = LEGACY_FOV


func _new_machine() -> void:
    if sm != null and sm.event_emitted.is_connected(_on_event):
        sm.event_emitted.disconnect(_on_event)
    sm = Machine.new(_profile, SEED + _serial)
    sm.action_speed_query = _action_speed
    sm.mag_query = func() -> int: return int(weapon.ammo_in_mag)
    sm.reserve_query = func() -> int: return int(weapon.reserve_rounds())
    if _snapshot_reload():
        sm.charge_query = func() -> bool: return bool(weapon.get_meta(_charge_key(), false))
    sm.event_emitted.connect(_on_event)


# ============================================================
#  每帧
# ============================================================

func tick(delta: float) -> void:
    if not is_managed():
        return
    _sync_settings()
    var vel: Vector3 = player.velocity
    var inp := {
        "on_floor": player.is_on_floor(),
        "speed": Vector2(vel.x, vel.z).length(),
        "vy": vel.y,
        "sprint": bool(player.get("_sprinting")),
        "crouch": player.is_crouched() if player.has_method("is_crouched") else false,
        "ads": _pressed("aim"),
        "ads_speed_scale": wm.ads_speed_scale if "ads_speed_scale" in wm else 1.0,
        "fire": _pressed("fire") or _fire_latch,
    }
    _fire_latch = false
    # Empty clicks still go through the FSM's dry-fire / auto-reload path.
    if view.has_method("fire_ready") and not view.fire_ready() and weapon.ammo_in_mag > 0:
        inp["fire"] = false
    var baked: bool = pipe.presentation_poses.get("baked_pistol", false)
    # Decay the previous flash before firing. A long render frame must still show a new shot.
    if baked:
        _tick_fx(delta)
    var frame_machine = sm
    var evs: Array = sm.step(delta, inp)
    if not _managed or frame_machine != sm:
        return                       # 本帧状态机切枪生效，已释放
    var snap: Dictionary = sm.snapshot()
    _drive_hand_action(snap)
    if not baked:
        _tick_fx(delta)
    if _gdq_pending:
        _apply_gdq_profile()
    if "long_gun_clearance" in player: snap["clearance"] = player.long_gun_clearance
    view.transform = pipe.step(delta, snap, _motion(delta, inp), evs)
    if gdq_on and _gdq != null and "trigger_pull" in view:
        view.trigger_pull = float(_gdq.trigger)
    var ads := float(sm.ads)
    if _snapshot_reload():
        if _uses_internal_tracks():
            view.ammo = int(weapon.ammo_in_mag)
            view.locked = view.ammo == 0 or bool(weapon.get_meta(_charge_key(),false))
            view.spare = int(weapon.mags.max()) if not weapon.mags.is_empty() else 0
        view.sync_fps_snapshot(snap, delta)
    elif view.has_method("sync_state"):
        var latched: bool = baked and view.needs_release
        view.sync_state(delta, snap, int(weapon.ammo_in_mag))
        if latched and not view.needs_release:
            _pistol_sound("slide_release")
    elif float(view.rate) != 0.0:
        view.advance(delta * _reload_action_rate)
        if _view_end_pending:
            _view_end_pending = false
            if float(view.rate) != 0.0:
                _view_reload_stop()     # 兜底：状态机已收尾而视图没走完，别让它悬着
        if ads > 0.001:
            # 视图换弹时间轴内部按腰射摆姿态；状态机的 ADS 还没放完的那几帧在这里补回去，避免瞄具突然弹开
            view._pose(ads, float(view.reload_t) if float(view.rate) != 0.0 else 0.0)
    else:
        view.motion_clock = float(view.motion_clock) + delta
        view.sample(ads)
    wm.ads_amount = ads
    if wm.vm != null:
        wm.vm.ads_t = ads


## 姿态管线的运动输入。yaw_rate/pitch_rate 取玩家“鼠标视角”的变化率（不含后坐，后坐已有自己的弹簧）；
## 单位 °/s，夹在 ±900 防止传送/重置产生尖峰。只给实验层用，原管线忽略多余键。
func _motion(delta: float, inp: Dictionary) -> Dictionary:
    var m := {"speed": float(inp["speed"]), "vy": float(inp.get("vy", 0.0))}
    if player != null and "_yaw" in player and "_pitch" in player and delta > 1.0e-5:
        var y := rad_to_deg(float(player._yaw))
        var p := rad_to_deg(float(player._pitch))
        if _look_init:
            m["yaw_rate"] = clampf(wrapf(y - _look_yaw, -180.0, 180.0) / delta, -900.0, 900.0)
            m["pitch_rate"] = clampf((p - _look_pitch) / delta, -900.0, 900.0)
        _look_yaw = y
        _look_pitch = p
        _look_init = true
    return m


## 手部动作叠加（P2.5 W4）：投掷/互动/检视时把动作与进度交给视图，由视图的 fps_hand_action.gd 改手的 IK 目标；
## 其它状态（含换弹）写空字典 = 不介入
func _drive_hand_action(snap: Dictionary) -> void:
    var a := int(snap.get("action", 0))
    if a == HandAction.A_THROW or a == HandAction.A_INTERACT or a == HandAction.A_INSPECT:
        view.hand_action = {"a": a, "p": float(snap.get("action_p", 0.0))}
        if a == HandAction.A_THROW:
            view.prop_kind = _throw_kind
    elif not view.hand_action.is_empty():
        view.hand_action = {}


func _pressed(action: String) -> bool:
    # Explicit test input injection is not a production input path.
    if input_source.is_valid():
        return bool(input_source.call(action))
    if action == "aim":
        return player.aim_requested()
    return Input.is_action_pressed(action)


func _action_speed(action: int) -> float:
    var scale := 1.0
    if _is_reload(action) and "reload_time_scale" in weapon:
        scale = float(weapon.reload_time_scale)
    elif action in [Machine.Action.DRAW, Machine.Action.HOLSTER] and "swap_time_scale" in wm:
        scale = float(wm.swap_time_scale)
    return 1.0 / maxf(scale, 0.01) if is_finite(scale) else 1.0


## Hot loadout replacement must retire holder-owned views as well as this node.
func dispose() -> void:
    _leave()
    if sm != null:
        if sm.event_emitted.is_connected(_on_event):
            sm.event_emitted.disconnect(_on_event)
        sm.action_speed_query = Callable()
        sm.mag_query = Callable()
        sm.reserve_query = Callable()
        sm.charge_query = Callable()
    for cached in _slots.values():
        if is_instance_valid(cached.view):
            cached.view.queue_free()
    _slots.clear()
    _fire_latch = false


## 准星红点：视图自带真实红点瞄具，HUD 那颗 2D 点在接管期间隐藏（临时手段，P6 重写 HUD 时换成正式接口）
func _process(delta: float) -> void:
    _tick_hurt(delta)
    if hitmark != null:
        hitmark.tick(delta)
    if not is_managed() or not is_inside_tree():
        return
    _hud_t -= delta
    if (_hud == null or not is_instance_valid(_hud)) and _hud_t <= 0.0:
        _hud_t = 1.0
        _hud = _find_hud()
    if _hud != null and is_instance_valid(_hud):
        for key in ["_ch_dot", "_ch_glow"]:
            var n = _hud.get(key)
            if n != null:
                n.visible = false
        var hm = _hud.get("_hm")            # HUD 旧命中 X：由 FpsHitMarker 接替
        if hm is Array:
            for r in hm:
                if r is CanvasItem:
                    (r as CanvasItem).visible = false


func _find_hud() -> Node:
    for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
        if "_ch_dot" in n:
            return n
    return null


# ============================================================
#  状态机事件 → 旧系统
# ============================================================

func _is_reload(a: int) -> bool:
    return a == Machine.Action.RELOAD_TAC or a == Machine.Action.RELOAD_EMPTY


func _on_event(event_name: StringName, data: Dictionary) -> void:
    match event_name:
        &"shot":
            _on_shot(data)
        &"dry_fire":
            _sfx("dry_fire", -10.0, 1.0)
        &"action_started":
            var a := int(data.get("action", 0))
            if _is_reload(a):
                _begin_view_reload()
            elif a == Machine.Action.THROW and view.has_method("sync_state"):
                _sfx("throw_pin", -12.0, 1.0)
            elif a == Machine.Action.MELEE and _is_knife():
                _sfx("melee_swing", -12.0, 0.95 + 0.07 * int(sm.snapshot().combo_stage))
            elif a == Machine.Action.HOLSTER:
                _sfx("reload_click", -18.0, 1.0)
        &"reload_commit":
            weapon._finish_reload()
            if view.has_method("commit_reload"):
                view.commit_reload(int(weapon.ammo_in_mag))
        &"action_cancelled":
            if _is_reload(int(data.get("action", 0))):
                _cancel_view_reload(bool(data.get("committed", false)))
            elif data.action == Machine.Action.INSPECT and pipe.presentation_poses.get("baked_pistol", false):
                # A check interrupted while open still closes, but its future markers are gone.
                if data.reason in [&"ads", &"sprint", &"move"] and not view.components.locked \
                        and view.slide.position.z > 0.012 and view.clip_time < sm.profile.inspect.markers.get("return_slide", 0.0):
                    _sfx("p17_return", -14.0, 1.0)
        &"action_finished":
            if _is_reload(int(data.get("action", 0))):
                _end_view_reload()
        &"marker":
            if _is_knife() and String(data.get("marker", "")) == "knife_hit":
                if weapon.has_method("commit_knife_hit"):
                    weapon.commit_knife_hit(int(data.stage), "%s:%s" % [_serial, int(data.attack_id)])
            else:
                _on_marker(int(data.get("action", 0)), String(data.get("marker", "")))
        &"swap":
            wm._commit_switch(int(data.get("slot", slot)))


## 开火：照旧让 Weapon 打出这一发（弹道/弹药/枪声/弹着点），然后在视图侧补上这一发的“手感”：
##   相机后坐换成固定图案（Weapon 已经加进去的随机量先扣掉，再补图案值）、视图焰光/余烟、拉机柄往复。
##   只有真的打出子弹（弹匣数减少）才触发，空仓/换弹中不闪。
func _on_shot(data: Dictionary) -> void:
    weapon._fire_cd = 0.0
    var ammo0 = weapon.get("ammo_in_mag")
    var r0: Variant = _recoil_read()
    var root := _fx_root()
    var n0 := root.get_child_count() if root != null else 0
    wm._try_shoot()
    var ammo1 = weapon.get("ammo_in_mag")
    if ammo0 != null and ammo1 != null and int(ammo1) >= int(ammo0):
        if pipe.presentation_poses.get("baked_pistol", false):
            data["rejected"] = true
        return
    if view.has_method("confirmed_shot"):
        view.confirmed_shot(int(ammo1))
    var jitter: Vector2 = data.get("jitter", Vector2.ZERO)
    _retarget_recoil(int(data.get("index", 0)), jitter, r0)
    if fx != null:
        fx.fire(jitter, float(sm.ads))
    _bolt_t = 0.0
    if _snapshot_reload():
        if not _is_special() and int(ammo1) == 0: weapon.set_meta(_charge_key(), true)
        view.on_fire_event()
    if hide_legacy_flash and root != null:
        _hide_legacy_flash(root, n0)
    var mz := weapon.get("_muzzle") as Node3D
    if is_inside_tree() and mz != null and mz.is_inside_tree():
        isolate_flash_lights(get_tree().get_nodes_in_group("flash_lights"), mz.global_position,
                _vm_layers(view.weapon))


## 玩家当前的后坐累积（度）；不是真玩家（缺字段）返回 null 值标记
func _recoil_read() -> Variant:
    if player == null:
        return null
    var p = player.get("_recoil_pitch")
    var y = player.get("_recoil_yaw")
    if p == null or y == null:
        return null
    return Vector2(rad_to_deg(float(p)), rad_to_deg(float(y)))


func _retarget_recoil(index: int, jitter: Vector2, before: Variant) -> void:
    if before == null or not player.has_method("add_recoil"):
        return
    var d = weapon.data
    var vert = d.get("recoil_vert")
    var horiz = d.get("recoil_horiz")
    if vert == null or horiz == null:
        return
    var after = _recoil_read()
    if after == null:
        return
    var applied: Vector2 = (after as Vector2) - (before as Vector2)
    var want := Recoil.kick(index, jitter, float(vert), float(horiz))
    var fix := Recoil.correction(want, applied)
    player.add_recoil(fix.x, fix.y)


func _fx_root() -> Node:
    if not is_inside_tree():
        return null
    if not ResourceLoader.exists(EFFECTS_PATH):
        return null                  # 没有旧特效脚本（测试/精简工程）：不做清理
    var scr = load(EFFECTS_PATH)
    return scr.root() if scr != null else null


## S6-3「每发只有一个枪口光源」：世界侧焰光灯（Effects 池里那盏，照房间）与视图层暖光（照枪和手）
## 本来会在视图枪上叠两份 —— ViewModelRig 会把所有世界灯的可见层补上视图层。
## 这里把“这一发”的世界灯从视图层摘掉（只照世界），池里其它灯（AI 开火用）把视图层还回去。
## 返回摘掉的盏数。纯节点操作，测试直接喂灯。
static func isolate_flash_lights(lights: Array, muzzle: Vector3, vm_mask: int) -> int:
    var n := 0
    for l in lights:
        var light := l as Light3D
        if light == null or not is_instance_valid(light):
            continue
        var mine := light.visible and light.global_position.distance_to(muzzle) < 0.05
        if mine:
            light.light_cull_mask = light.light_cull_mask & ~vm_mask
            n += 1
        else:
            light.light_cull_mask = light.light_cull_mask | vm_mask
    return n


func _hide_legacy_flash(root: Node, from_child: int) -> void:
    for i in range(from_child, root.get_child_count()):
        var n := root.get_child(i) as MeshInstance3D
        if n != null and n.mesh is BoxMesh and ((n.mesh as BoxMesh).size - LEGACY_FLASH_SIZE).length() < 0.001:
            n.visible = false


func _tick_fx(delta: float) -> void:
    if fx != null:
        fx.tick(delta)
    if _bolt != null and is_instance_valid(_bolt):
        if _bolt_t < BoltCycle.TOTAL:
            _bolt_t += delta
            _bolt.position = _bolt_rest + Vector3(0, 0, BoltCycle.offset(_bolt_t))
        elif _bolt.position != _bolt_rest:
            _bolt.position = _bolt_rest


func _pistol_sound(marker: String) -> void:
    var cue: Array = PistolProfile.G17_AUDIO.get(marker, [])
    if not cue.is_empty():
        _sfx(cue[0], cue[1], cue[2])


func _on_marker(a: int, marker: String) -> void:
    if a == Machine.Action.INSPECT and pipe.presentation_poses.get("baked_pistol", false):
        _pistol_sound(marker)
        return
    if _uses_internal_tracks() and a in [Machine.Action.DRAW, Machine.Action.INSPECT]:
        _sfx("reload_click" if marker in ["out", "latch"] else "reload_slide", -15.0, 1.08)
    if _is_reload(a):
        if _snapshot_reload() and marker == "charge_handle":
            weapon.set_meta(_charge_key(), false)
            _sfx("reload_slide", -12.0, 1.05)
        if view.has_method("marker"):
            view.marker(marker, int(weapon.ammo_in_mag))
        if pipe.presentation_poses.get("baked_pistol", false):
            _pistol_sound(marker)
        elif marker in ["mag_release", "lock"]:
            _sfx("reload_click", -14.0, 1.0)
        elif marker == "mag_seat":
            _sfx("reload_slide", -12.0, 1.0)
        elif marker == "slide_release" and view.has_method("sync_state"):
            _sfx("reload_slide", -14.0, 1.1)
    elif a == Machine.Action.THROW and marker == "release":
        # Managed hand clip already reached release; do not start legacy ThrowView.
        if view.has_method("sync_state") and wm.has_method("_release_throw"):
            var remaining: int = int(wm.flash_count) if _throw_kind == "flash" else int(wm.frag_count)
            if remaining > 0:
                wm._release_throw(_throw_kind)
        else:
            wm._throw(_throw_kind) # Test/legacy manager compatibility.


func _sfx(key: String, db: float, pitch: float) -> void:
    if sfx.is_valid():
        sfx.call(key, db, pitch)


# ---- 换弹：状态机管时间与结算，视图管手与弹匣 ----

func _begin_view_reload() -> void:
    _reload_action_rate = sm.action_rate
    # Weapon 的内置换弹计时器让位给状态机：保持“换弹中”状态，由 reload_commit 事件调 _finish_reload
    weapon.is_reloading = true
    weapon._reload_timer = 1.0e6
    weapon._slide_sound_done = true
    if _snapshot_reload():
        if not _is_special() and int(weapon.ammo_in_mag) == 0: weapon.set_meta(_charge_key(), true)
        return
    if view.has_method("begin_reload"):
        view.begin_reload(sm.action == Machine.Action.RELOAD_EMPTY)
        return
    _view_reload_stop()
    var rules = view.rules
    rules.reset()                    # 视图的演示库存每次回到固定初始布局（弹匣外观一致），真实弹药只看 Weapon
    var b: Dictionary = rules.begin()
    if bool(b.get("ok", false)):
        view.attempt = b
        view.pending_begin = false
        view.reload_t = 0.0
        view.rate = _reload_speed
    else:
        push_warning("FpsDirector: 视图换弹未能开始：%s（弹药结算不受影响）" % str(b))


func _cancel_view_reload(committed: bool) -> void:
    if _is_ak47():
        weapon.is_reloading = false
        view.cancel_ak_reload(committed or bool(sm.snapshot().charge_only), _reload_action_rate * RELOAD_REWIND)
        return
    if _snapshot_reload():
        weapon.is_reloading = false
        view.reset_demo()
        return
    if view.has_method("cancel_action"):
        weapon.is_reloading = false
        view.cancel_action(committed)
        return
    if committed:
        _view_reload_stop()          # 已提交：弹匣已经换好，视图直接收尾
        return
    weapon.is_reloading = false      # 未提交：回到换弹前的状态，弹匣原样
    if float(view.rate) > 0.0:
        var r: Dictionary = view.cancel_reload()
        if bool(r.get("ok", false)):
            view.rate = -_reload_speed * RELOAD_REWIND
        else:
            _view_reload_stop()
    else:
        _view_reload_stop()


func _end_view_reload() -> void:
    if _snapshot_reload():
        weapon.is_reloading = false
        return
    if view.has_method("sync_state"):
        return
    # 状态机按 120Hz 量化，可能比视图早结束不到一帧：不当场掐断，让视图在本帧 advance 里走完 reload_end
    if float(view.rate) != 0.0:
        _view_end_pending = true


func _view_reload_stop() -> void:
    if _snapshot_reload():
        view.reset_demo()
        return
    _view_end_pending = false
    view.rate = 0.0
    view.reload_t = 0.0
    view.pending_begin = false
    view.attempt = {}
    view.settle.clear()
    view.rules.reset()


# ---- 受击 ----

func _on_player_damaged(hp: float, from_pos: Vector3) -> void:
    var amount := maxf(_last_hp - hp, 5.0)
    _last_hp = hp
    var dir := Vector2.ZERO
    if from_pos != Vector3.ZERO and player != null and player is Node3D and (player as Node3D).is_inside_tree():
        var rel: Vector3 = (player as Node3D).global_transform.affine_inverse() * from_pos
        dir = Vector2(rel.x, -rel.z).normalized()
    if hurt != null and is_instance_valid(hurt):
        hurt.on_damage(amount, dir)   # 画面层不看是否接管：拿别的武器挨打也要红
    if not is_managed():
        return
    sm.on_damaged(amount, dir)


## 受击画面每帧推进（接管与否都跑）；玩家死亡时血丝拉满
func _tick_hurt(delta: float) -> void:
    if hurt == null or not is_instance_valid(hurt) or player == null or not is_instance_valid(player):
        return
    var dead := bool(player.is_dead) if "is_dead" in player else false
    if dead != _was_dead:
        _was_dead = dead
        hurt.set_dead(dead)
    hurt.model.intensity = hurt_intensity
    hurt.tick(delta, float(player.hp) if "hp" in player else 100.0)


func _cache_slot() -> void:
    _slots[slot] = {"view":view,"weapon":weapon,"fx":fx,"suppressor":suppressor,
        "bolt":_bolt,"bolt_rest":_bolt_rest}


func _select_slot(index: int) -> void:
    var c: Dictionary = _slots[index]
    slot = index; view = c.view; weapon = c.weapon; fx = c.fx
    suppressor = c.suppressor; _bolt = c.bolt; _bolt_rest = c.bolt_rest
    _bolt_t = 1.0e9; _fire_latch = false; _view_end_pending = false
