class_name WeaponData
extends Resource
## 武器参数（纯数据，代码构造，不进编辑器）。

var display_name := "WEAPON"
## 稳定标识：回归与装备面板按它认枪，不再按 `weapons` 数组下标认
## （三槽各选一之后下标会随玩家的选择变）。
var id := "weapon"
## 这把枪属于哪个槽（0 主武器 / 1 破门 / 2 副武器）。
## 以前它只是写了没人读的字段；V5.4 起它是「该落在哪个键位」的真值。
var slot := 0

var auto_fire := false
var rpm := 400.0                 # 每分钟转数
var damage := 25.0
var headshot_mult := 2.2
var limb_mult := 0.45                # 四肢擦伤：打不死的部位，但会打掉士气
var mag_size := 17
var reserve := 68                # 备弹
var reload_time := 1.4
var pellets := 1                  # 霰弹一次 8 丸

var spread_hip_deg := 2.8         # 腰射散布
var spread_ads_deg := 0.35        # 瞄准散布
var recoil_vert := 0.55          # 每发垂直后坐（度）
var recoil_horiz := 0.35         # 水平
var ads_fov := 55.0
var ads_speed_factor := 0.72

## 穿透力：命中物按材质给的"抗性"比较，够就穿过去再打一段（伤害减半）。
## 参考：松木门板 20，石膏内隔墙 26，砖/混凝土/金属 = 拦死。
var penetration := 16.0
## 抑制器：枪声半径 46m → 9m，清房策略完全不同
var suppressed := false
## 出发前能不能装抑制器：破门霰弹枪要的就是那一声响，不给装
var sup_avail := false
## 瞄具是否被枪身固定（自带嵌入光学等）：true 时配置的瞄具不生效、沿用枪身的默认瞄具。
## 这是配件适用性的唯一真值（2026-11-03 P4-2 收口）：原先 weapon_manager 里
## 有一张按 id 写死的强制红点名单，与数据表两处说法，现统一到本字段。
var fixed_optic := false


## 按 id 查配件适用性（菜单置灰、setter 闸门、装配三处共用同一口径）。
## 未知 id 按 make() 的回落枪（ar15）算——反正它也装不上出发面板。
static func suppressor_ok(id: String) -> bool:
    return make(id).sup_avail


static func fixed_optic_of(id: String) -> bool:
    return make(id).fixed_optic
## 低致命弹：命中人体不扣血，直接迫降（走 `Enemy.submit()`，人质则完全不掉血）。
## 执行者在 `Weapon.apply_hit_on_person`（V5.7 片 4）——那里是嫌犯与人质共用的唯一分流口，
## 所以这条规则只有一处定义，不会一头硬一头漏。
var less_lethal := false

const OPTIC_DOT := 0
const OPTIC_SCOPE := 1
const OPTIC_IRON := 2

static func classic_ak(gun_id: String) -> bool:
    return gun_id == "ak" and OS.get_environment("CQB_AK_V4") != "1"

static func optic_name(kind: int) -> String:
    if kind == OPTIC_IRON:
        return "机械瞄具"
    return "三倍镜" if kind == OPTIC_SCOPE else "红点"

## 0 红点、1 三倍镜、2 AK 机械瞄具。
var optic := OPTIC_DOT
## D3 战术侧挂（手电）：装了的光束从枪口出（SpotLight3D 挂 _muzzle 下），
## 开关镜像玩家的 flashlight_on（T 键心智模型不变）；阴影关（影子预算纪律）
var flash_mounted := false

## 装配件。抑制器换来的是安静：代价是枪更长（腰射飘）、换弹要连它一起拆。
## 倍镜换来的是远距离稳：代价是视场窄、贴脸腰射基本没法看。
static func apply_loadout(d: WeaponData, sup: bool, optic_kind: int, flash := false,
        mag: String = "std", stock: String = "std") -> void:
    if d.fixed_optic and d.optic == OPTIC_IRON:
        optic_kind = OPTIC_IRON
    d.optic = optic_kind
    d.flash_mounted = flash
    # 枪匠一期：弹匣管供弹/换弹节奏，枪托管后坐/散布。
    if mag == "extended":
        d.mag_size = int(round(float(d.mag_size) * 1.5))
        d.reload_time += 0.2
    elif mag == "quick":
        d.mag_size = int(round(float(d.mag_size) * 0.85))
        d.reload_time *= 0.8
    if stock == "stable":
        d.spread_ads_deg *= 0.85
        d.recoil_vert *= 0.85
    elif stock == "light":
        d.spread_hip_deg *= 0.9
        d.recoil_vert *= 1.08
    if sup and d.sup_avail:
        d.suppressed = true
        d.spread_hip_deg += 0.5
        d.reload_time += 0.25
    if optic_kind == OPTIC_SCOPE:
        d.ads_fov *= 0.72
        d.spread_ads_deg *= 0.7
        d.spread_hip_deg += 0.4

var sound_key := "pistol_shot"
var loudness := 1.0              # 声音半径倍率（SoundBus 基准 × 这个值）

# viewmodel 局部位置（挂相机下）
var hip_pos := Vector3(0.24, -0.22, -0.46)
var ads_pos := Vector3(0.0, -0.155, -0.34)
var model_kind := "pistol"       # pistol / rifle / shotgun
## FPS 视图族：FpsDirector 按这个字段选第一人称视图（2026-11-03 P4-2 M2）。
## 原先路由靠 id 名单 + 兜底猜测（新步枪会无声落进 AK 视图），现每把枪在
## 自己的工厂里显式声明；可选值与 FpsDirector.VIEW_BY_FAMILY 的键一致。
var view_family := ""


static func make_pistol() -> WeaponData:
    var w := WeaponData.new()
    w.display_name = "P-17 SIDEARM"
    w.id = "p17"
    w.slot = 2
    w.auto_fire = false
    w.rpm = 420.0
    w.damage = 34.0
    w.headshot_mult = 2.6
    w.mag_size = 17
    w.reserve = 68
    w.reload_time = 1.35
    w.spread_hip_deg = 2.2
    w.spread_ads_deg = 0.3
    w.recoil_vert = 0.6
    w.recoil_horiz = 0.3
    w.penetration = 16.0         # 9mm 打不透松木门板，只能贴门框打
    w.sup_avail = true
    w.ads_fov = 60.0
    w.sound_key = "pistol_shot"
    w.loudness = 0.85
    w.hip_pos = Vector3(0.22, -0.2, -0.42)
    w.ads_pos = Vector3(0.0, -0.145, -0.32)
    w.model_kind = "pistol"
    w.view_family = "pistol"
    return w


static func make_rifle() -> WeaponData:
    var w := WeaponData.new()
    w.display_name = "AKM"
    w.id = "ak"
    w.slot = 0
    w.auto_fire = true
    w.rpm = 780.0
    w.damage = 27.0
    w.headshot_mult = 2.0
    w.mag_size = 30
    w.reserve = 90
    w.reload_time = 2.15
    w.spread_hip_deg = 3.2
    w.spread_ads_deg = 0.5
    w.recoil_vert = 0.42
    w.recoil_horiz = 0.28
    w.penetration = 34.0         # 5.56 步枪弹：打穿松木门板和石膏隔墙，打不动砖/混凝土
    w.sup_avail = true
    w.ads_fov = 55.0
    w.sound_key = "rifle_shot"
    w.loudness = 1.0
    w.hip_pos = Vector3(0.24, -0.22, -0.5)
    w.ads_pos = Vector3(0.0, -0.152, -0.36)
    w.model_kind = "rifle"
    w.view_family = "ak"
    return w


static func make_shotgun() -> WeaponData:
    var w := WeaponData.new()
    w.display_name = "M870 BREACHER"
    w.id = "m870"
    w.slot = 1
    w.auto_fire = false
    w.rpm = 68.0
    w.damage = 13.0               # × 8 丸
    w.headshot_mult = 1.5
    w.mag_size = 6
    w.reserve = 24
    w.reload_time = 2.6
    w.pellets = 8
    w.spread_hip_deg = 5.5
    w.spread_ads_deg = 3.2
    w.recoil_vert = 2.4
    w.recoil_horiz = 0.5
    w.penetration = 6.0          # 鹿弹：连薄门板都穿不过去，破门霰弹枪靠的是威力不是穿透
    w.sup_avail = false          # 破门霰弹枪要的就是那一声明响，不给装抑制器
    w.ads_fov = 62.0
    w.sound_key = "shotgun_shot"
    w.loudness = 1.1
    w.hip_pos = Vector3(0.24, -0.22, -0.5)
    w.ads_pos = Vector3(0.0, -0.15, -0.34)
    w.model_kind = "shotgun"
    w.view_family = "m870"   # 实际走 M870 专属导演，不经 FpsDirector 路由
    return w


static func make_realism_shotgun() -> WeaponData:
    var w := make_shotgun()
    w.id = "m870_realism"
    w.display_name = "M870 FIELD"
    return w


# ============================================================
#  V5.4 三把新枪：每一把都占已有槽位，出发前三选一
#  差异化只走「运行期真有人读」的那几维：穿透、声半径、弹丸数、散布、
#  弹匣制、机瞄视场、ADS 机动（`ads_speed_factor` 从这一版起才有人读，见 player.gd）。
#  一律挂现成的红点镜筒，不加机械瞄具立柱（制作人 2026-10-09 的口径）。
# ============================================================

## VK-9 冲锋枪：最安静、最好腰射、端枪最快，但穿不过任何门板。
## 装抑制器后枪声半径 9 × 0.78 = 7.0m，比 AI 主动过来查的 18m 小一大截
## ——「只惊动同一间房」是一句可以被回归证伪的话，不是文案。
static func make_smg() -> WeaponData:
    var w := WeaponData.new()
    w.display_name = "VK-9 SUBGUN"
    w.id = "vk9"
    w.slot = 0
    w.auto_fire = true
    w.rpm = 1050.0
    w.damage = 19.0
    w.headshot_mult = 1.7         # 9mm 弹头轻：点不爆头（躯干 6 发 vs AR 4 发）
    w.mag_size = 32
    w.reserve = 96
    w.reload_time = 1.72
    w.spread_hip_deg = 1.7        # 全场最好的腰射
    w.spread_ads_deg = 0.55
    w.recoil_vert = 0.30          # 上跳小……
    w.recoil_horiz = 0.42         # ……但连射往左右飘
    w.penetration = 12.0          # 穿不过松木门板(20)：想打门后的人只能真把门打开
    w.sup_avail = true
    w.ads_fov = 66.0
    w.ads_speed_factor = 0.86     # 举着枪也走得动
    w.sound_key = "smg_shot"
    w.loudness = 0.78
    w.hip_pos = Vector3(0.22, -0.21, -0.44)
    w.ads_pos = Vector3(0.0, -0.15, -0.30)
    w.model_kind = "smg"
    w.view_family = "smg"
    return w


## M490 短管双管：0.4s 出两发、换弹 1.42s、端枪能走，代价是 2m 之外几乎没杀伤、
## 66.7m 全场知道你的位置（比踹门还响，而且不给装抑制器），而且是误伤人质风险最高的一把。
## 它照样能吃 `pellets > 1` 那条破门规则（打门锁一发开）。
static func make_sawed() -> WeaponData:
    var w := WeaponData.new()
    w.display_name = "M490 SAWED-OFF"
    w.id = "m490"
    w.fixed_optic = true   # 锯短枪管只有照门，固定红点口径（与旧名单一致）
    w.slot = 1
    w.auto_fire = false
    w.rpm = 150.0                 # 双管：两发在 0.4s 内出得完
    w.damage = 13.0               # × 9 丸
    w.headshot_mult = 1.4
    w.limb_mult = 0.5
    w.mag_size = 2                # 一「匣」就是弹巢里那两发
    w.reserve = 16                # 8 巢
    w.reload_time = 1.42          # 折转、丢两发、压两发
    w.pellets = 9
    w.spread_hip_deg = 7.0        # 散布半径 @2m ≈ 0.24m ≈ 躯干半宽：这就是"贴脸"的几何依据
    w.spread_ads_deg = 3.4
    w.recoil_vert = 3.1
    w.recoil_horiz = 0.9
    w.penetration = 4.0           # 连木门板都吃不下，玻璃(5)都勉强
    w.sup_avail = false           # 它要的就是那一声
    w.ads_fov = 70.0
    w.ads_speed_factor = 0.90     # 全场最能边走边举的一把
    w.view_family = "special"
    w.sound_key = "sawed_shot"
    w.loudness = 1.45
    w.hip_pos = Vector3(0.23, -0.2, -0.36)
    w.ads_pos = Vector3(0.0, -0.145, -0.26)
    w.model_kind = "sawed"
    return w


## IR-40 40mm 低致命发射器：五发迫降，人质打不死，能顺着 28° 门缝点名（hitscan，不新增投射物类）。
## 它的"不致命"写在 `less_lethal` 上，读者是 `Weapon.apply_hit_on_person`（V5.7 片 4）：
## 命中嫌犯 → `Enemy.submit()`（不扣血、直接跪地举手，铐走算逮捕）；命中人质 → 什么都不发生。
static func make_launcher() -> WeaponData:
    var w := WeaponData.new()
    w.display_name = "IR-40 LAUNCHER"
    w.id = "ir40"
    w.fixed_optic = true   # 发射器自带提把瞄具，固定红点口径（与旧名单一致）
    w.slot = 2
    w.auto_fire = false
    w.rpm = 110.0                 # 转轮单动：0.55s 一发
    w.damage = 30.0               # 迫降接线前的临时结算值（低致命命中不看它）
    w.headshot_mult = 1.2         # 低致命弹不许藏着处决键：打头也不加伤
    w.limb_mult = 0.6
    w.mag_size = 5                # 弹巢五格，一「匣」就是一巢
    w.reserve = 15                # 3 巢
    w.reload_time = 2.2           # 逐发压巢
    w.spread_hip_deg = 3.4
    w.spread_ads_deg = 1.1        # 40mm 初速低、弹道飘：精度差是它天生的代价，不用新机制表达
    w.recoil_vert = 1.6
    w.recoil_horiz = 0.4
    w.penetration = 8.0           # 玻璃穿得，门板穿不过
    w.sup_avail = false
    w.ads_fov = 62.0
    w.ads_speed_factor = 0.66     # 端着它走路最慢（弹巢沉）
    w.less_lethal = true
    w.sound_key = "40mm_thump"
    w.loudness = 0.75             # "咚"而不是"炸"：六把枪里最安静的一响
    w.hip_pos = Vector3(0.23, -0.21, -0.4)
    w.ads_pos = Vector3(0.0, -0.15, -0.3)
    w.model_kind = "launcher"
    w.view_family = "special"
    return w


# ============================================================
#  枪表：槽位 → 该槽可选的枪，顺序就是装备面板上循环的顺序
# ============================================================

const SLOT_PRIMARY := 0           # 键位 1
const SLOT_BREACH := 1            # 键位 2
const SLOT_SIDEARM := 2           # 键位 3

const CATALOG := [
    {"id": "ak", "slot": SLOT_PRIMARY},
    {"id": "ar15", "slot": SLOT_PRIMARY},
    {"id": "ar_longrail", "slot": SLOT_PRIMARY},
    {"id": "vk9", "slot": SLOT_PRIMARY},
    {"id": "br01", "slot": SLOT_PRIMARY},
    {"id": "qbz", "slot": SLOT_PRIMARY},
    {"id": "scar_l", "slot": SLOT_PRIMARY},
    {"id": "cs01", "slot": SLOT_PRIMARY},
    {"id": "m4a1", "slot": SLOT_PRIMARY},
    {"id": "mp5", "slot": SLOT_PRIMARY},
    {"id": "m870", "slot": SLOT_BREACH},
    {"id": "m870_realism", "slot": SLOT_BREACH},
    {"id": "m490", "slot": SLOT_BREACH},
    {"id": "p17", "slot": SLOT_SIDEARM},
    {"id": "ir40", "slot": SLOT_SIDEARM},
]

## 默认装备＝制作人已经实机验过的那三把，一个字不改（回归里有契约断言钉着）。
const DEFAULT_LOADOUT := ["ak", "m870", "p17"]
## 带几把枪 = 几个槽。三槽各选一（键位仍是 1/2/3）：加枪不改背包大小，
## 改的是"每个槽装什么"，于是"带哪把"才变成一个真决策。
const SLOT_COUNT := 3


static func ids_for_slot(slot: int) -> Array[String]:
    var out: Array[String] = []
    for e in CATALOG:
        if int(e["slot"]) == slot:
            out.append(String(e["id"]))
    return out


static func slot_of(id: String) -> int:
    for e in CATALOG:
        if String(e["id"]) == id:
            return int(e["slot"])
    return -1


## 存档是明文可改的：读到不存在的 id 不能崩、也不能变成"手里没枪"，回落该槽默认那把。
## 未知 id 的回落约定（全游戏三处，写在这里免得各处猜）：
## make(未知) → ar15；GameState.gun_id(非法) → 该槽首把；cycle_gun 补位 → ar15。
## 三处都是「给一把能打的枪、别让流程崩」，语义一致、落点按调用层不同。
static func make(id: String) -> WeaponData:
    match id:
        "ar15":
            return make_ar15()
        "m4a1":
            return make_m4a1()
        "ar_longrail":
            return make_ar_longrail()
        "ak":
            return make_rifle()
        "br01":
            return make_br01()
        "qbz":
            return make_qbz()
        "scar_l":
            return make_scar_l()
        "cs01":
            return make_cs01()
        "m870":
            return make_shotgun()
        "m870_realism":
            return make_realism_shotgun()
        "p17":
            return make_pistol()
        "mp5":
            return make_mp5()
        "vk9":
            return make_smg()
        "m490":
            return make_sawed()
        "ir40":
            return make_launcher()
        _:
            return make_ar15()


## Always-carried utility slot; not part of the three selectable gun loadout slots.
static func make_knife() -> WeaponData:
    var d := WeaponData.new()
    d.id = "dagger"
    d.display_name = "DAGGER"
    d.slot = 3
    d.model_kind = "knife"
    d.view_family = "knife"
    d.mag_size = 0
    d.reserve = 0
    d.damage = 38.0
    d.auto_fire = false
    d.hip_pos = Vector3.ZERO
    d.ads_fov = 75.0
    d.ads_speed_factor = 1.0
    d.spread_hip_deg = 0.0
    d.spread_ads_deg = 0.0
    return d


## Opt-in CS01: existing catalog/unlocks/saves remain unchanged.
static func make_cs01() -> WeaponData:
    var w := make_smg()
    w.id = "cs01"
    w.view_family = "cs01"
    w.fixed_optic = true   # 枪身自带嵌入光学，固定红点
    w.display_name = "CS-01 COMPACT"
    w.rpm = 800.0
    w.mag_size = 30
    w.reserve = 90
    w.reload_time = 1.72
    return w


static func make_ar15() -> WeaponData:
    var w := make_rifle()
    w.id = "ar15"
    w.display_name = "AR-15 CARBINE"
    # 固定红点由派生枪继承（ar_longrail / br01 / qbz 同此口径）；
    # 唯一的例外是 scar_l，它在自己的工厂里显式改回 false。
    w.fixed_optic = true
    w.view_family = "ar"
    return w


static func make_mp5() -> WeaponData:
    var w := make_smg()
    w.id = "mp5"
    w.display_name = "MP5"
    w.view_family = "mp5"
    w.rpm = 800.0
    w.mag_size = 30
    w.reserve = 90
    w.reload_time = 1.92
    w.fixed_optic = true
    w.optic = OPTIC_IRON
    return w


static func make_m4a1() -> WeaponData:
    var w := make_ar15()
    w.id = "m4a1"
    w.view_family = "m4a1"
    w.display_name = "M4A1"
    return w


static func make_ar_longrail() -> WeaponData:
    var w := make_ar15()
    w.id = "ar_longrail"
    w.display_name = "AR LONG-RAIL"
    return w


static func make_br01() -> WeaponData:
    var w := make_ar15()
    w.id = "br01"
    w.display_name = "BR-01 BATTLE RIFLE"
    w.rpm = 650.0
    w.damage = 32.0
    w.mag_size = 20
    w.reserve = 80
    w.reload_time = 2.3
    w.recoil_vert = 0.52
    return w


## QBZ：国产小口径步枪那一档。取舍写清楚，免得后面被当成"又一把 AR"。
## 单发伤害比 5.56 低一点、射速更高、后坐更轻 → 爆发伤害最高的自动步枪，
## 但每一发更"肉"：25×2 爆头 = 50，打不死 AK 一发爆头能收的人。
## 穿透与 AK/AR 同档（34）：口径不同不影响"步枪能穿木门和石膏板"这条规则。
static func make_qbz() -> WeaponData:
    var w := make_ar15()
    w.id = "qbz"
    w.display_name = "QBZ-191 RIFLE"
    w.rpm = 820.0
    w.damage = 25.0
    w.mag_size = 30
    w.reserve = 90
    w.reload_time = 2.05
    w.spread_hip_deg = 3.0
    w.spread_ads_deg = 0.42
    w.recoil_vert = 0.34
    w.recoil_horiz = 0.24
    return w


## SCAR-L：5.56 同档，短行程活塞那一路。取舍与 QBZ 正好反着来：
## 射速照真实循环射速 625 RPM 钉，是全自动步枪里最慢的一把 → 爆发最低；
## 换来的是每一发最稳（后坐比 AR 轻、ADS 散布比 AR 紧），中距离点射不飘。
## 单发伤害与穿透不另开档：与 AR/AK 同为 27 / 34，步枪穿门穿石膏板那条规则不变。
## 第一人称走 AK V4 视图（与 ak 同路，不进 AR 专属族）：scar_l_v1 素材是
## NPC 级单文件世界模型（4104 tris、无 WPN 锚点与模块拆分），不满足 AR 视图的
## 装配前置；它进枪表靠的是数据与路由，世界模型本体仍只作 NPC/实验室资产。
static func make_scar_l() -> WeaponData:
    var w := make_ar15()
    w.id = "scar_l"
    w.fixed_optic = false   # 不继承 ar15 的固定红点：SCAR-L 可换瞄具（与旧名单口径一致）
    w.view_family = "ak"   # 不继承 ar 视图：走 AK V4 视图（素材前置决定，见本工厂头注）
    w.display_name = "SCAR-L RIFLE"
    w.rpm = 625.0
    w.damage = 27.0
    w.mag_size = 30
    w.reserve = 90
    w.reload_time = 2.1
    w.spread_hip_deg = 3.1
    w.spread_ads_deg = 0.45
    w.recoil_vert = 0.36
    w.recoil_horiz = 0.25
    return w
