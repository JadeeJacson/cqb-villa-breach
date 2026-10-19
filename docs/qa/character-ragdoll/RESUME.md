# 恢复检查点02 · WIP

分支feat/character-ragdoll-lab-20261019，Draft PR26，禁止自动合并。基线main567601593a3ae71ac0252fd156a3a78a17e4b32c，第一门槛检查点1d45c795d73c9431c0ac4ae442b0014934cba9ba。

已新增16身体段/80kg独立适配器、场景、预算控制、姿态快照和测试；仅V2实验室，不改生产代码/人物资产/别墅/project.godot。当前未验收，不能称效果完成。

## 已执行和失败

- 官方Godot4.7.2实际运行，11份原始V2 glTF已逐Git blob验证；manifest及definition经MCP补回原blob。仅恢复人物依赖，不是完整git clone。
- 原版缺模块能力红：1检查1失败；不是既有游戏缺陷。
- 首版ConeTwist+Hinge原型：268检查14失败；约束分离、穿地与自然静止门槛失败，不能交付。
- 修正关节轴先写后创建类型（源码确认joint_rotation不会重建joint）。该修改并未消除组合约束不稳定。
- 降低求解偏置响应仍失败：348检查15失败（新增80条初始速度断言），日志保留。未放宽验收阈值。
- 控制实验：只用Pin、用Pin替换Cone或Hinge之一不再出现同样爆炸；无角度限制的Pin不作交付。不能据此宣布引擎bug根因已证实。
- 当前尝试受限6DOF：所有平移锁0，肘膝z轴-5°..140°，其他关节扭转沿段长Y、两摆动轴取原锥角/sqrt(2)的内接矩形。不是扩大角度限位，不切换物理后端；尚待完整结果。规划的ConeTwist是初值方案，实际类型变化明确记录。
- 已安装Xvfb/Mesa离线软件图形依赖，图形首次能启动并产图；尚未逐图验收/归档，不借此宣称效果通过。Compatibility/llvmpipe、Dummy音频，V-Sync警告保留。

## 恢复后第一步

核对最新远端HEAD与后续RESULTS，不能以本历史WIP节覆盖新修复。恢复V2原始11模块、manifest、character_v2.gd，以及本分支新增源码/场景/配置/门槛。按实际运行的Godot4.7.2导入，先跑tests/ragdoll/verify_ragdoll.tscn，检查RAGDOLL_DONE、失败数、ERROR和退出码。

独立验证project.godot位于本地/data/cqb-ragdoll，不上传覆盖生产配置。独立验证不加载生产autoload；后续需要再以仓库实际配置进行接线smoke，不能宣称已验生产。

本地工具/data/tools/godot-4.7.2；原始日志/图/data/cqb-qa/ragdoll。软件包/缓存/临时下载URL/凭据不入仓。关键日志会同步本目录logs，重要图像必须持久化后再声明远端可恢复。

下一步：定位并收敛约束候选、实际图像检查蒙皮/接触/倒地姿态，补往返/预算/无效配置反例，保留失败。自然静止与timeout_forced/budget_forced分别报告。尚未接生产死亡/血泊/命中区、局部受击、V3与完整S5回放。
