# 双环旅馆：最新 main 整合验收

## 最新有效检查点
源码 `707f38b455d27dc3b625d6ace86e4d0e68730c86`，基于 main `1e107095f0deba758487c6511c2e630b0669b7c4` 普通合并整合；不强推。保留 PR67 商场重制及弹壳修复、PR83 仓库美术、PR85 人物跳跃与现代武器断言。旅馆按钮与商场按钮同时存在，模态面板统一隐藏两入口。

**选定 7,463 项断言 / 0 失败**，旅馆240、基础回归440与扩展门禁详见三个 summary.json。另有跳跃17/0、商场入口11/0与Python运行器6/0，分别记录，不混入总数。商场专项用真实商场运行时，但返回别墅用--legacy-villa控制；本地缺少新版别墅完整资源，不宣称默认新版别墅返回通路验收。最新 main 的 verify.gd 原样采用现代四槽 FPS 契约，未用旧视觉夹具替代正式生产配置；WeaponManager 已恢复 main 原版，不增加可关闭 V4 的参数。

首次并发综合816/3在重开与后续伤亡记账阶段失败；独立重复816/0、随后串行整套结果见原始日志，不抹掉时序敏感风险。商场首次超时由恢复工程缺新版别墅资源/任务数据引起，诊断保留；未修改生产地图规避。

`../final-main/` 的7458/0与811旧视觉夹具属于旧输入历史，不作为本次整合结果。旧迁移/失败日志保留，不删除也不追改旧数字。源码精确SHA256见source-sha256.json。本地为恢复工程而非独立完整Git检出，不能宣称全仓库全套通过。GitHub check-runs接口403，未声称远端CI通过。

## 本次修改
选择页五尺寸适配、中文换行、44px按钮、键盘滚动可达和切场防重；旅馆专用跨楼层FOLLOW使用玩家实际位置，保留真实RVO、实体移动、独立射击和门恢复。真实默认四槽武器/ADS/实际耗弹测试34项，连续实体队友六路点测试10项。旧队友基线偶发，旧实现最后一次也能通过，不宣称所有卡点根治。截图工具自动创建输出目录并检查PNG保存错误。

## 真实渲染与限制
visual-review.html为整合后12张真实Godot4.7.2 Compatibility / Mesa llvmpipe预览，不是AI效果图。主菜单含旅馆和商场双入口，选择页含390/320窄窗口。前两次取证的目录缺失与双实例鼠标抓取NO GRAB错误作为诊断保留；单实例最终取证12张完成、无引擎错误，VSync不支持警告保留。FPS director故意拒绝假视图产生1条fallback警告；fps_feel首次结构测试200/0但退出时报告12个ObjectDB泄漏，串行复跑200/0无此警告；其偶发退出泄漏风险保留，不声称根治或全仓库无警告。

真人四模式完整实战、交火下护送/协作、最终美术、Windows RTX4060性能与键鼠耳机体验未签收。16个紧凑卫生间面积警告保留；其他模块严格物理/CPU门槛未自动关闭。合并代码不等于完整游戏成品验收。

## 复现
使用官方Godot4.7.2先导入，然后运行：
```
python tools/check_motel_mission.py --godot /path/to/godot --with-regression --output /outside/project/motel
python tests/run_regression.py --godot /path/to/godot --no-import --suites verify buddy fps_state fps_pose fps_director fps_hand_action fps_fx fps_hurt fps_refiner fps_reload_v4 fps_motion_clock fps_feel fps_gdq --output /outside/project/extended
```
入口：原主菜单左侧「夜栖旅馆 · 双环行动」或scenes/dev/motel_ring_select.tscn。保留docs下原换弹门禁数据。回退使用普通revert，不覆盖main历史。
