# VILLA BREACH

Godot **4.7.2** / GDScript 的 Windows 单机近距离战术游戏。目标是完成可分享给朋友的游戏闭环：背景与教学、靶场、行动准备、观察与交战、任务、撤离复盘；枪械取 COD16 的爽快反馈，战术取 Ready or Not 的节奏，玩家主导、搭档辅助。

> 项目处于重构与制作中，不是已完成产品。已经制作人验收的内容（含早期由较低一级模型制作的部分）视为可信基线；未通过项仍按最新验收记录保留，不能以已提交或已合并代替验收，接手时不必为复核而整体重跑回归，只验证本次新改动及其影响面；“测试通过”只证明该套件的契约，不等于地图、手感或产品方向正确。

## P28：按需开启的整局战术复盘

主菜单手动开启录制，结算后默认第三人称自由飞行；整局时间轴、独立存盘、角色配色与可选透视。默认关闭，以低画质/无光照/简化角色换取较低开销；不是视频或原骨骼动画还原。操作、取舍和硬上限见 [战术回放说明](docs/TACTICAL-REPLAY.md)，本分支实测见 [P28证据](docs/qa/tactical-replay-p28/README.md)。本段不表示已经并入 main，也不代表全部 A–H 或目标硬件验收完成。


## 双环旅馆 · 最新主线整合（#68）

两层16客房、四行动、AI队友与五尺寸选择页已接通；原主菜单同时保留旅馆、商场和既有入口。整合 main `1e107095` 后选定 **7,463项/0失败**，采用主线现代四槽FPS契约，不是旧兼容视觉夹具。完整日志、12张真实软件渲染与范围见[整合验收](docs/qa/motel-ring/integrated-main/README.md)。不是全仓库全套或成品验收；真人完整实战、最终美术、Windows RTX4060性能未签收。

## 北仓完整重置任务（2026-10-23，#77，WIP／未验收）

全新仓库布局与独立「封存行动」已制作，接入原版玩家、搭档、敌人、人质、武器、证据与结算；**不替换主菜单默认地图，不修改共享生涯存档格式**。运行：`python tools/depot_reset/launch_mission.py --godot /path/to/Godot`，使用官方 Godot 4.7.2；隔离目录为 `VillaBreachDepotResetLab`。

R38 干净副本八阶段引擎测试通过，R40 打包冷启动检查通过；仅证明所列夹具范围，不代表完整游戏、人工通关或最终美术验收。本次收尾未重跑合并后全仓库 compile/ui/verify/ops/buddy 套件；Windows 执行、目标 GPU 性能和完整人工战斗仍未验收。按用户明确授权，以 WIP 方式准备并入 main，保留其余并行功能。

详细入口、证据、未验证项与回退方式：[收尾记录](docs/DEPOT-RESET-MAIN-CLOSEOUT.md)、[R38 交付](docs/DEPOT-RESET-DELIVERY-R38.md)。

## 当前状态（2026-10-22）

> 下列条目按 GitHub PR 记录（合并时间与标题）整理，**未在本次整理中重新实测**；“已合入 main”不等于“已验收”。

**已合入 main 的主要能力**

- **人物**：164 骨原生蒙皮角色已接入正式游戏——八方向步态（#34/#35）、姿态反馈：窄步态/低肘/35°探头（#36）、投降/上铐/人质起立/队友反馈/转身及捡枪（#37）、稳定性与过渡抛光（#44）、战术动作 P4–P6（#49）、死亡布娃娃与武器脱手模块（#29），经 #55 接入 Enemy / Buddy / Hostage 正式死亡路径（WIP，完整游戏与实机验收未完成）。
- **第一人称**：状态机 + V4 手臂 + 姿态管线 + 手感增强层（#41/#48；F9 可 A/B 开关）。
- **战术**：搭档指令生命周期、夜视设置与独立投掷物系统（#30，E1–E5）。
- **枪械**：枪表 6 把可选（AR-15 / VK-9 冲锋枪 / M870 / M490 短管 / P-17 / IR-40 发射器），部分靠战绩解锁；AK 外观与可复用光学件（#50）；管式霰弹枪与紧凑冲锋枪的写实模型（#51/#52，标题带 WIP，FPS 接入程度以各自 PR 正文为准）。
- **主菜单**：开局、装备、战功、说明在主页；**行动（地图 + 玩法）/ 难度 / 时段现在也直接在主页右侧「行动选择卡」里翻**（装备面板里的同名按钮保留，两处同步）。

**仍在 Draft 的分支**

- #53 实验室三层分级 + 实验室 Hub + 白盒启动器 + 武器 roster 实验室。
- #54 UI 风格重做（夜间机位 / 行动档案）+ 冲突点修复，**未在引擎里跑过**，合并前按 `docs/UI-STYLE-2026-10-22.md` 的“本地验证”走一遍。

**已知未闭环**：历史综合 verify 曾为 804 项 / 3 失败；本轮资源恢复后实际重跑为 786 项 / 15 失败，含 FPS 契约差异、搭档指令失败（根因待诊断）及测试释放后访问。严格自然落地仍未收口；正式任务测试驱动修正后已连续三轮27/0，见文末本轮人物记录；不以局部套件通过宣称全游戏通过。

制作人要求按新参考图重制人物：保留头盔本体，可省略头盔复杂附件及眼镜；适配当前 164 骨，不换骨架，不直接覆盖生产角色。当前事实、失败证据与兼容门槛见[人物当前状态与重制基准](docs/CHARACTER-CURRENT-STATUS-2026-10-21.md)；其他功能的入口见[功能入口表](docs/FEATURE-MAP.md)。

## 接下来的制作顺序

**先做透一张地图（暂以别墅为样板）→ 人物识别与骨架动作 → 枪械手感、换弹/检视/模块化配件 → 夜视、投掷物与搭档深化 → 完整流程收口 → Windows 实机试玩。**

地图按连续可玩区域同时推进结构、家具、材质与灯光；尺度、门洞/楼梯、导航和真实通行与美术一起验，不等整栋灰盒结束才开始视觉制作。旧几何与低模家具不是必须保留的规格；基础灯光与完整流程骨架并行。现有执法保持正确，不继续堆规则。完整小队、多人联网、搜刮经济不在首版范围。

当前已在 M0 技术样板之上制作带完整家具的别墅起居翼切片，不代表整栋别墅、敌人整合或完整游戏完成；具体门槛、Blender 管线、质量与复用要求见 [完整游戏制作计划](docs/DEVELOPMENT-PLAN-2026-10-14.md)。

## 当前范围

- 四张地图：**夜袭别墅 → 北仓 → 夜栖旅舍 → 商场**。地图身份使用 `villa/depot/motel/mall`，不把菜单位置当永久 ID。
- 商场为 **B1 / 1F / 2F / 3F** 四层；旧版三层/屋顶布局不是现行关卡规格。
- 清剿、解救、守点、突袭按行动配置开放，不是每张图都有全部模式。
- 单人、可选一名 AI 搭档；已有门交互、射击/投掷、听视感知、据守、威慑/投降、逮捕、人质、物证与结算实现。
- 参数与平衡仍需玩法验证。当前实现只能证明“现在怎样”，不能单独证明“应该怎样”。

配置入口：[地图](scripts/world/missions.gd) · [行动](scripts/world/scenarios.gd) · [全局/难度](scripts/core/game_state.gd)。

## 运行

使用 Godot **4.7.2 stable** 打开本目录的 `project.godot`，按 F5；或：

```bash
godot --version
godot --editor --path .
# 直接启动游戏（需要图形环境）
godot --path .
```

Windows 可用 `start-game.bat`，但脚本依赖相邻引擎目录；未采用该目录结构时直接使用 Godot 编辑器。Headless 只用于自动化，不是第一人称体验验收。

## 新别墅 · 起居翼精修切片

在主菜单点击右下角 **「新别墅 · 环境预览」**；或在编辑器打开 `scenes/dev/villa_art_slice.tscn` 按 F6。

- 连续玄关、客厅、餐厅、廊厅、楼梯与二层廊道；原创建模的软包沙发、木作/柜体、餐桌椅、窗帘、灯具、绿植与餐具，5 组可追溯 CC0 PBR 材质。
- 使用真实 Player、既有武器与动态门，不是 Blender 离线宣传渲染。**尚未接入完整任务、敌人布点和整栋别墅**，旧四图仍从原入口运行。
- WASD/鼠标移动观察，F 门、T 手电、F8 室内灯、F9 Balanced/Low、F3 统计；Esc 放开/捕获鼠标，Shift+Esc 回主菜单。
- 该区 202,404 实例化三角形、245 个网格实例、3 盏世界阴影灯；玩家手电另计。这是结构/图形检查，不是 4060 笔记本帧率验收。

```bash
godot --path . res://scenes/dev/villa_art_slice.tscn
python3 tools/validate_villa_art.py
python3 tests/run_regression.py --godot /path/to/godot \
  --suites compile villa_art nav_ready render_layers art_entry ui --output /path/outside/project/qa-art
```

制作内容、Blender 重建、材质来源、真实通行与画面检查的边界见 [起居翼阶段记录](docs/VILLA-ART-SLICE-2026-10-14.md)；[环境美术方向](docs/ENVIRONMENT-ART-PLAN-2026-10-14.md) 不把预算目标冒充实机测量。

## 血迹 V1

新增真实命中墙血、倒地后渐长血泊、门随动与关闭/少量/标准设置；不改变伤害规则。观察场 `scenes/labs/blood_lab.tscn`（Godot 4.7.2 打开后 F6），不替换F5主入口。实现范围、命令、实画与未完成验收见 [血迹 V1](docs/BLOOD-V1-2026-10-15.md)。墙面溅血和地面血泊按制作人确认线性放大到初版2倍，经PR13正常整合；目标机性能与门口偶发超时仍待确认，不称全游戏完成。

## M0 地图技术样板

目标硬件已确认为 **RTX 4060 笔记本**，不是桌面卡。1080p/60 FPS 仍是待 Windows 实机验证的目标。

- 在编辑器打开 `scenes/dev/level_sample_lab.tscn` 后按 **F6**，不会替换 F5 的现有游戏入口。
- **WASD / 鼠标**移动观察，**F** 操作门，**T** 手电，**Esc** 释放/捕获鼠标；使用现有真实 Player，不是自由飞行摄像机。
- 样板包含真实 Blender 导出的房间、门洞、走廊、地板接缝与楼梯；是尺度和管线试验件，**不是成品美术或重制别墅**。
- `data/levels/villa_blueprint.json` 是新别墅动线/房间/关键点草案，尚未接管旧关卡的出生、导航或 AI 决策。

```bash
# 直接运行技术样板（有图形环境）
godot --path . res://scenes/dev/level_sample_lab.tscn
# 校验资产结构、源文件指纹和导出清单（不代替实际导入/物理测试）
python3 tools/validate_level_assets.py
# 房间语义、门的坐标变换、真实角色双向通行
python3 tests/run_regression.py --godot /path/to/godot \
  --suites compile level_definition door_space level_sample --output /path/outside/project/qa-m0
```

重建 Blender 源、实测证据、到达距离与平台净空的教训、未完成项见 [M0 地图与资产管线记录](docs/M0-MAP-PIPELINE-2026-10-14.md)。

## 验证

日志和隔离存档放在工程目录外，先导入再测试。入口同时检查退出码、完成标记、检查数量与引擎错误；警告单列。不能只看 Godot 退出 0 或某行“全绿”。

```bash
# 不需要引擎的验收入口反证
python3 -m unittest discover -s tests/tools -p 'test_*.py'

# 快速契约门禁
python3 tests/run_regression.py --godot /path/to/godot \
  --suites compile audit_contract spawn foundation --output /path/outside/project/qa-fast

# 标准回归；默认含独立威慑仪器，耗时较长
python3 tests/run_regression.py --godot /path/to/godot \
  --output /path/outside/project/qa-full

# 四图探索性审计；它不是整图验收证书
python3 tests/run_regression.py --godot /path/to/godot \
  --suites map_audit --output /path/outside/project/qa-map

# 缩小复现范围；必要时增加 --trace-audit-paths 记录每次查询端点
python3 tests/run_regression.py --godot /path/to/godot \
  --suites map_audit --audit-maps 3 --audit-only islands anchors \
  --output /path/outside/project/qa-mall
```

### 如何读结果

- 标准套件通过，只证明该套件执行的契约；不证明整张地图无缺陷。
- `audit_contract` 用独立地面、低天花、断开导航区等夹具检验诊断器本身。
- `map_audit` 的 `passed` 只代表仪器无错误地完成指定地图/检查；`map_acceptance` **始终是 `not_assessed`**。含引擎错误、漏图、漏检查或超时即失败。
- `map-audit-findings.json` 保存候选、查询状态和覆盖；AABB 相交、单条射线与导航顶点采样不等于确认缺陷数。输出截断也不等于没有其他候选。
- 威慑仪器自检不等于概率平衡达标；headless 不验画面、动画、输入手感、帧率或目标硬件性能。

## 当前未关闭的风险

- 制作中预览早期出现过一次导航 `timeout_map_sync`；最终相关回归、独立复测及额外 8 次菜单往返未复现，但未定位根因，不认定已根治，详见起居翼阶段记录。

- 商场屋顶端点的导航查询仍有原生错误，需定位网格/查询原因；没有通过跳过屋顶样本将其消红。
- 部分短测仍出现音频对象退出清理警告。
- 门洞、站位、边缘与碰撞宽相交仍有待复核候选；没有宣称全场几何验收通过。
- 整图剩余精细资产、完整人物动画管线、换弹/检视/每枪配件、夜视与完整教学/行动准备流程仍需制作；AI/搭档与地图语义按当前切片改造，不能把路线图当已实现列表。

## 维护入口

- [开发方向与分阶段计划](docs/DEVELOPMENT-PLAN-2026-10-14.md)
- [工程与验收规范](docs/ENGINEERING-STANDARDS.md)
- [本批审计器重构与实际验证](docs/AUDIT-REFACTOR-2026-10-14.md)
- [首批修复记录（历史快照）](docs/TAKEOVER-REPORT-2026-10-14.md)
- [追加式重构账](docs/REFACTOR-2026-10.md)
- [功能入口表](docs/FEATURE-MAP.md)
- [UI 风格说明（2026-10-22）](docs/UI-STYLE-2026-10-22.md) · [冲突点复查](docs/CONFLICT-REVIEW-2026-10-22.md)

制作人已授权阶段成果直接提交 GitHub **`main`**，不再交付压缩包；WIP 并入 main 的门槛见 `AGENTS.md`「合并门槛」；使用可回退的普通增量提交，禁止 force-push、覆盖并行修改或推送合成基线。方向和架构可以根据独立证据重构或重写，不为维持旧断言继续堆补丁。

旧 README 混合了过时地图、人数、断言数与历次“已修复”结论，已退出当前规格入口；其内容保留在 [Git 历史](https://github.com/JadeeJacson/cqb-villa-breach/blob/11d95cbbd34381ff3a762b874d0b6024a3bc7204/README.md)，其内容已被现行文档取代，仅供追溯。

### 投降受击下沉修复（WIP）

已修复投降敌人在受击硬直期间因无碰撞重力移动而逐枪下沉的问题。Godot 4.7.2 原生窄范围物理复现：修复前 69 项 / 35 失败，修复后 69 项 / 0 失败；未完成完整游戏编译、入口实玩与 Windows/GPU 验收。详见 `docs/qa/character-ragdoll/SURRENDER-HIT-GROUND-SINKING.md`；WIP 合并不等于正式验收。

### 主游戏死亡表现接入（#55，WIP）

从现有 `start-game.bat` 进入行动，Enemy / Hostage 致死与 Buddy 流血死亡调用统一布娃娃演出、武器脱手及尸体生命周期；不需要实验室开关。投降受击下沉修复 #59 保留。按制作人本次明确授权接入 main，但不等于完成完整入口实玩、目标 Windows/GPU 或正式任务验收；本轮受控测试结果和未测项目见 `docs/qa/character-ragdoll/MAIN-INTEGRATION-20261022.md`。

### 本轮人物与死亡收口（WIP）

完整工程已实际通过编译72项、正式角色死亡29项、真实弹道投降受击180项（旧逻辑负对照34失败）、捡枪47项；这取代“仅最小物理夹具”的验证范围，但不等于完整任务验收。手臂自接触改进通过严格28项和受控死亡23套7985项；严格自然落地仍389项/10失败，个别世界碰撞代理峰值仍有风险。身体/武器接触音效接入正式死亡路径，57项通过，音色/Windows实听未验。多人同步死亡仍有激活尖峰，性能不达标。

本轮旧综合verify786项/15失败，含过时FPS/搭档契约与测试释放后访问；正式别墅早前路线卡点保留；修正自动测试驱动的真实长按确认/邻门接触过滤后，正式三轮27/0（不是人工试玩/目标GPU验收）。PR63另修腹部初速度采样覆盖，18/0。旋转惯性交接现已补齐有界世界角速度，实际骨骼夹具22/0，改后再跑受控23套7985/0与正式三轮27/0；全姿态目检仍未完。后续诊断与全次数记录见[长任务计划](docs/qa/character-production-closeout/PLAN.md)、[接触修订](docs/qa/character-production-closeout/CP2-CONTACT-WIP.md)与[正式接触音效](docs/qa/character-production-closeout/CP4-PRODUCTION-AUDIO.md)。默认入口和存档未改，合入不等于全部验收。


## 人物收尾 R2 运行时预算（2026-10-23，#65，WIP）

已在当前正式角色适配器加入依赖链 IK、骨索引/P5 缓冲复用、保守表现调度和静态地面探测缓存；保留最新角速度交接、死亡音频、掉枪缓存和尸体管理。默认主入口、项目设置、存档格式未改。`--character-perf` 仅 CPU 阶段计数；`--character-reference` 不是完整历史版本 FPS 对照。

本轮同一运行时代码实测：compile72/0；ops230/ui24/buddy72/blood67 均0失败；真实角色唤醒27/0；21组动作对照63/0、945帧；受控布娃娃23套7985/0；正式别墅三轮27/0；默认120秒真实角色清理15/0；8/16/24人同帧死亡候选与参考各66/0。均保留原始日志，不以断言数量冒充独立功能数。Linux headless CPU 与软件渲染不是 Windows/GPU/FPS 或人工实玩验收。

**仍未收尾**：严格布娃娃389/10；遗留综合786/15及生命周期错误；新增持续步态诊断暴露的斜向滑步/侧移脚部交叠（R3独立修正中）；目标设备/耳机/键鼠实玩。完整边界、失败尝试与回退见 `docs/qa/character-production-closeout/PERF-ADAPTATION-20261023.md`，遗留分类见同目录 `LEGACY-GATE-TRIAGE-20261023.md`。本条 WIP 进 main 不代表人物模块最终验收。


## 人物收尾 R3 脚步接触修正（2026-10-23，#69，WIP）

移除斜向步态的身体局部 x 单轴夹限，保留完整线性支撑轨迹，消除约10cm的斜向支撑期滑步；横移步态按半周期行程与既有脚部代理尺寸设置对称基础间距，不改角色速度、AI、根运动、全局物理和存档。

新增16方向持续运动门禁：含全腿3D代理检测的基线64/6 → 候选64/0；相关15个角色/动作场景通过，compile72/0；实际引擎侧移/斜向录像完整72帧，已检查画面。该结论不等于楼梯/所有环境/键鼠实玩/Windows GPU验收；严格布娃娃与遗留综合门禁仍另行追踪。完整失败链和原始证据见 `docs/qa/character-production-closeout/DIRECTIONAL-FOOT-CONTACT-20261023.md`。最终正式任务复跑结果以该文末更新为准。

## 北仓素材库美术收尾（2026-10-24，#83，WIP／平台验收待完成）

制作人确认当前画面效果可接受并授权收尾并入main。15种原始素材库模型已接入北仓独立封存行动，包含PBR材质、货架层位适配、叉车/结构细节及灯光修正；原586个碰撞形状不变。沿用 `python tools/depot_reset/launch_mission.py --godot /path/to/Godot`，不替换默认入口，不改共享存档。

本轮八阶段回归全通过；合并前补跑art_contract57/0、Python24/0。证据限恢复R38依赖的隔离工程，非最新main全仓compile/ui验证；Windows、RTX4060、声音和完整人工战斗未验收，GitHub checks读取403，不宣称CI通过。普通merge保留并行成果，合并不等于整款发布验收。详见[本轮主线收尾](docs/DEPOT-ART-MAIN-CLOSEOUT-20261024.md)，最终是否已合并及准确SHA以PR #83为准。

## 人物收尾 R5b 搭档测试夹具修正（2026-10-23，#71，WIP）

旧综合测试把已倒地搭档当成能执行命令的人，直接诊断已确认三种指令被正确拒绝为 `buddy_downed`。改用独立存活测试主体，实际破门/闪光/手雷指令通过；救援测试不再通过改死亡标志强行复活旧布娃娃。生产保护规则未改，真实角色独立指令与失能拒绝20/0，组合源码compile72/0。

本轮官方完整综合结果为 **804项／5失败**，无引擎报错或警告，本次未超时；不以这一轮宣称所有时序问题永久解决。剩余5项涉及第一人称 FOV、后处理层选择、ADS准星、枪口几何与旧换弹驱动，仍为红门槛；严格布娃娃389/10及目标设备人工验收也未关闭。原始全量日志、直接因果证据和失败分类见 `docs/qa/character-production-closeout/LEGACY-GATE-TRIAGE-20261023.md`。


### 人物组合验收：正式操作员防夹反例（2026-10-23，WIP）

新增实际B1半开门+墙体固定反例：原9/3→选门单修9/2→实际受阻侧退9/0；只改自动游玩测试输入策略，不改玩家/门/地图碰撞/导航。组合compile72/0，未改转身的同地图对照三轮27/0；最终转身+修复后的完整三轮27/0、exit0、三次won且各3证据，无引擎错误/警告；这仍不称人物模块最终验收。原始失败和具体边界见`docs/qa/character-production-closeout/OPERATOR-DOOR-RECOVERY.md`。


### 人物快速转身连续性（2026-10-23，限定切片通过 / 模块WIP）

#75修复骨盆水平偏移和重心随root瞬间翻转而脚仍分步的空间错配；基线54/6→最终54/0，平移+90°夹具54/0，原48项合同不变。最终输入18套角色专项全绿、组合compile72/0；结合#78实际主入口三轮27/0。默认材质及降级材质在Linux Compatibility/llvmpipe各完整170帧，VSync警告保留；不是默认forward_plus或Windows/GPU人工验收。原正式4/1、超时、中间失败不删。严格物理389/10、综合804/5、同步死亡尖峰和完整设备/环境声画仍开放，见`docs/qa/character-production-closeout/TURN-PELVIS-SPACE.md`与REPLAN。


### 死亡激活精确指纹复用（限定优化通过，模块WIP）

单槽精确值复用避免相同骨架重复字符串格式化；同步核对骨名/父索引/local rest，不依赖延迟通知或角色ID，不改签名字节/存档/死亡时序/物理。等价负向230/0、compile72/0、23套7985/0、生产死亡矩阵624/0、手臂28/0、实际主入口三轮27/0；原严格389/10的SAMPLE/FAIL逐字未变，仍红。串行8/16/24角色各66/0，候选耗时低于两侧基线但24角色仍约151ms CPU尖峰；仅受控Linux CPU，非GPU/60FPS认证。详见`docs/qa/character-production-closeout/REST-FINGERPRINT-CACHE.md`及原始对照。严格物理、旧综合804/5、完整环境声画和设备人工验收仍OPEN。


## 楼梯受阻前跳增量（PR #81，限定通过／模块仍 WIP）

Enemy/Buddy真实移动与自动正式任务操作员均增加受限楼梯前跳；持续受阻、上升踏面、双侧支撑、整胶囊净空同时满足才启动，冷却1.4秒，同1米锚点最多两次，不瞬移／穿墙／越门。新增搭档空中倒地继续重力并真实落地，救援／死亡清除脱困状态。生产Player motor、地图、任务规则未改。

冻结v3的27套2003项均通过，实际主入口三轮27/0、每轮won/3证据，compile72/0；最终专项8套165/0、无错误／警告且源指纹不变。首次专项57/0伴退出泄漏警告仍判红并保留，仅测试改用既有标准退出清理后复验。**旧综合804/5仍红**（未改main对照804/6、首轮738/9也保留），严格389/10本次未重跑，专门跳跃动画／全环境声画／剩余死亡CPU尖峰／Windows4060与人工键鼠耳机验收仍OPEN。详见 `docs/qa/character-ragdoll/STAIR-STALL-HOP-20261023.md`。合并不是整模块验收。

## 制作人 M870 模型接入（2026-10-23，Draft #76，WIP）

用户原始GLB/Blender源已保留；M870正式Weapon路径替换为实际导入模型，语义枪口/抛壳口、共享SQ02红点、55mm护木/环泵动、扳机与射后抛壳已接线，切枪/死亡复位不改弹药。原伤害、射速、散布与旧换弹结算保留。

观察：本PR分支运行原游戏按2，或 `start-m870-model-lab.bat`。专项262/0、空项目冷导入66/0、compile76/0、基础与V4换弹各4172/0；实际Godot截图及所有失败尝试见 `docs/qa/m870-user-model/README.md`。主综合与FPS导演既有红门槛未关闭，PR不合并；专项ObjectDB退出泄漏warning仍保留。

没有完成蒙皮双手、逐发管式装填、新红色弹壳外观、第三人称/掉落模型或Windows4060验收；不以模型接入冒称最终枪械精品。原文件字节与官方Godot4.7.2下载digest已校验。


### 商场重制 R6（WIP：平台与整款游戏发布验收未完）

四层商场地图和收证撤离闭环已收尾：99房间、137连接、生产门/双疏散梯、店铺陈列和导视、四层图、AI双人/每日种子、独立记录。菜单选商场或“新商场·重制行动”进入，默认入口和存档不改，旧图可用`--legacy-mall`。

最终源码718/0、PCK流程36/0；最新main集成后compile76/UI24/ops230/buddy72和全部商场回归均通过。已修复真实F9返回菜单的原生崩溃；重建Linux发布包通过射击→楼层图→菜单→重试→正常退出0。Windows仅导出成功，Windows运行/RTX4060/人工完整交火尚未验证，旧综合verify问题仍开放；WIP合并不等于整款游戏发布验收。完整边界与原始证据见[商场R6](docs/MALL-RESET-R6.md)。

已通过真实普通merge保留最新main的人物/楼梯、手枪/匕首、M870与北仓成果，并重跑合并态718项、PCK36项及Linux原生正常退出0；当前证据以商场R6文末“最新 main 集成复验”为准。


## PR80 M870 第一人称接线收口（2026-10-24，WIP／未完成完整工程复验）

按用户明确授权准备以普通merge并入main，保留并行人物、手枪/匕首与地图成果。恢复丢失的Player/WeaponManager/Weapon接线，修复动作marker回调取消/替换后的过期tick；新动作机契约60/0、门禁反证10/0。**部分资源快照的compile尝试失败；本轮未完成有效的完整工程compile/UI/M870 arms与主游戏回归，不沿用旧通过数字。** 默认入口/存档不改，普通游戏需`CQB_M870_FPS=1`，关闭即回旧显示；总装载6发。最终美术、Windows/GPU/真实音频键鼠未验收。详情、失败原始日志、复现与回退见[PR80收口](docs/qa/m870-fps-arms/closeout/README.md)。


## BR01 / CS01 武器入库（2026-10-24，WIP／非成品验收）

本轮按用户明确授权处理 #60、#66、#70；实际是否已合并以各 PR 和整合 PR 为准。BR01 是可导入的美术候选；CS01 的第一人称动作通过 opt-in 接入，不更换默认枪表、不改存档。主游戏 CS01 入口：`CQB_CS01_FPS=1`，可选 `CQB_CS01_OPTIC=none`；隔离场景 `scenes/labs/cs01_fps_actions_lab.tscn`（仅动作分支/整合后可用）。

本轮实测是恢复源码/资产依赖的隔离工程，不是全仓库或正式关卡验收：BR01资产43/0，CS01资产68/0，附件原子切换同一负向测试12/3→12/0，CS01动作97/0、枪托72/0、主线导演104/0、状态机218/0、姿态62/0、CS01/假手枪切槽15/0。完整工程compile/UI、真实任务弹道/物理/生命周期、第三人称掉落、宽屏与Windows/GPU/人工声画仍未验收；BR01并未新增生产FPS动作。不会以入库合并宣称这些门槛已完成。

原始日志与范围：`docs/qa/weapon-integration-2026-10-24/`；合并与回退：[武器入库记录](docs/WEAPON-INTEGRATION-CLOSEOUT-20261024.md)。

本轮模型已通过#60、#66普通合并入库；CS01动作以#86干净整合替代#70冲突路径。最新证据与未完成项见`docs/qa/weapon-integration-2026-10-24/cs01-fps/FINAL-PORT.md`；是否合并及准确SHA以PR状态为准。合并仍为WIP，不代表成品验收。
