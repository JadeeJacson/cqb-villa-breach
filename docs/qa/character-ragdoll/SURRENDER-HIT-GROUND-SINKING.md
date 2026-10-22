# 投降受击逐枪下沉修复（WIP）

## 根因与最小改动

投降时 Enemy 将 collision_mask 设为 0。每次受击设置 _stun_timer，_update_state 中硬直优先于投降状态 tick，进入 _move → 无导航分支 _hold；_hold 累加向下速度并 move_and_slide。无地板碰撞使角色下沉，残余向下速度使连续受击继续累积。

仅修改 scripts/ai/enemy.gd 的硬直分支：SURRENDER 时清零角色和导航速度，不调用移动；其他状态保留原来的 _move。没有改变伤害、投降保护、ROE、死亡结算或碰撞掩码，也没有全局禁用投降状态的移动（捡枪流程仍需移动）。这是防止新增下沉，不会自动把已下沉的旧实例抬回地面。

## 实际测试与边界

官方 Godot 4.7.2.stable.official.ed1daf0bf，Linux headless，固定 60 FPS。

测试脚本从指定 Enemy 源码抽取原始 _update_state 和 _hold 方法，放入最小 CharacterBody3D / NavigationAgent3D 物理场景；_move 仅复现 inactive-navigation → _hold 路径，其余状态 tick 为桩。以设置硬直计时器模拟命中，不实例化完整 Enemy、角色模型、射击、伤害或计分系统。不能据此宣称完整游戏编译或入口实玩通过。

- 0m / 3.6m 根节点高度，各连续 8 次受击；每次检查高度、角色速度、导航速度、状态和碰撞掩码。
- 检查残余速度清除、战斗状态仍积分重力、战斗到投降切换、无硬直时仍执行投降 tick。
- 修复前：69 checks，35 failed，退出码 1。
- 修复后：69 checks，0 failed，退出码 0。
- 首轮和增加逐枪测量后的第二轮结果一致；仓库保存第二轮原始日志与摘要，没有把首轮失败隐藏为重试成功。
- 修复前窄场景根节点 0m 第 1 枪 y=-0.455，第 2 枪 y=-1.755，第 8 枪 y=-27.300；修复后全部保持 0m。3.6m 场景修复后保持 3.6m。这些数值仅是最小复现测量，不是完整游戏录像。

复现：

```bash
python3 tests/character_gameplay/run_surrender_hit_motion_probe.py \
  --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 \
  --out /tmp/surrender-hit-after
# 对修复前基线额外传 --source /path/to/old/scripts/ai/enemy.gd
```

完整工程导入/编译、真实武器连续射击投降者、致死与非致死路径、楼层/楼梯、捡枪恢复战斗、完整任务和 Windows/GPU 尚待验证。WIP 合并不等于验收，不改变默认入口或存档。

## 与布娃娃接入的关系

此修复从 main 独立分支，不包含 #55 布娃娃生产接入。#29 合并了死亡模块，但当时未替换正式 Enemy / Buddy / Hostage 死亡路径。#55 仍是 Draft，完整回归存在阻塞；不得把本修复或 #29 当成主游戏入口已启用布娃娃的证明。

## 回退

本提交为普通增量提交，无 force-push。可整体 revert 本提交；如仅回退运行时代码，将 Enemy 的硬直分支恢复为无条件 _move(0.0, delta)，但会重新引入下沉。其余改动仅测试、证据和 WIP 状态说明，不影响存档或入口。
