# 正式死亡路径接入 main（WIP，2026-10-22）

## 本次交付与合并决定

制作人本次明确授权“都可以接入main了，你可以测试”。按此新指示将 #55 从 Draft 推进为 WIP main 集成；原恢复检查点中“完整验收前不合并”的处置改为明确披露的合并后待验收项，不把未执行项改成通过。合并不等于完整游戏验收。

运行时代码基于集成 HEAD `c8cdb209a931b5a5cf5fab72261ac4c1bac9587c`，已同步 main 的 #59 下沉修复，保留并行 Buddy 命令结束、UI 与地图工作。此后的发布检查点只补文档、证据与正常生成的缩放测试 UID，不重新覆盖运行时代码。

## 实际入口与数据流

正常 `start-game.bat` → `scenes/main.tscn` → 行动中的 Enemy / Buddy / Hostage；不是要求玩家先进入实验室，也不新增开关或修改 project.godot。已有正式角色构造均创建 gameplay_rig。

- Enemy._die、Hostage._die、Buddy._die 调用 GameplayRig.present_death；Buddy 可救援倒地不等于死亡，最终死亡才交给布娃娃。
- P5 命中/根速度 → 按物理 profile 逐部位转换 → DeathPresenter → CharacterRagdoll。
- 继承武器单次掉落；无武器人质不会制造掉落物。尸体共享 registry（12具/120秒，活动目标6/硬上限12）。
- 物理开始后停止动画/IK骨骼写入，兼容挂点仍跟随；退休清理皮肤引用和挂件，不改变权威玩法死亡/评分。
- presenter 启动前明确拒绝时才走旧死亡演出兜底；启动后不再叠加旧根节点倒地 tween。运行日志含 Production ragdoll setup/presentation rejected 应视为待排查，而非接入通过。

这些是调用路径审查结果，不是完整入口实玩录像。

## 本轮真实执行结果

官方 Linux Godot 4.7.2.stable.official.ed1daf0bf。11份真实角色 glTF 与 manifest SHA256 全匹配，使用真实角色模块、164骨骨架、物理 profile、presenter/registry/aftermath，不替换成假布娃娃。

| 范围 | 结果 | 边界 |
|---|---|---|
| 隔离死亡实验室资源导入 | 完成，日志无引擎错误 | 最小 project.godot，不是完整主游戏 compile |
| 23套受控死亡系统回归 | 23/23通过；7985 checks / 0 failures | 独立 V2 实验室，不是完整 Enemy/Buddy/Hostage 生产夹具 |
| 缩放接受/拒绝契约 | 10 checks / 0 failed | 允许微小浮点漂移；真实缩放仍拒绝 |
| 投降受击定向回归（集成 Enemy 源码） | 69 checks / 0 failed | 抽取真实 dispatcher/hold 的原生物理最小复现；非真实武器命中/计分 |

23套各执行一次，全部 exit0；完成标记、计数、引擎错误均核对。原始日志和摘要存于 main-integration-native/。本次结果与历史7985/0数值相同，但确为本轮新跑，不能推广为全游戏通过。日志扫描没有 SCRIPT/Parse/Compile Error、ERROR、WARNING 或生产拒绝消息；隔离环境不存在正式角色回调，故“无拒绝消息”本身不证明主入口已实玩验证。

压力样本暴露过很高的物理尖峰（24具同批隔离样本，physics_ms_max约443ms）；本测试不是目标GPU认证，也不是稳定帧率承诺。budget_grounded / presentation_settled 是显式视觉保持策略，不称自然物理sleep。

## 合并后仍待验证，不隐藏失败债务

- **完整工程 import/compile、本PR扩展后的29项真实角色production fixture、verify/ops/UI/buddy/blood、正式别墅三轮任务：本轮未执行。**完整工程运行资源尚未在本沙箱恢复，不能拿隔离导入替代；测试命令保留于 run_production_death_ci.py 和恢复文档。
- 真实武器连续命中投降者、非致死→致死、楼梯/高层与捡枪恢复战斗，需完整入口实测；#59不会抬回已下沉的旧实例。
- 历史严格 verify_ragdoll 389/10、verify_arm_clearance 28/2 未修，本轮未重跑；不属于这23套受控发布范围。
- Windows/RTX4060、实际画面/声音/键鼠、极端同帧大量死亡、长任务循环尚未认证。
- GitHub commit status为零条状态pending；check-runs读取403。没有安装/运行的CI，不声称平台绿灯，不绕过权限。
- 缩放测试.uid由本次Godot正常导入生成；生产夹具.uid仍待完整工程导入，不伪造。

## 复现与回退

使用源码相同的隔离目录（不要覆盖生产 project.godot）：复制 scripts/characters/{ragdoll,actions,v2}、scripts/characters/character_materials.gd、assets/characters/v2、data/characters/ragdoll_v2.json、tests/ragdoll、tools/qa/run_death_systems.py，将 main-integration-native/isolated-project.godot.example 复制为该隔离目录 project.godot。先 --headless --editor --import，再运行：

```bash
python3 tools/qa/run_death_systems.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --out /outside/project/death
```

要验证完整主游戏，必须恢复完整仓库并用原 project.godot 执行，不能用上述隔离配置。各测试输入指纹存于 inputs-sha256.json；原始资源与脚本仍以仓库为准。

回退：revert #55 普通 merge commit，恢复旧死亡演出，保留先前已经合并的 #59 及其他主线工作；不改存档格式或启动入口。main 是 WIP 接入状态，不是最终发布验收版本。
