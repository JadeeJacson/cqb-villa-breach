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


### 商场重制 R6（WIP：平台与整款游戏发布验收未完）

四层商场地图和收证撤离闭环已收尾：99房间、137连接、生产门/双疏散梯、店铺陈列和导视、四层图、AI双人/每日种子、独立记录。菜单选商场或“新商场·重制行动”进入，默认入口和存档不改，旧图可用`--legacy-mall`。

最终源码718/0、PCK流程36/0；compile72/UI24/ops230/buddy72通过，最后界面修复后重跑compile/UI及全部商场回归。已修复真实F9返回菜单的原生崩溃；重建Linux发布包通过射击→楼层图→菜单→重试→正常退出0。Windows仅导出成功，Windows运行/RTX4060/人工完整交火尚未验证，旧综合verify问题仍开放；WIP合并不等于整款游戏发布验收。完整边界与原始证据见[商场R6](MALL-RESET-R6.md)。
