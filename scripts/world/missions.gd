extends RefCounted
## 任务表：一局 = 一张图 + 一句简报 + 一条评级分数线。
## 加内容只动这张表和对应的 builder，机制（AI、伤害、门、音效、结算规则）一行都不碰。
##
## 0 号「夜袭别墅」是制作人 2026-10-06 两轮实机验过的那一版，所以它的 `par` 必须逐字等于
## 原先写死在 `GameManager.rank()` 里的三个数 —— 加第二张图不等于顺手重调第一张的分数线。
## 每张图自己带 `par`，是因为图不同、人数不同，"跑得多快算 S"本来就不该是同一个数。
##
## 不注册 class_name：headless 跑回归时全局类表可能没更新，引用方一律 preload。

const MISSIONS := [
    {
        "id": 0,
        "name": "夜袭别墅",
        "builder": "res://scripts/world/level_builder.gd",
        "brief_head": "夜间行动 · 清除别墅内全部敌人",
        "span_note": "别墅纵深约 34 m",
        "par": [170.0, 230.0, 300.0],      # S / A / B 的用时上限（秒）
    },
    {
        "id": 1,
        "name": "北仓",
        "builder": "res://scripts/world/depot_builder.gd",
        "brief_head": "夜间行动 · 清除北仓内外全部敌人",
        "span_note": "库房单层，装卸口朝南开",
        # 上限按"这张图要求你走多少路"推出来的，不是拍的：
        # 同一口径（出生点 → 每个嫌犯/人质/物证的导航路程，19 个目标，标准难度同一份布点种子）实测
        # 别墅 431.8m（最远一格 33.7m）vs 北仓 308.0m（最远一格 24.1m）→ 0.713，
        # 于是 170/230/300 × 0.71 ≈ 120/165/215。等制作人窗口里跑过一遍再校准手感。
        "par": [120.0, 165.0, 215.0],
    },
    {
        "id": 2,
        "name": "商场",
        "builder": "res://scripts/world/mall_builder.gd",
        "brief_head": "夜间行动 · 在劫匪的卡车开走前拦截装卸月台的抢劫团伙",
        "span_note": "商场纵深约 70 m，含 2 层回廊 + 中庭 + 装卸月台",
        # 商场是限时图：卡车倒计时（240/180/120s，relax/std/hard）是硬约束，truck_escape
        # 之前没清完即任务失败；par 必须给 std 档（180s）留出余量，所以 B 档卡 170s。
        # S 80 / A 120 / B 170 是首版实机前占位，跑过制作人窗口再校准。
        "par": [80.0, 120.0, 170.0],
    },
    {
        "id": 3,
        "name": "夜栖旅舍",
        "builder": "res://scripts/world/motel_builder.gd",
        "brief_head": "夜间行动 · 肃清公路旅舍两层客房与附楼，旅客可能还锁在房里",
        "span_note": "主楼 21m 两层带外廊 + 三间附楼 + 24×15m 院子与后巷",
        # 口径与前两张图一字不差：同一份布点种子（20261005）、标准难度、
        # "出生点 → 每个嫌犯/人质/物证"的导航路程合计、_len 只算水平位移。
        # 旅舍实测 446.6m（17 个目标，probe_motel 连跑两轮同数）。
        # 分母用的是**今天重测**的别墅 388.2m，不是北仓那条注释里的 431.8m：
        # 别墅这期间西扩 3m、长了阁楼，目标数也从 19 变成 17，拿旧记录当分母等于拿两把尺子比。
        # 446.6 / 388.2 = 1.150 → 170/230/300 × 1.15 ≈ 196/265/345。
        # （这一版从 442.4m 抬到 446.6m：客房巡逻腿按实测跨度拉长之后，八个房内哨位的
        #   站位从走道中段挪到了北头，目标点自己动了 —— 不是几何改了，是布点表跟着动。）
        # 仍是下界（未交火、未逐间搜）。占位待制作人窗口里跑过再校准。
        "par": [196.0, 265.0, 345.0],
    },
]


static func count() -> int:
    return MISSIONS.size()


## 编号越界一律夹回表内（与 difficulty / level_variant 同一约定）：
## 存档是明文可改的，读到 9 号不能崩、也不能变成"没有地图"。
static func at(i: int) -> Dictionary:
    return MISSIONS[clampi(i, 0, MISSIONS.size() - 1)]


static func name_of(i: int) -> String:
    return String(at(i)["name"])


static func builder(i: int) -> GDScript:
    return load(String(at(i)["builder"]))


## S/A/B 三档的用时上限
static func par(i: int) -> Array:
    return at(i)["par"]
