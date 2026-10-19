# 功能入口表（2026-10-19，全部 PR 合并后）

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

另有 `start-lab.bat`（通用实验室入口，用途未核对）。
