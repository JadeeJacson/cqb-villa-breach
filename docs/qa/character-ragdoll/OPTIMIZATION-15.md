# 阶段15：多尸体与资源生命周期

状态：独立模块已实现，后续 PR #29；不依赖并行移动动画，不修改生产方块人。

新增 scene-owned `death_registry.gd`，只接收已死亡的角色及其 presenter / aftermath，不创建或适配方块人。
- 复用现有最多6个活动布娃娃 budget。第7个入场时最旧的定姿，不伪称自然休眠。
- 尸体总数默认12，寿命默认120秒；容量或TTL回收时一并清理角色、独立掉枪、世界下的血泊组件。
- 外部删除角色后，下一 tick 清理孤立掉枪与血泊；场景退出和重复清理安全。
- 未采用距离剔除或视野内突然消失策略；调用方可按关卡调整上限和寿命。
验证：真实8个V2角色，63项 / 0失败，包含活动上限、总数上限、孤儿清理、TTL和重复释放。未做目标GPU帧时间承诺。
调用：使用 registry.budget 配置各 presenter；present 成功后 registry.adopt(actor,presenter,aftermath)。manager 与 actor / aftermath 推荐同一关卡根下；不要先手工删除它们再把引用传入。
