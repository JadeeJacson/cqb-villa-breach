# 功能与内容入口

更新：2026-10-24。本表描述当前 main 的观察入口，不替代各模块验收记录。游戏启动仍为 `scenes/main.tscn`，默认任务、枪表、解锁和存档格式不变。

## 主菜单：直接游玩与查看

| 功能 | 入口 | 范围 |
| --- | --- | --- |
| 单人 / AI 双人 / 每日行动 | 主菜单中间；右侧选择行动、难度、时段 | 四张地图身份为 villa / depot / motel / mall；主线商场使用重制路由 |
| 装备、配件、解锁、战功 | 中间查阅按钮 | 原有三个枪械槽；4 为匕首，非第四个选枪槽 |
| 训练与自由靶场 | 左侧训练入口 | 教学、队友基础、破门/协同投掷/上铐；详见 [回放与教学](TACTICAL-REPLAY.md) |
| 双环旅馆 | 左侧双环行动 | 独立行动/规模选择页；保留旧旅舍身份与地图 |
| 四层新商场 | 左侧重制行动，或行动选择卡 | 保留旧图 `--legacy-mall` 对照入口 |
| 战术录制与保存回放 | 左侧录制开关、已保存回放 | 默认关闭；支持整局观察，不等于录像/全部声画重演 |
| 内容观察与实验 | 右侧「内容与实验室」 | 分类、搜索、独立窗口、不可用原因和返回入口 |
| 旧起居翼 | 右侧「别墅 · 旧切片预览」 | 历史美术切片，不再称作当前“新别墅”；完整别墅仍从正式行动进入 |

## 内容与实验室：分类浏览

在游戏内与 `start-whitebox-labs.bat` 打开的 Hub 使用同一张索引，不再对游戏内入口隐藏白膜内容。

| 分类 | 当前主要内容 |
| --- | --- |
| 推荐 | AR / CS01 / M870 动作、六款模型库、北仓封存行动、M3 移动样板 |
| 武器 | 六款模型库、P17 模型、M870 用户模型与动作、AK 红点/换弹、方形反射镜、三个独立游戏候选 |
| 人物 | M3 八方向移动、服装、布娃娃、动画到物理交接与死亡专项观察 |
| 地图 | 北仓封存行动/环境预览/实体调试场、双环旅馆、别墅街区与天际线 |
| 表现 / 回放 | 血迹、道具素材、回放核心实验；正式保存回放仍在主菜单 |
| 历史 | 早期 V2/AK 接触、旧 AR/AK 陈列、起居翼和 M0 技术样板；保留制作占位但禁用无场景项 |

搜索推荐页可找全部非历史内容；历史需显式切换分类。其他分类内搜索不会混入无关结果。完整场景路径、启动参数及状态以 `scripts/lab/lab_registry.gd` 为单一实现索引；旧登记 ID、启动器与技术捕获场景保留。

### 新枪观察

- **六款模型库**：`scenes/labs/weapon_roster_lab.tscn`；A/K/S/G/B/C 分别切换 AR、AK、SMG、管式霰弹枪、BR01、CS01；1–6 视角、M 拆弹匣、Space 运动、R 复位。管式霰弹枪不伪造可拆弹匣。
- **AR 长导轨**：`scenes/labs/ar_fps_actions_lab.tscn`；**CS01**：`scenes/labs/cs01_fps_actions_lab.tscn`。二者依赖 `tests/` 中的动作审阅夹具，使用测试库存；发行包不含它们时明确禁用，需完整源码工程。
- **M870**：`scenes/labs/m870_fps_arms_lab.tscn` / `m870_user_model_lab.tscn`；**P17**：`scenes/labs/pistol_model_lab.tscn`。
- **游戏候选**：独立打开原游戏主菜单；只对新进程设置 `CQB_AR_FPS=1`、`CQB_CS01_FPS=1` 或 `CQB_M870_FPS=1`，不污染父进程，保留原有装备/解锁。不是新增枪械解锁，也不把 BR01 当已完成 FPS。

### 北仓安全边界

北仓封存行动和实体调试场使用 `scripts/lab/depot_bootstrap.gd`：在 autoload 读取设置前切换到现有 `VillaBreachDepotResetLab` 独立档，保留生产场景对共享生涯的拒绝检查。不是直接绕过保护切场景。此入口先限源码工程，发行包启动未验证；原 `tools/depot_reset/launch_mission.py` 保留。

### 窗口与返回

桌面实验通过独立进程运行，沿用当前渲染器。多数 Esc 关闭或释放鼠标，以场内提示为准；关闭实验窗口即可回到原 Hub。游戏内 Hub 的返回按钮/Esc 回主菜单；独立启动 Hub 的返回按钮/Esc 关闭入口。网页环境不支持独立窗口时，明确显示不可用，不假装启动。

## 状态与证据

已合并的旧 #53/#54、模型 #60/#66、CS01 替代整合 #86、教学与回放 #87、AR #57 不再以“当前 Draft / 尚未合并”展示。旧分支原文只供追溯，合并不代表验收。

| 模块 | 当前边界 / 证据 |
| --- | --- |
| AR 第一人称 | opt-in WIP；[AR 收尾](qa/ar-closeout-20261024/README.md)；完整任务、第三人称掉落、Windows 声画与目标 GPU 未签收 |
| BR01 / CS01 | [入库记录](WEAPON-INTEGRATION-CLOSEOUT-20261024.md)；BR01 是美术候选，CS01 动作为独立接入；各隔离套件不代表全仓验收 |
| M870 | [模型](qa/m870-user-model/README.md)、[动作接线](qa/m870-fps-arms/closeout/README.md)；不是最终整局/平台验收 |
| 人物与死亡 | [人物当前状态](CHARACTER-CURRENT-STATUS-2026-10-21.md)、`qa/character-production-closeout/`；严格落地、综合回归与死亡尖峰仍有独立开放项 |
| 北仓 | [任务](DEPOT-RESET-MAIN-CLOSEOUT.md)、[美术](DEPOT-ART-MAIN-CLOSEOUT-20261024.md)；独立任务，人工通关与平台性能另验 |
| 双环旅馆 / 商场 | [旅馆记录](qa/motel-ring/integrated-main/README.md)、[商场 R6](MALL-RESET-R5.md)；具体集成与发行边界以各自后续记录为准 |
| 教学 / 回放 | [使用说明](TACTICAL-REPLAY.md)、[P29 集成](qa/training-replay-p29/README.md) |
| 本轮入口整理 | [本轮记录](qa/content-hub-20261024/README.md)；局部 UI/启动/模型验证不冒充全工程 compile/ui/verify/ops/buddy |

## 历史与开发入口

- `docs/LAB-MAP-2026-10-22.md` 为历史分类记录，不再是玩家当前入口规范。
- 旧入口表已原样冻结到 [归档](archive/FEATURE-MAP-before-content-hub-20261024.md)，旧首页见 [归档](archive/README-before-content-hub-20261024.md)。归档相对路径按原文件所在目录理解；当前导航使用本表。
- 工程规范与新增验收纪律仍以 [AGENTS](../AGENTS.md) / [ENGINEERING-STANDARDS](ENGINEERING-STANDARDS.md) 为准。没有批量删除测试、旧场景、源资产、UID 或历史失败日志。
