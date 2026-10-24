> 最新main整合验收见[当前记录](../qa/motel-ring/integrated-main/README.md)；下文7458与旧视觉夹具属于历史输入，已由主线现代FPS契约替代。

# 双环旅馆 · 游戏内入口与环境饰面

## 当前状态
恢复后的制作改动已保存到 PR #68；默认场景、旧地图、存档格式不变。主菜单「夜栖旅馆 · 双环行动」可选清剿/解救/守点/突袭、难度/时段与AI队友；任务返回本选择页。

本次新增墙裙/地面饰面、导向牌、庭院植物、灯具及到达区标线。饰面不增加实体碰撞；修复壁灯遮挡品牌招牌，反例四玩法各一次均失败，移灯后同一判据通过。

## 已修正的验收问题
- 真实播放对象在音频线程上异步退场，固定3帧等待会偶发泄漏。只在旅馆测试使用已有 AudioManager.drain_playbacks(1000)，超时会明确失败，不改共享音频或忽略泄漏。修复前重复5次中3次泄漏；修复后runtime同一套件5次均13/0且零泄漏。
- 原增援夹具把步枪兵已从约9.5m造成465点伤害仍判为“未推进”，错误地要求开放视线交火也必须近至3.8m。保留该失败报告；现在增援测试有6次完整AI试验：暴露中心要求进入建筑/移动>5m/实际伤害，办公区后侧掩蔽站位仍要求<3.8m且实际伤害，三入口逐一覆盖。后者没有扩大近距门槛；没有改生产AI、开火角度/感知/伤害，也没有为通过而筛选种子，六试验固定连续种子20261023–20261028。最终统一回归23项0失败。

## 最新收尾（2026-10-24）
选定7,458项/0失败；旅馆240、compile76/foundation110/ops230/ui24与扩展6,778。综合verify在显式旧视觉兼容夹具上连续两次811/0；真实默认V4/刀由native-loadout34和动作/换弹专项独立验证，V4换弹4172/0。详见[最终收尾与失败链](../qa/motel-ring/final-main/README.md)及其acceptance-summary.json。此前610/0、verify741/7属于历史阶段，原始证据保留，不代表当前结果。

选择页适配五种尺寸，键盘焦点可滚至返回；新增旅馆队友连续两层巡回与实际四槽武器测试。12张本轮真实Godot渲染及逐图说明在final-main/visual-review.html和visual-review.json；Linux Compatibility/Mesa llvmpipe，不是Windows目标机性能或人工完整实战。

## 进入与复现
Godot4.7.2运行原项目→主菜单左侧「夜栖旅馆 · 双环行动」；或打开`scenes/dev/motel_ring_select.tscn`。直接正式任务`scenes/dev/motel_ring_mission.tscn --motel-op=0..3`；整图预览`motel_ring_preview.tscn`。

```sh
python tools/check_motel_mission.py --godot /path/to/pinned-godot --output /outside/project/qa --with-regression
```

按用户本次明确要求准备普通合并main；不force-push。默认场景、旧地图和存档格式不变。真人四玩法完整交战、最终美术、Windows RTX4060笔记本性能仍未签收；16个紧凑卫生间面积警告保留，其他模块既有严格物理/CPU风险未关闭。合并不等于完整游戏验收。
