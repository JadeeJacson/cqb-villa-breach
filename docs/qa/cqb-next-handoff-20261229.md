# CQB 开发交接与后续阶段计划

交接日期 2026-12-29。当前按制作人最新安排暂停在工作分支，未向 main 合并。下一位开发者先从工作分支继续，保留尚未验收的内容和旧存档。

## 从哪里继续

工作分支为 `work/cqb-four-stages`。下列命令适用于首次在已有仓库中取得这条分支。若已有同名本地分支，先检查本地改动再切换。

```powershell
git status --short
git fetch origin
git switch --track origin/work/cqb-four-stages
git log -7 --oneline
git diff --stat 297826e HEAD
```

基线 main 为 511bd99。整合提交 297826e 已同时包含 dot/continuous-development 的 7492def 和 PR #91 的 d09bc81。不要把这两条分支的旧提交再重放一次。接手时复核它们是否有新提交。第三阶段结束点 b263226，第四阶段骨架优化 d72e615。希望只看本轮接手者的改动时，从 297826e 比较。

[已执行内容、数据与复测命令](cqb-four-stages-20261229.md) 记录了四阶段首轮结果。最终选跑的 15 组回归共 19969 项通过，另有独立用例。各组覆盖有重叠。用 Godot 4.7.2 stable 导入，使用单独的测试玩家目录，关闭测试遥测。注意看退出码、完成标记和引擎报错三项，不能只看日志末行。

## 接下来按这个顺序做

| 阶段 | 先检查的入口 | 要完成的工作与通过条件 |
| --- | --- | --- |
| A　商场实玩 | scripts/world/mall_reset/ 下的 mall_wayfinding.gd、mall_reset_floorplan.gd、mall_reset_runtime.gd | 在 Windows Forward+ 从菜单进标准单人，再试带队友。按两个顺序分别实际走完 3F 管理室与 B1 仓储，带齐证物回南门。检查西梯、东梯、3F 门牌可读且不悬空，地图和结算文字不截断，空手、剩投降者、未到绿圈时能解释为何不能撤离。记录最后一名目标耗时，区分找人、堵路与上铐。先根据实玩修定位和遮挡。 |
| B　动作与 AI | scripts/fps/core/fps_pose_pipeline.gd、scripts/fps/shotgun/m870_fps_director.gd、scripts/ai/buddy.gd、scripts/characters/actions/tactical_action.gd | 用同一门口、转角和楼梯对照 AK、AR15、M870。录制贴墙探身、瞄准、连续开火、换弹中断、切枪。核对准星、手指接触和余弹。实测队友让路、开门、敌人受压转投降再上铐。复核倒地碰撞与落地声。只改实测发现的穿插、跳变和节奏问题。 |
| C　性能尖峰 | tests/bench/mall_phases.tscn、tests/character_gameplay/production_death_stress.tscn、scripts/characters/locomotion/gameplay_rig.gd | 先在目标机同画质各测三轮，分离主视口 CPU、GPU、生成和死亡交接。首批同步生成约 2.33 秒，8 人同帧移交约 50 毫秒，以上均为 Linux 样本。优先拆分角色创建、网格装配、物理接管的计时。按最大项选择预热或分批准备。死亡规则和命中框要当帧生效。复跑 945 帧等价对照和死亡矩阵，报告 P50、P95 和尖峰。 |
| D　公开版本与合并 | README.md、docs/FEATURE-MAP.md、export_presets.cfg、项目根目录的启动入口 | 从干净目录导入并打 Windows 包，核对第三方素材来源、字体、实验资源是否进入包体、首次启动和旧存档回读。走北仓单人／小队、重开和返回，复测商场每日独立记录。核对 main 和并行分支新提交，更新 PR 的已验与未验项。按制作人的合并安排处理，保留两个父分支历史。 |

## 当前边界和回退

- 北仓每日入口暂时停用。若要恢复，先实现每日成绩写入和读回，同日种子稳定，重开不串档。两张独立场景的战术回放入口也暂时停用。
- 商场两条自动流程验证了导航与事件，会直接设置场景状态。不能据此声称玩家已在实机找到全部路径。动作沿用现有模型和时间轴，本轮改的是表现与事件接线。
- 现有脚本已经可以在有图形环境时采集主视口渲染时间。Linux 无窗口环境的 GPU 样本为 0，保留为空。没有 Windows 导出包，没有实机盲测或录屏结论。
- 如单独撤回批量姿态计算，可在后续分支回退 d72e615，注意该提交同时包含基准和测试。若只为诊断，先使用完整参考路径。未合并分支不需要对 main 做任何回退。
