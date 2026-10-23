# P15｜生产视觉回放序列化：生命周期修复与分配优化

## 范围与结论

基准：唯一执行分支 `feat/cqb-complete-execution-20261023` 的 `b573cf528cac22c03e5e53c48581883a4b4c67a7`；仅追加 Draft PR #56，不合并、不强推。

修改 **实际生产** `scripts/replay/live_visual_track.gd`：

1. 每次 `build()` 先释放旧木偶并清布局，避免重复构建遗留节点、骨架和渲染 RID。
2. 固定初始骨骼数；新增/减少骨骼时明确失败，不继续生成与轨道布局不符的 payload。此为失败保护，**不是动态拓扑回放支持**。
3. 预分配连续 Float32/Int32 缓冲区，移除每个节点/骨骼的临时 packed-array，保留先 Float32 舍入再定点量化的顺序。apply 解码也按确切长度分配。
4. 不改 v1 字节格式、1e-4 精度、8KiB actor/64KiB frame/128KiB raw 预算，不降采样率，不跳骨骼。原生产 UID 保留。

## 真实原生验收，不是完整战局验收

官方 Godot `4.7.2.stable.official.ed1daf0bf`。测试直接加载生产文件，合成原生 Node3D/MeshInstance3D/Skeleton3D；没有替身序列化器、AI、资产、autoload 或真实地图。大量检查来自 90 帧×12角色的重复采样，不代表4350种功能。

| 实际尝试 | 退出/检查 | 引擎错误/警告 | 说明 |
|---|---|---|---|
| exploratory/00 | 0；4320/0 | 0/0 | 原生产旧/新编解码器双向兼容首测；完整原始时间样本保留 |
| exploratory/01 | 0；4350/0 | 0/0 | 首轮契约；计时对照为独立参考打包函数，不用于生产前后性能结论 |
| before | 6；4350/6 | 3/3 | 同一最终测试跑 b573cf5 旧生产文件；增长/缩减骨骼、重复构建及释放失败，RID/ObjectDB泄漏原日志保留 |
| after | 0；4350/0 | 0/0 | 完整旧/新生产实现配对；原 runner 版本 |
| final | 0；4350/0 | 0/0 | runner补正常导入UID保留后重新冷启动，GDScript源码与after相同 |
| gate-tests | 11通过 | 不适用 | 仅Python证据解析门禁，不是11个游戏场景 |

覆盖：正常/隐藏恢复、root世界姿态隔离、位置/基轴精度、全部字节相同、旧→新和新→旧解码、错误布局/短包/超预算/非法visibility/非法quaternion的原子拒绝、越界输入恢复、增减/释放骨骼、重复build释放旧木偶、dispose幂等。没有删旧失败、缩检查数或放宽容差。

冻结旧生产文件：`tests/replay_live/fixtures/live_visual_track_b573cf5.gd`，Git blob SHA1 `49a8250ce5fce9bfc6ce88d2c8c901c7a61fc325`，与远端原文件完全相同；只做测试对照，不接入游戏。

## 性能口径与完整原始样本

`after/summary.json`、`final/summary.json`各保留10帧热身、80组配对的全部微秒值；每组完整采12个164骨骼、各20网格的**合成原生角色**，交替旧→新/新→旧顺序，骨骼每帧改变；不计建模、apply、渲染、record_frame、实际地图或音频。本机共享CPU，不设时间绿灯阈值。

- after：旧/新中位 4165.0/4011.0µs，P95 4386/4204µs，峰值 4445/4600µs；新实现较快 76/80 对。
- final：旧/新中位 4203.0/4040.0µs，P95 4323/4173µs，峰值 4368/4259µs；新实现较快 77/80 对。

只证明局部减少分配、在该合成样本上的实测结果；峰值仍会抖动（after的新实现峰值反而高于旧实现），**不宣称所有延迟更快、达到0.3ms或生产14–33ms已降至上述数字**。两轮最终原始数据均保留，不挑最好的一次。`metrics-summary.json`仅从这些原始数组计算，中位按排序两中值复核。

## 完整工程阻塞与未关闭项

本轮沙箱恢复后，P12–P14的完整检出和终端Git授权未保留；MCP源码读写仍可用。官方CLI设备授权等待超时，未恢复资产，不把MCP凭据转移到终端、不记录设备码/token。本片没有完整主游戏 compile/ui/verify/ops/buddy 或生产场景255项的新运行；P14旧数字不冒充本轮实测。

第一阶段原综合 verify **786检查/14失败/1引擎错误，最低802**继续保留。已分析到V4与旧视图契约不一致、重开后超时访问已释放场景、队友正向夹具可能继承倒地状态；这些是下一片的复现/修复目标，**本片未改 verify.gd/队友/FPS，不宣布14项已修复**。

回放继续默认关闭且标注高开销；生产重新采集、真实图形、跨进程文件、动态附件/布娃娃拓扑、完整声画、Windows4060与盲测均未结。PR当前GitHub报告 mergeable_state=dirty，未擅自解决/合并，不代表可直接发布。

## 恢复与回退

```bash
python tests/replay_live/run_visual_isolated.py --godot /path/to/Godot_v4.7.2 --output /outside/source/fresh-visual
python -m unittest discover -s tests/tools -p test_visual_track_gate.py -v
```

runner只复制3个必要GDScript到全新隔离工程，保存源码SHA256、原生导入日志、退出码/唯一完成标记/精确4350覆盖/引擎错误与警告；旧实现完整反例见before。正常生成的新测试UID在此提交，原UID不改。

可正常revert本检查点，或单文件恢复`live_visual_track.gd`到b573cf5；文件格式无需迁移。下一步先恢复完整检出，在真实场景复验本片并处理综合verify失败；随后继续生产性能/图形与文件线。A–H全部范围保留，未称前三阶段全部完成。
