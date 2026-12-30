# 2026-11-03 收尾：制作人 11-01 在途改动落地

起点：HEAD `83cdb67c`（2026-11-01 20:52，QBZ 入库），工作区 17 个文件未提交 + 教学楼整片未跟踪
（制作人在途，非本切片所写）。本轮只做**收尾与补账**：把已经改掉的口径接到断言上、清掉两处
读已删除属性的死代码、把第 5 张图纳进门禁与文档，然后分笔提交。**没有推远端**（75 笔待制作人点头）。

引擎 4.7.2.stable.official.ed1daf0bf，本机 RTX 4060。日志全在工程外
`F:\Dev\Projects\game-lab\_scratch\regress\`。

## 1. 口径三改接上断言（`verify` 835/2 红 → 838/0）

制作人 2026-11-01 拍的两条口径 + 一条收工规则，生产代码都改了，`tests/verify.gd` 还在按旧账问：

| 旧断言 | 现在 |
| --- | --- |
| 「突袭判据：拆了且收齐才收工」+「反证：只拆弹或只搜证都不收工」 | 拆了就收工；**物证选收**（一件没封也收工，收证仍进结算与「铁证如山」/抑制器解锁）；反证只留「装置还在读秒不收工」。与 `verify_ops.gd:306-308` 同口径 |
| 「同一位置连打 40 发腿，中间会有一次直接举手（可逮捕）」 | 旧 `LIMB_BREAK_CHANCE=0.24` 已撤，改成**反证**：满血连打 40 发腿一次都不举手。同一条加了命中计票 `leg_hits >= 30`（实测 40/40），否则「没举手」是白得的绿 |
| 清剿收工 = 敌人处理完 + 站进撤离圈 | `objective_director` 加人质账：**全扶起才算完**（`_hostages_done()`），`rescued` 进结算字段 |

「血见底那一发落四肢才跪地举手」这条入口没丢，由既有的 `_check_limb_mercy()` 段真调覆盖
（hp=`LIMB_MERCY_HP`、举手播报恰好一次、再补一发不重播），所以本片只钉反面。
`enemy.gd:42` 那句还写着「两条逼降路径」的注释一并改掉。

## 2. 两处读已删除属性的死代码（静默失效，不报错只失效）

抓门口径重做（`20794cb1`）把 `Player._hold_door/_hold_fired/_hold_started` 删了，两处消费侧没跟上：

- `tests/villa_round2/verify_interaction_occlusion.gd:22` `check(player._hold_door==null, ...)`
  —— 读不存在的属性会 SCRIPT ERROR 后按 `null` 短路，于是这条**永远为真**：假绿。改成问现役状态
  `_push_door`，改完仍 7/0 通过、0 引擎错误（`_scratch/regress/villa-round2b-20261103/`）。
- `tests/villa_round2/play_full_mission.gd` 的「等 handler 认账」循环 —— 同样死读，条件第一次求值
  就报错并整段放弃 `clear_door()`，`Input.action_release("interact")` 因此**没执行过**，按键留在按住态。
  清掉死读之后每扇门少刷 3 条引擎错误（整轮 8→0），但见下：这条改动把失败形态换了一种。

## 3. `spawn` 套件那条引擎报错（全量里唯一的非断言红）

全量跑出来 `spawn` 是 `checks=6 failed=0 exit=0` 但 `engine_errors=1`：
`NavigationServer navigation map query failed because it was made before first map synchronization`，
栈在 `reinforcements.gd:164 _snap` ← `_spawn_one` ← `tests/verify_spawn.gd:59`。根因是这条
`_snap` 在**导航面一次都没同步过**的时候问 `map_get_closest_point`：夹具建完 nav region 当帧就调用，
引擎报错后返回的是垃圾值，而 `_snap` 那句 `p.distance_to(at) > 2.5` 恰好把它兜成了「原样用入口」，
所以断言照过——**结果对，路径错**。修法按同一条既有分支走：`map_get_iteration_id()==0` 就直接返回入口，
不问引擎（增援在真局里永远晚于首次同步，这条守卫只让开局那一帧与夹具不再刷错误）。
改完 `spawn 6/0`、引擎错误 0。**没查清的是它是哪一笔引入的**：`reinforcements.gd` 自 10-23 没动过，
10-26 的全量还是 48/48 零引擎错误，所以是这 30 笔里的某笔改了调用时序——留给下次动增援时顺手归因。

## 4. 生产别墅 runner：verify 关掉了，play 仍红（本片的头号未结项）

- `verify_full_mission` **89/0 PASS**，预算已在 `51cabe10` 之后的在途改动里抬到 180s（实测 ~115s）。
  10-26 记的「预算过紧必超时」这条**可以划掉**。
- `play_full_mission` **FAIL**，且现在两种形态都红、都**不是预算问题**（69s 就出局，480s 预算空转）：
  - 死读版（11-03 上午）：操作员打到 B1 走廊，`hp=0.0 dead=true kills=5 handled=6 shots=34`，
    12 人局只处理了 6 个 —— 四肢不再概率逼降之后敌人站着头打，脚本操作员撑不住。
  - 清掉死读版：0 引擎错误，操作员在 `FrontApron_Collision (-2.779, 0.0, 9.750)` 前
    卡住 4649 帧出不了门，**一枪没开**就判负。
  - 4 个种子（20261019 / 20261032 / 4242 / 90011）红在同一处 → 不是种子运气，是夹具的操作员
    逻辑跟不上抓门/交互语义。要收这条得重写 `clear_door`/`move_to` 那套（对着 `_tick_door_push`
    重新量时序），属另一个切片，**不在今天这轮里糊过去**。
  - 证据：`_scratch/regress/villa-round2-20261103/`、`villa-round2b-20261103/`、`seed-*/`。

## 5. 第 5 张正位图「放学后教学楼」（id 4）入库，状态 WIP

- 10-31 起草、11-01 夜里收在途的那片：`scripts/classroom/`（world + builder + nav_stitcher）、
  `data/levels/classroom/` 五份 JSON、`tests/classroom/`（冒烟 + 三个 diag）、`tools/build_classroom_data.py`。
- 进门禁：`classroom_smoke`（11 项）**加进默认套件**，日常门禁从四件套变五件套 360 项；
  `--audit-maps` 默认加 4；`probe_map_audit` 认识新式 `initialize()` builder；
  `probe_achievements` 的「三图各拿 S」用例改成跟随 `Missions.count()`（写死 3 张在加图后空红过一轮）；
  `graphics_maps` 表加第八张 —— 教学楼自带 `CampusEnv/WorldEnvironment`，环境项/阴影预算/
  敌人视觉剔除/命中框不受动逐项落地，整表 **219 项 0 红**。
- 坑记一条：用 `--maps=classroom` 只跑一张图时，末尾「全局层」会假红（`far_interval` 要跑完全表
  才回到签名的 15Hz）。跨图层的东西得整表跑。
- **如实写明的未证部分**：`map_audit --audit-maps 4` 是仪器不是验收，它给的候选一条没结
  （navfit 26 / islands 26 / anchors 19 / edges 60 / overlap 19 / swing 100，`_scratch/regress/audit-map4-20261103/`）；
  par 由 `diag_route` 实测走路 546.6m 折算，未实机校准；教室深处锚点等课桌 nav 修好才能用。
- **入库代价要制作人过一眼**：教学楼是第 5 张图里唯一带烘焙几何的，五个 GLB 运行时全部要 load
  （building=campus_shell、shell=classroom_shell、furniture V1/V2/V3），合计 **44.5 MB 首次进仓**；
  仓库没有 LFS，而本机 push 有「HTTP/1.1 单次传输 ~46MB 被掐断」的既往记录（AGENTS.md）。
  不提交这五个文件的话，这张图的唯一副本就在这台机器的未跟踪目录里。

## 6. 门禁数字（本机实测，不借旧账）

- 快速五件套：`_scratch/regress/postfix-20261103/` → compile 145 / ui 37 / foundation 110 /
  mission_launch 57 / classroom_smoke 11 = **360 项，0 失败，0 引擎错误**。
- `verify` **838 项 0 失败 0 引擎错误**（61.7s）。顺手把 `_check_avoidance_outcome()` 的
  最紧间隙阈值从压在实测带下沿的 0.60m 抬到带外 0.58m（连跑 4 轮实测 0.60/0.63/0.67/0.68），
  并把原来只 print 的「贴压时长」变成判据（`<0.62m` 整局累计 ≤0.10s，实测 0.00s）。
- 全量 `--all`：**67 套全绿，111092 项断言，0 失败，0 引擎错误**，墙钟 19.2 分钟
  （`_scratch/regress/final-all-20261103/summary.json`，`sha256` 逐套在表里）。
  对照：10-26 那轮记的是「48/48 绿」，当时 SPECS 49；现在 SPECS 68（`--all` 跑 67，
  `map_audit` 按设计显式跑），AGENTS.md 的数字已同步。
