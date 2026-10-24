# CS-01 第一人称动作候选

状态：Draft，叠加在 CS01 模型 PR #66 上；不合并 main、不修改默认装备或解锁存档。
基线：main e482cf62a4b650019571d5e2a146c75b42ee831c；模型 c898021539df0bb79a57627b30faaa68683d1bf6。
已核对本次修改的 5 个现有文件：模型分支 Git blob 与所测主线源文件一致，没有把其它并行任务的版本覆盖回去。

## 本次接入

- 第一人称使用真实 CS01 glTF 模块 + 原项目 V4 双手；V3 作为兼容回归。
- 腰射持枪、ADS、扳机手指、成功开火后的枪机往复、既有导演枪口效果/后坐。
- 战术换弹：直拔、收旧匣、取新匣、直插到位；在 `mag_seat` 提交，非 AK 前钩挂接。
- 空仓换弹：插匣后继续拉机柄、回握；开火时拉机柄不随枪机往复。
- 沿用 PosePipeline 的拔/收枪和冲刺低持姿态，不另设最终视图 Transform 写入者。
- 中断恢复：插匣前取消不提交；插匣后取消保留弹药，但 chamber latch 未释放时只能补拉机柄，不会重复提交弹匣；切枪、死亡/复活后保持这个状态。
- 手臂仅整体标定与旋转 IK；不改骨骼位置、比例、长度。Revision 3 已恢复第一人称完整枪托、尾垫和相关五金；不再隐藏枪托。源资产与世界模型未修改。

## 所有权

StateMachine 是动作时间源；视图只消费快照。Weapon 仍是实际弹药/弹道/命中/枪声权威，`reload_commit` 才调用原 `_finish_reload()`。CS01 profile 独立，VK9 与旧 AK 默认路径不变。

无手感倍速、无抑制器时：战术 1.72s（seat 1.38s）；空仓 2.08s（seat 1.36s、charge 1.82s）；补拉机柄 0.72s（charge 0.46s）。既有手感层启用时按 1.10 倍速等比例缩放；抑制器沿用真实 WeaponData 的 +0.25s 惩罚再同比缩放。

CS01 当前复用原 SMG 游戏平衡基线，800RPM / 30 发 / 90 备弹；不是新一轮伤害平衡验收。

## 在完整仓库试用

```bash
CQB_CS01_FPS=1 godot --path .
```

仅本进程主武器替换为 CS01，不写存档。删除该环境变量即恢复原选枪。默认 SQ01 1x；无瞄具、仅前准星模式可用（后照门已在 Revision 2 移除）：

```bash
CQB_CS01_FPS=1 CQB_CS01_OPTIC=none godot --path .
```

本候选只支持 `none` / `sq01_frameless`，不冒充三倍镜；候选主武器固定按 1x 配件参数处理，未改存档里的瞄具选择。

交互动作验收场景（使用真实导演与双手，但弹药、玩家是 fixture，不是关卡）：

```bash
godot --path . scenes/labs/cs01_fps_actions_lab.tscn
```

左键开火、右键 ADS、R 换弹、E 模拟空仓并补测试备匣、Shift 冲刺、2 收枪、1 切回、F9 手感层对比。

## 已执行检查

Godot 4.7.2；实际 Compatibility/X11 渲染器、Mesa llvmpipe。GPU 性能不能由这个软件渲染环境验收。

| 检查 | 结果 |
| --- | --- |
| CS01 真实视图/导演/状态机，V3/V4 × 无瞄具/SQ01 | 97 检查，0 失败 |
| Revision 3 枪托存在/可见/近裁面/ADS 中心/肩部复位 | 72 检查，0 失败 |
| 原 FPS State | 218，0 失败 |
| 原 FPS Director | 104，0 失败 |
| 原 FPS Pose | 62，0 失败 |
| 原 FPS FX | 76，0 失败 |
| 原 FPS HandAction（补齐原 AK 资源后） | 849，0 失败 |
| 原 FPS Hurt | 54，0 失败 |
| 真实 WeaponData 构造/默认装备不变/抑制器参数 | 6，0 失败 |
| 交互验收场景启动 | 无 SCRIPT ERROR / ERROR |
| 实际渲染连续动作 | 11s / 1280×800 / 30fps；录像过程 0 IK 失败 |

97 是专项测试断言计数，不把每个骨骼/采样帧包装成独立功能。包含 30/60/144/240fps 提交事件 tick 一致性、seat 前后取消、无备弹的补拉机柄、切枪/复活恢复及骨骼位置/缩放不变。

原导演测试补了 FakeData.id，以及一个 `authored_port: Node` 显式类型，解决 Godot 4.7.2 对动态视图的类型推断错误；未改测试预期。

## 明确尚未验收

- 本轮没有启动完整游戏关卡：玩家/弹药/管理器在动作验收中仍是测试替身。未声称真实 Weapon 的射线、命中、物理与整关生命周期已联合通过。
- 未做真实 GPU 帧率验收、全分辨率/超宽屏矩阵、最终手指表面穿插测量、第三人称持枪/掉落模型替换或正式装备面板发布。
- 手部沿用现有 rig 握形并做 CS01 手腕/掌部适配，是动作候选，不是最终解剖/写实手套美术验收。

下一道门：在完整工程开启候选开关，完成真实玩家射击、整匣打空、两种换弹与中断、切副武器、死亡重开、关卡重置和配件组合实机回归，再讨论合并。


## Revision 2 — 后照门移除 / CS01 专属构图收小

- 从生成源和 core.gltf 真实删除 RearSightBase、RearSightDrum 和两枚 RearSightPivot；保留前准星。不是遮挡或截图隐藏。
- WPN_SightRear 仅保留为无瞄具模式的虚拟对齐基准，不代表仍有后孔；none 模式现在是仅前准星的开放视野，不再是完整机械照门。
- CS01 hip 镜头空间 Z 从 -0.16 改为 -0.24 m（枪前移 8 cm）；ADS eye relief 从 0.25 改为 0.32 m（前移 7 cm）。整副手臂 Z 偏移从 +0.10 改为 +0.02 m，随枪前移。
- 不缩放枪的米制网格，不缩放/平移骨骼，不改 75° FOV。换弹动作仍由原状态机快照驱动。
- 已核对并行 PR #58：AK 专属视图也在前移。这次增量不写 scripts/fps/ak、共享双手资源、fps_director、fps_pose_pipeline、状态机、WeaponManager 或 WeaponData；不覆盖另一 AI 的调整。此前 Draft #70 的共享接入差异仍需日后与 #58 人工整合。
- 重建其他模块只出现 Blender 内部 mesh datablock 名字变化；比较 primitives/accessors/buffers/materials/images 全部相等后保留其原文件，只提交真实变化的 core 与 interface。
- 更新专项：97 checks / 0 failed（V3/V4 × none/SQ01，瞄准、弹药边界、动作可达、骨骼姿态约束及后孔真实移除）。既有 State 218/0、Director 104/0、Pose 62/0、FX 76/0、HandAction 849/0、Hurt 54/0。
- 实际 Godot 4.7.2 / Compatibility / llvmpipe，1280×800；hip、ADS、reach、mag_out、draw、seat、charge 逐帧渲染无 IK 求解失败。人工检查 hip/ADS/charge：枪画面占比收小，后照门无残留，红点中心通畅，拉机柄阶段仍可达。
- 仍是专项动作与弹药 fixture 验证，不是完整任务/真弹道/目标 GPU 验收。


## Revision 3 — 恢复完整枪托并优化换弹呈现

- 删除第一人称 `_hide_stock` 逻辑。完整 FixedSolidStock、StockButtpad、ButtpadTread、Sling 与销钉始终保留可见，随原模型刚性运动；没有动态开关、缩放、剪短或换假枪托。
- 保留 Revision 2 已认可的 hip/ADS 距离、75° FOV 与真实网格尺度；后照门依然不存在。
- CS01 专属换弹位置峰值由 (-.06,+.11,-.10) m 改为 (-.20,+.06,-.24) m；yaw .40→.65 rad，roll .65→.55 rad。换弹离眼更远、稍向左展示，避免完整枪托占满画面。
- 肩部整体节点跟随 (-.03,0,-.07) m × 同一换弹包络，不改骨骼局部位置/缩放；中断、动作结束、reset 回到保存的 arms_rest。
- 时间源/弹药提交时刻不变，不新增动作时钟。全程仅修改 CS01 视图、CS01 测试/证据/文档。AK、共享资源和公共参数不变。
- 新增 `godot --headless --path . --script tests/cs01/verify_cs01_stock.gd`：72/0，V3/V4 × none/SQ01；检查完整枪托组件始终可见；每个动作 61 个采样；真实 PosePipeline 覆盖腰射/半 ADS/ADS/战术与空仓换弹/补拉/拔收枪/检视/近战/投掷/互动/冲刺。
- 枪托专项用实际三角形检测画面内近裁面的切割，以及 ADS 中心射线遮挡。仅针对 1280×800 / 75° / near=.01 的所测参数；不冒充全宽高比/全关卡/最终手套表面穿插验收。肩部复位与所有采样 IK 亦检查。
- 原 CS01 97/0（含骨骼位置/比例不变、提交/中断/跨帧率）、原共享回归另附日志。
- 实际 Godot/llvmpipe 图形复核；枪托在腰射/ADS 自然延伸到画面外，在换弹侧转能看到托身和尾垫，无原来机匣后盖裸露的无托外观。完整关卡、真实弹道与 GPU 性能仍待验收。
