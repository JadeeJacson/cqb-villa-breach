# Character V2 × AK 动作/接触联调（Draft）

## 当前交付边界

2026-10-15 制作人指定 AK，人物与武器动作由本支线负责；别墅由另一 agent 并行制作。本支线不修改别墅、地图/任务、生产 Enemy/Buddy/Hitboxes、生产射击或弹药系统。

- 输入：main `8f70a38` 已合并 Character V2；AK 使用 PR #7 `4dca0e4` 的 `realism-ak-v1` 候选。
- 工作分支：`feat/character-v2-ak-action-integration`，从 PR #7 分出；Draft PR 的 base 是 `feat/weapon-model-realistic-ar-ak`。这是依赖 PR #7 的 stacked review，不可直接声称可独立合入 main。PR #7 合并后需重新对齐 base、复测。
- 原人物/枪械 glTF、接口、骨架 rest、骨长和基础 loader 均未修改。不复制另一套 AK 美术，不隐藏问题网格。仅在独立 adapter 中把旧训练枪/手铐切换为 AK 可见物。
- 这是**程序化动作/接触工程样板**，不是新 Blender 手工动画资产，也不是游戏内人物/枪械整合完成。

## 已实现

1. 164 骨基底姿态逐次恢复，固定处理顺序：基底动画 → 肩部旋转 → 解析两骨 IK → 挂点。AnimationPlayer 不与 IK 同帧争写。不改骨骼局部平移/缩放或骨长，超出可达范围明确拒绝。
2. 低准备/抬枪、右手持握、左手护木接触；换匣中右手维持武器，左手改变接触目标。
3. 左手抓旧匣 → 解锁/摇出 → 侧腰收纳 → 取新匣 → 前端挂入/摇锁 → 回护木。弹匣由真实 wrist socket 驱动并保持世界变换切换父节点；前端支点是 adapter 的虚拟动画枢轴，不是已建模卡榫或真实制造尺寸。
4. 时间轴 `5.1` clip 秒、播放率 `0.85`（实际约 `6.0` 秒）。事件游标和 action token 拒绝重复/乱序结算，跨大 dt 不漏事件。拆匣前可取消，0.35 秒平滑回位；拆匣后拒绝取消，不伪装已完成任意中断恢复。
5. 单次战术换匣库存 demo：枪内17＋备用30，锁定后枪内30＋收纳17，总量47；锁定前不结算。每次试验一只备用匣，需 Backspace 重置，不接生产弹药。

## 运行与复现

使用仓库完整 checkout（含 PR #7 资源），官方 Godot `4.7.2.stable.official.ed1daf0bf`：

```sh
godot --path . res://scenes/labs/character_ak_integration_lab.tscn
```

Windows 可用 `start-character-ak-integration-lab.bat`，先设置 `GODOT` 为 exe 完整路径或把 `godot.exe` 放 PATH。**该批处理仅提供入口，未在 Windows 执行验收。**

- A：低准备/抬枪；R：换匣；C：拆匣前取消；Space：暂停；Backspace：重置试验。
- 拖动环视、滚轮缩放；1全身、2手部、3侧面、4后面。
- 人物是原 V2，未接移动/站蹲叠加、开火后坐力、受击/死亡、门交互或 Enemy/Buddy。

冷启动隔离验收（不加载生产 autoload；输出必须位于源码目录外且为新目录）：

```sh
python -m pip install numpy trimesh rtree
python tools/characters/accept_ak_character.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --project . --output /tmp/cqb-ak-new-check --geometry
```

环境版本、全部源输入指纹与日志见 [QA README](qa/character-ak-integration/README.md)。检查脚本不会把此结果当成整款游戏验收。

## 实测与保留问题

- 冷导入、行为、运行时动作矩阵导出、实际导入网格候选穿透检查通过；行为 **4521 checks / 0 failed**。
- 60Hz 左手最大单步31.783mm（门槛35mm），挂点接触误差约0.000281mm，骨链漂移约0.000179mm。这是数学挂点/骨链结果，**不代表皮肤与手指表面接触精度**。
- 实际旧/新匣722个姿态、32,388个 broadphase 候选顶点；闭合枪体子网格中深于1mm的顶点候选0。故意穿透的负例返回非零并检出15条记录。不是完整三角形边交叉碰撞证明，也没覆盖人体/手套表面。
- Godot Linux llvmpipe 实际渲染13帧，人工逐张看6帧并原样归档；不是实时视频/目标硬件帧率验收，VSync warning保留。
- **仍需制作**：手指/拇指完整包握、肩颈/衣领蒙皮变形、真实弹袋收纳位、枪托与肩部表面贴合、眼—准星 ADS、连续动作观感和站蹲/移动混合。当前截图仍能看到这些缺陷，故保持 Draft。
- 空仓拉机柄/机件动画、开火与真实弹药、任意时刻中断恢复、目标硬件/Windows/全游戏回归未验收。

## 下一个 checkpoint

先修手部与肩颈/弹袋接触并做连续视频评审，再加站蹲/移动混合与生产适配层。生产状态切换、弹药权威和 AI 射击接口须另立门槛后接入，不能直接把本 demo 当正式战斗逻辑。
