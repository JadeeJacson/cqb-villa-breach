# P19 · 可选战术姿态训练（2026-10-24）

## 实际交付
- 原正式训练入口增加独立可选路线：蹲伏 → 左侧倾 → 右侧倾 → 夜视切换/恢复 → 手电切换/恢复，共七步。原六步基础引导、自由靶场、简报、暂停和退出路径保留。
- 读取正式 Player 的 `is_crouched()`、`lean_amount()`、`night_vision_on`、`flashlight_on`；不是收到按键就假通过。侧倾阈值 ±0.75，一次观察至多前进一步，无效/非有限输入原子拒绝。
- 记住进入时的夜视/手电状态，完成需要玩家自己恢复原状态，不强写玩家偏好。提示显示 GameState 实际重绑定键名，继续遵循原长按/切换设置。
- 完成打开独立交接面板；不发任务胜利/生涯奖励，不替代交战、投掷、上铐、人质或队友教学。人质死亡仍走原失败流程。

## 本轮有效证据
官方 `4.7.2.stable.official.ed1daf0bf`。首次 `first/`、最终同源码两次独立新工程/进程 `accepted1/`、`accepted2/`：
- 实际 training_tactics 状态机 78/0，覆盖四种初始照明组合、不可跳课、阈值、恢复、无效值、重练与重绑定文案。
- 实际 training_flow 接线 23/0，覆盖新入口、基础引导不变、真实公开状态接口调用、暂停恢复、独立完成交接、简报跳过、人质失败和不写生涯。
- 全部导入/用例 exit0，引擎错误0、警告0。Python证据门禁13通过，拒绝缺失/重复/不符计数/失败/引擎错误/非零退出码等。
- `.uid` 来自官方引擎首次导入，最终两次保留相同UID；未覆盖既有生产UID。`source-hashes.json` 可核对推送的源码Git blob。

**边界**：adapter运行正式训练脚本，但 Player/Enemy/Hostage/Door/HUD/Effects/GameState/EventBus/Ui 均为具名测试替身，位于 tests/training/fixtures，仅隔离临时工程使用。没有重跑真实玩家碰撞、武器、正式UI/字体、既有27项生产机制检查或完整游戏验证；没有渲染、Windows/4060/音频/陌生玩家验收。不能把101项状态/接线断言当作101种已完成玩法。

## 重现与回退
`python tests/training/run_tactics_isolated.py --godot <官方4.7.2> --output <源码外的新目录>`

`python -m unittest discover -s tests/tools -p test_training_tactics_runner.py -v`

不改默认入口/装备/生涯/任务，追加同一PR56分支，普通revert可回退。本片没有解决main冲突，不声称A–H或全战术已完成；仍需正式工程整合与完整影响面回归。
