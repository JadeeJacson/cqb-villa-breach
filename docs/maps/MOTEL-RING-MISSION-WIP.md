# 旅馆重制 · 正式游戏适配 WIP

本检查点新增独立 `scenes/dev/motel_ring_mission.tscn`，不改变默认场景、任务表、旧旅馆或存档。
使用现有 main 流程、Player、Enemy/Buddy 生产子类、Door、人质、物证、导演与结算界面。
**适配代码已备份；目前尚未通过正式运行门禁，不得当作游戏完成。**

- main 只增加 scene-owned `mission_builder` metadata 覆写；无覆写时完全沿用已有 runtime_builder。
- 共用结构/家具/灯光，正式入口不创建预览胶囊或预览 UI。
- 38 扇正式 Door 代替 SiteDoor，保留已有开缝/推拉/破门/AI 接口。
- NavigationRegion 在 mesh/map 赋值之前调用已有 configure_navigation_region，并按原契约等待区域归属与查询就绪。
- 任一关键任务脚点占用、错区域或水平吸附超过 5cm 时拒绝刷人，不挪角色、不缩胶囊、不回退旧图。
- 两层嫌犯、人质、三份物证，四玩法配置；清剿需回前场撤离。评分时限暂沿用旧图，未校准。

## 打开与回退
Godot 4.7.2 打开上述新场景后 F6。参数 `--motel-op=0..3` 选清剿/救援/守点/突袭。旧主场景与旅馆选择仍加载旧图。
如需回退适配：普通 revert 本检查点；保留前一 furnished preview 检查点可用。不要 force-push。

## 下一步门槛
补齐本地正式工程依赖后实际跑 tests/*.tscn（真实 autoload），检查原生导航/生产门/角色路径/真实目标撤离；完整任务、交火平衡、长廊/中庭遮蔽、空间打磨和 Windows 性能仍未验。
