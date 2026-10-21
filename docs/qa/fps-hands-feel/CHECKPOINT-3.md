# 恢复点 3 · 袖口权重修正 + AK换弹节奏/受力接入

## 变更边界

仅 Stage-03 FPS 隔离实验室使用 `hands_v3/arms_ads.gltf`。由 Stage-02 原 `square_ads/arms_ads.gltf` 可重复派生：袖口最后55mm由lowerarm02承托，前65mm以smoothstep回到原权重。没有修改网格顶点/法线/UV、手套、骨架rest/骨长/缩放、动画、枪械接口。原Stage-02资产与view保留。生成器与单测逐字节检查仅袖子JOINTS_0/WEIGHTS_0改变，输出hash见cuff-derivation。

通用动作采样器增加时间变速smoothstep；AK时间轴独立指定退匣1.35、脱离0.80、挂钩0.85、卡锁1.65的drive。保留原2.80s总时长与所有语义事件/挂钩提交时间，不改库存或取消规则。短促卡锁与反向回稳取绝对时间采样，幅度不靠随机抖动。枪身偏移在每帧手部IK之前叠加，双手接触目标跟随同一枪身。

## 本轮已执行

- Python unittest：8测试通过（7拇指审计反例 + 1确定性权重衍生保护）。
- Godot 4.7.2动作曲线/分段进度：12395检查，0失败。
- 加入最终分段节奏后原换弹回归：4172检查，0失败，无IK/请求失败；覆盖1/4/10/20/30/60Hz、事件、换父节点连续性、取消、ADS锁定等。详见reload-regression-rhythm。
- H3按原门槛0.70、原测量窗口不变：hip/mid/ADS双侧6样本均约1.005–1.013；原版ADS右0.568/左0.679。换弹14时点×双侧28样本也全部通过。不是全三角面视觉证明。
- 原H1/H2/H3表面门槛12项全部通过，右/左最大手套穿入约1.00/1.85mm。没有把尚未修正的拇指算作新门槛通过。
- 实际Godot llvmpipe渲染20张袖口近景，已对照查看ADS右外/右内、ADS左上、hip右内/左下5图。ADS腕部收缩改善；原有袖口开口/低模接缝仍可见，不宣称完整美术精修。VSync驱动warning单列，不是目标硬件性能验收。
- 正在录制最终节奏的完整实际换弹/取消流程；录像未完成前不宣称动态视觉验收。

## 尚未验收

F1：新拇指候选仍须虎口、自相交/对掌及持匣检查。右候选虽然全枪身穿入降到0.55mm，但指腹距离中位8.22mm仍超过冻结8mm，且顶部近景发现不自然卷曲，因此没有接入。本提交继续使用hands_v2握形，不以降门槛冒充完成。

F2：数值收缩门槛通过，袖口开口/美术接缝仍需后续处理；不得将半径通过当作全视觉完成。

F3：已接入第一版节奏/反作用；待动态近景验收和主观手感调参。尚未接生产Player/真实库存，不合并main。

## 复现

```sh
python tools/fps/build_cuff_skin.py assets/fps/ak/square_ads/arms_ads.gltf /absolute/derived.gltf /absolute/derivation.json
python -m unittest discover -s tests/tools -p 'test_*.py'
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_action_motion.gd
godot --headless --audio-driver Dummy --path . --script res://tests/verify_fps_reload.gd
CQB_SURFACE_OUT=/absolute/dump CQB_SURFACE_VIEW=res://scripts/fps/ak/fps_ak_reload_view.gd CQB_SURFACE_MODE=reload godot --headless --audio-driver Dummy --path . --script res://tools/fps/dump_hand_surface.gd
python tools/fps/audit_cuff_radius.py /absolute/dump /absolute/cuff.json
```

恢复后先核对本分支最新HEAD和CHECKPOINT；隔离project.godot/引擎缓存不提交。上次恢复点不是最新状态，最终未做Windows、生产关卡或性能验收。
