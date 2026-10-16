# B1 结构检查点 QA — 2026-10-16

## 下一道门槛：双人迎面通行 **未通过**

在 ff76a44 的单人整合回归之后，新增 `verify_basement_shared_passage.tscn`。两人同时运动：正式 Player motor 与生产 Buddy `_move_nav`；保留原碰撞层、掩码、避让配置与到达半径，不在行进中重设坐标。13 条 B1 路线 × Buddy 左右避让侧，26 个迎面案例。

`b1-shared-run2.log`：**26 cases / 94 checks / 26 failed，退出 26**，无 SCRIPT ERROR。两人到达与单步／无自救断言均通过；失败全部是角色胶囊互穿。按实际半径 .34/.32m、高度 1.8/1.75m 计算两条竖直胶囊轴段距离，包含高差，不把不同楼层误报为重叠；允许 .02m 容差，所有案例仍超过。各例最小表面间隙范围约 −.649 至 −.129m。首轮较少断言的 run1 为 68 checks / 26 failed，同样保留。

定位到共享运行时口径：Player 和 Buddy 均在 layer 2，移动 mask 均为 1|4|8（不含 layer 2）；Player 没有 NavigationObstacle3D/Agent 注册。Buddy 原有 RVO 因此没有玩家的避让表示，端点走到并不意味着可靠会车。**不能把“都能到达”称为双人让行通过，也不能把“无卡死”称为无互穿。**

这是独立的下一阶段红色门禁，不推翻前一阶段单人/门API通过，也不等于地图需要整体重做。暂未改全游戏角色碰撞、未把楼梯简单拓宽掩盖问题、未加入只在测试中生效的避让器。接下来优先确定 M1 窄门/楼梯的先后通行与让行点，并接入真实预览/搭档使用链；若要改共享角色碰撞或避让，必须补原游戏回归，不能只验 B1。

该诊断仍使用 MovingBuddy 测试目标驱动，不能代表完整 FOLLOW/SECTOR/BREACH 行为决策。未测同向编队、停在门口、玩家主动侧让、完整任务与敌人交火。以上都不能借此宣称通过。

复现：
```bash
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_shared_passage.tscn
# 当前预期是红色结果：退出 26；不是“允许失败”的自动通过测试。
```

## 生产整合检查点（2026-10-16，新增于结构检查点之后）

- 使用实际 M1 客厅／服务翼／batch1 导入资产、原生产 autoload、Player、Door 与继承生产 Buddy `_move_nav` 的测试驱动器。未替换生产运动代码；Buddy 行为决策被限定为向测试目标移动，不等于敌人／搭档战术验收。
- `b1-production-run5.log`、`run6.log` 连续两轮 **748 checks / 0 failed**；每轮 46 条路线双向，Player 92 次，Buddy 左右避让侧共 184 次。含所有原 M1 33 条和 B1 13 条。地下内部路线明确拒绝上楼绕路；含 via 的路线连续行走，不在中途重设坐标。无 SCRIPT ERROR / ERROR，退出 0。
- 真实预览场景输入 smoke：**10/0**，覆盖构建与导航 ready、正式 Player、F1/F2/F4/F5 传送、F6 灯、F7 质量档。通过引擎输入事件触发，不是直接调用 `_unhandled_input`。没有画面审阅、Esc 主菜单回退或鼠标/F门交互验收。
- 动态门 API + 玩家 motor：**32 cases / 194 checks / 0 failed**，8 门 × 两侧 × 推/拉。每例关门阻挡、28°开缝、摆向、100°全开、真实 Player 走过，再关闭阻挡。不是玩家与 Buddy 同时过门，也不是手动按 F 操作验证。
- Python 规格检查仍为 8/0。指定实际 dev 场景的编辑器导入退出 0，无 SCRIPT ERROR / ERROR。

### 首轮失败与修正（不修改地图或放宽通过条件）

首轮导入缺仓库字体，并且未获取主菜单场景；补齐真实字体、以实际 dev 场景导入后干净通过。生产 run1/run2 的玩家 arrival↔wine 有 3 项失败：导航网格在楼梯底部插值得到的拐点高出实际地面 .261m，原测试 .26m 高度阈值使玩家已到 XZ 点却不换点。Buddy 与其他路线能通过。

生产验证器现在要求每个路径点在向上 .20 / 向下 .40m 内有可行走世界碰撞支撑，只投影路径点 Y、不变 XZ；仍使用原玩家 motor、原 .26m 换点阈值、严格终点和无传送要求。不改角色位置以跨过障碍，不改原 M1/B1 几何。保留所有失败与小范围复现日志；子集通过不能替代 run5/run6 全量结果。

### 明确未完成

玩家和搭档并行／迎面通行、搭档动态门处理、楼梯口视线和交火、敌人／任务、人质与证物、精细美术、画面／声音、Windows 目标机性能。全量成功日志无退出泄漏告警；短时单路线与动态门测试出现 ObjectDB 音频 playback 释放警告，verbose 诊断记录 AudioStreamWAV/PlaybackWAV，尚未修复，不隐去警告、不作“无警告”承诺。

### 复现

```bash
godot --headless --editor --path . --import res://scenes/dev/villa_basement_m1.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_production.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_preview.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_doors.tscn
```

下方为 e90229c 的历史结构夹具记录；其中“未运行生产整合”的说法仅指当时，不是当前状态。


## 已执行

- 官方 Godot 4.7.2 stable `ed1daf0bf`，Linux headless；实际执行新几何核心和生产 LevelDefinition。
- `verify_basement_structure.tscn` 最后两轮各 **175 checks / 0 failed**，26/26 路线方向实际胶囊移动，无行进中重设坐标；最大水平单步约 0.055 m。
- 新地下区域间路线要求全程在 B1；下楼路线检查长度，拒绝绕另一入口；内外入口互通要求经地下 via 点，不可从一层抄近路。
- 8 组门的关闭阻挡／默认开启放行、10 个锚点胶囊净空与落脚、楼板漂移拒绝、负尺寸／缺门板／垂直楼梯／错门端点／锚点漂移负例。
- Python 8 项：生成一致性、坡度／步高、房间重叠、楼板补片面积、门板摆向、唯一 ID、正尺寸、目标房支线与双入口、面积与 underground via。
- `villa_basement_builder.gd` 单独语法检查通过；不等于实际加载全部依赖并运行 create。
- 最终两轮结构日志与语法日志均无 SCRIPT ERROR / ERROR，退出 0。保留所有先前失败轮，不能用最终绿灯抹掉失败。

## 夹具边界

本机普通 git clone 私有仓库被拒绝；通过已连接 GitHub 工具读取所需源文件，未索取或绕过认证。
独立测试工程只有原 M1 JSON、新 B1 文件和 LevelDefinition；按 M1 JSON 构建原灰盒区域，没有复制全部 Blender 导入资源与主游戏 autoload。

胶囊是 CharacterBody3D（半径 .34、高 1.8），不是生产 Player；门是明确的碰撞适配器（与生产门同层、同宽高厚度），不是生产 Door 行为。没有 Buddy、敌人或任务。无图形画面、声音或硬件成绩。

**生产整合套件已提供但未运行**：`tests/villa_b1/verify_basement_production.tscn`，将调用真实附加构建器、Player、Buddy、Door 与完整 M1 资产。原 M1 的历史 704/0 不能冒充本批整合通过。

## 失败与修复

| 记录 | 事实与处置 |
| --- | --- |
| run1 | 夹具误用 NavigationRegion3D 不存在的属性，运行期报错；停止进程，改用生产已验证的 NavigationServer API。不是地图通过。 |
| run2 / run3 | 只看烘焙多边形或固定等待帧数，服务器仍为空地图；改为真实 bake_finished 边界并等待查询 owner。另修正一个被开门板占用的锚点。 |
| run4 | 梯底过窄导致部分地下路线绕回一层，且轴向门摆向符号错误；拓宽梯底北侧通路、修正门摆向。 |
| run5 | 相邻打开门板仍横切储藏／后勤路线；移动门位至近墙角，重排货架。 |
| run6 | 货架距储藏锚点仅 .3m，站立胶囊相交；把锚点移到真实净空并重测，不删除检查。 |
| Python area check | 测试把超出源楼板 .05m 的孔边也算入原面积，属夹具算式错误；按源楼板边界求交后校验面积守恒。 |
| run7 / run8 | 加强覆盖后连续两轮 175/0；仍仅是上述结构夹具范围。 |

最终源文件指纹：`tested-files-sha256.json`。文件里的“已记录源”不表示所有文件均完成运行时验收：适配器只做语法检查，dev 预览仍待完整资源实测。

## 下一步

先在完整仓库执行生产整合门禁、真实预览和既有路线影响面测试，再做动态门双向／同时通行与敌人交火。不要先整屋精修后才发现动线错误。
