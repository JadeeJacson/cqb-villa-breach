# 人物 × AK 动作联调：实现前冻结

用户指定 AK；别墅由另一 agent 制作，本片不得改地图/任务、生产 Enemy/Buddy/Hitboxes、既有角色或枪械资源。人物输入 main 8f70a38 的原 V2，AK 输入 PR #7 / 4dca0e4 的 realism-ak-v1，模型、锚点、单位均不修改。本片为独立联调，不代表生产替换。

本片目标：可见 AK 替代旧训练枪；双手接触与两骨 IK；低准备到抵肩抬枪；左手抓旧匣、绕前端摇出、收纳、取新匣、挂入、摇锁、回护木。不是旧独立枪械 lab 的直线分离。AK 前端摇入的动画支点属于联调 adapter，不伪称枪模型保存的真实卡榫或制造数据；实际网格干涉必须单独验证。

动画由基底 clip → 接触目标 → 解析 IK 唯一有序写入；不靠骨骼位移/改骨长/移地面达到接触。动作事件有固定时间轴和唯一动作 token；跨大 dt 不漏事件，重采样不重复结算。库存 demo 显式记录枪内/备用/收纳弹匣，插入锁定才交换，不写生产弹药。

门槛（实现前）：持握接触误差≤2mm、骨链长度漂移≤0.1mm；换匣父子转换世界位置/角差≤0.1mm/0.1度；右手持续接枪；固定枪口方向与实际锚点一致；缺资源/错接口/缺锚点明确拒绝；重复换弹/错误事件不能发弹；取消在拆匣前允许且不改库存、拆匣后明确拒绝至本片动作完成（不伪装任意打断恢复已制作）；本片不声称正式 ADS/手指全表面接触/任意地形/空仓拉机柄/生产射击。

需真实 Godot 图形逐张查看：正/侧/手部近景与拔匣、取匣、摇入、锁定序列。软件渲染不是目标硬件帧率。若干涉/动作观感不达标，保留 Draft 和失败，不以数值通过冒称完成。


## 实测 checkpoint：2026-10-15（保留 Draft）

上面的实现前门槛保留原样。当前是独立动作/接触样板通过，不是美术最终接受或生产完成。完整说明与运行入口见 [CHARACTER-AK-INTEGRATION](../../CHARACTER-AK-INTEGRATION.md)。

### 冷启动结果

- `summary.json`：官方4.7.2、输入SHA256、各步骤返回码/日志SHA256；所有步骤passed。正向命令返回0，故意穿透负例应返回1。
- `behavior.json` / `behavior.log`：4521 checks / 0 failed，最大挂点误差2.8115e-7m、骨链漂移1.7881e-7m；60Hz左手单步最大0.031783m≤0.035m。
- 单步门槛是路径诊断后新增，**不是实现前冻结项**。先测得37.3mm失败（`path-speed-failed.log`），将播放率降为0.85后复测，不是放宽门槛。
- `motion.json`：Godot实际父子变换722姿态；`geometry.json`：闭合子网格内大于1mm穿透候选0，候选顶点测试32388；不覆盖完整三角边交叉、人体/手指表面。
- `negative-poses.json` / `geometry-negative.json`：故意把弹匣放进枪体的3个姿态，检出15条穿透记录、预期exit1。曾因缺SciPy崩溃的尝试不计作负例通过；已改用naive最近表面距离并完整重跑。
- `python-environment.json`记录依赖版本；几何脚本需要numpy/trimesh/rtree，不需要SciPy。

### 失败记录与修复

- `first-failed.log`：与Godot内置ease同名造成首轮解析/执行错误，重命名后重跑。
- `third-failed.log` / `third-failed-probe.json`：动画剪枝未覆盖的锁骨姿态逐帧累加，修复为每次恢复164骨完整位置/旋转/缩放快照。
- `acceptance-first-failed.log`：首轮断言假设了错误的导入父节点，另有fixture owner warning；检查实际结构后改验WPN_Body/WPN_Magazine同级父节点、清理fixture owner，并重跑。
- `path-speed-failed.log`：新增路径连续性门槛的真实失败，减速后通过。早先3521项结果不代替当前4521项结果。

### 真实图形检查

`graphical-render.log`为实际Godot Compatibility渲染，保留不支持VSync的warning。`visual-review.json`列出13个原始PNG SHA256、其中6个已人工逐张查看且在此归档。SVG只无损嵌入原PNG，不是手绘或重建画面。

| 已查看原帧 | 归档 | 结论 |
|---|---|---|
| 00-low-ready.png | [原帧](00-low-ready.svg) | 低准备；非ADS |
| 02-shouldered-side.png | [原帧](02-shouldered-side.svg) | 眼/准星未对齐，肩颈蒙皮待修 |
| reload-1.20.png | [原帧](reload-1.20.svg) | 旧匣脱离，指/拇指握持粗糙 |
| reload-2.10.png | [原帧](reload-2.10.svg) | 侧腰通用收纳点，未贴合真实弹袋 |
| reload-3.55.png | [原帧](reload-3.55.svg) | 挂入阶段 |
| reload-4.15.png | [原帧](reload-4.15.svg) | 锁定阶段库存30/0/17 |

未做连续视频评审、目标硬件帧率、Windows、全游戏回归；完整手指/蒙皮接触、站蹲/移动混合、正式ADS、空仓机件、生产弹药/射击未完成。数值通过不能覆盖这些视觉和集成缺口。
