# G1 Windows 构建与 4060 实机测量（2026-10-25）

按 `docs/release/WINDOWS-PLAYTEST.md` 契约执行的第一轮真实构建与目标机测量。
**本轮性质：exported + runtime_measured（自动开局负载）；朋友盲测（G2）与
交火/投掷/布娃娃压力样本未做，不冒充发布验收。**

## 构建

- 工具：`tools/release/build_windows.py`（失败关闭契约），官方 Godot 4.7.2 stable
  + 官方导出模板（tpz 逐文件解包，SHA256 入 manifest）
- 源修订：`22057621`（本地 main，含影子预算/D2 推广切片）
- 结果：`status: exported_not_runtime_tested`，import/export 双步骤 exit 0、
  0 引擎错误；产物 `build/game/VillaBreach.exe`（内嵌 PCK）
- 输出：`F:\Dev\Projects\game-lab\_scratch\g1-build-20261025c\`（工程外）
- 备注：build 脚本的模板预检走 XDG_DATA_HOME（Linux 沙箱口径），Windows 上
  Godot 只认 `%APPDATA%\Godot\export_templates\4.7.2.stable\`——模板需装到
  该标准位置（等同编辑器"管理导出模板"），这是本机独有的坑，已记入记忆。

## 4060 实机测量（RTX 4060 Laptop GPU，本机，Vulkan Forward+）

固定条件：`--seed=20261024 --mission=0 --variant=0`（钉死布点/图/时段），
自动开局（--auto），完整导入别墅（5819 节点/2965 网格/45 灯/约 980-1140 万
三角形/39235 draw 峰），含影子预算（最近 4 盏投影）与 M870 生产路由。

| 场景 | 帧均值 | <16.7ms 帧占比 | GPU 利用率 |
| --- | --- | --- | --- |
| 720p 窗口（项目默认） | 10.3-10.7ms（≈95 FPS） | 99% | ~15-38% |
| **1080p 原生全屏** | **10.9-11.5ms（≈90 FPS）** | **100%** | 67%（显存 1.6GB） |

- 进图首帧尖峰 ~144-150ms（shader/管线编译，进入瞬间一次）。
- 总规划目标「1080p 原生稳定 60FPS」：**达成并有余量**（均值 90 FPS、无帧 ≥33ms）。
- 对照：同一负载在影子预算关闭时约 100ms/帧（见 `a6fb938c` 提交说明）——
  影子预算是本成绩的直接来源。
- 真实听感/键鼠手感/长时间局/交火与投掷压力样本：**未测**，按契约另列
  （人工盲测属 G2）。

## 边界

- `runtime_acceptance: not_assessed` 的自动档已被本轮部分覆盖（真实 exe 冷启动
  + 实机帧时间），但存档退出重进、分辨率切换、按键重映射未跑。
- G2 盲测需要陌生玩家，不在本轮。
