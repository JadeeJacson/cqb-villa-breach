# Windows 试玩构建契约

## 本次交付边界

已加入 Windows Desktop x86_64 内嵌 PCK preset，保留原 Web preset；提供失败关闭的构建脚本和测试。这不是已经生成的 Windows 游戏包，也不是4060性能、画面或朋友验收。当前机器只有经 Git blob 校验的部分文本，缺完整私仓工程、资产和Windows模板；构建预检明确失败，不以零退出码或旧exe冒充成功。

## 完整检出后的命令

使用官方 Godot 4.7.2 stable 和完全匹配的 Windows 导出模板。先在完整工程跑项目规定的 compile/UI/verify/ops/buddy 等影响面回归并解决失败；本脚本不替代这些游戏测试。模板通过官方来源安装，脚本不自动下载、不索取凭据。

```bash
python tools/release/build_windows.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --project /path/to/clean/cqb-villa-breach --templates /path/to/4.7.2.stable --output /outside/project/fresh-attempt
python -m unittest discover -s tests/tools -p 'test_windows_build.py' -v
```

输出目录必须在工程外且为空；源必须是完整、干净Git检出。导入生成/改变UID需先正常提交再重跑，不能丢弃或强推。日志及user数据放工程外。失败写`build-manifest.json`，非零退出；引擎错误即使退出0也拒绝。导入/导出超时均拒绝。检查导出exe的AMD64 PE32+与内嵌Godot PCK头尾，保留所有导出依赖并记录SHA256，确认导出前后同一干净修订。只支持本契约的未签名内嵌PCK包，未来签名要改协议而非绕门禁。

成功仅标记`exported_not_runtime_tested`，不是“全部通过”。Windows目标机另验收：冷启动、分辨率与输入、首局到结算重开、存档退出重进、4060笔记本目标负载实测、无开发工具陌生玩家完成任务。记录硬件/驱动/分辨率/场景/时长/帧耗，保留崩溃和错误日志。游戏测试、性能和朋友结果未做时继续`not_assessed`。

## 已执行证据

- 构建工具13个Python单测通过；PE数据是合成测试头，不是可运行游戏。
- 官方Godot原生ConfigFile成功解析Web及Windows配置并验证平台/架构/PCK项；不是调用导出器。
- 本机部分文本目录的真实构建尝试：`project.godot missing`失败，未产生游戏exe。
- 原生配置测试初次夹具因Variant类型推断失败，改成显式bool后重跑通过；不隐瞒初次错误，也不归因游戏源代码。

原始输出见`docs/qa/cqb-execution-20261023/windows-*`。下一关是恢复完整工程和模板，而不是宣称Windows完成。

模板路径说明：Linux默认查找原XDG_DATA_HOME（或~/.local/share）下godot/export_templates/4.7.2.stable，也可显式--templates。因日志/存档隔离改变XDG_DATA_HOME，脚本会预检并复制官方Windows debug/release x86_64模板到隔离目录、记录SHA256，避免模板被隔离后找不到。新增3个模板隔离门禁单测，本轮工具单测总计46通过。模板单测使用合成文件，不是实际Windows导出。
