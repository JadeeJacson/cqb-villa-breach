# Bot 学习 P0–P2：本机规格补录（2026-11-11）

> **这份文档为什么存在**：原设计文档 `BOT_LEARNING_DESIGN.md` 与结账报告
> `P2_EVOLUTION_REPORT.md` 位于远程沙箱 `~/workspace/bot_learning_design/`，
> **本机不存在**（全盘检索 `F:/Dev/Projects` 无命中）。本文件把仓内可核查的
> 规格重新汇总，供接手者判读，不替代原文。
>
> **证据等级（全篇按此标注）**
> - **[代码]** 仓内 `.gd` / `.json` / `.py` 的实际内容与断言 → 可直接验证。
> - **[转述]** 工具文件头对「设计 5.2 / 6.2 / 6.3 / 6.4」的转述 → 是二手引用，
>   原文缺失，**不得当成已批准的设计定稿**。
> - **[提交]** `git log` 的提交序列与标题 → 只证明做过什么，不证明验收结论。
> - **[缺失]** 原文才有的内容（如 9 个 unmapped 参数的逐项清单）→ 保持空白，不推理填充。

## 1 时间线与提交序列 [提交]

2026-11-05 ~ 11-07，主线之外连续 25 笔左右，按阶段分组：

| 阶段 | 内容 | 代表提交 |
|---|---|---|
| P0 | 遥测记录层（`telemetry_recorder` + 结算点挂钩）、离线统计 `build_heatmap.py`、`verify_telemetry` 套件、事件信封字段修复与竞技场样本生成器 | `193e3e19` → `e07f01e5` |
| P1 前半 | 卡门专项（开门改先推后拉）、六图批量跑测 `batch_driver` + `run_batch` + heatmap 门格聚合、DefensePlan 生成器 v1（只生成不接线）+ 图册流水线、导航与帧预算修复 | `21a89da8` → `3337ea78` |
| P1 后半 | DefensePlan **v2 楼层拆分** + 六图计划落仓、布防接线（加载器 + 六图选择点加权 + 遥测审计）、导演 press/relocate 杠杆与玩家技能估计 v1、`verify_defense_wiring` 35 项 | `933f8e04` → `e3deb127` |
| P2 | BotProfile 参数收口、锦标赛运行器、进化主循环（两次定标）、四档产物落仓、实验性标注 | `8ea29cf3` → `177527f3` |

## 2 P0：遥测记录层 [代码]

- `scripts/telemetry/telemetry_recorder.gd` 在结算点写一行挂钩；`round_stats.py`
  把逐局 JSONL 聚合成账目，**全部取自既有事件字段，不新造数据源**：
  `dmg_by_defense / dmg_by_attack`（按 hit 的 attacker_role）、友伤 `ff_events_defense`
  （attacker_role=enemy 且 victim_role=enemy）、`kills_*`（kill 的 victim_role）、
  `throws_defense / throws_ineffective_defense`（投后 3 秒内无 player/buddy 受击）、
  `stuck_*`（combat/alert/search 状态在同一 1m 格驻留 ≥3s）、`engage_dist_defense`、
  `cover_occupancy_end`、`first_contact_dists`。
- 闸门 `--suites telemetry`（SPECS 最低检查数 16）。

## 3 P1：DefensePlan 布防计划

### 3.1 数据契约 [代码]

格式定稿见 `tools/telemetry/DEFENSE_PLAN_FORMAT.md`（`cqb.defense_plan` v2），
产物在 `data/telemetry/defense_plans/{villa,depot,mall,motel,classroom,tv_station}.json`。

- 站位倍率：`gain = route_heat / 全图最大 route_heat`，
  `multiplier = clamp(1 + gain_coef × gain, 0.5, 2.0)`，再过保底 `≥ 1/3`；
  存的是**倍率不是概率**，运行时抽样时才归一化。
- 巡逻：冷门路线（share < 0.15）上调，上限 ×1.5；没有真实巡逻数据的图
  `patrols` 为空，**不拿流线硬凑**。
- 投掷微调：入口集中度 `top_share > 0.60` 才触发，`|delta|` 恒为 1，item 固定 flash。
- 决定性：种子经整数散列派生，浮点 round 到 4 位，自带
  `--verify-determinism`（同输入同种子两遍字节一致）。

### 3.2 v2 楼层拆分 [代码]

v1 的 heatmap 是 XZ 柱口径、跨楼层混合；v2 新增 `grid.dwell_by_floor` /
`grid.flow_top_by_floor`，跨层流线不计入任一层，`gain` 按**本层**最大值归一化。
`stations[]` 增加 `floor` / `floor_unknown`；定不了层的站位倍率强制 1.0、gain 记 0。
楼层带与 `scripts/world/floors.gd` 的 BANDS 同源；教学楼 / 电视台按实测可行走面
标高（教学楼 0/4.8/8.4/12.0，电视台 0/3.4/6.8/10.2）自备带并落盘溯源。

### 3.3 运行时接线 [代码]

`scripts/telemetry/defense_plan_runtime.gd` 只做三件事：读计划、夹倍率、决定性加权抽选。

- **回退红线**：开关关 / 无文件 / 格式不符 → `active()=false`，所有 builder 走
  `baseline_order()` 原抽法，分配序列与接线前逐字一致（`verify_defense_wiring` 第 1 组钉住）。
- **决定性**：`seed_mix = 关卡种子 ⊕ audit.inputs_digest ⊕ Adaptive.digest(sd, career)`；
  用 16 位 hex 的 `inputs_digest` 而非 64 位整数 `digest`（后者经 JSON 会落进 float 精度）。
- **二次夹具**：站位 [0.5, 2.0] 后过 1/3 保底、`floor_unknown` 强制 1.0、
  巡逻 [1.0, 1.5]；投掷条目只收 `item=="flash"` 且 `|delta|==1`。
- **已知降级**：本仓库敌人**没有闪光库存**——进攻闪光是噩梦档冷却制能力
  （`enemy._tick_stun`），逼掩体破片雷同理（`_tick_flush`），两条路都没有「配几颗」的量。
  加载器只解析、校验、交遥测记账，**不伪造消费点**。
- 闸门 `--suites defense_wiring`（35 项，`verify_defense_wiring.gd`）。

## 4 P2：BotProfile 与进化

### 4.1 参数收口 [代码]

- `scripts/ai/bot_profile.gd` 加载 `data/telemetry/bot_profiles/<id>.json`，
  结构 `{profile_id, derived_from, version, classes{infantry/rusher/marksman/buddy}}`。
  `GameState.bot_profile_id` 是唯一选择面；缺文件 / 缺段 / 缺键一律回落到
  `baseline_v0` → 空段（调用方用代码现值作 default），**档案系统坏掉时行为等于没有它**。
- 测试 / 进化工具可用 `CQB_BOT_PROFILE_DIR` 指向仓外目录读候选档案（不入仓）。
- **28 参盘点：19 mapped / 9 unmapped** [提交 + 转述]。19 个 mapped 参数逐字等于
  `GENOME`（`run_evolution.py`）：`vision_cone_cos, vision_range_m, hear_gain,
  reaction_ms, peripheral_alert, burst_len, burst_gap_ms, peek_time_s,
  peek_cooldown_s, cover_score_w_dist, cover_score_w_height, cover_score_w_angle,
  advance_speed_pref, retreat_hp_frac, grenade_cooldown_s, callout_radius_m,
  morale_hit, morale_recover_s, surrender_threshold`。
- **9 个 unmapped 的逐项清单 [缺失]**：仓内只说明「无对应机制、不进基因组」，
  其中 `aim_settle`（公平红线 150ms）被点名；`reaction_ms` 域下限 230ms 高于该红线。
  其余 8 项不可考，**不要凭推理补**。
- `verify_bot_profile` 钉住「基线值逐项等于代码现值」与「出生级零漂移」，
  含 `Enemy.KIND_CFG` 的 burst 中枢与 `burst_cd` 对照、`bad id` 回落。
  默认 `baseline_v0` 行为与接入前逐字一致。

### 4.2 基因组与适应度 [代码 + 转述]

- 一个个体 = 三兵种参数组打包的完整守方档案；19 参 × 3 兵种 = **57 基因**。
  `buddy` 段逐字复制基线（攻方恒定）。`GENOME` 域以设计 6.2 为准，设计域不含
  现行值时以「初始 = 现值」扩域；`marksman.burst_len` 下限例外取 1。
- **攻守交换不可行**：BotProfile 只参数化守方敌人，攻方恒为脚本操作员队 +
  生产 Buddy AI。因此只打守方局，「交换比」实现为两档分别守同一组配对种子 / 路线。
- 单局得分（守方视角，6.4 公式逐字落码）：
  ```
  100×held + 4×kills_by_defense − 3×kills_by_attack
  + 0.5×(dmg_by_defense/10) − 0.3×(dmg_by_attack/10)
  − 2×stuck_defense − 1×throws_ineffective_defense
  − 0.01×sim_seconds − 10×ff_events_defense
  ```
  `done=false`（超时 / 未完成）记 **−500**；个体适应度 = 当代 2 局中位数（防运气局）。
- 协议（6.3）：种群 12、精英保留 8、均匀交叉、高斯变异 σ=域宽 5%、
  逐基因 30% 概率、每 10 代注入 4 随机、每 5 代与 gen0 最优打复古赛。
- 行为体检（带外只标记待审、不自动晋级）：`engage_dist_mean` 须在 1–22m，
  `stuck_per_match > 35` 标红。

### 4.3 地图池与两次定标 [代码]

- 电视台（map 5）**硬编码留出**，进化全程禁用，启动时自证（池里出现 5 直接退出）。
- 初版：每代 3 局（别墅/北仓 + 第三槽轮换）、8 代、预算 9h。
  `gen0` 跑 28 分钟仅完 2/36 局 → 按实测重开（**未消费任何适应度结果，公式与协议未动**）。
- v2 定标：商场局在 4 并行下 269–894s、6 局全 timeout、操作员只处理个位数敌人
  （近零信号）；一代 36 局按当时速率约需 5 小时。故改为**每代 2 局（别墅 + 北仓）**、
  商场退出训练轮换只进验收（双方同条件）、验证轮换取消（由复古赛与留出图承担）、
  计划 10 代、预算 5.5h。商场 / 电视台帧上限 9000（150 模拟秒），其余 15000。
- 设计原案 48×12×40 在单局 228–604s 的实测下需数百小时，明确记为不可达，
  按「宁小而跑完」缩减。**这一步是规模缩减，不是方法验证通过。**
- 断点续跑：`state.json` 落盘种群与历史，同命令重跑即续。

### 4.4 验收赛口径与结果 [代码 + 提交]

- `run_acceptance.py`：`elite` vs `rookie`（rookie 侧直接用 `baseline_v0`，同物），
  种子段 990xxx 与进化种子完全不重叠，训练图 [0,1,3] + 留出图 5，
  默认每图每档 6 局（5 种子 × 路线 0/1 的实现见脚本）、parallel 4、timeout 1800s。
- **达标线**：训练图交换比 ≥ **1.5**，电视台留出图 ≥ **1.3**。
- **2026-11-07 结论：四图全部未达线**。商场 1.13、电视台 0.26；
  别墅与北仓精英得分反而低于新手。进化只跑完 **2 代**，样本不足以学出分离度。
- 裁决（Turner，2026-11-07）：**按机制合入**——加载器、锦标赛 / 进化工具、
  四档档案落地，难度分档标注 `experimental`；**重验通过前不作正式难度依据**。
  该结论已写进 `data/telemetry/bot_profiles/*.json` 的 `status` / `note`、
  `GameState.profile_for_difficulty()` 注释、README 与本表。
- **2026-11-11 本机大样本重验（160 局完整版）**（每图每档 20 局、独立种子段 990xxx、
  8 并行）：修复电视台正式开局建图缺陷后 **160/160 局全部完成**，无 timeout / 无建图失败。
  elite 均分在**四张图全部低于** rookie（别墅 −52.87 vs −32.19、北仓 −91.75 vs −79.26、
  商场 45.16 vs 47.66 / 交换比 0.948、留出图电视台 26.60 vs 43.46 / 交换比 0.612 < 1.3），
  **0/4 达线，四档继续维持 experimental**。
  详见 [`docs/qa/BOT-LEARNING-20261111.md#p2-reverify-20261111`](qa/BOT-LEARNING-20261111.md#p2-reverify-20261111)。
  阶段性 143 局版（留出图当时判为不可评估）已作废。
- 四档来源：`rookie = gen0 基线(=baseline_v0)`、`veteran = gen0 最优(g0i7)`、
  `elite = gen1 最优(g1i5)`、`ace = elite + 协同组精英中位`。
  映射：标准→rookie、硬核→veteran、噩梦→elite、噩梦且小队战术档→ace。
  `rookie` 与 `baseline_v0` 数值等价，区别只在身份与 `derived_from` 记账。

## 5 本机门禁与复现命令

引擎固定 `F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`，
日志 / 产物一律落工程外（`_scratch/`）。

```powershell
cd F:\Dev\Projects\game-lab\cqb-villa-breach
# 相关三套专项（默认六件套不含它们）
python tests/run_regression.py --godot <godot-console.exe> --output F:\Dev\Projects\game-lab\_scratch\regress\<名字> --suites telemetry defense_wiring bot_profile
# 单局锦标赛（一局一进程，headless --fixed-fps 60）
python tools/telemetry/run_tournament.py --godot <godot-console.exe> --out <工程外目录> --def-profile elite --maps 0,1 --seeds 101,102 --routes 0 --parallel 2
# 进化（长任务；--work 必须工程外）
python tools/telemetry/run_evolution.py --godot <godot-console.exe> --work <工程外目录> --pop 12 --gens 10 --parallel 4 --budget-hours 5.5
# 验收
python tools/telemetry/run_acceptance.py --godot <godot-console.exe> --out <工程外目录> --per-map 6 --parallel 4
```

`run_tournament.run_job` 已为每局设 `XDG_DATA_HOME` **与 `APPDATA`** 隔离 profile，
不会写真实存档；日志解析前做 CRLF 归一化（`.replace("\r\n","\n")`）。

## 6 仍然缺失 / 红线

1. **原文缺失**：`BOT_LEARNING_DESIGN.md`（5.2 / 6.2 / 6.3 / 6.4 / 6.5 / 10.2 全文）、
   `P2_EVOLUTION_REPORT.md`（逐代适应度、逐局账目、四图交换比原始表）、
   `P1_WIRING_REPORT`。本文件只汇总仓内可见事实，**不等价于原文**。
2. 9 个 unmapped 参数清单、设计 6.2 的域出处、48×12×40 原案的完整理由均不可考。
3. 四档仍是 `experimental`；`baseline_v0` 不得被进化改写（收口基线）。
4. 不得把「按机制合入」读成「验收通过」，不得把 379 项默认六件套绿读成
   P0–P2 三套专项绿，也不得借用旧代数 / 旧交换比数字。
5. 进化与验收是**离线工具**，不被游戏运行时引用；`--work` / `--out` 落在工程内会污染仓库。

## 7 成本问题已由环境迁移解决 [实测]

2026-11-11 本机实测：单局 **41.2 秒**（独占）/ 中位约 64 秒（8 并行），
沙箱记录的 228–894 秒是 Linux 软渲染口径，**瓶颈是环境不是算法**。
因此不需要改适应度公式、砍帧上限或提前终局——那些都会改变被测对象；
正确做法是在本机跑、把并行度提到 8、把样本量恢复。
完整进化（10 代 × 12 种群 × 2 局 = 240 局）按此速率估计 25–40 分钟可跑完，
2026-11-11 已在本机**跑完 10 代 / 244 局 / 1.12 小时**（原被建图缺陷阻断），结论见
[`docs/qa/BOT-LEARNING-20261111.md#p2-evolution-20261111`](qa/BOT-LEARNING-20261111.md#p2-evolution-20261111)：最优 `g9i9`
经 160 局正式规模复验四图差值全为正、留出图 1.664 达线，说明代数不足是四档不达线的主因；
但候选仅 1/4 达线（商场 1.053 未达、两图比值无定义），四档仍未替换。
原阻断项「电视台锦标赛开局 `wrong_nav_owner`」同日已定位并修复（`6a758735`，
时序竞态：资源已就绪但 server graph 未提交），详见
[`docs/qa/BOT-LEARNING-20261111.md#nav-owner-fix-20261111`](qa/BOT-LEARNING-20261111.md#nav-owner-fix-20261111)；
**修复只让留出图变得可评估，没有翻转四档不达线的结论**。
