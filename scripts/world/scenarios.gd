extends RefCounted
## 行动表：「哪张图 × 哪种玩法」→ 目标参数 + 剧情文案 + 分数线 + 玩法锚点。
##
## 与 missions.gd 的关系是**单向继承**，这是这张表最重要的一条设计：
## 清剿（SWEEP）那一行不在本表里写，而是**从 missions.gd 现场合成** ——
## 图名、简报抬头、纵深说明、S/A/B 分数线全部原样取自任务表。
## 为什么：制作人 2026-10-06 验过的就是那一局，加三种玩法不该把那局的文案与分数线复制一份到别处，
## 以后任何人改任务表，清剿局跟着变；不会出现"两张表说的不是同一局"。
## 于是这张表里只有真正新增的东西：别墅上的解救 / 守点 / 突袭三行。
##
## 内容量落在别墅（制作人 2026-10-08 判：下一步是把别墅用起来，而不是再画一张图）。
## 北仓「感觉一般，先搁置」，商场是限时拦截局 —— 两张图各只留清剿，等他在窗口里跑过再说。
##
## 锚点不是手填的坐标：撤离点 / 五个增援入口 / 守圈 / 装置位全部由
## `tests/probe_anchors.tscn` 对着**烘焙好的 NavMesh** 逐个量过（在网上、从出生点走得到、
## 走进圈走得到），实测数记在 README 的 V5.4 段与探针输出里。
##
## 不注册 class_name：headless 跑回归时全局类表可能没更新，引用方一律 preload。

const Objectives = preload("res://scripts/world/objectives.gd")
const Missions = preload("res://scripts/world/missions.gd")

const MISSION_VILLA := 0
const MISSION_DEPOT := 1
const MISSION_MALL := 2

# ============================================================
#  玩法锚点（探针实测，见文件头）
# ============================================================

## 别墅：前院东侧那台车的位置（人质最后要走到这儿）。
## 实测 nav=0.07（正落在导航面上）、从出生点 8.0m 导航路程。
## 更关键的一条：**六个真人质候选点逐个问过路径**（撤离点→人质点），最远的一段 26.3m／42 段路径，
## 包括地下室那三个 —— 也就是说不管这局把人质抽在哪儿，他都得能自己走到这儿。
## （这条之所以要专门问：map_get_path 从地下室/西翼的多边形起步会退化成 2 点，
##   反过来问却是完整的路；见 tests/probe_anchors.gd 文件头那条方向不对称。）
const VILLA_EXFIL := {"center": Vector3(8.0, 0.1, 13.0), "radius": 3.0, "name": "前院东侧 · 装甲车"}

## 守圈：一层客厅（x[-9,-2.5] × z[-6,6]）。取半径 3.2 的圆，横竖都还留在房内，
## 门口与沙发都在圈内 —— 实测从出生点走进它 17.7m（14.4m 直线）。
const VILLA_HOLD := {"center": Vector3(-5.75, 0.1, 0.0), "radius": 3.2, "name": "一层客厅"}

## 增援入口：五个都在屋外、都贴在导航面上、都**实测能从自己脚下走到守圈中心**
## （探针里唯一按玩法真正需要的那个方向问的一条：入口→客厅，19.5~21.7m、21~33 段路径）。
## 东侧车道 (13.5, 0.1, 2.0) 与东南角 (13.5, 0.1, -12.0) 被**剔掉**了：
## 它们从出生点走得到（18~19m），却问不出通往客厅的路；那正是"增援生成在屋外一步不动"的形状。
## 选点口径：正面三道（前院中西东）＋ 身后两道（后院西东）——
## 玩家守客厅时脚步会从两个轴向来，这才叫守点，不是守一条走廊。
const VILLA_INGRESS := [
    Vector3(0.0, 0.1, 15.0),      # 前院正中：玩家从这儿进来，增援也从这儿进来
    Vector3(-7.0, 0.1, 12.0),     # 前院西
    Vector3(7.0, 0.1, 12.0),      # 前院东（与撤离点同一侧，守点局里这处最热闹）
    Vector3(-4.0, 0.1, -14.0),    # 后院西
    Vector3(4.0, 0.1, -14.0),     # 后院东
]

## 装置位：一层书房（实测 nav=0.11、出生点→它 22.5m／37 段路径）。
## 为什么不用酒窖：酒窖是人质候选点之一（HOSTAGE_SPOTS 第二组第一个候选 (-4.5,-2.5,-4.0)，
## 与酒窖那个装置位只差 0.3m），装置挨着人质 = 起爆时把要救的人一起炸了，那是惩罚而不是设计。
## 书房与六个真人质候选里最近的一档是 **2.01m**（储藏室候选 (-7.6,0.1,-0.6)）——
## 回归按"装置到每个人质候选 ≥ 2.0m"逐个量，钉住这条不靠记忆。
const VILLA_CHARGE := {"center": Vector3(-9.4, 0.15, -1.5), "name": "一层书房"}

# ============================================================
#  北仓锚点（同一套口径量的：探针 [DEPOT] 那一段）
# ============================================================

## 撤离点：院当中。六个真人质候选点逐个问过路径（撤离点→人质，22.6~25.9m，全 OK）——
## 包括档案室那三个（档案室的门是锁着的：玩家得先把锁破了才割得带，割完之后门已经开了，他才走得出）。
const DEPOT_EXFIL := {"center": Vector3(0.0, 0.1, 12.5), "radius": 3.0, "name": "院中 · 装甲车"}

## 守圈：库房西北的货架巷（贴面 0.28m）。选这里而不是选装卸口 (2.6,0.1,3.0) 的理由是几何的：
## 装卸口那格离院子里任何一个门都只有 9.5~11.8m，而"增援不许当面刷人"的门限是 12m ——
## 守在那儿等于让玩家自己把援军挡在生成规则之外。挪进库房深处之后五个入口全在 15m 开外。
const DEPOT_HOLD := {"center": Vector3(-6.0, 0.1, -4.0), "radius": 2.8, "name": "库房西北货架巷"}

## 增援入口：院子四个方位 ＋ 东侧货棚外。全部实测「这个点自己走到守圈中心」通得（18~34m、27~33 段），
## 且离守圈中心都 ≥15m（上面那条 12m 生成门限的余量）。
const DEPOT_INGRESS := [
    Vector3(0.0, 0.1, 13.0),      # 院南正门内：外围墙 z=13.85，不能刷在墙外
    Vector3(-8.0, 0.1, 13.0),     # 院西南
    Vector3(6.0, 0.1, 12.0),      # 院东南
    Vector3(9.0, 0.1, 10.0),      # 装卸口东侧
    Vector3(9.5, 0.1, -6.0),      # 东墙外货棚
]


# ============================================================
#  双环旅馆锚点（2026-10-25 转正：数字逐字抄自 data/levels/motel_ring/motel.mission.json
#  的 anchors——spec 是唯一事实，这里抄一份给「不进场景也要能查行」的菜单/回归用；
#  进场景后 objective_director 会调 motel_ring builder 的 configure_scenario，
#  用 spec 里的同一批点覆写，两张账对不上当场就能发现）
# ============================================================

const MOTEL_EXFIL := {"center": Vector3(0.0, 0.0, 19.32), "radius": 1.8, "name": "前场撤离点"}
const MOTEL_HOLD := {"center": Vector3(4.80, 0.0, 10.20), "radius": 2.2, "name": "前台办公室"}
const MOTEL_CHARGE := {"center": Vector3(12.10, 3.30, 4.95), "name": "二层东侧客房"}
const MOTEL_INGRESS := [
    Vector3(4.00, 0.0, -14.20),   # ingress.north
    Vector3(17.20, 0.0, 0.0),     # ingress.east
    Vector3(-17.20, 0.0, 0.0),    # ingress.west
]


# ============================================================
#  新增行动行（只写别墅的三种玩法）
# ============================================================

const ROWS := [
    {
        "mission": MISSION_VILLA,
        "op": Objectives.RESCUE,
        "name": "别墅 · 带人出来",
        "brief_head": "夜间行动 · 把别墅里的两组人质带到前院撤离点",
        "span_note": "别墅纵深约 34 m，人质在西翼储藏室与地下室酒窖",
        # 简报里的那段剧情：情报 / 现场 / 为什么这局不能照清剿那么打
        "story": [
            "失踪第三天，钱进了这栋楼。人在里面，枪也在里面。",
            "两组人质都蒙着眼 —— 他们看不见你，只能跟着你的脚步走。",
            "房子不用清空，人必须送完。前院东侧那台车是撤离点。",
        ],
        "rule": "把背铐人质逐个扶起、一路带到撤离点；不解铐，人必须送完",
        "exfil": VILLA_EXFIL,
        # 场上台本：按事件触发，一局每个 key 只播一次（导演的 _beats_seen 守着）。
        # 清剿行没有这一栏 —— 那一局的播报与接系统之前逐字相同。
        "beats": {
            "cut_first": "只跟着听得见的人走 —— 别离开他半步",
            "evac_one": "一人上车。还剩一个，地下室那个自己摸不出来",
        },
        # 这局不打满全屋，所以驻守人数原样（1.0）：你要在 12 个人中间把人往外带
        "initial_mult": 1.0,
        # 分数线不是拍的。护送局慢的那条腿是人质的 1.55 m/s，探针按**最坏候选**量出：
        #   你走过去（出生点→两组各自最远的那个候选）22.4m ＋ 19.5m ＝ 41.9m ÷ 2.54 ＝ 16.5s
        #   他走回来（撤离点→同一人质点）26.3m ＋ 23.4m ＝ 49.7m ÷ 1.55 ＝ 32.1s
        #   ⇒ 零交火、零绕路、他从不停下的理想局 t_min ＝ 48.6s
        # 清剿那局的口径是"S＝纯路程时间"（431.8m÷2.54 恰好＝170s），护送局不照搬那一条：
        # 他落在你 8m 牵引线以外就会停下等你，那段时间是**白等的**，所以给到 1.5×t_min。
        # S=75（1.54×）、A=105（2.2×）、B=145（3.0×）。回归里重量一遍这两段路程，
        # 断言 S 线不低于实测 t_min —— 分数线够不着比分数严更重要。
        "par": [75.0, 105.0, 145.0],
        "debrief": {
            "win": "人齐了。司机的姐姐在第三个人的名单上 —— 他今天没白来。",
            "lose": "没能把人带出来。撤离点上等着的装甲车，最后接走的是裹尸袋。",
            "hostage": "人质死在屋里。这一局砸在任何一条分数线之前就已经砸了。",
        },
    },
    {
        "mission": MISSION_VILLA,
        "op": Objectives.HOLD,
        "name": "别墅 · 守住客厅",
        "brief_head": "夜间行动 · 站住一层客厅，等财务组进人",
        "span_note": "守圈：一层客厅；增援从屋外五个口进来",
        "story": [
            "人已经带出来了，楼里剩的是钱和账。你的活儿是站在客厅，别让人把它们搬走。",
            "增援会从五个口来：前院两道、东侧车道、后院两道。",
            "你站在圈里表才走 —— 走出去，时间就停在那儿等你。",
        ],
        "rule": "守住指定区域，站满时限；敌方援军会从外面一直进来",
        "hold": VILLA_HOLD,
        "hold_name": "一层客厅",
        # 站圈时长：这局的"目标"本身，不随难度变（难度改的是来多少人，见 scaled_waves）
        "hold_seconds": 90.0,
        # 开局只留一半驻守：另一半由波次表送进来，这才叫"一直有人来"
        "initial_mult": 0.5,
        "ingress": VILLA_INGRESS,
        "beats": {
            "wave1": "接触 —— 正门过来了，站在客厅别动",
            "half": "过半。财务组还有四十多秒",
            "wavelast": "最后一批，狙击手压在后头 —— 别站在空旷那一侧",
            "last30": "最后三十秒。现在撤出圈，表就停了",
        },
        # 标准档的波次表。scaled_waves 按难度人数比值缩放 count，标准档**逐字等于这几个数**
        "waves": [
            {"at": 16.0, "count": 2, "kind": 0},     # 前锋：两个步枪，试出你在哪
            {"at": 34.0, "count": 2, "kind": 1},     # 冲锋兵：逼你离开沙发那条射界
            {"at": 52.0, "count": 3, "kind": 0},
            {"at": 70.0, "count": 3, "kind": 0},
            {"at": 88.0, "count": 2, "kind": 2},     # 狙击手压在后头，收工前最后二十秒最难站
        ],
        # 场上活人上限 = 该难度清剿局的总人数（9/12/14）：到顶顺延，不把门厅挤成保龄球道
        "rein_cap_from_diff": true,
        # 守点局的时长下限由玩法本身决定：走进圈 17.7m ≈ 7s ＋ 站满 90s ＝ 97s 是物理下限，
        # 所以分数线只能是"下限 + 交火余量"。余量按清剿那局实测每人 ≈ 14s（431.8m/170s 那同一份口径）折：
        # S 给 3 个人的量（97+42≈139 → 取 140）、A 给 6 个（97+85≈182 → 取 185）、B 给 10 个（97+140≈237 → 取 240）。
        "par": [140.0, 185.0, 240.0],
        "debrief": {
            "win": "客厅还在。钱箱没搬走，账本没烧 —— 财务组今晚能进人。",
            "lose": "圈丢了。里面那点纸现在在河对岸。",
            "hostage": "人质在圈里被流矢打死 —— 守住的房子救不了没保住的人。",
        },
    },
    {
        "mission": MISSION_VILLA,
        "op": Objectives.RAID,
        "name": "别墅 · 抢在引线之前",
        "brief_head": "夜间行动 · 拆掉书房的装置（物证选收）",
        "span_note": "装置在读秒；书房在一层西翼最里头",
        "story": [
            "撤出来的口供只有一句：书房那箱东西能掀掉半栋楼。物证也在同一层，顺手就收。",
            "按住 F 拆 —— 拆的这三秒你得站在那儿不动，他们会知道。",
        ],
        "rule": "在引信走完之前拆掉装置；物证选收",
        "charge": VILLA_CHARGE,
        "defuse_hold": 3.0,
        # 引信不随难度变（与 V3.3「速度类不参与倍率」同一条纪律），而且这里还有一条硬约束：
        # **B 档分数线必须永远短于引信** —— 把 190s 的线写在 150s 就结束的局里，那条线谁也别想碰到，
        # 等于给这局发了一张"没有 C 档"的假分数表。回归钉着这条不等式。
        # 探针按"最坏串联"量出净走路：出生点→书房装置 22.5m ＋ 装置→三处物证（每类取最远候选）
        # 34.4 ＋ 29.3 ＋ 33.4m ＝ 119.5m ÷ 2.54 ＝ 47.1s，再加拆弹那 3.0s ⇒ t_min ＝ 50.1s。
        # S=75（1.5×t_min，与解救局同一倍率口径：两局都有一段"你不能快"的时间）
        # A=110、B=150；引信给 210s ＝ B 线之外再留 60s，也就是"磨蹭到最后照样来得及"是假的，
        # 但不会因为走错两个房间就来不及。
        "fuse": 210.0,
        "evidence_need": 3,
        "beats": {
            "defused": "引线剪了。把东西带走，我们走",
            "fuse60": "装置还剩一分钟 —— 没拿的物证现在拿",
            "fuse30": "三十秒。拆不掉就撤出来，房子没了我们什么也没有",
        },
        # 屋里的守军减到四分之三：这局对手是时间，不是人数
        "initial_mult": 0.75,
        "par": [75.0, 110.0, 150.0],
        "debrief": {
            "win": "引线剪了。三件物证加一块完整的电路板 —— 这案子第一次有了能定罪的东西。",
            "lose": "东西拿到了，人没等到收工。",
            "hostage": "人质死了。装置拆得再干净也不算赢。",
            "detonated": "半栋西翼没了。物证、账本、还有我们自己的两个人。",
        },
    },
    # —— 北仓两种。内容量的口径仍然是"同一套机制换个目标"，北仓的几何、布点、门一个没动
    {
        "mission": MISSION_DEPOT,
        "op": Objectives.RESCUE,
        "name": "北仓 · 带人出来",
        "brief_head": "夜间行动 · 把北仓的两个活人带进院子",
        "span_note": "库房单层，两个人一个锁在档案室、一个在地下储藏间最深处",
        "story": [
            "货单上少了两箱，账上多了两个活人。北仓留人不留证据。",
            "档案室的门锁着 —— 不砸开就无法解救；扶起后仍保留背铐。",
            "院子当中那台车是撤离点。地下那位自己摸不出来，你得下去一趟再上来。",
        ],
        "rule": "把背铐人质逐个扶起、一路带到撤离点；不解铐，人必须送完",
        "exfil": DEPOT_EXFIL,
        "initial_mult": 1.0,
        "beats": {
            "cut_first": "只跟着听得见的人走 —— 别离开他半步",
            "evac_one": "上来一个。还剩地下那个，得下去一趟",
        },
        # 探针实测：你走 19.9 ＋ 17.4m ＝ 38.4 ÷2.54 ＋ 他走回 25.1 ＋ 22.6m ＝ 48.9 ÷1.55
        # ⇒ t_min 46.7s。倍率沿用别墅那条（1.55× / 2.2× / 3.0×），两局是同一件事，别改口径
        "par": [72.0, 103.0, 140.0],
        "debrief": {
            "win": "两个人都进了院子。少的那两箱货，现在有两个名字可以问。",
            "lose": "没能把人带出来。库房清点完了，缺的还是缺。",
            "hostage": "人质死在屋里。这一局砸在任何一条分数线之前就已经砸了。",
        },
    },
    {
        "mission": MISSION_DEPOT,
        "op": Objectives.HOLD,
        "name": "北仓 · 守住货架巷",
        "brief_head": "夜间行动 · 站住库房西北那条货架巷，等装卸口的车到位",
        "span_note": "守圈：库房西北货架巷；增援从院子四个方位与东货棚压进来",
        "story": [
            "货上有编号，搬走就查得出来；留在原地，今晚就是证据。你的活儿是别让它们上卡车。",
            "库里的人不多，院子外的多 —— 他们会从五个方向进来。",
            "你站在巷口表才走。退到装卸口那一侧，时间就停在那儿等你。",
        ],
        "rule": "守住指定区域，站满时限；敌方援军会从外面一直进来",
        "hold": DEPOT_HOLD,
        "hold_name": "库房西北货架巷",
        "hold_seconds": 90.0,
        # 开局只留一半驻守：北仓标准档 12 人 → 6 人，剩下的靠波次送（与别墅同一倍率口径）
        "initial_mult": 0.5,
        "ingress": DEPOT_INGRESS,
        # 北仓比别墅开阔，增援走路程更长（18~34m），所以第一波给到 20 秒，后面密一点
        "waves": [
            {"at": 20.0, "count": 2, "kind": 0},
            {"at": 38.0, "count": 2, "kind": 1},
            {"at": 54.0, "count": 3, "kind": 0},
            {"at": 72.0, "count": 3, "kind": 0},
            {"at": 88.0, "count": 2, "kind": 2},
        ],
        "beats": {
            "wave1": "接触 —— 院里来人了，站在巷口别动",
            "half": "过半。装卸口的车还有四十多秒",
            "wavelast": "最后一批，带狙击手 —— 别站在过道正中",
            "last30": "最后三十秒。现在退出去，表就停了",
        },
        # 走进圈 16.9m ≈ 6.7s ＋ 站满 90s ＝ 96.7s 物理下限；余量同别墅折法（每人≈14s 的 3/6/10 人）
        "par": [140.0, 185.0, 240.0],
        "debrief": {
            "win": "巷口还在。两箱货没上卡车 —— 明天它们就是呈堂证物。",
            "lose": "巷口丢了。清点下来，库房少了两箱、多了几个弹孔。",
            "hostage": "人质死在巷口附近 —— 守住货没守住人，这局还是砸了。",
        },
    },
    # —— 双环旅馆三种（2026-10-25 转正；锚点/波次/分数线逐字取自 motel.mission.json，
    #    场景侧由 configure_scenario 用 spec 同一批数覆写 —— 行内容与 spec 是同一份账）
    {
        "mission": 2,
        "op": Objectives.RESCUE,
        "name": "双环旅馆 · 带人出来",
        "brief_head": "解救两名旅客并护送到前场撤离圈",
        "span_note": "双环围合旅馆 · 1F / 2F · 双楼梯",
        "story": [
            "内环连接客房，公共节点通向外廊；两处楼梯连接上下层。",
            "园墙、风屏与遮棚可阻断视线，但旅客可能仍在客房内；辨认目标后再开火。",
        ],
        "rule": "把背铐人质逐个扶起、一路带到撤离点；不解铐，人必须送完",
        "exfil": MOTEL_EXFIL,
        "initial_mult": 1.0,
        "beats": {
            "cut_first": "旅客已扶起，保持八米内护送；撤离点在南侧前场。",
            "evac_one": "一名旅客安全撤离，继续寻找另一名。",
        },
        "par": [210.0, 300.0, 420.0],
        "debrief": {
            "win": "行动结束。旅客安全撤离。",
            "lose": "行动失败。没能把人带出来。",
            "hostage": "旅客伤亡，行动失败。",
        },
    },
    {
        "mission": 2,
        "op": Objectives.HOLD,
        "name": "双环旅馆 · 守住前台",
        "brief_head": "守住前台办公室，警戒外廊增援",
        "span_note": "守圈：前台办公室；增援从北口与东西两翼进来",
        "story": [
            "外廊与公共区都通着前台，增援会从三个方向压进来。",
            "你站在圈里表才走 —— 走出去，时间就停在那儿等你。",
        ],
        "rule": "守住指定区域，站满时限；敌方援军会从外面一直进来",
        "hold": MOTEL_HOLD,
        "hold_name": "前台办公室",
        "hold_seconds": 90.0,
        "initial_mult": 0.5,
        "ingress": MOTEL_INGRESS,
        "beats": {
            "wave1": "外廊发现增援，注意公共区的侧门。",
            "half": "守点过半，离开办公室圈不会累计时间。",
            "wavelast": "末批增援接近，守住办公室。",
            "last30": "守点最后三十秒。",
        },
        "waves": [
            {"at": 16.0, "count": 2, "kind": 0},
            {"at": 34.0, "count": 2, "kind": 1},
            {"at": 52.0, "count": 2, "kind": 0},
            {"at": 70.0, "count": 2, "kind": 2},
        ],
        "par": [180.0, 240.0, 330.0],
        "debrief": {
            "win": "前台还在，增援没能夺回去。",
            "lose": "圈丢了。外廊失守。",
            "hostage": "旅客在圈里被流矢打死 —— 这局还是砸了。",
        },
    },
    {
        "mission": 2,
        "op": Objectives.RAID,
        "name": "双环旅馆 · 抢在引线之前",
        "brief_head": "拆除二层东侧客房装置；物证选收",
        "span_note": "装置在读秒；二层东侧客房",
        "story": [
            "客房里那箱东西能掀掉半层楼，物证散在同层，顺手就收。",
            "按住 F 拆 —— 拆的这三秒你得站在那儿不动，他们会知道。",
        ],
        "rule": "在引信走完之前拆掉装置；物证选收",
        "charge": MOTEL_CHARGE,
        "defuse_hold": 3.0,
        "fuse": 480.0,
        "beats": {
            "defused": "装置已拆除。",
            "fuse60": "装置还剩一分钟。",
            "fuse30": "装置还剩三十秒。",
        },
        "initial_mult": 0.75,
        "par": [240.0, 330.0, 420.0],
        "debrief": {
            "win": "装置已拆除，全身而退。",
            "lose": "东西拿到了，人没等到收工。",
            "hostage": "旅客死了。装置拆得再干净也不算赢。",
            "detonated": "装置起爆，行动失败。",
        },
    },
]


# ============================================================
#  查表
# ============================================================

## 这张图排了哪几种玩法（清剿永远在，且永远是 0 号）
static func ops_for(mission: int) -> Array[int]:
    var out: Array[int] = [Objectives.SWEEP]
    for r in ROWS:
        if int(r["mission"]) == mission:
            out.append(int(r["op"]))
    return out


## 排上"新玩法"的行数（不含各图那条合成的清剿行）—— 回归用它算平铺列表应有的长度
static func row_count() -> int:
    return ROWS.size()


## 主入口：按（图, 玩法）查一行。
## 查找顺序：手写行（ROWS）→ spec 派生行（spec 驱动图，见 _spec_row）→ 清剿行。
## 找不到就回落到该图的清剿行 —— 存档是明文可改的，读到「北仓·守点」这种没排过的组合
## 不能崩、也不能变成"没有目标"，回落之后 HUD 显示的行动名是回落后的那行，屏幕上不撒谎。
static func lookup(mission: int, op: int) -> Dictionary:
    var m := clampi(mission, 0, Missions.count() - 1)
    var o := clampi(op, 0, Objectives.count() - 1)
    if o != Objectives.SWEEP:
        for r in ROWS:
            if int(r["mission"]) == m and int(r["op"]) == o:
                return _fill(r, m)
        var cfg := _spec_op_cfg(m, o)
        if not cfg.is_empty():
            return _spec_row(m, o, cfg)
    return _sweep_row(m)


## 清剿行现场合成：文案与分数线逐字取自 missions.gd，本表不复制一份。
## op_label（2026-10-25 三新图转正）：北仓重置/商场重制的正局是自家运行时的整段玩法
## （封存行动/证物撤离），不走四玩法 —— 这两张图的 0 号行名字换成 op_label，别叫「清剿」撒谎。
static func _sweep_row(mission: int) -> Dictionary:
    var m: Dictionary = Missions.at(mission)
    var op_name := String(m.get("op_label", Objectives.name_of(Objectives.SWEEP)))
    return {
        "mission": mission,
        "op": Objectives.SWEEP,
        "name": "%s · %s" % [String(m["name"]), op_name],
        "op_name": op_name,
        "brief_head": String(m["brief_head"]),
        "span_note": String(m["span_note"]),
        "story": [],
        "rule": Objectives.rule(Objectives.SWEEP),
        "par": Missions.par(mission),
        "initial_mult": 1.0,
        "debrief": {"win": "", "lose": "", "hostage": ""},
        "hold_seconds": 0.0,
        "fuse": 0.0,
        "evidence_need": -1,
    }


static func _fill(r: Dictionary, mission: int) -> Dictionary:
    var out := r.duplicate(true)
    out["mission"] = mission
    out["op_name"] = Objectives.name_of(int(r["op"]))
    out["evidence_need"] = int(r.get("evidence_need", -1))
    return out


# ============================================================
#  spec 派生行（2026-11-04 包一修复）
#
#  教学楼 / 电视台是 spec 驱动图：四玩法的分数线与读秒只活在各自的
#  *.mission.json 里（builder 读的也是同一份），本表不给它们登记手写行。
#  修复前 lookup 对这两张图的非清剿玩法一律落回清剿行，而主管线在
#  objective_director.setup 里正是拿 lookup 的行喂 builder.configure_scenario、
#  builder 按 row.op 出行 —— 于是菜单里选的解救/守点/突袭在导演行被悄悄
#  换成清剿（builder 的配表再对也没用，它根本没收到那个 op）。
#  现在手写行没命中时，按任务表登记的 spec 路径在运行时读 operations
#  派生一行：数字仍只有 spec 一处来源，改 spec 即全线生效，不抄第二份。
#  进场景后 builder 仍用 configure_scenario 覆写成带锚点/文案/台本的
#  完整行；本行只负责「不进场景也要能查」的身份与分数线记账
#  （菜单行动名、结算 par、开局倍率、GameState 切图时的 op 存续）。
# ============================================================

static var _spec_cache := {}


## 这张图的 spec operations 表（没登记 spec 或读不到就空表 —— 回落语义不变）
static func _spec_operations(mission: int) -> Array:
    if _spec_cache.has(mission):
        return _spec_cache[mission]
    var ops: Array = []
    var path := String(Missions.at(mission).get("spec", ""))
    if path != "" and FileAccess.file_exists(path):
        var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
        if parsed is Dictionary:
            var raw = parsed.get("operations", [])
            if raw is Array:
                ops = raw
    _spec_cache[mission] = ops
    return ops


static func _spec_op_cfg(mission: int, op: int) -> Dictionary:
    for row in _spec_operations(mission):
        if row is Dictionary and int(row.get("op", -1)) == op:
            return row
    return {}


## 派生行：骨架取清剿行（键齐全、文案取自任务表），身份与数字逐项换成 spec 的。
## 剧情/台本/点位不在这里编 —— 那是 builder 的活，本行不复制它们。
static func _spec_row(mission: int, op: int, cfg: Dictionary) -> Dictionary:
    var out := _sweep_row(mission)
    var op_name := Objectives.name_of(op)
    out["op"] = op
    out["op_name"] = op_name
    out["name"] = "%s · %s" % [String(Missions.at(mission)["name"]), op_name]
    out["rule"] = Objectives.rule(op)
    if cfg.has("par"):
        var p: Array = []
        for v in cfg["par"]:
            p.append(float(v))
        out["par"] = p
    out["initial_mult"] = float(cfg.get("initial_mult", 1.0))
    for key in ["hold_seconds", "fuse", "defuse_hold", "waves", "evidence_need"]:
        if cfg.has(key):
            out[key] = cfg[key]
    return out


## 选单用的平铺列表：图 × 玩法。0 号必须是别墅·清剿（制作人验过的那一局是默认局）
## P1 主菜单聚焦：跳过 menu_hidden 的 WIP 图（实验室仍可玩）；0 号默认局不变。
static func menu_list() -> Array:
    var out: Array = []
    for m in Missions.menu_missions():
        for o in ops_for(m):
            out.append(lookup(m, o))
    return out


static func menu_count() -> int:
    return menu_list().size()


## 按平铺编号取一行（越界夹回，与难度/时段同一约定）
static func menu_at(i: int) -> Dictionary:
    var list := menu_list()
    return list[clampi(i, 0, list.size() - 1)]


static func menu_index(mission: int, op: int) -> int:
    var list := menu_list()
    for i in list.size():
        if int(list[i]["mission"]) == mission and int(list[i]["op"]) == op:
            return i
    return 0


# ============================================================
#  地图 / 玩法 分选（2026-10-25 制作人指令：选地图和选玩法分开）
#  菜单不再走「图 × 玩法」平铺列表，而是地图一行、玩法一行各自翻。
# ============================================================

## 正位地图列表（菜单「地图」行）：带版本标注的显示名
## P1 主菜单聚焦：跳过 menu_hidden 的 WIP 图（实验室仍可玩）。
static func menu_maps() -> Array:
    var out: Array = []
    for i in Missions.menu_missions():
        out.append({"mission": i, "label": Missions.menu_name_of(i)})
    return out


## 这张图在正位菜单上提供哪些玩法：任务表 menu_ops 显式给（北仓重置/商场重制只有
## 一条自家玩法），没给就回落到 ops_for（清剿 + 行动表里排了的）。
static func menu_ops(mission: int) -> Array[int]:
    var m := Missions.at(clampi(mission, 0, Missions.count() - 1))
    if m.has("menu_ops"):
        var out: Array[int] = []
        for o in m["menu_ops"]:
            out.append(int(o))
        return out
    return ops_for(clampi(mission, 0, Missions.count() - 1))


## 玩法行显示名：0 号行在有 op_label 的图上显示 op_label（封存行动/证物撤离），
## 其余显示玩法本名（清剿/解救/守点/突袭）。
static func op_display(mission: int, op: int) -> String:
    if op == Objectives.SWEEP:
        var m := Missions.at(clampi(mission, 0, Missions.count() - 1))
        var l := String(m.get("op_label", ""))
        if l != "":
            return l
    return Objectives.name_of(op)


static func par(mission: int, op: int) -> Array:
    return lookup(mission, op)["par"]


static func name_of(mission: int, op: int) -> String:
    return String(lookup(mission, op)["name"])


# ============================================================
#  波次缩放（纯函数，标准档逐字等于表里的数）
# ============================================================

## 增援人数按难度缩放，缩放系数就是「这一档清剿局有多少人 / 标准档 12 人」——
## 不另立一套难度语义：宽松就是人少，硬核就是人多，跟敌人 hp/伤害那四项同一个来源。
## 标准档系数 1.0 ⇒ 返回的表与 ROWS 里写的那份逐字相同（回归钉着这条）。
static func scaled_waves(rows: Array, diff: Dictionary) -> Array:
    var factor := float(diff.get("enemies", 12)) / 12.0
    var out: Array = []
    for w in rows:
        var row: Dictionary = w.duplicate(true)
        row["count"] = maxi(1, int(round(float(int(w["count"])) * factor)))
        out.append(row)
    return out


## 这局开局留几个人：initial_mult × 难度人数（守点局只留一半，另一半靠波次送进来）
static func initial_plan(diff: Dictionary, mission: int, op: int) -> Dictionary:
    var row := lookup(mission, op)
    var mult := float(row.get("initial_mult", 1.0))
    var out: Dictionary = diff.duplicate(true)
    out["enemies"] = maxi(1, int(round(float(int(diff.get("enemies", 12))) * mult)))
    out["marksmen"] = int(round(float(int(diff.get("marksmen", 2))) * mult))
    out["rush"] = int(round(float(int(diff.get("rush", 3))) * mult))
    return out
