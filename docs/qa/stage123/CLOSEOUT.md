# stage123 结账总卷（P11–P14）

> 2026-11-15 物理归并，**内容零丢失**：各文档原文逐字保留，按主题分章。四份 README 归并；原 log/json 证据留本目录。
> 原文件名以章节标题标注，旧引用对应本卷同名章节锚点。

## 目录

- [README](#readme)
- [README](#readme)
- [README](#readme)
- [README](#readme)

---

<a id="readme"></a>

## README（原 docs\qa\stage123\README.md）

> 最新状态：完整授权/资产阻塞已解除。P12–P14最终实测与未结项见 `final/README.md`。下文为P11历史检查点，不代表当前资产状态。

# 前三阶段执行：P11 回合生命周期修复

基线c139f99，唯一PR56。已复现并修复：死亡慢动作回调永久残留会跨局重复结算/提前终止下一局，begin不清上局显式失败原因，_finish未封口导致重复结果/排名写入。

实际生产GameManager全文不改造地运行，EventBus也是当前生产全文。GameState/AudioManager/Scenarios/Enemy是明确隔离fixture；Enemy fixture存为.gd.fixture，只在临时工程复制为.gd，防止在完整工程污染全局Enemy类。不是完整main/生产AI/地图/UI验证。

Godot4.7.2官方：修复前14检查10失败，修复后和最终各14/0；exit1→0，全部0引擎错误。覆盖旧原因、新轮取消、胜负、重复信号、幂等finish、每结果一次rank及释放。每次完整日志和输入SHA256都保留，没有删除红样本或降低覆盖。

运行：`python tests/run_lifecycle/run_isolated.py --godot /path/to/4.7.2 --output /outside/source/fresh`。基线反证加`--manager /outside/baseline/scripts/core/game_manager.gd`。官方正常导入生成新增测试UID，生产原有UID未动。

本片是第一阶段中的一个真实流程缺陷修复，不等于前三阶段完成。历史伤害3红、逮捕超时和真实全游戏验证未销账；第二阶段真实死亡回放与第三阶段整栋路线/教程/靶场/流程仍待制作/验收。主入口和生产存档格式没改。回退只需正常revert该片。

完整资产恢复已启动官方GitHub CLI设备授权，等待用户在自己的浏览器确认；不把设备码/凭据提交到仓库，不重试既有workflow403。

---

<a id="readme"></a>

## README（原 docs\qa\stage123\production\README.md）

# P13 — 实际战局回放与真实训练闭环（局部交付，不是前三阶段全结）

官方 Godot 4.7.2 Linux，完整私仓/资产已检出并实际导入。保留同一 Draft PR56。

## 已验证的生产接入

- 主菜单新增「行动前训练 / 自由靶场」；可跳过、重置、暂停继续、返回菜单后重入。
- 训练使用正式 Player / Weapon / Enemy / Hitboxes / Door / Hostage / Evidence。
  练习靶明确禁用自主 AI，不宣称它是自主战斗演示。真实移动、瞄准命中、弹药减少、
  换弹、门转动、解救与证物收取推进课程；不是点击下一步伪造成功。
- 无 GameManager，不发 run_started / run_finished，不写入生涯、排行、每日胜场。
  简报保留当前任务配置，可回菜单改装备或进入正式任务。测试直接调用门/人质/证物
  的生产交互方法；这部分不是每个教学步骤的端到端键盘/鼠标盲测。
- 主菜单「战局回放（实验性，高开销）」**默认关闭，显式自选**。开局后接实际角色，
  真实死亡冻结数据，结果页查看，独立 SubViewport，只允许纯视觉克隆，不复发伤害、
  AI、计分或生涯事件。关闭/重开仍回到同一个结算，释放清理暂停和角色。
- 实测 12 人 × 164 = **1968 根实际骨骼**，30 门、2 人质、物证与玩家视点。
  1e-4 定点局部姿态 + 有界 gzip；单实体峰值 2851 B，不提高原格式 8192 B 实体、
  65536 B 整帧预算。首次浮点压缩超预算的红样本保留。
- 序列化无对象反序列化；解压前检查布局/原始字节数；所有数值、可见位、骨骼四元数
  验证完成才写木偶。木偶无脚本/碰撞/导航/计时器/AnimationPlayer。

## 最终严格门禁

`run_villa_round2.py --suites verify_live_replay verify_training_flow`：

| 范围 | 检查 | 失败 | 引擎错误 | 警告 | 退出 |
|---|---:|---:|---:|---:|---:|
| 正式场景死亡回放/倒放 | 255 | 0 | 0 | 0 | 0 |
| 训练→简报→菜单重入→正式任务 | 27 | 0 | 0 | 0 | 0 |
| 编译（含新增生产脚本） | 77 | 0 | 0 | 0 | 0 |
| 主菜单/HUD/暂停/结算排版 | 22 | 0 | 0 | 0 | 0 |

全部使用实际引擎进程、独立工程外 profile。summary 内含原日志 SHA256，另有待提交源码
SHA256；不接受重复完成标记、失败行、少样本、引擎错误、非零退出。新 --suites 只选择
集合，不降低原样本/路径/三次获胜门槛或放宽 480 秒整轮守门。

## 必须保留的未完成项

- 骨骼采集实测约十几毫秒/样本（日志有样本均值/峰值，含首次原型创建，共享 CPU；
  不是目标机实时基准）。**没有达到 0.3 ms 目标**，所以绝不默认开启。
- 这是会话内视觉原型；未提供跨进程独立文件回放，不把实验室的 SAVE/LOAD 当成
  生产骨骼原型已可移植。未接生产音频、枪焰/弹壳/血迹全量历史、动态新增附件和
  所有 ragdoll/拾枪拓扑转换。静态场景在打开时复制，不是历史世界重建。
- Linux 图形尝试 180 秒超时，**没有合格原生截图**；上述通过均为 headless。
  不把私有视口逻辑通过说成实际画面、Windows/4060 性能或操作手感通过。
- 旧综合 verify 在本次实跑仍 786 检查 / 14 失败 / 1 引擎错误，非全绿。
  新旧视图模型约定、队友命令夹具/状态、WAIT_RESTART 超时与已释放场景引用需继续定位。
- 正式别墅整栋路线/模式等 10 个门禁先前通过；首次整轮实战受并发/实验默认录制
  影响而超时，最终默认关闭后已重跑，结果另记。不能据局部通过宣布三阶段全部完成。
- 教学暂不覆盖全部喊话上铐、队友战术、每武器、全部任务模式与陌生玩家盲测。

---

<a id="readme"></a>

## README（原 docs\qa\stage123\final\README.md）

# P14 — 前三阶段本轮最终验收账（仍有未结项）

完整资产授权已成功；唯一 Draft PR #56，未新开 PR，未合并。P11 5f375ba，P12
330b7bc，P13 ce9bb10。生产源码已逐文件核对远端 18 份 blob，无不一致。

## 实际结果，不混用范围

| 验收 | 范围 | 检查 / 失败 | 引擎错误 / 警告 | 结论 |
|---|---|---:|---:|---|
| 编译 | 包含新增生产脚本 | 77 / 0 | 0 / 0 | 通过 |
| UI | 主菜单、HUD、暂停、结算 | 22 / 0 | 0 / 0 | 通过 |
| verify | 显式 legacy-villa 综合夹具 | 786 / 14 | 1 / 0 | **失败，低于802最低覆盖** |
| ops | legacy几何上的独立玩法 | 230 / 0 | 0 / 0 | 通过，不代替正式全图 |
| buddy | legacy几何上的独立队友 | 72 / 0 | 0 / 0 | 通过，不替综合红项销账 |
| 正式模式/地图 | furnished正式全别墅四玩法 | 81 / 0 | 0 / 0 | 通过 |
| 完整路线 | 正式全图，92次Player＋92次Buddy motor | 462 / 0 | 0 / 0 | 修复测试驾驶员后通过 |
| 动态门反例 | 原错误门叶盲走仍阻塞、真实Buddy往返 | 6 / 0 | 0 / 0 | 通过 |
| 交互遮挡 | 正式几何 | 7 / 0 | 0 / 0 | 通过 |
| 门侧/锁 | 正式几何 | 6 / 0 | 0 / 0 | 通过 |
| 门扫掠 | 正式几何 | 4 / 0 | 0 / 0 | 通过 |
| 初始闪光 | 正式流程 | 4 / 0 | 0 / 0 | 通过 |
| 视图模型停滞 | 正式流程 | 4 / 0 | 0 / 0 | 通过 |
| 自主AI | 实际生产AI | 13 / 0 | 0 / 0 | 通过 |
| 正式失败/重试/菜单 | 实际主场景 | 12 / 0 | 0 / 0 | 通过 |
| 完整实战 | 主场景真实操作员，连续三轮全部获胜 | 27 / 0 | 0 / 0 | 通过，409.99秒，未改480秒守门 |
| 真实死亡回放 | 1968根骨骼/30门/2人质、无计分副作用 | 255 / 0 | 0 / 0 | 逻辑通过，实验性高开销 |
| 训练闭环 | 真实机制→简报→菜单重入→正式任务 | 27 / 0 | 0 / 0 | 基础闭环通过，不计生涯 |

这是分组验收结果，不宣称单次默认全量命令全绿。正式全图通过不能掩盖旧综合 verify
失败。全部为实际 Godot 4.7.2 headless；不是图形效果/Windows/4060/手感认证。
P13 `production/` 下有最终严格功能与编译/UI日志；本目录保留上述其他实际进程输出。

## 本轮继续修复的最后一项路线红灯

冻结代码复验时，侧门到浴室路线出现 462 检查 / 1 失败：Player 在 HallEastB 碰撞墙角
耗尽原 3600 帧，Buddy 同路线通过。原始红日志完整保留，不忽略为“偶发”。

根因在**自动化路线驾驶员**：真实 F/拉门/横移已经把 Player 移开原路径，夹具仍追旧
下一个拐点，切进墙角。仅修改夹具：物理交互结束后从当前位置重新请求导航，并丢弃
旧朝向。没有动生产地图/碰撞/门状态/玩家速度，没有改终点、帧数或15秒单路线时限。

- 同一全图：462/1 → 462/0，覆盖仍为92次Player＋92次Buddy，非只跑失败路线。
- 原错侧门反例仍保持盲走失败，真实Buddy往返通过：6/0。
- 侧门反例再用三个新进程/新profile重复，每次双向Player＋Buddy：各12/0、覆盖2/2。
  这些局部复测明确不是全图验收替代品。

## 保留的失败与未完成

1. **第一阶段未结**：综合 verify 14红、1引擎错误（WAIT_RESTART超时，收尾读取已释放
   主场景的PerfProbe）；新旧FPS约定和队友命令前置状态尚需迁移/定位。不降低802最小
   覆盖、不修改生产拒绝倒地队友命令的规则以讨好夹具。历史伤害三红也不凭新绿灯销账。
2. **第二阶段未结**：生产骨骼采集约十几ms/样本，含原型创建，非目标机基准，远高于
   0.3ms目标；所以默认关闭、主菜单显式选择。未完成可移植生产回放文件、完整特效/
   音频、动态附件/拾枪/全部ragdoll拓扑，静态世界在打开时复制，并非历史重建。
3. 原生图形尝试180秒超时，保留日志，**没有有效截图或图形通过结论**。先前实验室
   48/0图形不能代替本次真实全图回放画面。
4. 首次整轮实战在并发/高开销默认录制期间480秒超时，保留历史失败，不作单变量归因。
   生产录制改为显式自选后，冻结默认配置复验三轮全部获胜。旧超时不删除、不改门槛。
5. **第三阶段本轮基础实现已交付**，但教程未教完全部战术和武器；陌生玩家盲测、所有
   玩法完整实战/最终目标机验收仍未执行。整体前三阶段不能标成全部完成。

没有后台自动完成承诺，没有隐藏的新PR或自动合并。上述未结项继续留在总规划中。

---

<a id="readme"></a>

## README（原 docs\qa\stage123\ui\README.md）

# P12 — full-checkout UI audit repair

Official Godot 4.7.2 Linux, complete private repository and imported assets.
`tests/run_regression.py --suites ui --no-import` (external isolated profile).

- Before: 21 assertions / 0 failed, **1 SCRIPT ERROR**. Gate correctly failed.
- After: 22 assertions / 0 failed, **0 engine errors, 0 warnings**, exit 0.
- Root cause: audit traversed a Timer and read nonexistent `visible`.
- Fix: only CanvasItem/CanvasLayer/Node3D gate their subtree on visibility;
  ordinary Nodes remain traversable. Added a visible label through a plain Node,
  a Timer and hidden overflowing subtree to guard against regressions.
- Full authenticated Git checkout succeeded; the former missing-assets blocker
  is resolved. This does not by itself close verify/ops/buddy or all three phases.
- Logs are real engine output; no generated simulation substituted for execution.
