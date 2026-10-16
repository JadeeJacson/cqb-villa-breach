# 第一人称 AK：手部精修与战术换弹 — 阶段三

## 实现前冻结的范围与门槛

基线：阶段二 Draft PR #14 / `274b0156df2e8d4db84df01407873fe2b3968ce6`（base `feat/square-reflex-library-20261015` @ `617d0a7f`）。新分支 `feat/fps-hands-reload-20261015` 从该 head 分出，独立 Draft PR 指向 PR #14 分支；不合并 main，不强推。别墅地图／任务／分支由另一 agent 负责，本阶段不读写。不修改生产 Player／弹药／Enemy／Buddy／Hitboxes，不修改阶段二 `fps_ak_view.gd`、`square_ads` 资源、原人物／AK 网格、骨架 rest／骨长／缩放、武器 `interface.json` 与挂点。所有新增均在独立 lab：`scenes/labs/fps_ak_reload_lab.tscn`。

### 1. 手部精修（先做）

基线实测（PR #14 head，CPU 线性蒙皮手套顶点对武器闭合网格逐三角面奇偶判定；工具 `tools/fps/dump_hand_surface.gd` + `audit_hand_surface.py`）：右手最大穿模 16.6mm／229 顶点>1mm；左手 21.7mm／383 顶点>1mm，掌心 19.5mm；袖口半径 p10 比值 ADS 右0.55／左0.24（hip 左0.25）；左腕相对前臂扭转约 ±157–163°（lowerarm02 几乎不分担），即"糖纸"拧缩根因。**骨骼挂点误差不等于皮肤贴合**，以下皮肤门槛与挂点门槛分开报告。

- H1 皮肤穿模：hip／mid／ads 三个样本，每侧手套顶点穿入武器闭合网格最大值 ≤3.0mm，>1mm 顶点数 ≤40。
- H2 接触：ADS 左手掌心最小间隙 ≤3mm；左手食／中／无名／小指中至少3指远端段间隙 ≤3mm。右手中／无名／小指至少2指 ≤3mm；右食指保持扳机纪律（不收入扳机护圈，只防穿模）。
- H3 袖口／腕部：袖口截面半径 p10 比值 hip 与 ads 每侧 ≥0.70。
- H4 扭转：前臂扭转分担后，腕部剩余扭转 |θ| ≤60°（ADS 与全部换弹帧）。
- H5 扭转分担只绕共线前臂轴旋转，腕位置变化 ≤0.01mm；仅旋转，不改骨原点／长度／缩放。
- 沿用阶段二门槛不放宽：右手挂点误差 ≤1mm（全帧），求解失败 0；阶段二冷验收（81127 / 1915 检查，150mm 负例必须失败）必须原样通过。

### 2. 战术换弹（在精修手部之上）

- 弹药与归属**唯一规则层** `scripts/fps/ak/fps_reload_rules.gd`；隔离 demo 库存：膛内1、A=12 在枪、B=30 袋位1、C=30 袋位2、袋位0空，总 73 发。动画只能用本次 token 请求"下一个预期"一次性语义事件：`mag_release → mag_stow → mag_draw → mag_seat → reload_end`；取消时为已发生事件的逆序 `mag_undraw / mag_unstow / mag_return` + `reload_abort`。
- R1 低帧率：60／30／20／10／4／1Hz 单步推进，事件严格按序各一次；大步长跨多个事件时逐事件在其标定时刻姿态下执行归属转移。
- R2 重复／乱序／过期 token 请求全部拒绝，且不改变库存快照。
- R3 守恒：任意帧总弹量=73；每个弹匣恰有一个归属；袋位表与归属一致。
- R4 换父节点：保持世界姿态，转移瞬间世界位移 ≤0.1mm、旋转 ≤0.1°；与目标局部姿态残差 ≤1mm／0.5°（0.1s 内收敛）。
- R5 AK 前挂钩摇出／摇入：摇出与摇入窗口内弹匣前挂钩点相对机匣挂钩枢轴偏差 ≤0.5mm，摇角单调、峰值 ≥15°；非直线拔插。
- R6 IK：左手换弹目标误差 ≤1mm、右手握把挂点误差 ≤1mm（全帧），求解失败 0。
- R7 连续性：60Hz 下弹匣世界位置单步 ≤30mm（重置除外）；腕部单步 ≤35mm（沿用阶段二）。
- R8 取消／恢复／重置：挂钩前任一阶段取消→倒放回到起点，库存与换弹前快照完全一致；挂钩后（提交点）取消被拒并完成换弹；暂停／恢复不重复事件；任一阶段重置→初始库存，旧 token 失效。
- R9 换弹期间禁止 ADS：开镜中请求换弹先放下再开始；换弹全程 ADS 量=0。
- R10 时长：由新时间轴实测，报告标定时长与实际帧数。
- 真实 Godot 连续渲染：GIF/MP4 来自实际帧，不补画准星、不插帧；记录软件渲染（llvmpipe）warning 与硬件限制。弹匣与机匣摇入时的几何干涉仅记录、不在本阶段宣称通过。

## 不在本 checkpoint 完成范围

空仓换弹（规则层支持计划，lab 不演示动作）、拉机柄上膛、射击后坐、空仓机件、生产玩家／弹药接入、走跑蹲／侧倾、Windows／RTX 4060 目标硬件、全量回归、Blender 关键帧烘焙版换弹 clip（本阶段换弹为 GDScript 标定时间轴 + IK 驱动）。旧第三人称换匣不计入。


## 本轮实现、实测与保存（2026-10-16，Draft checkpoint，独立实验室）

> 结论：**独立实验室 checkpoint（Draft PR #15）**，不是正式游戏整合。生产 Player／弹药／Enemy／Buddy／Hitboxes 未改；骨架、rest、骨长、缩放与武器接口未改。H3（ADS 袖口）**未达标**，如实保留。

### 事故与重建

- 实现中途沙箱被重置，未提交的实现／QA／媒体全部丢失。之后改为**每写完一个文件或一小组就立即推送**：`7144c82` 规则+时间轴 → `93db5fe` 换弹视图+手形层 → `8a31402` lab+场景 → `20aeaf6` verify → `c26593f` 离线手部工具 → `740d956` 导出／近景／评估／录制审计／编码／冷验收 → `9edf601` 握持手形数据 → `9a8986e` QA。
- 复现性：`grip_shapes.json` 用重建后的工具链重新求解，sha256 `a9401d8e…`（8765 B）与重置前**逐字节一致**；基线表面审计（右16.6mm/229，左21.7mm/383，掌心19.5mm，袖口0.55/0.24）同样复现。以下数字全部来自重置后的新运行。

### 实现

- 手部：`assets/fps/ak/hands_v2/grip_shapes.json`（grip_R 7 骨、grip_L 7 骨、mag_L 10 骨，均为既有骨架上的局部旋转 delta）由 `tools/fps/solve_hand_grip.py` 按 CPU 蒙皮手套顶点到武器三角面的距离求解（只保留真正缩小间隙的弯曲；伸展限位 -45/-30/-30°，拇指 -60/-30/-30°），`build_grip_shapes.py` 生成；`scripts/fps/ak/fps_hand_pose.gd` 运行时施加，并把前臂扭转分配到 lowerarm 链（`TWIST_SHARE=[0.35,0.45]`），只绕共线前臂轴旋转。
- 换弹：唯一规则层 `fps_reload_rules.gd`（token + 下一预期事件、逆事件取消、提交点后取消拒绝）；`fps_reload_timeline.gd` 为 **GDScript 标定时间轴 + IK 驱动**（不是 Blender 烘焙 clip），时长 2.80s，`mag_seat` 在 2.42s；`fps_ak_reload_view.gd` 负责换父节点保持世界姿态、AK 前挂钩摇出／摇入、左手 IK；`fps_ak_reload_lab.gd` + `scenes/labs/fps_ak_reload_lab.tscn` 为演示 lab。

### 实测（重置后新跑）

| 检查 | 结果 |
|---|---|
| `tests/verify_fps_reload.gd`（隔离工程） | 4172 检查，0 失败，求解失败 0，请求失败 0 |
| `tools/fps/accept_fps_reload.py` 冷隔离 | import／reload 均 0 error 0 warning，4172 检查通过；**早 seat 变异体**（mag_seat 2.42→1.80）按预期失败（5 项，exit 1） |
| 阶段二回归 `accept_fps_ak.py`（原样） | 81127 + 1915 检查通过；150mm 负例按预期失败 |
| H1 皮肤穿模 | 通过：右 1.0mm／0 顶点>1mm，左 1.85mm／5 顶点（hip/mid/ads） |
| H2 接触 | 通过：左掌心 0mm，左远端接触 2/3/4 指；右 3/4/5 指 |
| H3 袖口 p10 比值 ≥0.70 | hip 右0.785 左0.736 通过；**ADS 右0.568 左0.679 未通过** |
| H4 腕剩余扭转 ≤60° | ADS 右2.3° 左33.5°；换弹全程 右2.4° 左35.4° |
| H5 扭转分担腕位移 | 0.0022mm（≤0.01） |
| R4 换父节点 | 世界跳变 0.00024mm／0.040°，残差 0.0019mm／0.040° |
| R5 挂钩点 | 0.00048mm，摇角峰值 18.0° |
| R6 IK | 左手目标 0.0022mm，右手挂点 0.00054mm |
| R7 60Hz | 弹匣单步 23.5mm，腕单步 18.6mm |
| 真实连续录制审计 | 330 帧（11s@30fps）全部保存；事件序列、满匣拒绝、守恒、取消／重置、换弹中 ADS=0、IK≤1mm 全部通过；30fps 弹匣单步最大 46.6mm（≤60mm，对应 R7 按帧距换算） |

- 表面审计口径：CPU 线性蒙皮手套顶点 vs 实际武器／弹匣闭合网格三角面的逐网格奇偶判定，是工程筛查，不是碰撞证明；**骨骼挂点误差不等于皮肤贴合**，两者分开报告。
- 渲染：Xvfb + Godot 4.7.2 `gl_compatibility`，Mesa **llvmpipe** 软件渲染（无 GPU）；日志唯一 warning 为 `Could not set V-Sync mode`（驱动不支持，非项目问题）。首次录制因重建环境缺 X11 库在出帧前失败（`capture-attempt-1-failed.json`），装库后未改代码／门槛重录通过。
- 已知渲染特性：蒙皮比骨骼晚 1 帧，录制在姿态切换处留了 settle 帧。
- 媒体：MP4 1280×720 30fps 330 帧（sha256 `d518169d…`）、GIF 960×540 15fps 165 帧（每 2 帧取 1，只丢帧不合成，sha256 `af6ecc45…`）；均为实际帧，不补画准星、不插帧。二进制媒体不入库（已发到 Notion 进度页），指纹见 `docs/qa/fps-hands-reload/media.json`。

### QA 文件（`docs/qa/fps-hands-reload/`）

`gates.json`（实现前冻结）、`hands-gates.json`／`hands-gates-baseline.json`、`surface-audit-ads.json`／`surface-audit-baseline.json`、`verify-fps-reload.log/.json`、`accept-reload-summary.json`、`accept-reload-negative-seat-early.log`、`accept-stage2-summary.json`、`capture.json`、`capture-audit.json`、`capture.log`、`capture-attempt-1-failed.json`、`media.json`。

### 未做／未达标

H3 ADS 袖口；空仓换弹与拉机柄上膛；射击后坐；空仓机件；生产接入；走跑蹲／侧倾；Windows／RTX 4060；全量回归；Blender 烘焙换弹 clip；袋中弹匣表面审计；弹匣—机匣摇入几何干涉（仅记录，未验证）；弹匣袋为占位几何。

### 观感反馈（2026-10-16 追加，制作人目视）

- 四指在握把、护木和弹匣上已大致包握；**大拇指始终呈张开姿态**，没有绕过握把／护木／弹匣闭合，所有姿态（hip、ADS、换弹各段）均可见。
- 现有 H1–H5 门槛只检查四指远节、掌心、指缝、腕部和袖口，**没有任何拇指包握或拇指—武器距离项**，所以数值“通过”不代表拇指正确；此前的 H2 通过不应被理解为整手包握完成。
- 下一小片：在不改骨架／rest／骨长的前提下，给求解器补拇指链（CMC/MCP/IP）的屈曲与对掌目标，并在实现前冻结新的拇指门槛（拇指远节到握把／护木／弹匣表面距离、拇指—食指虎口闭合），附近景截图对比。本条仅记录问题，尚未修复。
