# 北仓完整重制 · 执行台账

最新状态：R38 已完成可玩封存任务候选与干净目录整套自动回归，不再只有空间原型。当前交付状态与剩余边界以 `DEPOT-RESET-DELIVERY-R38.md` 为准；下文 R12/R13 是历史记录，其中要求用户提供 ZIP 的阻塞已自行解决。原游戏默认仓库与 main 分支尚未替换。

历史状态：R12 空间原型与隔离实验适配器，WIP；空间测试通过，但完整游戏重制尚未完成。制作人 2026-10-23 明确授权完整重制仓库，不以旧仓库几何为约束；参考库确定为 asset-library 与 procedural-city。

## 范围与基准

主库 main 67987a958487fbe56e1354cf8a32c3dacdbb08f0；独立分支 feat/depot-complete-reset-20261023。保留 depot 身份、旧入口与别墅/其他并行地图、人物、枪械成果，不合并其他 Draft。新图未过完整门槛前不替换默认入口。

## 设计方向

正常物流转运仓被局部占用；收货→验货暂存→储存→拣选打包→出货暂存→发运构成真实物流，办公/员工/设备区域与人车流分离。采用 U 型物流，收发货同向、彼此分开。战术路线为主干+侧路+可重新进入的回环，三种入口：收货口、员工门、维护侧门；没有地下秘密通道、全图通透高台或强制攀爬。

单层首版优先：仓库高净空保留工业感，先不为高差增加夹层/楼梯验收面；用货架货物、隔间、柱网控制射界，避免把真实叉车通道塞成迷宫。办公与仓储用门控隔开。纸箱/帆布/空架不承诺防弹；材质表现必须与现有弹道规则一致。普通接触尽量由玩家触发，固定种子、局部随机流；不新增背后刷怪机制。

## 连续执行阶段

- R0：当前入口、契约、资源与现实参考核对；独立远端检查点。
- R1：同源蓝图、房间/开口/路线/锚点、建筑/物流尺度；独立栅格膨胀可达性和负例。
- R2：整图结构、货架/功能家具、灯光材质、碰撞与导航、可探索入口。
- R3：既有 Enemy/Buddy/Hostage/Evidence 与任务桥接；种子/出生安全/双向门通行验证。
- R4：真实引擎渲染逐张检查、关键路线物理验证、性能计数、相关回归。
- R5：远端核对、发布与恢复记录；Windows/RTX4060/键鼠盲测另列，不冒称完成。

完成状态按证据更新；不能把蓝图/静态检查/隔离夹具通过写成正式任务通过。无法取得完整工程或正式依赖时只发布新增可回退场景，默认任务不切换。

## 复用来源

- asset-library @ e61c82914f739c2e0833f6f9e248d89e26468c10：catalog 配方/模型/材质；按实际选取资产裁剪引入，记录来源与修改，不整包复制其项目设置/全局物理交互。其源 .blend ZIP 并非运行时 glTF 复用的必要前提。
- procedural-city @ e0e5b588f82730b696636ecded61b9e8675bf446：参考 citygen/interiors.py 的障碍膨胀+栅格可达性与门口净空方法，参考 citygen/rng.py 的分流随机。新图是人工设计，不整体接入城市生成、流式加载、人车流或天气。
- POLYPAL 仓储布局参考：https://polypal.com/en/warehouse-layout-how-to-perform-a-correct-floor-plan-design-and-its-benefits （收发货、存储、打包与辅助分区、U 型流）。这是功能逻辑参考，不是建筑/消防合规图纸；本轮未取得可直接使用的真实建筑 CAD 图。

## 工具与限制

终端 git clone 私库未获认证（MCP 可读不等于终端 git 已授权）；通过 MCP 与其原样提供的文件链接恢复指定版本文件，不推送合成 git 历史。官方 Godot 4.7.2.stable.official.ed1daf0bf 已下载并实际核验版本。完整工程编译、正式任务、真实玩家/搭档、目标 GPU 均未执行。后续测试必须保留失败尝试和完整日志。

## 最新交付检查点

- 14分区/19拓扑开口/10扇门/70道具/29锚点；3个入口。全新平面，不继承旧仓几何。
- Python10项通过；同源空间夹具R11的685项通过，含双侧开门、双向物理路线、掩体实测和生产布点纯数据契约。最终R12同样685项、0失败。
- 静态视觉656→102网格，12m分块合批，独立碰撞不变。六机位绘制调用明显下降，但不等于目标GPU性能通过。
- 新增生产builder和real-actor lab源码，原类动态加载，无stub；实验复制品使用独立用户目录。仅语法/布点数据部分受测，完整正式角色和任务仍未验收。
- `Missions`、`project.godot`、旧`depot_builder.gd`、共享AI/人物/武器、存档格式均未改。
- 详见 `DEPOT-RESET-DESIGN.md` 与 `qa/depot-reset/README.md`；逐项未完成必须保留，不得把本检查点称为最终游戏交付。

恢复：继续本分支；重生蓝图后重跑Python和同源夹具。完整库恢复后先跑生产复制品，不先切默认。生产门尺寸、AI真实驾驶、交火盲玩、任务/评级桥接、PBR美术、全回归与目标GPU都完成后，才另作默认入口切换提交。回退只需不使用新增场景/丢弃本分支，无存档迁移。


## R13：真实运行阻塞与隔离工具修复（仍未验收）

本轮连续两次沙箱重置，已恢复的大量正式角色/武器依赖与第一次真实启动原始日志未能跨重置保留。一次启动曾观测到角色初始化失败后继续进入视觉骨骼查询、产生 `bone=-1` 错误；不能根据丢失的日志判定首因已定位或已修复。完整正式工程运行目前仍未通过，不能用本节替代 R3/R4 验收。

已确认并修复的独立问题：`production_fixture.py` 原来写入 `application/config/custom_user_dir`，Godot 实际使用 `application/config/custom_user_dir_name`。旧键被忽略，场景中的目录保护因而拒绝启动。新复制器替换 application 段中的相关键（避免旧值/重复键），保留 autoload 配置；禁止源/目标重叠，复制前检查已知角色清单及其资源校验和。检查已知资源不等于证明整库完整。

`production_lab.gd` 现在在启动信号前检查所有预期 `SkinnedCharacter` 数量与 `movement_ready`/`load_failure`。已知初始化失败时不再输出 STARTED；smoke 模式以非零码退出，交互模式暂停并显示原因。不修改共享角色骨骼/AI代码，也没有用代理角色修补正式依赖。新增 guard 仅通过语法检查，完整角色路径仍待重新实测。

新增 `run_production_check.py`：要求官方 `4.7.2.stable.official.ed1daf0bf`、复制器配置的工程；按顺序运行 import 与 10 秒 idle smoke。使用额外的独立系统数据根目录。完整保留日志，拒绝进程超时/非零退出、任何引擎错误，以及缺失 STARTED/SMOKE_END 标记的结果。即使进程返回 0、有 STARTED 字样，只要有引擎错误仍判失败。这个工具本轮没有对完整正式工程跑通，idle smoke 本身也不证明任务/交火/护送/重开完成。

### 本轮实际证据

- `python -m unittest -v test_production_tools`：11 项通过。是复制器/日志判定器的单元测试，临时文件不是真实角色。
- 官方引擎最小项目隔离正例：实际目录 `VillaBreachDepotResetLab`，退出 0；旧键负例：实际目录仍为应用名，退出 2。负例日志中的 ERROR 是有意触发，不能当作生产工程错误已消失。
- 新版 lab 在原同源空间夹具中执行 `--check-only` 无语法错误；未实例化真实 Player/Buddy/Enemy。
- 原空间夹具本轮重跑 685 项、0 失败（headless、固定帧率加速）；仍只覆盖原先的代理胶囊/预览门空间契约，不覆盖正式门和 AI。
- 原始日志：`docs/qa/depot-reset/production-tools-unittest.log`、`production-lab-parse.log`、`isolation-positive.log`、`isolation-negative.log`、`space-recheck.log/json`。

### 恢复与继续

1. 优先取得此工作分支的完整工程 ZIP（GitHub Code → Download ZIP），不要再次用数百次逐文件恢复消耗沙箱寿命。MCP 可读写私库不等于终端已有整库认证；设备授权尝试未返回可用授权码，已停止。
2. 在完整源工程中运行 `python tools/depot_reset/production_fixture.py --output /outside/project/lab`。
3. 运行 `python tools/depot_reset/run_production_check.py --project /outside/project/lab --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --output /outside/project/report`。先保存首个失败和完整日志；不要从最后的骨骼错误倒推根因。
4. 补齐并修复真实角色首因，再测正式门、AI通行与掩体、武器/交火、护送撤离/证据、任务和评分闭环、重开与回归，最后做精修材质/模型及目标GPU测试。

本检查点没有改默认入口、旧仓库、共享AI/枪械或存档格式；PR继续 Draft/WIP。完整重制未完成，也未合并main。
