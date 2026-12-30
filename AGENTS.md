# Agent 接手入口

开始制作前先读 `docs/ENGINEERING-STANDARDS.md`（怎么改、怎么验）和
`docs/MASTER-PLAN.md#master-plan-2026-10-23`（产品方向与阶段账）。

## 本机环境（固定，不要换）

| 工具 | 路径 | 版本 |
|---|---|---|
| Godot | `F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe` | 4.7.2-stable |
| Blender | `F:\Dev\Projects\game-lab\blender\portable-5.2.2\blender.exe` | 5.2.2 |
| Python | 系统 3.13.15（`python` / `python3` 都是它） | 3.13.15 |
| Node | 系统 | 24.13.0 |

- 引擎固定 **4.7.2**，禁止换版本，不以其他版本冒充验收。
- 本机有独显，观感以本机实机为准；headless / 软件渲染的结果不能替代实机验收。
- **用哪个 Python**：本机的 `python3` 是 uv 装的**全局** shim（`F:\Dev\Bin\python3.exe`），
  不会自动用任何虚拟环境，而全局环境**没有 yaml / trimesh / matplotlib**。
  需要这些包的脚本按各自目录的 `requirements*.txt` 建环境（`tools/fps/`、`art_sources/` 下各有一份）；
  只用 numpy/scipy/PIL 的脚本直接 `python3` 跑即可。

## 工作方式（2026-10-24 起，本机口径）

早期文档里的「沙箱约 90 分钟可能重置」「重要文件一律位于 `/data`」「每个阶段必须推送
GitHub」是**远程沙箱时期**的产物，在本机不适用，不要再照着执行：

- 本机工作区长期存在，不会中途重置。`F:\Dev\Projects\game-lab` 就是唯一工作区，
  asset-library / cqb-villa-breach / procedural-city / destruction-spike 是四个独立 clone。
  前三者是 HTTPS remote + `main`；`destruction-spike` 是 SSH remote + `master`，
  且是物理破坏技术验证 spike，不是游戏内容仓，别把它当第四个正位工程。
- 备份靠 git + 本地目录，不需要 `/data` 那套外部存储。
- 提交节奏不变（每个可恢复的小阶段先提交，留下检查点），但**推送改为按需**：推之前先跟用户
  确认推哪个分支、什么时候推，不再「每阶段必推」。
- **远端 main 是制作人已在 GitHub 合并完的成果**（2026-10-24 制作人确认）：接手时只需
  `git fetch` + 快进，不需要再去核对/处理 open PR；远端遗留的几十条已合并 `feat/*` 分支
  按需取回即可，不在本机常驻。
- 2026-10-22 的本地分支 `fix/windows-crlf-and-ui-audit-20261022`（本机口径 + CRLF +
  UTF-8 + 入库规则）已于 2026-10-24 重放进 main，该分支留作历史，**不要再次合并，不推远端**。
- **文档已瘦身（2026-10-24）**：过时的规划、里程碑与验收记录已删除（git 历史可查）。
  不要按旧文档里的链接找文件；当前有效文档以根 `README.md` 和 `docs/FEATURE-MAP.md` 的链接为准。

仍然保留的纪律（与沙箱无关，靠的是工程常识）：

- 禁止 force-push、覆盖并行修改、推送合成基线；只做普通、可回退的增量提交
  （历史记录里的强推恢复方案一律不执行）。
- 已经验收内容为可信基线，仅针对新增改动和影响面验证；本轮没有新实测就不得借用旧数字声称通过。

## 本机特有的两个坑（每次动网络或门禁都要检查）

1. **`github.com` 直连不通**，必须走本地代理，而且必须用 HTTP/2：

   ```
   git config http.proxy http://127.0.0.1:7897
   git config http.version HTTP/2
   ```

   HTTP/1.1 单次传输到 ~46MB 会被掐断（`curl 18 transfer closed with outstanding
   read data remaining`），大仓库必挂。注意 `api.github.com` / `codeload.github.com`
   直连正常，所以「`gh` 命令能用」不代表 `git fetch` 能用 —— 这两个是不同主机。
   **这两项配置会被外部工具改掉**（2026-10-24 发现本仓库 `http.version` 被改回了
   HTTP/1.1）；fetch 异常时先检查这两项还在不在。

2. **Windows 文本层**：

   - Godot 的 stdout 经 CRT 文本模式落盘是 CRLF。带 `$` 行尾锚的完成标记正则会**全部失配**
     （`(?m)^...$` 的 `$` 只匹配 `\n` 前面，而 `\r` 挡在中间），看起来像回归崩了，其实是行尾问题。
     读日志统一 `.replace("\r\n", "\n")`（LF 环境是 no-op；`tests/run_regression.py` 已内置）。
   - Python 的 `read_text()` 不给 `encoding` 就走平台默认编码，中文 Windows 是 GBK，
     读 UTF-8 的 JSON 会抛 `UnicodeDecodeError: 'gbk' codec can't decode byte 0xb1`。
     读文件一律 `read_text(encoding="utf-8")`。
   - 起子进程读它的 stdout 时，收发两端编码必须一致；不一致时 Windows 会在读取线程里抛
     `UnicodeDecodeError`，表现是 `stdout` 直接变成 `None`（不是报错），断言信息全丢。
     `subprocess` 一律显式 `encoding="utf-8"`。
   - 以上三类问题已于 2026-10-24 全树清零；**新增 Python 工具必须保持显式编码**，
     Godot 日志解析必须做 CRLF 归一化，否则远端（Linux）没事、本机必炸。

## 门禁

日常门禁 = 快速六件套（compile + ui + foundation + mission_launch + classroom_smoke +
tv_station_smoke，2026-11-04 起；当前 385 项断言：153+37+116+57+11+11（2026-11-25 本机实测；含 import 全程约 80 秒）），
`--output` 指到 `F:\Dev\Projects\game-lab\_scratch\regress\...`，不要落进工程：

```
python tests/run_regression.py --godot F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --output F:\Dev\Projects\game-lab\_scratch\regress\<名字>
```

- 全量回归（`--all`，当前 97 套；`run_regression.py` 共 98 个 SPECS（2026-11-25），探索性的 `map_audit` 按设计只在显式点名时跑，
  含 legacy 几何 fixtures 与威慑仪器）只在发布前或大改动后跑：加 `--all`；
  也可 `--suites <名字>...` 挑单套件。跑过的套件才代表该套件的契约，没跑的不借旧数字。
- **全量基线（2026-11-25）**：最终代码覆盖 97 套、180538 项、0 引擎错误。首轮 `verify` 3 条旧枪表断言已同步；同步后首复跑 6 条已知门交互时序波动，第二复跑 `verify` 842/0。中途失败不删除、不改写成一次全绿。
- **第 5 张正位图「放学后教学楼」（id 4，2026-11-03 入库，WIP）**：闸门是
  `classroom_smoke`（11 项，已在默认六件套里）。几何账于 **2026-11-11 重跑并分类入账**：
  `map_audit --audit-maps 4` 给 241 条候选，767 条 partial 查询中 442 条是跨楼层全对全查询
  （`end_gap>2m` 的 598 条里 442 条由此产生，非同层断裂），`navfit` 全部 `硬堵 0`；
  逐类处置见 [`docs/qa/BOT-LEARNING-20261111.md#map-audit-20261111`](docs/qa/BOT-LEARNING-20261111.md#map-audit-20261111)。
  **仪器仍判 `map_acceptance: not_assessed`，分类入账不等于验收结清**。
  动这张图先读 `data/levels/classroom/classroom.mission.json` 的 `note` 与
  `tests/classroom/diag_*.gd`，别把冒烟绿当成图做完了。
- **第 6 张正位图「深夜电视台」（id 5）**：闸门是 `tv_station_smoke`（11 项，2026-11-04 进默认六件套）。
  几何账 2026-11-11 复跑 `map_audit --audit-maps 5` 得 87 条候选，与 11-04 旧账逐项一致
  （doors=3 navfit=26 islands=7 anchors=2 edges=46 overlap=3，锚点 65/65 可达）——
  同为**候选清单不是验收**，逐项处置（全部入账不修：门前落点擦碰、道具顶导航点、
  屋顶/地块边缘有 main.gd 图外兜底）见同一份分类处置报告；spec 图四玩法派发由
  `spec_ops_launch` 套件钉住（非默认集）。
- 生产别墅另有一套更严的 `tests/run_villa_round2.py`（22 套，含三轮完整实战）。该 runner 在 Windows 上只设
  `XDG_DATA_HOME`，不隔离 `user://`；复跑时额外设 `APPDATA=<工程外目录>`，不要写进真实存档。
- **回放/训练专项门禁**（2026-11-03 P4-4 立）：四套 isolated 契约（回放核心、live 控制、
  live 视觉、训练战术）不在 run_regression 的 SPECS 里，改 `scripts/replay/` 或
  `scripts/flow/training_*` 时另跑聚合脚本 `python tests/run_isolated_all.py --godot <路径>
  --output <工程外目录>`，四套全绿才算过。
- 首次或大量新增资源后，导入可能超出回归器内置的 180 秒 import 预算；先手动跑
  `--headless --editor --import --quit`（不限时），成功后再给回归加 `--no-import`。
- **画质与性能设置层**（2026-10-27 新增，`scripts/core/graphics_settings.gd`）：动了设置表、预设、
  面板、敌人骨骼预算或任何渲染落地路径，要额外跑 `--suites graphics_settings`（85 项）
  **与 `--suites graphics_maps`（246 项 / 九张图，2026-11-03 起含电视台）**。
  它的两条硬契约是「默认档逐字等于出厂观感」与「每一项玩家都改得动」——
  这两条红了就是动了已验收的基线，不是设置项本身写错。
- **跨地图适配要靠 `graphics_maps` 证，不靠推理**（2026-10-27）：九张图逐张启动（2026-11-03 起含电视台），
  验「玩家的选择跨换图存活」与「跟随场景回到那张图自己的作者值」。
  三个反复踩到的坑，写设置层时先记住：
  ① `SceneTree.current_scene` 在新场景的 `_ready` 期间**还是上一张图** ——
     不显式传场景就会把设置落到刚被换掉的那张图上；
  ② Godot 的**实例 id 是回收复用**的 —— 拿它当键存「作者值基准」会跨图串台
     （实测双环旅馆拿到了北仓的基准），基准要存在节点自己的 meta 里；
  ③ **自己补的节点**（阴影预算）不能被当成「地图自带的」再收掉一次 ——
     `_find_by_script` 要排除它，否则下一轮 apply 就把它删了且不再补。
- **敌人骨骼的性能旋钮只许开不改判定的**：视觉剔除（`MeshInstance3D.visibility_range_end`）
  与既有 tier LOD 安全；**骨骼推进降频会通过命中框陈旧改变弹道判定**——
  `gameplay_rig.gd` 的 `update()` 注释记着一次已回退的实验（「打断腿谈判术」要命中框准）。
  被缚敌人的刷新率因此不给玩家调，别在别的旋钮上把它偷偷放回来。
- **面板上有的每一项都要有引擎落点**：写之前先用 `ClassDB.class_get_property_list` /
  `class_get_method_list` 查这版引擎到底有什么，别照着记忆写。
  2026-10-27 实测：4.7 的 `Environment` **没有** `ssao_quality`（该项已删）；
  `Viewport.vrs_mode` 只有 Disabled/Texture/XR；`OS.LowProcessorMode` 没暴露给 GDScript。
  没有落点的项就**删掉**，别摆一个改不动的假旋钮给玩家。
- **Bot 学习 P0–P2（2026-11-05~07）**：`data/telemetry/` 下的 DefensePlan / BotProfile 档案是**数据契约**。
  改 `scripts/ai/bot_profile.gd`、`scripts/telemetry/defense_plan_runtime.gd` 或 `tools/telemetry/` 时，
  除默认六件套外另跑 `--suites telemetry defense_wiring bot_profile`（套件名以 `run_regression.py` 的 SPECS 为准）。
  四档难度档案（rookie/veteran/elite/ace）与进化体验档 `evolved_g9i9`（DIFF_EVOLVED=3，
  2026-11-11 制作人拍板接入，数值行=标准档）**都是实验性产物，验收未通过**，转正前不得当作
  正式难度或对外宣称的难度分离度依据；默认 `baseline_v0` 必须保持与接入前逐字一致。
- **规格文档**：2026-11-11 已补录 `docs/BOT-LEARNING-P0-P2.md`（按 [代码]/[转述]/[提交]/[缺失]
  四级证据汇总，含 6.4 适应度公式、6.3 协议、地图池两次定标、验收阈值与结果、本机复现命令）。
  **原文** `BOT_LEARNING_DESIGN.md` / `P2_EVOLUTION_REPORT.md` 仍在远程沙箱
  `~/workspace/bot_learning_design/`，本机不存在；9 个 unmapped 参数清单等原文专有内容
  保持空白，不要凭推理填设计参数。
- **破坏技术接线（2026-11-11）**：新增 `breach_wiring` 套件（29 项，进 `--all`、不进默认六件套），
  钉住 §6.12.5 三条待办的接口与「出厂关闭零漂移」。实现见 `scripts/destruction/breach_wiring.gd`，
  边界与未落地项见 `docs/qa/breach-integration-20261111/README.md`——**开洞几何本体不在本机**，
  不要把接线层绿读成开洞玩法已可玩。
- **P2 重验（2026-11-11，160 局完整版）**：本机单局 41.2 秒（沙箱 228–894 秒是
  软渲染口径，别再按它缩样本）。四图 × 两档 × 20 局 **160/160 全部完成**，
  elite **四图全不如 rookie**、0/4 达线（留出图交换比 0.612 < 1.3），
  四档 `experimental` 保留。详见 `docs/qa/BOT-LEARNING-20261111.md#p2-reverify-20261111`。
- **电视台正式开局建图缺陷已修**（提交 `6a758735`）：`SiteLevel.wait_nav_ready()`
  旧版只验资源层信号，正式 `main.tscn` 开局下 server graph 未提交就让 `fit_error`
  查询，于是 `wrong_nav_owner` / `done=false` / 682.9 秒。现复用仓库既有
  `navigation_status().queryable` 判据显式等 region 查询所有权，单局 43.3 秒正常收局。
  诊断证据见 `docs/qa/BOT-LEARNING-20261111.md#nav-owner-fix-20261111`。**这是时序竞态不是地图几何缺陷**，
  以后再看到 `wrong_nav_owner` 先查 region 查询所有权，不要改 `fit_error` 判据或地图数据。
- **完整进化（2026-11-11）**：10 代 × 12 种群 × 2 局（244 局 / 1.12 小时）已在本机跑完，
  最优 `g9i9`，gen5 复古赛在固定种子上明显优于 gen0；**正式规模 160 局**独立种子复验里
  `g9i9` 四图差值全为正、留出图交换比 1.664 达线，但商场 1.053 未达线、另两图比值无定义，
  与已合入 `elite` 的 160 局验收 0/4 达线形成反转。
  **说明「四档不达线」主要是只跑 2 代、四档取自 gen0/gen1 的问题，不是方法无效；
  但候选仍不满足「四图全达线」**。
  结论见 `docs/qa/BOT-LEARNING-20261111.md#p2-evolution-20261111`。当日制作人拍板把 `g9i9` 接入为
  **体验档「进化」**（`DIFF_EVOLVED=3`，菜单第四档；数值行逐字抄标准档——10 代进化全部在
  `difficulty=0` 下训练，同数值才能与「标准」一对一对照；档案 `evolved_g9i9.json` 入仓、
  `bot_profile` 套件 39 项钉住契约）。四档未动、五份档案全部仍 `experimental`；
  转正仍需补回规格原文的派生规则与负均分图判据、并四图全达线。
- **全量基线（2026-11-11）**：`--all` 81 套在本机全绿，累计 133936 项检查、
  0 引擎错误 / 0 timeout（约 24 分钟，最慢 intimidation 399s / ops 185s / verify 112s）。
- 门禁是**四重守门**：退出码 + 唯一完成标记 + 最低检查数 + 引擎错误数。
  退出码 0 不等于通过；引擎错误即使退出码 0 也算失败。
- 每套件必须有唯一完成标记和明确的检查数；外部超时、未完成、Parse/Script Error 均算失败。
- 未验收进度可留在工作分支，也可按下面「合并门槛」并入 main；必须明确 WIP 与失败门槛，不得冒充通过。

## 合并门槛（2026-10-22 放宽）

目标：小步快合，别让 WIP 长期挂在分支上互相冲突。**WIP 可以并入 main**，前提是同时满足：

1. **说清楚**：PR 标题带 `WIP`；正文写明改了什么、哪些没验证（含“没在引擎里跑过”这类事实）、怎么回退。
2. **门禁不新增红**：至少本地跑过 `compile`（动到 UI 再加 `ui`）。没有条件跑的，正文明写“未跑”，且改动限于新增文件或可单文件回退。
3. **不动默认入口和存档格式**：不删旧入口；新入口走新增按钮/场景。
4. **不破坏他人工作**：仍禁止 force-push、覆盖并行修改；有依赖链的按顺序合。
5. **阻塞项先解除**：标题或正文写着「回归阻塞 / 失败门槛未过」的，先解除再合。

并入 main 不等于验收：README 与 `docs/FEATURE-MAP.md` 里照实标注 WIP / 未验收；“测试通过”仍只代表该套件的契约。制作人或用户当场授权的合并，不受上面第 2 条限制，但仍须写明未验证项。

本机直改 main 时等价执行：提交信息写明 WIP / 未验证项，改动限于新增文件或可单文件回退；
将来推送或开 PR 时，按上面 1–5 执行。
