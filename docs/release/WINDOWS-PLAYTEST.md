# Windows 试玩构建契约

## 本次交付边界

已加入 Windows Desktop x86_64 内嵌 PCK preset，保留原 Web preset；提供失败关闭的构建脚本和测试。2026-11-25 本机已具备完整私仓工程、资产与官方 4.7.2 Windows 模板；实际导出与导出包启动结果见下方「已执行证据」。构建成功仍不等于 4060 性能、画面或朋友验收。

## 完整检出后的命令

使用官方 Godot 4.7.2 stable 和完全匹配的 Windows 导出模板。先在完整工程跑项目规定的 compile/UI/verify/ops/buddy 等影响面回归并解决失败；本脚本不替代这些游戏测试。模板通过官方来源安装，脚本不自动下载、不索取凭据。

```bash
python tools/release/build_windows.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --project /path/to/clean/cqb-villa-breach --templates /path/to/4.7.2.stable --output /outside/project/fresh-attempt
python -m unittest discover -s tests/tools -p 'test_windows_build.py' -v
```

输出目录必须在工程外且为空；源必须是完整、干净Git检出。导入生成/改变UID需先正常提交再重跑，不能丢弃或强推。日志及user数据放工程外。失败写`build-manifest.json`，非零退出；引擎错误即使退出0也拒绝。导入/导出超时均拒绝。检查导出exe的AMD64 PE32+与内嵌Godot PCK头尾，保留所有导出依赖并记录SHA256，确认导出前后同一干净修订。只支持本契约的未签名内嵌PCK包，未来签名要改协议而非绕门禁。

成功仅标记`exported_not_runtime_tested`，不是“全部通过”。Windows目标机另验收：冷启动、分辨率与输入、首局到结算重开、存档退出重进、4060笔记本目标负载实测、无开发工具陌生玩家完成任务。记录硬件/驱动/分辨率/场景/时长/帧耗，保留崩溃和错误日志。游戏测试、性能和朋友结果未做时继续`not_assessed`。

## 已执行证据

- Windows 构建工具专项 18 个单测：16 通过、2 因本机无创建符号链接权限跳过；缺失/损坏/超时/引擎错误等硬门禁均执行。
- 官方 Godot 原生 ConfigFile 已验证 Web / Linux / Windows preset；Windows 为 x86_64 内嵌 PCK。
- 全部 `tests/tools` 214 个单测另有 5 个既有错误：3 个缺 `docs/qa/fps-hands-feel/thumb-edge-boundary.json`，2 个既有 art 源指纹不匹配；相关文件本轮未改，不把专项构建工具通过写成全部工具通过。

### 2026-11-25 实际导出与启动冒烟

- 源修订：`83655d9f39a5df4936947ff836b04297ecf4d83e`；引擎：`4.7.2.stable.official.ed1daf0bf`。
- 输出：`F:\Dev\Projects\game-lab\_scratch\release\cqb-windows-20261125\game\VillaBreach.exe`。
- 导入 13.48s / 0 引擎错误；导出 64.31s / 0 引擎错误；官方 debug/release 模板 SHA256 已写入 `build-manifest.json`。
- 产物：316,515,480 字节，AMD64 PE32+，内嵌 PCK；SHA256 `5a12f51e17138d5be381232982995230a1fe90713508fb042b4aaf6721f8ed08`。
- 隔离 `APPDATA` 后以 `--headless --quit-after 180` 启动，退出码 0，日志无 `SCRIPT ERROR` / `ERROR:`，见 `runtime-startup.log`。
- 边界：只证明导出包能启动到主菜单；完整首局、存档退出重进、分辨率/输入、4060 长时帧率与陌生玩家验收仍为 `not_assessed`。

模板路径说明：Linux默认查找原XDG_DATA_HOME（或~/.local/share）下godot/export_templates/4.7.2.stable，也可显式`--templates`。因日志/存档隔离改变XDG_DATA_HOME，脚本会预检并复制官方Windows debug/release x86_64模板到隔离目录、记录SHA256，避免模板被隔离后找不到。模板单测使用合成文件，不是实际Windows导出。