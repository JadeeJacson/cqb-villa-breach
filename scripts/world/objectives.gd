extends RefCounted
## 玩法表：同一张图上「这一局到底要干什么」。
##
## 与 missions.gd 的分工是刻意分开的两张表：
##   missions.gd ＝ 哪张图（几何、布点、入口）；objectives.gd/scenarios.gd ＝ 在这张图上干什么（目标、规则、剧情）。
## 分开的理由：加一种玩法不该逼我再画一张图，加一张图也不该逼我重写四种胜负判据。
##
## 这一层**只有数据和纯函数**，没有任何节点引用 —— 判据写成纯函数是这套系统的硬要求：
## 运行时和回归测试问的是同一份代码，测试里绿的「守满 90 秒算胜」和玩家实际遇到的那道门槛是同一个 if。
## （见 [[project-cqb-verification-harness]]：判据分两处写＝验的不是玩家碰到的那道门。）
##
## 不注册 class_name：headless 跑回归时全局类表可能没更新，引用方一律 preload。

const Floors = preload("res://scripts/world/floors.gd")

const SWEEP := 0      # 清剿：现有那局的规则，一个字没改
const RESCUE := 1     # 解救：割带 → 人质跟着你走到撤离点
const HOLD := 2       # 守点：在指定区域站满 N 秒，期间敌方增援不断进来
const RAID := 3       # 突袭：引信走完之前拆掉装置（物证选收，不挡收工）

const NAMES := ["清剿", "解救", "守点", "突袭"]

## 一句话规则，进简报也进 HUD —— 玩家必须在开枪之前就知道这局「怎么才算打完」
const RULES := [
    "屋里每个持枪的人都得有下场：击毙或者戴铐",
    "把背铐人质逐个扶起、一路带到撤离点；不解铐，人必须送完",
    "守住指定区域，站满时限；援军会从外面一直进来",
    "在引信走完之前拆掉装置；物证选收，不影响收工",
]

## 每种玩法 HUD 目标行的抬头（清剿不用：它走 hud.gd 里原来那套渲染，见 replaces_clear）
const HUD_HEAD := ["需制服", "待撤离", "守　圈", "拆　弹"]


static func count() -> int:
    return NAMES.size()


static func name_of(op: int) -> String:
    return NAMES[clampi(op, 0, NAMES.size() - 1)]


static func rule(op: int) -> String:
    return RULES[clampi(op, 0, RULES.size() - 1)]


static func valid(op: int) -> bool:
    return op >= 0 and op < NAMES.size()


# ============================================================
#  胜负判据（纯函数）
# ============================================================

## 清剿：每个人都被处理过（击毙或戴铐）。total>0 那条不能省 —— 空场不该算胜。
static func sweep_done(handled: int, total: int) -> bool:
    return total > 0 and handled >= total


## 解救：要送的人都送到了。没割带的人不算「送到」，所以 tied>0 时永远为假。
static func rescue_done(evacuated: int, needed: int) -> bool:
    return needed > 0 and evacuated >= needed


## 守点：累计站圈时长够数。held 只在人站在圈里时累加，见 inside_zone
static func hold_done(held: float, need: float) -> bool:
    return need > 0.0 and held >= need


## 突袭：装置拆掉就收工。物证不再挡收工（制作人 2026-11-01 口径）——
## 收证仍是真收益：进结算、喂「铁证如山」和抑制器解锁，只是不再是一道门。
static func raid_done(defused: bool, _taken: int = 0, _need: int = 0) -> bool:
    return defused


## 只有清剿沿用 GameManager 里那条「人人有下场」的原判据；其余三种由导演报胜。
## 这条存在的意义：制作人 2026-10-06 验过的那一局走的必须是原来那段代码，
## 加四种玩法不等于把那局重判一遍。
static func replaces_clear(op: int) -> bool:
    return op != SWEEP


## 统一入口：导演每帧问一次。s 里放的是这一局的计数字段。
static func is_complete(op: int, s: Dictionary) -> bool:
    match op:
        SWEEP:
            return sweep_done(int(s.get("handled", 0)), int(s.get("enemy_total", 0)))
        RESCUE:
            return rescue_done(int(s.get("evacuated", 0)), int(s.get("hostage_total", 0)))
        HOLD:
            return hold_done(float(s.get("held", 0.0)), float(s.get("hold_seconds", 0.0)))
        RAID:
            return raid_done(bool(s.get("defused", false)),
                    int(s.get("evidence_taken", 0)), int(s.get("evidence_need", 0)))
    return false


# ============================================================
#  几何门槛（纯函数）：站没站进圈、人质跟不跟得上、援军能不能在这儿刷
# ============================================================

## 在圈里吗（只算水平距离：二楼站在客厅正上方不该算守住了客厅）
## 旧实现只比 XZ，注释说跨层不算、代码却算了（测试也照着错的写）。后来加的是
## `|dy| > 1.8` 高差门槛；2026-10-13 楼层统一后改问楼层表（floors.gd）：
## 传了 map_id 就按层判，没传（探针/未登记图）退回高差近似。1.8m 小于一层层高
## （~3.2m），又大于脚底/胶囊中心的差 —— 这个数只留在兜底路径里。
const ZONE_DY := 1.8

static func inside_zone(at: Vector3, center: Vector3, radius: float, map_id: int = -1) -> bool:
    if map_id >= 0:
        if not Floors.same_floor(map_id, at, center):
            return false
    elif absf(at.y - center.y) > ZONE_DY:
        return false
    var a := Vector2(at.x, at.z)
    var b := Vector2(center.x, center.z)
    return a.distance_to(b) <= radius


## 牵引进范围了吗：人质只在你 8m 内才走，否则他停在原地等你 ——
## 没有这一条，"护送"就变成"割完带他看烟花"，玩家第一次走远就学会了不救。
static func leash_ok(hole: Vector3, player: Vector3, radius: float) -> bool:
    var a := Vector2(hole.x, hole.z)
    var b := Vector2(player.x, player.z)
    return a.distance_to(b) <= radius


## 增援落点合不合格：离玩家够远（默认 12m），而且不在玩家正前方的视野锥里。
## 「背后或隔墙」是这类玩法的底线 —— 当面刷一个人出来，玩家只会觉得游戏在变戏法。
## 挡不挡视线是射线的事，导演在运行时补问那一句；这里只管距离与朝向。
## 增援落点合不合格：离玩家够远（默认 12m），不在玩家正前方的视野锥里，
## 并且（传了 map_id 时）与玩家同层 —— 后者是 5.5 的跨层漏项：在楼板另一面刷人，
## 玩家只听到动静却找不到人。没传 map_id 时只按距离与朝向判（探针口径）。
static func ingress_ok(at: Vector3, player: Vector3, player_fwd: Vector3,
        min_d: float, max_align: float, map_id: int = -1) -> bool:
    var to := at - player
    to.y = 0.0
    var d := to.length()
    if d < min_d:
        return false
    if d < 0.05:
        return false
    if map_id >= 0 and not Floors.same_floor(map_id, at, player):
        return false
    var fwd := Vector3(player_fwd.x, 0.0, player_fwd.z)
    if fwd.length_squared() < 0.0001:
        return true          # 没有朝向可言（headless 探针）时只按距离判
    var align := to.normalized().dot(fwd.normalized())
    return align <= max_align


## 波次到点没到点（一秒钟内多波同时到期要一次全发，所以是 >= 而不是 ==）
static func wave_due(elapsed: float, at: float) -> bool:
    return elapsed >= at


## 按住拆弹：松手就从头来（与上铐/割带/救队友同一套手感，见 player.gd 那三条 _tick_*）
static func defuse_done(held: float, need: float) -> bool:
    return need > 0.0 and held >= need
