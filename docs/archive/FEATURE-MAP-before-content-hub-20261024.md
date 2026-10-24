# 功能入口表（2026-10-22 更新；10-19 之前的行保持原样）

## 双环旅馆 · 最新主线整合（#68）

两层16客房、四行动、AI队友与五尺寸选择页已接通；原主菜单同时保留旅馆、商场和既有入口。整合 main `1e107095` 后选定 **7,463项/0失败**，采用主线现代四槽FPS契约，不是旧兼容视觉夹具。完整日志、12张真实软件渲染与范围见[整合验收](qa/motel-ring/integrated-main/README.md)。不是全仓库全套或成品验收；真人完整实战、最终美术、Windows RTX4060性能未签收。

## 北仓素材库美术收尾（2026-10-24，#83，WIP／平台验收待完成）

制作人确认当前画面效果可接受并授权收尾并入main。15种原始素材库模型已接入北仓独立封存行动，包含PBR材质、货架层位适配、叉车/结构细节及灯光修正；原586个碰撞形状不变。沿用 `python tools/depot_reset/launch_mission.py --godot /path/to/Godot`，不替换默认入口，不改共享存档。

本轮八阶段回归全通过；合并前补跑art_contract57/0、Python24/0。证据限恢复R38依赖的隔离工程，非最新main全仓compile/ui验证；Windows、RTX4060、声音和完整人工战斗未验收，GitHub checks读取403，不宣称CI通过。普通merge保留并行成果，合并不等于整款发布验收。详见[本轮主线收尾](DEPOT-ART-MAIN-CLOSEOUT-20261024.md)，最终是否已合并及准确SHA以PR #83为准。

## 北仓完整重置任务（2026-10-23，#77，WIP／未验收）

全新仓库布局与独立「封存行动」已制作，接入原版玩家、搭档、敌人、人质、武器、证据与结算；**不替换主菜单默认地图，不修改共享生涯存档格式**。运行：`python tools/depot_reset/launch_mission.py --godot /path/to/Godot`，使用官方 Godot 4.7.2；隔离目录为 `VillaBreachDepotResetLab`。

R38 干净副本八阶段引擎测试通过，R40 打包冷启动检查通过；仅证明所列夹具范围，不代表完整游戏、人工通关或最终美术验收。本次收尾未重跑合并后全仓库 compile/ui/verify/ops/buddy 套件；Windows 执行、目标 GPU 性能和完整人工战斗仍未验收。按用户明确授权，以 WIP 方式准备并入 main，保留其余并行功能。

详细入口、证据、未验证项与回退方式：[收尾记录](DEPOT-RESET-MAIN-CLOSEOUT.md)、[R38 交付](DEPOT-RESET-DELIVERY-R38.md)。

## 别墅门前街区与天际线首版（2026-10-23）

已接正式主游戏别墅，门前转身看街道与远楼；不可进入的环境，不扩任务区域。复用 procedural-city 与 asset-library；新增6464面/27表面/2无阴影灯，25栋建筑基部局部地基。别墅相机900m、三面护栏与可选blocks_mantle守闸，其他地图默认不变。

本轮组件103/0、地形97/0、正式任务与真实Player21/0、导出/来源141/0；正式建筑原灯光三图逐张观察。仅为外景首版，非最终写实美术、完整任务或Windows4060验收。观察场景 `scenes/dev/villa_city_context_preview.tscn` 需 `VILLA_CONTEXT_FORMAL=1`；默认是组件夹具。详细见 `docs/qa/villa-context/README.md`。


入口依据：仓库根目录 `start-*.bat`、`scenes/labs/*.tscn`、PR 标题。**操作键位与实际画面未在沙箱验证**，以各 docs 为准。

| PR | 功能 | 在哪看 | 入口 |
|---|---|---|---|
| #3/#9/#17/#19/#20/#21/#22/#23/#25 | 别墅整栋结构、各层家具与外立面、任务链 | **主游戏** | `start-game.bat` |
| #27/#28 | 人物布料材质（敌/友/人质已接入）；服装形体与褶皱 | 材质：主游戏里的人物；服装：实验室 | `start-game.bat`；`start-character-wardrobe-lab.bat` |
| #13 | 墙血与倒地血泊 | 主游戏；单独场景 | `start-game.bat`；`scenes/labs/blood_lab.tscn`（无 bat，Godot 内运行） |
| #1/#2 | 人物 V2 蒙皮、IK、瞄准姿态 | 实验室 | `start-character-v2-lab.bat` |
| #4 | 全身/手指/脚踝 authoring | 实验室 | `start-character-v2-authoring-lab.bat` |
| #6 | 站立脚接触 | 实验室 | `start-character-v2-foot-contact-lab.bat` |
| #8 | 站→蹲过渡 | 实验室 | `start-character-v2-stand-crouch-lab.bat` |
| #5 | AR 卡宾枪、可拆弹匣 | 实验室 | `start-carbine-model-lab.bat` |
| #7 | AR/AK 写实外观候选 | 实验室 | `start-realistic-weapon-lab.bat` |
| #10 | 人物 V2 × AK 接触与换弹 | 实验室 | `start-character-ak-integration-lab.bat` |
| #11 | AK 手臂与红点 ADS | 实验室 | `start-fps-ak-reddot-lab.bat` |
| #12/#14 | 方形反射镜资产库、导轨与 ADS | 实验室 | `start-fps-square-reflex-lab.bat` |
| #15 | 手部 v2 握持与 AK 战术换弹 | 实验室 | `scenes/labs/fps_ak_reload_lab.tscn`（无 bat，Godot 内运行） |
| #26 | 死亡布娃娃、武器脱手、腰部阻尼 | 实验室 | `start-character-ragdoll-lab.bat`；另有 `character_ragdoll_motion_lab.tscn`、`character_ragdoll_aftermath_lab.tscn` |
| #24 | Skeleton V3 第 1 阶段候选资产 | 无可玩场景，仅候选资产与报告 | `docs/CHARACTER-SKELETON-V3-PLAN.md`、`docs/qa/character-skeleton-v3` |
| #16/#18 | 基线声明、并行工作包索引 | 仅文档 | `docs/` |
| #29 | 死亡表现模块：布娃娃、武器脱手、余波 | 模块 / 实验室；正式路径接入由 #55 完成 | 布娃娃实验室及 #55 |
| #55 | Enemy / Buddy / Hostage 正式死亡路径 → 布娃娃 / 掉枪 / 尸体管理（WIP） | **主游戏代码已接入，完整实玩未验收** | `start-game.bat` 正常行动；范围和测试见 `qa/character-ragdoll/MAIN-INTEGRATION-20261022.md` |
| #59 | 投降敌人受击逐枪下沉修复（WIP） | 主游戏；原生最小物理回归通过，完整实玩未验收 | `start-game.bat`；详见 `qa/character-ragdoll/SURRENDER-HIT-GROUND-SINKING.md` |
| #30 | 战术 E1–E5：搭档指令、夜视设置（I 键，暂停菜单里调增益/颗粒）、独立投掷物 | **主游戏** | `start-game.bat`（G/B 投掷，F1/F2/F4/H 指挥搭档） |
| #34/#35 | 八方向蒙皮步态并入敌人与搭档 | **主游戏** | `start-game.bat` |
| #36/#37 | 姿态反馈；投降/上铐、人质起立、队友反馈、转身 | **主游戏** | `start-game.bat` |
| #41/#48 | 第一人称状态机 + V4 手臂 + 手感增强层 | **主游戏**（F9 开关手感层） | `start-game.bat` |
| #44/#49 | 人物抛光；战术动作 P4–P6 | **主游戏** | `start-game.bat` |
| #46 | 参考人物 authoring（视觉门槛未通过） | 仅资产/文档，未接入 | `docs/` |
| #50 | AK 外观与可复用光学件、抛壳契约 | 实验室 | 见 PR 正文 |
| #51/#52 | 管式霰弹枪、紧凑冲锋枪写实模型与 FPS profile（WIP，接入程度见 PR 正文） | 实验室 / 枪表 | 见 PR 正文 |
| #53（Draft） | 三层实验室分级、实验室 Hub、白盒启动器、武器 roster 实验室 | 主菜单「实验室 · 接入中」 | 主菜单 |
| #54（Draft） | UI 风格重做；主页「行动选择卡」（地图+玩法 / 难度 / 时段） | 主菜单、暂停、结算、HUD | `start-game.bat` |

另有 `start-lab.bat`（通用实验室入口，用途未核对）。

## 人物/死亡本轮增量（WIP，非完整验收）

| 增量 | 正式入口与观察 | 当前验证 / 未完成 |
|---|---|---|
| 手臂/身体被动预接触与局部solver bias | 原`start-game.bat`死亡；楼梯观察场保持原入口 | 手臂28/0、受控23套7985/0；严格落地389/10仍红，世界代理取舍见CP2 |
| 身体/原实际掉落武器接触声 | 原正式Enemy/Buddy/Hostage死亡自动启用，无实验室开关 | 真实接触57/0，地面/二层/清理；声音资产复用，Windows耳机听感未验 |
| 真实弹道投降受击与正式尸体压力回归 | `tests/character_gameplay/surrender_hitscan.tscn` / `production_death_stress.tscn` | 下沉反例和修复验证；多人激活尖峰尚在优化，不能称60FPS达标 |

执行计划与所有失败边界：`qa/character-production-closeout/PLAN.md`。人物片段已通过实际Godot软件渲染取帧，非全游戏人工试玩或Windows4060验收。

### 正式自动游玩新增证据

正式别墅三轮任务在测试驱动真实长按确认与邻门接触过滤修正后27/0，三轮实际处置、取证和步行撤离；生产Player/Door/地图未因此改动。不是人工键鼠或Windows4060验收；旧综合verify786/15、严格自然落地389/10仍开放。PR63独立修复腹部spine03初速度采样，18/0；有界世界角速度衔接已加入实际物理骨骼并通过22/0，改后复跑23套7985/0和正式三轮27/0；全姿态/近墙目检仍未完成。详见`qa/character-production-closeout/CP1-NEIGHBOR-DOOR-FORMAL-PASS.md`与`CP-D0-PROFILE-COVERAGE.md`。


## 人物收尾 R2 运行时预算（2026-10-23，#65，WIP）

已在当前正式角色适配器加入依赖链 IK、骨索引/P5 缓冲复用、保守表现调度和静态地面探测缓存；保留最新角速度交接、死亡音频、掉枪缓存和尸体管理。默认主入口、项目设置、存档格式未改。`--character-perf` 仅 CPU 阶段计数；`--character-reference` 不是完整历史版本 FPS 对照。

本轮同一运行时代码实测：compile72/0；ops230/ui24/buddy72/blood67 均0失败；真实角色唤醒27/0；21组动作对照63/0、945帧；受控布娃娃23套7985/0；正式别墅三轮27/0；默认120秒真实角色清理15/0；8/16/24人同帧死亡候选与参考各66/0。均保留原始日志，不以断言数量冒充独立功能数。Linux headless CPU 与软件渲染不是 Windows/GPU/FPS 或人工实玩验收。

**仍未收尾**：严格布娃娃389/10；遗留综合786/15及生命周期错误；新增持续步态诊断暴露的斜向滑步/侧移脚部交叠（R3独立修正中）；目标设备/耳机/键鼠实玩。完整边界、失败尝试与回退见 `docs/qa/character-production-closeout/PERF-ADAPTATION-20261023.md`，遗留分类见同目录 `LEGACY-GATE-TRIAGE-20261023.md`。本条 WIP 进 main 不代表人物模块最终验收。


## 人物收尾 R3 脚步接触修正（2026-10-23，#69，WIP）

移除斜向步态的身体局部 x 单轴夹限，保留完整线性支撑轨迹，消除约10cm的斜向支撑期滑步；横移步态按半周期行程与既有脚部代理尺寸设置对称基础间距，不改角色速度、AI、根运动、全局物理和存档。

新增16方向持续运动门禁：含全腿3D代理检测的基线64/6 → 候选64/0；相关15个角色/动作场景通过，compile72/0；实际引擎侧移/斜向录像完整72帧，已检查画面。该结论不等于楼梯/所有环境/键鼠实玩/Windows GPU验收；严格布娃娃与遗留综合门禁仍另行追踪。完整失败链和原始证据见 `docs/qa/character-production-closeout/DIRECTIONAL-FOOT-CONTACT-20261023.md`。最终正式任务复跑结果以该文末更新为准。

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

最终源码718/0、PCK流程36/0；最新main集成后compile76/UI24/ops230/buddy72和全部商场回归均通过。已修复真实F9返回菜单的原生崩溃；重建Linux发布包通过射击→楼层图→菜单→重试→正常退出0。Windows仅导出成功，Windows运行/RTX4060/人工完整交火尚未验证，旧综合verify问题仍开放；WIP合并不等于整款游戏发布验收。完整边界与原始证据见[商场R6](MALL-RESET-R6.md)。

已通过真实普通merge保留最新main的人物/楼梯、手枪/匕首、M870与北仓成果，并重跑合并态718项、PCK36项及Linux原生正常退出0；当前证据以商场R6文末“最新 main 集成复验”为准。


## PR80 M870 第一人称接线收口（2026-10-24，WIP／未完成完整工程复验）

按用户明确授权准备以普通merge并入main，保留并行人物、手枪/匕首与地图成果。恢复丢失的Player/WeaponManager/Weapon接线，修复动作marker回调取消/替换后的过期tick；新动作机契约60/0、门禁反证10/0。**部分资源快照的compile尝试失败；本轮未完成有效的完整工程compile/UI/M870 arms与主游戏回归，不沿用旧通过数字。** 默认入口/存档不改，普通游戏需`CQB_M870_FPS=1`，关闭即回旧显示；总装载6发。最终美术、Windows/GPU/真实音频键鼠未验收。详情、失败原始日志、复现与回退见[PR80收口](qa/m870-fps-arms/closeout/README.md)。


## BR01 / CS01 武器入库（2026-10-24，WIP／非成品验收）

本轮按用户明确授权处理 #60、#66、#70；实际是否已合并以各 PR 和整合 PR 为准。BR01 是可导入的美术候选；CS01 的第一人称动作通过 opt-in 接入，不更换默认枪表、不改存档。主游戏 CS01 入口：`CQB_CS01_FPS=1`，可选 `CQB_CS01_OPTIC=none`；隔离场景 `scenes/labs/cs01_fps_actions_lab.tscn`（仅动作分支/整合后可用）。

本轮实测是恢复源码/资产依赖的隔离工程，不是全仓库或正式关卡验收：BR01资产43/0，CS01资产68/0，附件原子切换同一负向测试12/3→12/0，CS01动作97/0、枪托72/0、主线导演104/0、状态机218/0、姿态62/0、CS01/假手枪切槽15/0。完整工程compile/UI、真实任务弹道/物理/生命周期、第三人称掉落、宽屏与Windows/GPU/人工声画仍未验收；BR01并未新增生产FPS动作。不会以入库合并宣称这些门槛已完成。

原始日志与范围：`docs/qa/weapon-integration-2026-10-24/`；合并与回退：[武器入库记录](WEAPON-INTEGRATION-CLOSEOUT-20261024.md)。

本轮模型已通过#60、#66普通合并入库；CS01动作以#86干净整合替代#70冲突路径。最新证据与未完成项见`docs/qa/weapon-integration-2026-10-24/cs01-fps/FINAL-PORT.md`；是否合并及准确SHA以PR状态为准。合并仍为WIP，不代表成品验收。

### PR56 P25（WIP，未并入 main）

训练 → 战术练习 →「队友 · 待命 / 归队 / 占区（独立场景）」；真实队友与烘焙导航，观察实际执行而非按键记账。单独入口 `scenes/flow/training_buddy.tscn`。仅三个基础命令；破门/协同投掷/上铐未在此教授。边界与原始验证见 [P25](qa/training-buddy-p25/README.md)。


### PR56 P26（WIP，未并入 main）

基础队友训练介绍页 →「破门与开缝投掷（独立场景）」；入口 `scenes/flow/training_buddy_door.tscn`。真实命令、导航、门开度、队友自身库存和实体起爆；不是按键即完成。正常训练门复位明确披露。上铐、人质安全/战斗协同未由此教学验收。见 [P26原始记录](qa/training-buddy-door-p26/README.md)。


## P27 教学收尾 / 整局视觉回放

队友上铐实操、整局分片存盘、独立回放库与视图模型已接入并通过影响面测试。开关默认关/高开销；视觉中性照明无音频，非全声画或目标硬件验收。详见 [P27证据](qa/teaching-replay-p27/README.md)。main整合尚待GitHub实际确认，不标作已合并。


## AR 长导轨 #57 收尾（WIP／目标平台未验收）

已补Godot4.7.2真实装配、V3/V4手臂、专属快照换弹、SQ01/SQ02实际红点及原子切换、切枪/取消/死亡恢复；按当前明确授权准备普通合并。主游戏候选 `CQB_AR_FPS=1` / `start-ar-fps.bat`；动作审阅 `start-ar-fps-lab.bat`（测试库存，O切瞄具）。默认入口、枪表、解锁与存档不变，旧AK/CS01/P17/匕首/M870及地图不替换。

冷复制隔离依赖工程：12套专项全部完成、无引擎错误，27张Godot软件渲染；不是完整游戏验收。完整工程compile/UI/verify/ops/buddy、真实任务、AR第三人称/掉落、Windows/GPU/真实声画未验收。复现、失败记录、精确检查数、限制与回退见[AR验收记录](qa/ar-closeout-20261024/README.md)。
