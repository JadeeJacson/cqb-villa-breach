# 人物动作与布娃娃完整收尾

## 当前交付口径

用户最新确认布娃娃效果不用过度严格：以实际游玩可见问题、角色权威状态、单次死亡交接/掉枪、清理与动作中断为本次退出条件。严格实验指标保留失败原始记录，不改门槛、不伪造全绿，但不再阻塞功能收尾。极端批量性能与目标设备实听实测列入交付边界，不因环境无法验证无限延长本任务。

## 主线与并行成果保护

最初固定 main `462d4e5488a995d282ea1ec634d1a2e3ffa170d9`，包含 #81 楼梯自救、#77 Depot、#76 M870。最终又通过普通 PR #84 将最新 main `543d890e98d05d990b89b7c9043fae7a64b7630f`（#67 商场及退出修复）合入本分支，合并 SHA `64d3970db96678395b37c69fe9aac960e3877c30`。不强推、不覆盖并行地图/武器/UI。当前 Godot4.7.2 ed1daf0bf、GodotPhysics、默认 main/forward_plus 不改。

本地是默认入口与人物影响面闭包，不是全仓美术归档；最新主线共享 main/menu/effects/casing/project 与商场脚本按 Git blob SHA 精确恢复。商场整图资产/完整商场专项不在本轮人物验收范围，其代码由普通合并保留。恢复的主线已有文件不作为本次人物差异重新推送。

## 收尾表

| 包 | 本次结果 | 保留边界 |
|---|---|---|
| R0 输入/依赖 | 已核对依赖闭包与关键源码资产指纹，保留两轮INPUT-INVALID记录 | 不是整仓/所有地图资产认证 |
| R1 物理诊断 | 保留严格389/10与新单体接触诊断；失败实验全部撤回，生产物理参数未改 | 实验室2cm/4秒自然sleep仍未达标；按用户确认转后续优化 |
| R2 运行资源 | 原缓存/清理合同保留；死亡时间与权威规则未延迟 | 极端24人同帧约151ms历史CPU尖峰未消除，不承诺60FPS |
| R3 动作 | 八向/脚接触/转身/握持/约束回归，真实楼梯自救跳跃takeoff→flight→landing及死亡/倒地中断；33帧跳跃预览已目检 | Linux llvmpipe实画不是目标GPU/人工手感认证，也不是所有地图每个角落逐帧覆盖 |
| R4 生产死亡 | 48组矩阵624/0、音效事件57/0；新增真实Enemy/Buddy/Hostage十场景完整868帧、80/0并目检正侧后/墙/楼梯过程 | 受控输入生产角色，不冒称十次正常关卡通关；Dummy音频不能代替耳机实听；视觉冻结不叫自然sleep |
| R5 综合合同 | 修复旧综合对刀槽、托管FOV/光学/渲染层和枪模空值的测试错配；816/0，6项负例拒绝错误FOV/缺枪模/漏层 | 原红日志保留，未放宽原runner最低802项或原回退枪模像素门槛 |
| R6 目标设备 | 已交付可选真实入口记录器与操作表 | Windows4060/真实键鼠耳机尚未认证；不属于本次可代验条件 |
| F 最终回归/提交 | 本轮受控死亡23套7985/0；整合最新main后31套2128/0，综合1285/0，正式三轮27/0；最终交付见FINAL-DELIVERY-20261024.md | 结果逐套、失败与重跑分开，不以某套通过冒称全工程所有实验都通过 |

## 可复现入口

- 现有综合：`python3 tests/run_regression.py --godot <Godot4.7.2> --suites compile verify ops ui buddy blood --output <工程外目录>`。
- 受控死亡：`python3 tools/qa/run_death_systems.py --godot <Godot4.7.2> --out <工程外目录>`。
- 新跳跃：`tests/character_gameplay/jump_motion_contract.tscn`、`stair_hop_visual.tscn`；观察用 `stair_hop_visual_preview.tscn`。
- 新生产死亡视觉：`tests/character_gameplay/production_death_visual_preview.tscn`；完整序列使用取帧脚本显式 `CHARACTER_CAPTURE_MAX_FRAMES=7200`（默认仍2400）。
- 综合负例：`tests/character_gameplay/fps_contract_negative.tscn`；接触诊断：`tests/ragdoll/diagnose_floor_contact.tscn`（13项只验证装配/有限性，不是严格物理绿）。
- 目标机入口：`DEVICE-ACCEPTANCE.md`。

最终提交仅包含本分支动作增量、测试、工具与证据文档；未采用任何失败物理候选，不把主线恢复内容或带临时凭据的MCP原始返回提交。
