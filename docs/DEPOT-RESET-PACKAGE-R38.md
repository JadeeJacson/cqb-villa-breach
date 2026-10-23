# 北仓 R38 独立运行包

- 文件：`NorthDepotReset-Windows-r38.zip`
- 字节数：107937967
- SHA256：`d1c4b2a62f1b506c99a47ba6f8aac1ab9ade3c20749616f934a95763084bd432`
- 逐文件校验：492 个清单条目全部匹配；压缩包额外只包含清单本身，无未列出的文件、无导入缓存或用户生涯数据。
- 源码检查点：`d0ffc092022eb417345a108b3dbedf869a64d7a3`。
- 入口：解压后双击 `START-DEPOT.bat`；包含官方 Windows 64 位 Godot 4.7.2，首次启动先导入；遇到非零退出或导入 ERROR 停止。
- 包中默认场景是正式 `depot_reset_mission.tscn`，不是空间漫游预览；GL Compatibility 为运行包默认渲染器。

## 运行证据边界

完整八阶段功能回归见 `docs/qa/depot-reset/r38/`。最终包逐文件校验见 `docs/qa/depot-reset/package-r40/archive-report.json`。从最终 ZIP 冷解压后、使用包内实际项目设置、由外部官方同版 Linux 引擎进行导入和默认入口启动，原始日志与退出码见同目录。

这证明了包内任务源与资源能冷导入和运行；不是在 Linux 上执行 Windows exe，也不是 Windows 主机或目标显卡验收。正式代码分支保留原默认地图和生涯不变，此包是独立可玩任务候选。没有把它标成完整游戏最终发布。
