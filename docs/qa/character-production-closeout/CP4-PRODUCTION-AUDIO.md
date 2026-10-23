# CP4 身体/武器接触音效正式接线（WIP）

正式 GameplayRig.present_death 成功后创建 ProductionDeathAudio，作为 DeathAftermath 子节点与尸体套件共同退休；Enemy、Buddy、Hostage共享该接入，不新增实验室开关，不改变默认入口/存档/伤害/AI声音刺激/物理冲量/随机序列。声音失败不能再次触发旧死亡回退。

观察7个身体代理与原实际掉落武器的PhysicsServer接触。只响应world层1/4，忽略尸体自碰撞；入接触时使用前后帧线速度最大值作近似能量，不宣称求解器冲量。低于0.8m/s静音；部位冷却0.35s、全尸冷却0.12s，每尸最多12声、最多观察10s。复用现有impact_soft/impact_metal合成声音，按能量限幅和确定性调音；不是新增真实装备录音或音色终审。

## 本轮红→绿与边界

- 初始两次夹具/脚本类型推断错误均保存，未计通过。
- 有效红测试：45检查/2失败，仅地面/二层未自动接线。
- 接线后有效绿：57检查/0失败、exit0、无ERROR/WARNING。真实生产Enemy死亡、真实求解器接触、同一把实体掉枪；正确楼层、预算/重复bind拒绝、退休后WeakRef失效。
- 同输入复跑compile72/0、production29/0、真实弹道surrender180/0、restraint36/0；手臂最初错用.gd入口超时，不计成绩，正确.tscn另测28/0。
- 只证明调用与定位/节流契约；Linux headless不能代替Windows声卡/耳机、遮挡和响度人工验收。对多个尸体全局混音/实际听感尚未验收。

## 观察命令与回退

Godot4.7.2：`godot --headless --fixed-fps 60 --path . res://tests/character_gameplay/production_death_audio.tscn`。
回退本次接线、observer及测试即可，不动#55/#59。物理候选为独立提交，严格落地389/10仍失败。
