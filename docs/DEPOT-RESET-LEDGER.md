# 北仓重置台账（重置 × 收尾 × 美术）

> 2026-11-15 物理归并，**内容零丢失**：各文档原文逐字保留，按主题分章。DEPOT-RESET-MISSION 为现行任务规格作首章；其余按时间分章。
> 原文件名以章节标题标注，旧引用对应本卷同名章节锚点。
> 注：原文中指向已佚文档（如 DEPOT-RESET-DELIVERY-R38.md）的链接为历史时态，不代表当前有效路径。

## 目录

- [DEPOT-RESET-MISSION](#depot-reset-mission)
- [DEPOT-RESET-20261023](#depot-reset-20261023)
- [DEPOT-RESET-MAIN-CLOSEOUT](#depot-reset-main-closeout)
- [DEPOT-ART-LIBRARY-20261024](#depot-art-library-20261024)
- [DEPOT-ART-MAIN-CLOSEOUT-20261024](#depot-art-main-closeout-20261024)

---

<a id="depot-reset-mission"></a>

## DEPOT-RESET-MISSION（原 docs\DEPOT-RESET-MISSION.md）

# 北仓重置：完整任务接入

## 入口与隔离

在原仓库根目录运行：

```sh
python tools/depot_reset/launch_mission.py --godot /path/to/Godot
```

脚本先复制到独立目录，再启动 `scenes/dev/depot_reset_mission.tscn`。原项目设置、默认地图、原版生涯文件均不变。独立生涯目录为 `VillaBreachDepotResetLab`。未通过隔离配置检查的直接启动会拒绝运行。

## 任务闭环

- 原版 Player、Buddy、Enemy、Hostage、Door、Evidence 和 FPS 武器，不用代理胶囊替代。
- 制服全部嫌犯（击毙或上铐）；投降但未上铐不算完成。
- 收集三处物证。
- 解救两名人质，使用原版导航与门交互真正护送到西南撤离区。只割带不算撤离；八米牵引半径仍然生效。档案室有锁，必须先破门。
- 玩家也返回西南撤离圈才判胜。
- 原版 GameManager 统计、失败分支、慢动作与 ResultsScreen；原版 HUD、PostFX、暂停、键位设置、重新部署、退出。
- 到达事件按人质身份去重。任务结算暂停世界，结算按钮仍可使用。
- S/A/B 初始时间线为 480/660/900 秒，仅独立测试评级；尚未由真人实玩校准。不继承旧仓库的短时间线。

## 验证边界

R17 已通过官方 Godot 4.7.2 导入与十秒完整任务启动。R20 的 38 项联合目标/真实平民护送检查、R21 的 13 项阵亡/人质死亡/暂停/恢复/重开/菜单检查、R26 的 269 项原版玩家/真实门碰撞与通行检查全部通过。

R26 将出货侧门由 Z=8.4 北移至 Z=7.4，消除与员工入口门全开时对门槛的干涉；生成器和蓝图同步。28 条路线、往返两向、门扇两种全开摆向均使用原版 Player 的输入与物理通过；另检查单扇门关闭阻挡、两侧全开净空和相邻门四种摆向组合。

自动合同另测联合目标的缺项不判胜、真实证据/上铐事件及原版平民导航护送。脚本化动作不等于玩家手动操作或战斗平衡验收。GPU 与最终美术验收不能由 headless 结果替代。

```sh
python tools/depot_reset/run_mission_check.py --project /isolated/fixture --godot /path/to/Godot --output /new/report
```

当前默认仓库地图没有被切换；待真实通行、护送、回归与画面检查完成后再做切换决定。


---

<a id="depot-reset-20261023"></a>

## DEPOT-RESET-20261023（原 docs\DEPOT-RESET-20261023.md）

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


---

<a id="depot-reset-main-closeout"></a>

## DEPOT-RESET-MAIN-CLOSEOUT（原 docs\DEPOT-RESET-MAIN-CLOSEOUT.md）

# 北仓重置 · main 收尾记录

## 合并范围与授权

2026-10-23，用户明确要求「收尾，然后提交到main」。按 `AGENTS.md` 的用户当场授权例外，以 **WIP／未验收** 交付 PR #77；合并提交号以 GitHub PR 的实际合并记录为准，不预填成功结果。

收尾前核对 main `cbc94084f88716e9aa2484630441e8abf6f18012`、任务分支 `b81348118f6a4a48b4187a58971386639424f610`。原任务 121 个变更文件均为新增；本次仅新增本记录，并在最新 main 的 README、FEATURE-MAP 上插入 WIP 入口说明，保留人物、别墅街区等并行工作和原始换行。使用普通 merge，不重写历史，不强推。

默认 `project.godot`、主菜单地图入口、原北仓 builder、共享 Player/AI/武器和生涯存档格式均未改动。独立场景 `scenes/dev/depot_reset_mission.tscn`，推荐通过 `python tools/depot_reset/launch_mission.py --godot /path/to/Godot` 在隔离副本启动。必须使用 Godot 4.7.2。

## 已有证据与本次未验证项

- R38 官方 Linux Godot 4.7.2 干净副本：import、smoke、mission、flow、player、buddy、combat、space 八阶段通过；详见 `docs/qa/depot-reset/r38/report.json` 与对应日志。结果为此前实际运行，不冒称本次再次运行。
- R40：打包清单校验与冷解压后官方 Linux 引擎导入、默认任务启动通过，见 `docs/qa/depot-reset/package-r40/`。Windows 引擎仅随包提供，未在 Windows 执行。
- 本次未重跑合并后全仓库命名套件 compile/ui/verify/ops/buddy，不将局部新地图测试代称全游戏回归。用户明确授权下采用可回退的新增入口，不切换默认流程。
- GitHub check-runs 读取返回 403（token 无该读取权限）；combined status 没有已上报状态（total_count=0）。不能据此声称 CI 通过或正在执行。若 GitHub 分支保护阻止合并，不绕过保护。
- 最终美术、Windows 实机、RTX 4060 笔记本性能、完整人工盲玩/战斗平衡仍未验收；评级时间是未校准初值。自动夹具退出存在少量已记录 ObjectDB 残留警告。

## 回退与后续

优先停用独立新地图入口即可避开此功能；共享默认地图与生涯无需迁移。需要源码回退时，对 GitHub 实际生成的 #77 merge commit 建立普通 revert PR（选 main 第一父提交），不 reset/强推、不回退无关并行提交。已生成的隔离测试存档不自动写回正式生涯目录。

此前 R38 交付文档中「尚未合入 main」是当时的历史状态；当前是否合并、准确 SHA 以 #77 为准。后续制作优先级为人工战斗与三入口体验校准、精修灯光/道具与掩体识别、Windows/GPU 性能及整仓回归，不能把本次授权合并解释为制作人验收通过。


---

<a id="depot-art-library-20261024"></a>

## DEPOT-ART-LIBRARY-20261024（原 docs\DEPOT-ART-LIBRARY-20261024.md）

# 北仓美术精修 · 素材库接入（WIP）

## 方向与范围

在 #77 独立可玩任务上精修，不切换默认地图，不改共享人物/AI/武器/生涯。方向是有使用痕迹的工业物流仓，而非靠泛绿灯光、堆更多箱子或概念图冒充实机。

实质复用 JadeeJacson/asset-library 固定版本 `e61c82914f739c2e0833f6f9e248d89e26468c10` 的15种原始glTF：货架、托盘、封箱纸箱、开箱、长件箱、周转箱、手推车、桌、椅、显示器、清点夹板、胶带枪、灭火器、应急壁灯、荧光灯。前14种保留原作者烘焙 basecolor、normal、ORM 贴图，荧光灯保留原始双色发光材质。不是仅引用目录或复制primitive配方。

原始资产逐字节不改；本项目的尺寸适配、色批变体、组合、批处理在 `art.gd` 完成。`data/art/depot_reset_library.json` 记录远端源路径、固定版本、git blob、SHA256与三角面；源模型累计19872三角面不等于整场景实例总面数。仅按用户授权在本项目复用，不另授予许可证、现实消防/电气认证或第三方权利；源仓库 AUTHORSHIP.md 边界继续适用。未修改源素材库或procedural-city，故不产生跨库同步义务。

## 本轮制作

- 真正加载带倒角与烘焙材质的货架、托盘、纸箱、手推车及办公桌椅；货物保留原有满载外形，避免凭空改变射击阻挡。
- 柱脚警示漆、叉车轮胎/轮毂/座椅/液压细节、集装箱瓦楞与物流标识、沿墙踢脚及线槽、上部承重连接、真实荧光灯组件与吊杆。
- 中性混凝土、低对比砌块/下墙涂层、轮胎磨痕、蓝灰外墙金属板、收货雨棚、统一分区与消防标识；无额外散落地面障碍。
- 固定12m空间块按实际材质批处理，导入mesh按surface保留其PBR材质，避免强行把多材质合成同一种。

## 测试状态（阶段记录）

首轮干净官方Godot4.7.2导入中，GDScript全局函数sign与自定义函数重名导致编译错误；已改名plaque并修复类型推导，再导入无脚本错误。保留初始失败日志，不用退出码0冒充通过。

新art_contract实际运行51项/0失败，15种模型全部实例化；586个原有碰撞shape（类型、尺寸、位置、基向量、layer/mask、穿透材质、disabled）与精修前实测基线一致；装饰层无额外物理或脚本。970个输入mesh按材质/12m分块合为191批。本记录尚未将这些数值称目标GPU性能。

当前仍在做实机逐图检查及原版Player/Buddy/战斗影响面回归；视觉未验收，不能把阶段上传称作精修最终交付。Windows/GPU和人工战斗验收仍未完成。

## 运行与回退

`python tools/depot_reset/launch_mission.py --godot /path/to/Godot`，官方4.7.2，独立生涯目录。艺术验收脚本：隔离工程内 `Godot --headless --path LAB --script res://scripts/world/depot_reset/art_contract.gd`。

回退本PR即可回到#77外观；数据布局、既有物理shape和正式默认入口未改变。后续完整验证与逐图评审结果在本文件末尾增补，不覆盖历史失败证据。

## 第二轮实机纠正

第一次运行原任务的图形抓取因沙箱无ALSA设备出现audio_driver的ERR_CANT_OPEN并退回dummy；图片虽生成，但该日志不作为无错误验收。最终图形抓取显式使用`--audio-driver Dummy`，不把它称作声音/耳机验收。VSync驱动能力警告仍需单列。

逐图看出原素材货架层板与既有层位不一致，已在运行时共享ArrayMesh上按原始accessor实测高度适配到0.19/1.24/2.29m三层承载面，立柱保持3m；源glTF和贴图仍逐字不变。补回每一个原配方纸箱的可见外观，避免上层留下看不见的阻挡；法线按局部高度导数、切线按变换方向同步修正。补齐叉车尾灯/通风格栅/保险杠与防撞柱反光环。

实机发现吊灯上方有点光源投出的硬黑块，仓储主灯已改为向下的SpotLight配光；三个投影主灯不再各渲染六面点光阴影。仍保留太阳与既有办公/内廊实用灯，不改变AI、照明规则或任务数据。第二版art_contract55/0，碰撞签名仍586个完全一致；1078个源mesh合为194个空间材质批。

第一轮美术的八阶段影响面测试已重新通过，非借用R38旧数字；第二轮层位/光照修正正在再次完整复跑。隔离工程使用已恢复的R38原角色/武器依赖，不声称与持续变化main的全部共享运行时逐文件相同；准确输入599项SHA256在最终验收目录记录，未覆盖新的M870/商场/人物楼梯主线回归。WIP边界保持，最终阶段不冒称整仓compile/ui已重跑。


## 收口结果（2026-10-24）

最后防撞柱反光环细分修正后再次运行官方Godot4.7.2八阶段：import、smoke、contract、flow、player、buddy、combat、space，全部退出0且无断言失败。精修版art_contract最后记录57/0，原碰撞586个签名不变，15种源资产实际加载；24项Python测试通过。最终art.gd与八阶段验收输入逐字节一致。空间套件是独立代理几何检查，不冒充真实角色通关。

最终八张软件OpenGL实机截图覆盖入口、货架/层板、打包、叉车、走廊、办公室与第一人称。修正了层位、吊灯顶面黑块与反光环重叠；图片是真实场景渲染，不是AI概念图。仍可见箱体排列重复、叉车轮廓偏简、局部硬阴影，保留WIP，不称写实成品。

本轮静态装饰预算234124三角面、4个世界投影灯；1078输入mesh合为194空间材质批。这不等于整帧draw calls，也不等于RTX4060性能；多视图连续帧的渲染计数受统计时序影响，仅保存原日志，不据此承诺帧率。

验收原始日志、report.json、输入哈希保存于docs/qa/depot-art-20261024。截图作为独立交付附件，不伪装文本上传仓库。测试范围是恢复的R38共享依赖隔离工程加本轮精修代码，未重跑持续变化main的全仓compile/ui/M870/商场/楼梯回归；Windows实跑、目标GPU性能、声音、真人通关与平衡仍未验收。PR保持Draft，未合入main。


---

<a id="depot-art-main-closeout-20261024"></a>

## DEPOT-ART-MAIN-CLOSEOUT-20261024（原 docs\DEPOT-ART-MAIN-CLOSEOUT-20261024.md）

# 北仓美术主线收尾（PR #83）

## 授权与范围

制作人当场确认“目前效果还可以，完整收尾后提交到main”。本次关闭制作分支的收尾事项，以WIP方式正常合并；不将该确认扩大成Windows、RTX4060、声音、整图人工通关或整款发布验收。

原始素材库15种glTF与贴图按固定e61c829版本保留并记录哈希；仅修改本项目北仓适配、场景材质/灯光、批处理与抓图工具。没有修改共享角色/武器/AI、默认主入口、地图数据或存档格式。保留商场、M870、人物/楼梯等所有并行代码，不提交本地恢复工程覆盖它们。

## 已完成

- 货架、托盘、纸箱、手推车、办公/消防及灯具真实模型接入；层板高度、原遮挡外形和原物理一致。
- 叉车、管线、承重结构、雨棚、分区标识与墙地面磨痕；修正吊灯顶面黑块与反光环重叠。
- 八张官方Godot实机图已逐图评审并交付；制作人确认当前效果。源资产清单及原始/失败证据不删除。
- 最终代码的官方4.7.2八阶段import/smoke/contract/flow/player/buddy/combat/space全部通过；详情在qa/depot-art-20261024/report.json。
- 收尾本轮重新执行art_contract57/0、Python工具测试24/0；586个原碰撞shape签名完全一致，15种模型实际实例化，退出0。

## 合并检查与未验证项

合并前PR head为e125b6f6c62481b826a5428879382e90cf986f88，main为543d890e98d05d990b89b7c9043fae7a64b7630f，GitHub报告mergeable_state=clean；评审、评论与评审线程均空。此后收尾提交仅含文档和测试日志，无运行时代码变更。最终merge SHA以GitHub实际结果为准。

combined status为pending但total_count=0，无已上报status；check-runs读取403 Resource not accessible by personal access token。不能将其解释为CI通过；仍由GitHub正常执行分支保护，不绕过。

八阶段工程使用恢复R38共享依赖加本轮精修，准确输入哈希保留；没有把隔离工程推入main，未重跑最新main全仓compile/ui/verify/ops/buddy，也未关闭其既有红门槛。本次按制作人明确授权及AGENTS当场授权条款合并。软件OpenGL/材质批数不是目标GPU性能。Windows、人工战斗/平衡、耳机和整款发布验收仍开放。

## 运行、复验与回退

沿用 `python tools/depot_reset/launch_mission.py --godot /path/to/Godot`，官方4.7.2，独立隔离生涯目录。美术检查：`Godot --headless --audio-driver Dummy --path LAB --script res://scripts/world/depot_reset/art_contract.gd`。工具检查：`python -m unittest discover -s tools/depot_reset -p 'test_*.py'`。真实任务需要图形环境，不把headless当人工体验。

优先停用独立封存行动即可避开此功能。源码回退对#83实际merge commit创建普通revert PR（main第一父），恢复此前北仓外观；不reset、不force-push、不回退并行成果。源素材库未改，无跨库回退。PR和此记录作为恢复入口；历史文档中的“保持Draft/未合main”是当时状态，不覆盖历史记录，当前状态以PR为准。

