# 回放打磨 P08：时钟精度与长局边界

- 基线：唯一PR56，`25b1a24`；先保存真实旧源码，再写在原版上会红的专项。旧recorder原样保留供之后A/B基准，不拿重写的伪实现当baseline。
- 发现：逐帧round(delta*speed)丢失/多算小数，0.25/0.3/0.5/1.25倍率下1000个1μs与一个1000μs不一致；暂停/seek/变速状态也受影响。固定点余数按1ppm倍率累积，未降低采样率。
- 发现：bounds返回Vector2i是32位，约35.8分钟后会话微秒边界溢出。改为包含start_us/end_us的64位int字典，三处lab调用已迁移，文件schema未改。
- 修复前原生专项39检查/17失败/exit1/0引擎错误；修复后39/0/exit0/0引擎错误。涵盖7种倍率的分割一致性、事件只跨过一次、暂停/seek/变速余数语义与1小时偏移。
- 关联回归：核心10153/0、precision39/0、实际场景39/0、原生软件图形41/0。图形有一个V-Sync warning；源码指纹及退出码见precision-associated-summary.json，前后原始日志均保留。
- 本轮第一次--render预检发现重置后xvfb-run已不在系统；该次runner明确拒绝、未出summary，不算通过。重新经Amazon官方包仓确认并安装Xvfb/libXcursor后跑了上述关联图形验证；不是用headless冒充画面。
- 本片尚未优化Recorder、未改UI外观、未接生产人物/死亡/AI；完整主游戏compile/verify/ops/UI/buddy和Windows4060未跑。独立切片可正常revert，其他已通过基线不为接手全量重跑。

复现：`python tests/replay/run_isolated.py --godot /path/to/4.7.2 --output /outside/source/fresh --render`。修复前反例可用真实25b1a24的Player及原.x调用恢复，不降低检查数或容差。所有后续继续PR56。
