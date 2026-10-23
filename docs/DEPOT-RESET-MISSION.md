# 北仓重置：完整任务接入

## 入口与隔离

在原仓库根目录运行：

```sh
python tools/depot_reset/launch_mission.py --godot /path/to/Godot
```

脚本先复制到独立目录，再启动 `scenes/dev/depot_reset_mission.tscn`。原项目设置、默认地图、原版生涯文件均不变。独立生涯目录为 `VillaBreachDepotResetLab`。未通过隔离配置检查的直接启动会拒绝运行。

## 任务闭环

- 原版 Player、Buddy、Enemy、Hostage、Door、Evidence 和 FPS 武器，不用代理胶囊替代。
- 制服全部嫌犯（击毙或上铐）；投降但未上铐不算完成。
- 收集三处物证。
- 解救两名人质，使用原版导航与门交互真正护送到西南撤离区。只割带不算撤离；八米牵引半径仍然生效。档案室有锁，必须先破门。
- 玩家也返回西南撤离圈才判胜。
- 原版 GameManager 统计、失败分支、慢动作与 ResultsScreen；原版 HUD、PostFX、暂停、键位设置、重新部署、退出。
- 到达事件按人质身份去重。任务结算暂停世界，结算按钮仍可使用。
- S/A/B 初始时间线为 480/660/900 秒，仅独立测试评级；尚未由真人实玩校准。不继承旧仓库的短时间线。

## 验证边界

R17 已通过官方 Godot 4.7.2 导入与十秒完整任务启动。自动合同另测联合目标的缺项不判胜、真实证据/上铐事件及原版平民导航护送。脚本化动作不等于玩家手动操作或战斗平衡验收。GPU 与最终美术验收不能由 headless 结果替代。

```sh
python tools/depot_reset/run_mission_check.py --project /isolated/fixture --godot /path/to/Godot --output /new/report
```

当前默认仓库地图没有被切换；待真实通行、护送、回归与画面检查完成后再做切换决定。
