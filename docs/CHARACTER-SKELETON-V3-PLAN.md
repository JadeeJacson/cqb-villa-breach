# 人物骨骼与关节动作优化计划（6 项）

## 当前状态校正（2026-10-21）

- GitHub 实际状态：PR [#36](https://github.com/JadeeJacson/cqb-villa-breach/pull/36) 与 [#37](https://github.com/JadeeJacson/cqb-villa-breach/pull/37) 已分别于北京时间 2026-10-21 09:59:23 / 09:59:51 合并到 `main`。本文下方的 Draft／未合并表述是当时的历史状态，不代表当前分支状态。
- **代码合并不等于验收全部通过**。最后交付记录仍有综合 `verify` 804 项 / 3 失败（举枪胸口伤害、IR-40 迫降事件、普通 AR 实弹对照）；不能把普通 AR 同样零伤害当作 IR-40 成功。原始失败和未复现的逮捕超时均保留，不在文档更新中宣布修复。
- 角色专项 12/12 套、853 项及家具别墅 11/11 套、626 项是该次冻结源码的历史实测，不是本次重跑或最新主线全绿证明。
- 现行入口：[人物当前状态](CHARACTER-CURRENT-STATUS-2026-10-21.md)。历史记录仅用于追溯。

**本页为独立V3计划及当时V2问题快照，不是当前运行时骨数或全部动作的现状报告。新人物重制以当前164骨契约为准，不自动执行本页精简方案。**

## 以下为历史交付记录（保留原始失败及当时状态）

制作人 2026-10-16 认可；Notion 计划页同步。依据为 main `6d20396` 中 `assets/characters/v2` 实际 glTF 的解析（权重、动画通道、swing-twist 分解）及 PR #10/#11/#15 正文。门槛在实现前冻结于 `docs/qa/character-skeleton-v3/stage1-gates.json`，不在实现后放宽。

## 已有换弹原型的定位

PR #10（第三人称程序化换匣）与 PR #11/#15（V2 派生第一人称 164 骨手臂、GDScript 时间轴换弹）都建立在 V2 第三人称骨架上，**只作参考，不作基底**。可复用：事件 token/游标、取消规则、时间轴分段、握持求解思路。不接管、不改写 #7/#10/#11/#15。

## 实测问题

| 编号 | 问题 | 数据 |
|---|---|---|
| P1 | 前臂旋转集中于腕骨 | aim_idle：wrist.L 绕骨轴约 160°，lowerarm02.L 约 3°，lowerarm01.L 约 24°；wrist.R 39–56° |
| P2 | 大量骨从未动画 | 9 clip 只驱动同一组 55 骨；clavicle、shoulder01、spine01/02/04/05、neck01/03、head、metacarpal 无关键帧（剪枝后） |
| P3 | 枪焊死在 wrist.R | TrainingRifle 2512 顶点 100% 单影响 wrist.R |
| P4 | 无指尖/掌心/道具挂点 | 末节无子骨，无武器/弹匣骨 |
| P5 | IK 仅 ready 首帧 | 无 FK/IK 对齐 |
| P6 | 运行时冗余 | 164 骨仅 96 带权重（5 模块），68 零权重 |
| P7 | 无分层 | 换弹无法叠在移动上 |

## 执行顺序

**1 → 2 →（3+5 合并为一次 V3 骨架契约升级）→ 4 → 6**；第一人称独立手臂为第 4 项之后的衔接项。

1. **前臂扭转再分配**：lowerarm01 / lowerarm02 / wrist 约 35% / 55% / 10%；仅绕前臂骨自身轴旋转，手的世界变换不变。
2. **补齐关节通道**：锁骨/肩上提与前伸、spine05–01 分摊弯曲与扭转（单节 ≤35%）、neck01–03+head 分摊（head ≤40%）、metacarpal 掌弓、锁骨使用绝对目标（避免 #10 的锁骨累积）。
3. **道具/挂点骨**：prop_weapon、prop_mag、prop_hand.L/R、tip_thumb/index/middle.L/R、pouch_mag.N；统一弹匣归属事件。
4. **武器空间 IK + FK/IK 对齐**；拇指包握门槛单列。
5. **运行时精简**：面部 59→3（jaw、eye.L/R），每脚 13 趾→1，删 breast；约 82 变形骨；MPFB 164 骨源保留，仅导出过滤；发布为契约 V3，保留 V2 资产与入口。
6. **上半身分层**：AnimationTree 骨骼遮罩，IK 在混合后。

## 阶段 1 范围（本分支）

第 1、2 项：只改 `build_character.py` 的分析姿态生成与制作源，不改骨架、rest、骨长、服装网格、生产 Enemy/Buddy/Hitboxes、地图、枪械或主入口。新烘焙的九段 clip 作为**独立候选资产** `assets/characters/v2_twist_channels/` 输出，原 `assets/characters/v2` 不动；替换原资产需另行制作人确认。standing_weight_shift、stand_to_crouch 等派生练习的重烘焙放在阶段 1b。

## 回退

普通 revert；不 force-push；生成器只写 `*.generated.blend`。
