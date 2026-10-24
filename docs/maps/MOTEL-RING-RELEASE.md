# 双环旅馆 · 游戏内入口与环境饰面

## 当前状态
恢复后的制作改动已保存到 PR #68；默认场景、旧地图、存档格式不变。主菜单「夜栖旅馆 · 双环行动」可选清剿/解救/守点/突袭、难度/时段与AI队友；任务返回本选择页。

本次新增墙裙/地面饰面、导向牌、庭院植物、灯具及到达区标线。饰面不增加实体碰撞；修复壁灯遮挡品牌招牌，反例四玩法各一次均失败，移灯后同一判据通过。

## 已修正的验收问题
- 真实播放对象在音频线程上异步退场，固定3帧等待会偶发泄漏。只在旅馆测试使用已有 AudioManager.drain_playbacks(1000)，超时会明确失败，不改共享音频或忽略泄漏。修复前重复5次中3次泄漏；修复后runtime同一套件5次均13/0且零泄漏。
- 原增援夹具把步枪兵已从约9.5m造成465点伤害仍判为“未推进”，错误地要求开放视线交火也必须近至3.8m。保留该失败报告；现在增援测试有6次完整AI试验：暴露中心要求进入建筑/移动>5m/实际伤害，办公区后侧掩蔽站位仍要求<3.8m且实际伤害，三入口逐一覆盖。后者没有扩大近距门槛；没有改生产AI、开火角度/感知/伤害，也没有为通过而筛选种子，六试验固定连续种子20261023–20261028。首次23项0失败，最终统一回归正在执行。

## 本轮实测与限制
- 新入口、真实SceneTree转换、四行动和存档隔离已有测试；受控交战三处使用标准100HP玩家、真实输入/V4弹道与完整Enemy。
- 11张新真实引擎画面已逐张看过，证据在 docs/qa/motel-ring/release-selected/visual-review.html 与 visual-review.json。两张正式Player取景冻结演员，其余是无HUD预览相机；不是AI效果图或真人通关。Linux Compatibility/Mesa llvmpipe，VSync环境警告保留。
- 补跑综合 verify 得到738项/15失败、低于运行器802最低数；它没有通过。Buddy另跑72/0。正在以两个共享入口文件恢复原5bf688a的对照项目复验，不把推测写成已证实旧问题，不宣称全仓回归全绿。
- 最终选定门禁仍在执行，结束后补齐独立结果和源码指纹。旧544项/旧587项不替代本次结果。

## 进入与复现
Godot4.7.2运行原项目 → 主菜单左侧旅馆按钮。直接打开 scenes/dev/motel_ring_select.tscn 也可。独立正式任务入口 scenes/dev/motel_ring_mission.tscn，命令参数--motel-op=0..3；整图预览 motel_ring_preview.tscn。

`python tools/check_motel_mission.py --godot /path/to/pinned-godot --output /outside/project/qa --with-regression`

`python tests/run_regression.py --godot /path/to/pinned-godot --suites verify buddy --no-import --output /outside/project/extra-qa`

仍未完成真人四模式完整交火/交火下护送/Buddy自主协同/最终美术和Windows RTX4060性能签收。16个紧凑卫生间面积警告保留。测试通过不是完整游戏完成。

本支线不合并main。回退使用普通revert；不force-push、不覆盖并行分支。
