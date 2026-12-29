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
        "map_key": "villa",
        "name": "夜袭别墅",
        "builder": "res://scripts/world/level_builder.gd",
        "brief_head": "夜间行动 · 清除别墅内全部敌人",
        "span_note": "别墅纵深约 34 m",
        "par": [170.0, 230.0, 300.0],      # S / A / B 的用时上限（秒）
    },
    {
        "id": 1,
        "map_key": "depot",
        "runtime_scene": "res://scenes/dev/depot_reset_mission.tscn",
        "name": "北仓",
        "builder": "res://scripts/world/depot_builder.gd",
        # 2026-10-25 三新图转正（制作人指令）：北仓槽位 = 北仓重置（封存行动）。
        # 玩法行只有一条（menu_ops=[0]），op_label 是它的名字；地图行不再写「· 重置」——
        # 那是开发期的版本标记，老图早就挪进「经典地图」入口了，玩家看到的只有「北仓」。
        # 正局由 main.gd 重定向到 depot_reset_mission.tscn（与商场同款机制），
        # 老北仓几何（depot_builder）保留给「经典地图」入口与回归（--legacy-depot）。
        "op_label": "封存行动",
        "daily_enabled": false,
        "menu_ops": [0],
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
        "map_key": "motel",
        "name": "双环旅馆",
        # 2026-10-25 三新图转正：旅馆槽位从「夜栖旅舍」（motel_builder，老图）换成
        # 「双环旅馆」（motel_ring/mission_builder，跑的就是 main.gd 主管线——
        # objective_director 会调 builder.configure_scenario 把玩法行换成 spec 里的
        # 锚点/波次/分数线）。老夜栖旅舍进「经典地图」入口。
        "builder": "res://scripts/motel_ring/mission_builder.gd",
        "brief_head": "夜间行动 · 肃清两层旅馆、扶起人质，返回前场撤离圈",
        "span_note": "双环围合旅馆 · 1F / 2F · 双楼梯",
        "menu_ops": [0, 1, 2, 3],
        # 分数线与人数口径取自 data/levels/motel_ring/motel.mission.json（spec 是唯一事实）：
        # 清剿 300/420/600；解救 210/300/420；守点 180/240/330；突袭 240/330/420。
        "par": [300.0, 420.0, 600.0],
    },
    {
        "id": 3,
        "map_key": "mall",
        "runtime_scene": "res://scenes/dev/mall_reset.tscn",
        "name": "商场",
        "builder": "res://scripts/world/mall_builder.gd",
        # 2026-10-25 三新图转正：商场槽位 = 商场重制（四层证物撤离，main.gd 重定向）。
        # 老商场（mall_builder）走「经典地图」入口 / 回归 --legacy-mall。
        "op_label": "证物撤离",
        "menu_ops": [0],
        "brief_head": "夜间行动 · 在劫匪的卡车开走前拦截商场里的雷管帮交易团伙",
        "span_note": "商场 56×48 m，地下停车场 + 两层卖场 + 交易层，中庭采光井贯通四层",
        # 2026-10-13 missions 对调：商场进 3 号终章位（叙事顺序 别墅→北仓→旅舍→商场，
        # 制作人拍板见 docs/PRODUCER-DECISIONS.md#producer-decisions-2026-10-13；同日商场重构为四层结构）。
        # 商场是限时图：卡车倒计时（truck_escape，difficulty 表）是硬约束，倒计时归零前
        # 没清完即任务失败。2026-10-13 四层重构后重推（probe_route_len 实测：目标 36 个、
        # 导航路程合计 1435.6m、最远一格 88m，约为旧版两倍）：
        # truck_escape 240/180/120 → 720/600/480；par 沿用旧口径（占 std 窗口的
        # 44% / 67% / 94%）→ 265/400/565。全是占位，等制作人窗口里实机跑过再校准。
        "par": [265.0, 400.0, 565.0],
    },
    {
        "id": 4,
        "map_key": "classroom",
        "name": "放学后教学楼",
        "builder": "res://scripts/classroom/mission_builder.gd",
        # spec 是本图任务数据的唯一事实（builder 与 scenarios 的派生行都读它）；
        # 这里只登记路径，不抄任何一行数字。
        "spec": "res://data/levels/classroom/classroom.mission.json",
        # 2026-11-03 新图（10-31 起草）：ClassroomAfterClass 教学楼接入，本图唯一一张日间图。
        # 几何资产 assets/environment/classroom/，数据管线 tools/build_classroom_data.py。
        # 四种玩法全开（spec.operations 四行各有 par），72 樘门、17 敌 3 人质；
        # 已知欠账：教室深处锚点等课桌 nav 修复后才能用（见 spec.note 与 tests/classroom/diag_*）。
        "brief_head": "日间行动 · 肃清整栋教学楼、扶起人质，返回中庭南端撤离圈",
        "span_note": "四层教学楼 · 32 间教室 · 两翼夹中庭 · 教室前后各一门",
        "menu_ops": [0, 1, 2, 3],
        # P1 主菜单聚焦（2026-11-26）：WIP 图移出首屏地图行循环，收进实验室「地图」分类
        # （lab_registry classroom_play / tv_station_play，--mission=N --auto 走主管线）。
        # 只影响菜单可见性，不改 id / count() / 存档映射；回归仍钉 count()==6。
        "menu_hidden": true,
        # 分数线唯一事实是 spec.operations 各行；这里只留清剿那一行，供不走 spec 的旧记账读。
        # 口径：diag_route 实测走路 546.6m × villa 米/秒（par 未实机校准，待制作人窗口）。
        "par": [215.0, 290.0, 380.0],
    },
    {
        "id": 5,
        "map_key": "tv_station",
        "name": "深夜电视台",
        "builder": "res://scripts/world/site/tv_station_mission_builder.gd",
        # 同教学楼：spec 路径登记，数字只活在 spec JSON 一处。
        "spec": "res://data/levels/tv_station/tv_station.mission.json",
        # 2026-11-03 新图（P1 接入第 3 步，WIP）：第一张 site 数据驱动的图——几何/摆件
        # 出自 procedural-city 生成管线 + asset-library 子集 vendor，装配走
        # scripts/world/site/site_level.gd；任务锚点/分数线以
        # data/levels/tv_station/tv_station.mission.json 为唯一事实。
        # 四种玩法全开（spec.operations 四行各有 par），23 樘门、15 敌 2 人质；
        # 已知欠账：par 是导航巡回实测 709.8m 折算的估算值（未实机校准，验收点 A），
        # 几何账（map_audit）未结，环境/灯光为首版（见 builder 的 make_environment）。
        "brief_head": "夜间行动 · 肃清电视台大楼、扶起人质，返回门前街道撤离圈",
        "span_note": "四层电视台 · 大堂/演播厅/导播间/机房 · 楼顶天线区",
        "menu_ops": [0, 1, 2, 3],
        # P1 主菜单聚焦（2026-11-26）：同教学楼，WIP 移出首屏，实验室可玩。
        "menu_hidden": true,
        # 分数线唯一事实是 spec.operations 各行；这里只留清剿那一行，供不走 spec 的旧记账读。
        "par": [280.0, 380.0, 495.0],
    },
]


static func count() -> int:
    return MISSIONS.size()


## 首屏地图行可见的任务 id（P1 主菜单聚焦）：跳过 menu_hidden 的 WIP 图。
## 不改 count() / at() / id —— WIP 图仍在表里、存档仍可明文存其 id、实验室仍可玩。
## 表里没有任何可见图时回落全表，杜绝「菜单空转」。
static func menu_missions() -> Array:
    var out: Array = []
    for m in MISSIONS:
        if not bool(m.get("menu_hidden", false)):
            out.append(int(m["id"]))
    return out if not out.is_empty() else range(MISSIONS.size())


## 编号越界一律夹回表内（与 difficulty / level_variant 同一约定）：
## 存档是明文可改的，读到 9 号不能崩、也不能变成"没有地图"。
static func at(i: int) -> Dictionary:
    return MISSIONS[clampi(i, 0, MISSIONS.size() - 1)]


## 地图身份不随菜单排序改变；未知编号不夹成另一张图。
static func map_key(i: int) -> String:
    if i < 0 or i >= MISSIONS.size():
        return ""
    return String(MISSIONS[i]["map_key"])


static func name_of(i: int) -> String:
    return String(at(i)["name"])


static func builder(i: int) -> GDScript:
    return load(String(at(i)["builder"]))


## S/A/B 三档的用时上限
static func par(i: int) -> Array:
    return at(i)["par"]


## Runtime defaults to the furnished villa; legacy builder() stays stable for old probes.
static func uses_furnished_villa(i: int) -> bool:
    return map_key(i)=="villa" and not "--legacy-villa" in OS.get_cmdline_user_args()


## 独立行动只在出击时接管场景。经典页显式指定的 builder 始终优先。
static func runtime_scene(i: int) -> String:
    var key := map_key(i)
    if key.is_empty() or ("--legacy-" + key) in OS.get_cmdline_user_args() \
            or Engine.get_meta("legacy_" + key + "_launch", false):
        return ""
    return String(at(i).get("runtime_scene", ""))


static func allows_daily(i: int) -> bool:
    return runtime_scene(i).is_empty() or bool(at(i).get("daily_enabled", true))


static func allows_replay(i: int) -> bool:
    return runtime_scene(i).is_empty()


static func runtime_builder(i: int) -> GDScript:
    if uses_furnished_villa(i):
        return load("res://scripts/world/villa_mission_builder.gd")
    return builder(i)
