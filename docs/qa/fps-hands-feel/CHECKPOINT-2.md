# 恢复点 2 · 通用动作受力采样器

新增 `scripts/fps/motion/fps_action_motion.gd` 通用无状态采样器、`scripts/fps/ak/fps_ak_reload_motion.gd` AK独立配置。输入绝对动作秒数，输出米/弧度的小幅局部变换；没有库存、输入、随机数、骨架或相机依赖。正向受力与反向回稳双波瓣，端点值与一阶导数均为零。配置的峰值对齐取匣/脱离/挂钩/卡锁等原时间点，不改变事件、时长或弹药规则。

本提交只提供独立模块与单测，尚未把运行时view的候选改动提交，也不代表视觉验收通过。后续必须将偏移置于手部IK之前，避免手与枪分别抖动。

## 本轮真实验证

Godot `4.7.2.stable.official.ed1daf0bf`，`tests/verify_fps_action_motion.gd`：6381检查，0失败。包含空配置/零时长、两端归零、C1边界、随机访问/倒放重复确定性、1/4/10/20/30/60/144Hz采样、幅度上界。AK profile密集采样峰值位移2.3431mm、角度0.4764°。报告 `action-motion.json`。这些数字不是视觉、硬件帧率或生产集成验收。

```sh
CQB_ACTION_MOTION_REPORT=/absolute/motion.json godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_action_motion.gd
```

## 其它候选仍在本地验证，不在此提交

- 拇指首版只约束握把/护木，右指腹间隙改善但拇指穿入枪身达21.52mm，明确淘汰。下一版增加枪身/主要零件碰撞约束。不得降低冻结门槛。
- 袖口刚性绑定wrist试验让hip/mid出现新收缩，淘汰。正在验证只调整权重、由lowerarm02承托末段的独立衍生资产。
- 与候选袖口及动作接入组合执行过原换弹回归4172检查、0失败、无IK/事件请求失败；待最终候选冻结后重新回归，不能把此中间结果冒充最终通过。
- F1/F2/F3及生产接入均未验收完成，保持工作分支，不合并main。
