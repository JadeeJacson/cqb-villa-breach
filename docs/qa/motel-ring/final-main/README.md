> 本文是旧输入检查点；最新 main 整合已改用原版现代FPS契约，结果见[最新整合验收](../integrated-main/README.md)。旧7458/811与失败链原样保留，仅为历史。

# 双环旅馆 · main 收尾记录（2026-10-24）

## 结果与范围
- 用户明确要求完成优化后提交 main。保留旧默认入口、原地图、存档格式；新增旅馆菜单入口和独立四行动任务，不覆盖并行功能。
- 源码检查点 `4ff14b35c2a7746a943ba0a1ddf4c627e78dd401`，整合 main `462d4e5488a995d282ea1ec634d1a2e3ffa170d9`。最终证据通过 PR #68 普通合并，不 force-push。
- **选定 7,458 项 / 0 失败**：旅馆240 + compile76/foundation110/ops230/ui24 + 扩展6,778。计数是断言，不是独立功能数；综合重复811和队友重复10不重复计入。另有 Python 运行器配置自检5/0。
- 最终引擎错误0；FPS导演故意拒绝测试视图触发1条fallback警告，真实默认loadout无该警告。渲染VSync环境警告单列。不是全仓库全套验收。GitHub check-runs接口返回403，未声称远端CI通过；以本地原始日志为证。

## 本轮修正
1. 选择页在1280×720、960×640、640×480、390×844、320×568范围内适配；44px按钮、中文换行、纵向滚动跟随键盘焦点、返回可达；阻止重复场景跳转，加载失败显示错误。原源文件没有乱码，未将显示工具的字符问题当代码修复。
2. 旅馆专用FOLLOW跨楼层时改用玩家实际坐标，避免肩后偏移目标投影到楼下；保留原RVO、实体运动、门恢复和独立开火，不传送队友、不放宽到达距离。修复后两个最终连续六路点巡回10/0；旧实现初跑卡楼梯，但最终基线复跑也10/0，故只说明风险修正与当前覆盖，不声称彻底消除所有卡点。标准Player100HP、Buddy120HP；早期夹具误写Buddy100的失败保留。
3. 主综合旧武器断言与正式四槽V4/刀的契约已分层：先验证真实默认四槽/导演/无假刀模，再显式构造`setup(..., false)`旧视觉兼容夹具跑原光学/FOV/HUD检查。生产调用默认仍V4，不回退正式游戏。独立native-loadout34项使用真实默认导入模型、切枪、ADS和实际耗弹，非假view factory；武器profile视场角75/50/68/72不修改。
4. 综合逮捕夹具换用独立健康Enemy，保留真实威慑/投降/铐捕与人数；不复用前面已交战的敌人、不强塞投降状态。
5. 换弹测量改为追踪腰射时实际位于屏内的同一批网格中心，并逐枪断言采样非空；M870原最低点在720高画面外约1764px，不能拿离屏枪托移动当可见枪身丢失。仍保留120px下移、25px枪口下垂、40px枪口/瞄具边界门槛。临时夹断最低点方案未作为最终判据。旧失败808/1和探针保留。

## 失败链与输入可信度
- `diagnostics/`包含恢复依赖不完整、共享入口对照、兼容迁移808/1、旧UI22/18、队友初失败与修复中失败、loadout错误FOV夹具34/2等记录。
- 首次扩展V4换弹1001/7且3脚本错误，因为恢复工程缺少仓库`docs/qa/fps-hands-reload/gates.json`，不是改阈值修复。按main blob `18d137d7434098a1b356fbfec4e12fbbdc4c6e3d`恢复原文件后4172/0；失败原始summary未覆写。
- 本地为恢复工程，不是独立完整Git检出。8个改动共享文件逐一与远端分支Git blob一致；新增文件可用完整PR patch核对，截断的大资产不据此宣称核对完成；精确输入见source-sha256.json。旧入口对照只回退入口，不代表干净完整main。
- 证据画廊在1280/390宽实际浏览器中12图均载入、无横向溢出（gallery-check.json）。12张新图为实际菜单/预览渲染；最终总览已复核，390/320窄屏单独检查。旧批次11张证据原样保留，不冒称本次重新拍摄的正式Player完整战斗。

## 复现
```sh
python tools/check_motel_mission.py --godot /path/to/official-4.7.2 --with-regression --output /outside/project/motel
python tests/run_regression.py --godot /path/to/official-4.7.2 --no-import --suites verify buddy fps_state fps_pose fps_director fps_hand_action fps_fx fps_hurt fps_refiner fps_reload_v4 fps_motion_clock fps_feel fps_gdq --output /outside/project/extended
```
先完成官方4.7.2导入；源码项目需保留docs下的换弹门禁数据。运行原游戏主菜单左侧「夜栖旅馆 · 双环行动」，或`scenes/dev/motel_ring_select.tscn`。

## 尚未签收
真人四模式完整交战、交火下人质护送/队友协作、最终美术、Windows RTX4060笔记本性能/键鼠耳机体验未验收。16个紧凑卫生间面积警告保留；其他人物严格布娃娃/CPU尖峰门槛未被本次关闭。完成本轮代码收尾和合并，不等于完整游戏成品验收。回退采用普通revert；合并提交回退须使用正确主线parent，不强推历史。
