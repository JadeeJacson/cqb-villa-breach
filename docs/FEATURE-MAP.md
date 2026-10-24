# 功能入口表（2026-10-22 更新；10-19 之前的行保持原样）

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
| #29 | 死亡表现：布娃娃、武器脱手、余波 | **主游戏** | `start-game.bat` |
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


### PR56 P25（WIP，未并入 main）

训练 → 战术练习 →「队友 · 待命 / 归队 / 占区（独立场景）」；真实队友与烘焙导航，观察实际执行而非按键记账。单独入口 `scenes/flow/training_buddy.tscn`。仅三个基础命令；破门/协同投掷/上铐未在此教授。边界与原始验证见 [P25](qa/training-buddy-p25/README.md)。


### PR56 P26（WIP，未并入 main）

基础队友训练介绍页 →「破门与开缝投掷（独立场景）」；入口 `scenes/flow/training_buddy_door.tscn`。真实命令、导航、门开度、队友自身库存和实体起爆；不是按键即完成。正常训练门复位明确披露。上铐、人质安全/战斗协同未由此教学验收。见 [P26原始记录](qa/training-buddy-door-p26/README.md)。


## P27 教学收尾 / 整局视觉回放

队友上铐实操、整局分片存盘、独立回放库与视图模型已接入并通过影响面测试。开关默认关/高开销；视觉中性照明无音频，非全声画或目标硬件验收。详见 [P27证据](qa/teaching-replay-p27/README.md)。main整合尚待GitHub实际确认，不标作已合并。
