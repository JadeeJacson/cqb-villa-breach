## 最新检查点：单人切片输入冲突已修复（2026-10-16）

独立接手确认远端仍为 `49348e9`，未覆盖后续提交。新沙箱恢复官方 Godot `4.7.2.stable.official.ed1daf0bf` 与实际资源。关键基线复现 Python **8/0**、CQB **510/0**（30次家具绕行），不冒称新一轮全图回归。

真实输入链发现：切片 `R` 重开抢占换弹、`1/2` 重开与切枪重叠。现仅将切片整局重开改为 **F1 内梯、F2 外梯、F4 当前入口**；**R 换弹、1/2/3 切枪**保留生产语义。无地图、共享角色、武器代码或任务规则变更。

新增 `tests/villa_b1/verify_basement_slice_input.tscn`，通过引擎分发物理键事件，不直接调用输入回调。最终等量红绿：原版 **18 checks / 9 failed**，修复 **18/0**；覆盖真实换弹、第二武器槽、非重开反例、三种整局重开的新实例/计数/上层出生点。早期日志保留：首版测试误用逻辑键且 headless 不支持鼠标捕获，随后改为真实物理键并明确 headless 光标为 NOT-ASSESSED；green1 18/2、red2 17/8、green2 18/0，最终固定计数见 red3/green3。没有把夹具错误当生产缺陷。

第一人称/活跃 AI 完整任务仍在推进，**尚未通过**。当前软件图形环境首帧等待过长，不能把 building 黑屏称为画面验收。无音频/Windows 4060 性能结论。历史 4 ObjectDB 泄漏、双人互穿 26 失败仍未修复；本轮不阻塞于双人问题。

本节取代下方历史快捷键说明；不改写历史失败和已验收范围。

## 当前检查点：家具占位先行，独立 CQB 任务切片

2026-10-16 12:51 Asia/Shanghai；单人开发。制作人明确本阶段不考虑双人同时通行，故下面历史“双人门槛优先”的计划被本节取代；26 个互穿失败仍保留，未修复、不改绿灯。

### 实现
- 6 件原有 B1 大件 + 5 件切片家具：档案桌、椅、沙发、工作台、储物箱，共 11 件真实尺寸 Mesh/Collision 灰盒，先占地后布置敌人／证物。不是精细资产或可破坏家具。
- 开门扫掠实测发现沙发、箱子、原储架和设备机挡门，局部调整它们及储藏锚点，不修改房间／门／双梯蓝图。切片家具在导航烘焙之前加入。
- 修正动态门板不参加静态导航烘焙导致路径穿过全开叶片：增加 layer128、mask0 的不可见导航专用标准开门体，演员／弹道／视线不与其碰撞。只表达 portal.start 默认推开 100° 姿态，不代表全部动态门状态。8 个代理的尺寸／位置／旋转均与真实 Door 打开后的叶片对照通过。
- 固定种子 2026101601，酒窖／设备间／档案室各 1 名原生产 hold 敌人；真实 Player、Enemy、Door、Evidence 和 GameManager 计数／事件。无需搭档。
- 任务：制服三名持枪嫌犯（举手未上铐不算），取账本，再到任意楼梯上层入口撤离。B1 同 XZ 不算撤离。独立 SliceManager 结束，不发 run_finished，不进入正式评分／战绩存档；退出恢复 mission/op。
- 沙发仅临时采用现有 wood 穿透标记（木框），不是绝对硬掩体。未统一敌人弹道穿透、金属厚度或破坏系统。

### 当前源代码实测
- CQB 早期 run8/run9 各 **486/0**；追加 8 门 ×3 项导航代理契约检查后 run10 **510/0**，真实家具绕行 30 次（13 条 B1 路线 + 两个入口至账本，均双向）。静态测试冻结敌人，不将此称为交火中通行通过。
- 变更后整图影响回归 **748/0**：原 M1 33+B1 13 条双向，Player92、Buddy184。Buddy 仅目标驱动，不是完整 AI 行为或双人互让。
- 动态 Door API + Player 仍 **32 cases / 194/0**，不是手动 F 门验收。
- 独立结构夹具变更后初次 **175/9**：重烘焙产生导航点 Y 与物理地面差值，夹具沿用旧高度点卡住。随后复用生产测试已有“附近物理支撑、仅投影 Y”的规则，新增每路线支撑断言后 **201/0**（26 次真实胶囊移动）；不改 XZ、运动代码、原阈值或终点。保留失败日志。
- Python **8/0**。实际 dev 场景导入与 headless smoke 退出0。
- 三处站位闭门遮挡、开门可见、真实 Enemy 感知及固定站位射击伤害、真实 Player 取证、生产逮捕事件去重、上下层撤离及胜败无战役结果路径均有断言。不是实时自主交火、平衡性或敌人跨层战术验收。
- 新切片短测试仍有 **4 ObjectDB instances leaked at exit**，未修复；不能称为无警告。保留原日志，不屏蔽。

### 本轮失败如何修正
run1：物理服务器未同步后即测证物射线，夹具等待3物理帧；run3/run4：家具碰到两侧0–100°门扇（5°步进）；run5–run7 与整图家具首轮：路径穿全开外门。只局部移动家具并增加真实标准开门导航源；不跳过失败案例、不降低到达门槛。扫掠检查只针对家具，不是墙面全角度门扇防夹验收。

### 运行与下一步
在完整 Godot 4.7.2 项目打开 `scenes/dev/villa_basement_cqb_slice.tscn` 按 F6。1 内梯整局重开，2 外梯整局重开，R 当前入口重开，Esc 切光标；非中途传送。保留原主菜单和 F5 主入口。

下一步先做真实第一人称视检／活跃 AI 单人实战：两入口各完整完成任务，检查开门角度、家具贴近／蹲姿视线、敌人据守、证物提示与退出；再补灰盒细节和材质。尚未验收画面／声音、长时间实战、完整门状态动态重规划、人质／误伤、Windows4060 性能；不得直接替换正式任务。双人互穿记录继续挂起，不作为此阶段阻塞。

复现：
```bash
python3 -m unittest discover -s tests/villa_b1 -p 'test_*.py' -v
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_encounter.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_production.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_structure.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_doors.tscn
```

下方内容为历史阶段记录；与本节冲突的下一步优先级以本节为准。

# M1 B1 production integration — resume checkpoint

Updated 2026-10-16 12:17 Asia/Shanghai. Single developer, no parallel agents.

## Durable baseline
- Branch: `feat/villa-m1-full-structure-20261016`.
- B1 implementation commit: `e90229c8d201d64acb9ccb5485adc95d8805826d`.
- 175/0 independent structural checks twice; Python 8/0. These are NOT production integration results.
- Next gate: `tests/villa_b1/verify_basement_production.tscn` using real Player, MovingBuddy, Door and imported villa assets; 46 routes both ways.
- Production suite now passed twice: 748/0 each, 92 Player + 184 Buddy walks. Preview smoke 10/0, dynamic Door API + Player 32 cases / 194/0. See README and run5/run6 logs. Next: simultaneous actor/companion passage, dynamic AI doors, then combat slice.
- Notion: https://app.notion.com/p/f1babd9add504831a9d6a63239d4df61

## Current recovery procedure
Private repository files can be acquired through GitHub MCP `get_file_contents` directory listings with `fields=[path,type,download_url]`, pinned to a commit. Download exact returned URLs immediately; never log, commit or reuse expired authentication query strings. No need to clone with missing credentials.

Local disposable resource staging was `/data/cqb-runtime`; prior authored checkpoint `/data/cqb-b1`; independent fixture `/data/b1-fixture`. Do not push a partial resource tree over the repository. Fetch only missing dependencies, then use the actual project autoload configuration and Godot 4.7.2.

Already downloaded at checkpoint: scripts player/core/ai/world, living assets. Service/batch1 assets, weapons, props and root level definitions were being downloaded. Still inspect/fetch original tests/villa_m1, data/levels/villa_rooms/batch1.json and exact transitive dependencies. Rebuild import cache rather than saving .godot.

Official Linux engine used: Godot 4.7.2 stable `ed1daf0bf`. Run import before production scene. Record completion marker, checks/failures, script errors and exit status; preserve failed logs, fix root causes, do not weaken assertions to call a pass.

## Scope constraints
Keep base M1/main menu untouched. B1 overlay opens generated west study and west yard floors only, preserving imported living/service art. No fine art or combat completion claims. After a completed production gate, checkpoint code + logs + updated plan + Notion. User warns sandbox may reset at 80 minutes; checkpoint early and repeatedly. At this checkpoint sandbox uptime was about 41 minutes.

Latest dependency staging is ready for actual dev preview and production tests. Import using the explicit dev scene to avoid requiring the untouched main-menu scene in this partial checkout. Tests use actual map/actor files and autoloads, not structural mock doors. The waypoint Y projection fix is harness-only; map and motors unchanged. Sandbox uptime around 52 minutes at this checkpoint. Short fast audio tests have recorded shutdown warnings; do not call all logs warning-free.

## Latest unresolved gate
`verify_basement_shared_passage.tscn`: 26 cases / 94 checks / 26 failed, exit26. All endpoints and bounded motor/no-recovery assertions passed; every case violates capsule separation. Keep this red. Existing Player and Buddy layer2/mask1|4|8 do not collide with each other, and Player has no navigation obstacle/agent. Do not mistake endpoint success for reliable yielding. No global actor code or geometry changed. Next design/implement a real M1 passage policy, not test-only avoidance; global motor changes require broader game regression. Logs run1/run2 and exact capsule metric are in QA README.
