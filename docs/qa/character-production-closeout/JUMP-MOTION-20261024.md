# R3 楼梯前跳动作补齐（WIP 检查点，不是整模块完成）

## 输入与范围

工作分支 `feat/character-complete-closeout-20261024`，来自 main `462d4e5488a995d282ea1ec634d1a2e3ffa170d9`。初始恢复包是 PR81；本次已通过 GitHub MCP 文件及其返回的资源下载链接恢复并校验最新 M870 模型、贴图、weapon、测试与实验室脚本的 Git blob SHA。没有推送这些并行文件的旧版本，没有改默认场景、存档、地图、Player motor 或导航规则。Depot standalone 不在本切片验收范围。

## 实现

- 新增 `jump_motion.gd`：只观察真实 grounded / vertical velocity；先看到实际着地才武装，离地上升进入 takeoff，随后 airborne；下降不假装着地，实际接触才 landing，.22秒恢复普通动作。
- 起跳后 .10 秒平滑收腿，腾空用独立双腿姿态而不是继续走路；落地快速放脚、骨盆有限吸收后恢复。复用实际骨架与既有双腿求解，不替换 rig。
- 所有权：不延迟启动、不写根 transform/velocity、不发 jump 输入，不改冷却/净空/双侧支撑。模型武器共享握持沿用现有管线。
- 腾空停止脚步序号和地面 IK；跳跃期间不做原地踏步转身；落地动作不被 presentation 降频跳过。
- 约束/取枪/倒地优先取消；死亡 presenter 成功时立即取消跳跃表现，P5 保留最后可见骨骼与真实运动，后续不再写物理骨骼。

## 本轮证据（全部失败保留）

`evidence/20261024-jump/`：

- 新真实 Enemy/Buddy 楼梯反例，原代码 `20 checks / 10 failed`：四阶段缺失、空中脚步失败；实际物理均能通过，不是为了造红阻止移动。
- 七套精确数量专项最终 **127/0**：state contract17、真实视觉20、几何/实际motor31、空中死亡24、空中倒地11、连续楼梯14、真实操作员输入10。exit0，唯一done，无引擎错误/警告。
- 真实两角色均1次起跳，观察四阶段齐全；每个视觉update前后根变换和速度严格相同；全骨架有限、共享握持最大约0.00000040m。
- 新 contract17 包括出生空中、走下边缘、NaN/Inf/负/零dt、非有限速度、落地丢失支撑、受保护取消、空中禁止重新武装、死亡取消及大dt边界。
- Linux/Xvfb / Compatibility / llvmpipe，实际生产角色、实际motor完整取帧32张，20/0、exit0。首轮环境音频回落与预览未添加节点未释放引起的资源泄漏均保留；显式 Dummy 音频与修正预览孤立Mesh后，最终只剩驱动不支持VSync的环境警告。不是无警告渲染通过，也不是音频/Windows/GPU验收。主项目默认 forward_plus 未改。
- 首轮七套执行器把 `OPERATOR-STAIR-INPUT` 误写成 `OPERATOR-STAIR-JUMP`，单项被正确判红；修正 runner 标记后全部精确复验，保留首轮summary，不伪造生产失败。

## 尚未完成

最新组合主线回归正在执行，不能提前写为通过。布娃娃严格389/10仍红，额外原生hinge实验389/12被否决，生产物理未改。全环境动作/死亡声画、剩余死亡CPU尖峰、旧FPS综合红、目标Windows4060/真实键鼠耳机仍按 FULL-CLOSEOUT-20261024.md 开放。此提交是可恢复进度，不是用户要求的最终完整收尾。

## 回退

正常 revert 本切片提交；不回滚 PR81 的真实楼梯移动、不回滚 M870/Depot/其他并行成果，不 force-push。
