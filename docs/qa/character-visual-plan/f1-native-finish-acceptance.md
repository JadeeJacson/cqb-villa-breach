# F1 · 独立饰面原生验收入口

目标：把 E9 的四件独立美术样品变成一次可重复的原生画面与资源预算验收，而不是逐件人工跑。保留 E10 F4 默认关闭，固定 sage 配色、灯光、正交相机和画布；不加载正式游戏场景。

## 一次运行

在 PR #91 分支根目录，只解压已交付 E9 ZIP 的 `artifacts/finish_collection/` 到对应目录。不覆盖最新脚本。Python 标准库即可，Godot 使用项目原指定 4.7.2 官方版。

Windows PowerShell 示例；先用实际安装路径替换参数，输出目录必须尚不存在：

```powershell
python tools/finish_art_acceptance/run.py --godot "F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe" --out artifacts/finish-acceptance-native --power-note "记录实际插电/电源模式及驱动限帧"
```

默认 1280×720、每进程预热 5 秒、计时 12 秒。不要最小化运行窗口，保持相同分辨率、驱动限帧、电源模式；可用 `--width --height --warmup --seconds` 自定义，但不得混用不同配置比较。运行仅临时隔离工程，原 project.godot、正式资源/控制不修改。

先做两独立进程高/低 PNG，再高低低高四独立进程记录预热后的帧时间。每个进程独立用户配置，截图与计时不重叠；不使用 movie/fixed-FPS。原始数据分别保存在每个目录的 `result.json`、`engine.log`，前两目录另有 PNG；总表 `timing-summary.csv`、`summary.json`，输入及 SHA-256 在 `inputs.json`，记录可获得的 Git revision。每档保持 19 mesh groups，高 19,152 / 低 4,296 三角形（独立四物件，不含台和地面）。

- wall_ms 是 frame_post_draw 相邻回调墙钟时间，p50/p95/p99 及平均 FPS；不可解释为纯 GPU 推理或 GPU 执行时间。
- viewport_gpu_ms 和 viewport_render_cpu_ms 来自 Godot RenderingServer 对当前 viewport 的可选测量，计时进程先开启测量。只有每帧有效正值才报相应分位数；缺失不等于零；样本数单列。不是整帧所有 CPU 操作或所有 GPU viewport 的总和。
- visible render info 分别记录可见 draw calls / primitives；Godot memory monitor 是引擎估计，非显卡驱动实际进程 VRAM。默认不测 F4，因为 E10 已发现同步切换更慢。
- 所有进程使用完全相同的脚本和 33 个共享资源精确 SHA-256；检测实际非 headless、Forward+、RenderingDevice、集成/独立 GPU 类型及非明显软件 adapter。检测失败立即停止，不生成成功汇总。最终状态 `native_data_collected_visual_review_pending` 只代表收集到数据，**不是视觉通过**，需看实际图和真实帧时间。
- [RenderingServer 4.7 文档](https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-gpu)：先启用 viewport timing，未启用返回 0；[命令行文档](https://docs.godotengine.org/en/4.7/tutorials/editor/command_line_tutorial.html)：固定帧率/影片捕获影响墙钟计时。本入口不采用它们。

## 云端真实验证及限制

```sh
python tools/finish_art_acceptance/run.py --godot <Godot-4.7.2> --out <new-folder> --smoke
cd tools/finish_art_acceptance
python -m unittest -v test_run.py
```

2026-12-28 在干净隔离工程，使用官方 4.7.2 ed1daf0bf，从 E9 ZIP 的 33 个真实共享资源运行两个 headless 独立实例，精确测到高/低 19,152/4,296 三角形、19 组、相同相机、sage、F4 off，无引擎错误/警告。另故意在 headless 请求 native timing，真实拒绝退出码 3、无 frame/GPU/PNG 数据；Python 11 项数据校验测试是合成 fixture，不是硬件成绩。见 [F1 证据](f1-evidence.json)。

本云端没有 DISPLAY 或 /dev/dri，故原生图、显卡时间、实际物理显存、Windows 执行、全游戏与正式角色/地图接入仍未测。不用 headless 的帧率称为 GPU 成绩。
