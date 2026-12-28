# F5 · 独立美术一键验收套件

将 F1 的饰面集验收与近/远人物、空手表面、原创展品表面归为同一入口。只打开独立展台，不运行正式游戏、关卡、角色控制或游戏物理。**验证重点不是声称所有美术已接入正式游戏，而是用一次命令收集能够实际复查的画面和指标。**

## 输入与一次运行

当前 PR #91 分支根目录中，已经下载的 D5、E5、E9、F3、F4 ZIP 放入同一个文件夹，保留原文件名；**不用解压**。

- CQB-D-stage-verified-art-assets.zip
- CQB-E5-unified-near-art-add-on.zip
- CQB-E9-complete-finish-collection.zip
- CQB-F3-cloth-hand-art.zip
- CQB-F4-enamel-collectible-art.zip

入口只读精确允许的 10 个固定 GLB 和 E9 的 33 个共享文件，逐 SHA-256、ZIP 长度及重复成员校验，复制到隔离临时工程；不会解压其他文件，也不会覆盖 repo。F2 复用 E5 源素材。Python 标准库，无新依赖。使用项目已指定的官方 Godot 4.7.2 console executable。若已正确解包至分支目录，可省略 `--packs-dir`。

Windows PowerShell（按实际 Godot 路径替换；输出路径须不存在）：

```powershell
python tools/art_acceptance_suite/run.py --godot "F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe" --out artifacts/art-acceptance-native --packs-dir "C:\Users\你的用户名\Downloads" --power-note "电源模式/插电/驱动限帧实际设置"
```

默认分辨率 1280×720、每进程预热 5 秒、采样 12 秒。运行窗口勿最小化，保持同样电源、分辨率及驱动设置。默认 F1 ABBA 两组计时，其他每组只做一次 A/B 计时对，约数分钟，`--repeat` 为后三组再加反序 BA（不冒充自动独立统计结论）。所有截图和计时分在独立进程；每个进程有隔离配置，本地原工程设置不改。

|独立组|A/B 固定艺术状态|截图与对比|
|---|---|---|
|finish|sage，高/低，F4 纹理复用关闭|四件饰面/家具，实际 F1 固定摄影棚|
|body|near_art / conservative_far，Idle 0.8 s，同全身机位|47,214 / 38,315 三角形|
|hands|细皮肤 / F3 布质表面，OpenHandsLift 0.8 s，同 graphite 衣袖|10,620 / 10,620 三角形，不声称两种外观等价|
|collectible|高/低，F4 独立展台、3.0 s 新装饰物旋转及普通抬手 1s 姿态|7,520 / 1,160 三角形（只计展品，不计原手部和展台）|

## 输出与判定

`summary.json` 记录套件是否完成数据收集、原生 GPU 数据是否完整；`inputs.json` 记录 SHA-256。F1 `finish/` 保持原结果结构；后三组 `character-art/` 每个执行目录保留真实引擎日志、原始 JSON 或 PNG，`character-timing-summary.csv` 记录墙钟 p50/p95/p99、平均 FPS、有效 viewport GPU/渲染 CPU 时间及实际可见 draw calls/primitives。引擎内存 monitor 仅估计，不是 GPU 驱动实际进程显存。

- 须 Godot 4.7.2 官方哈希、非 headless、Forward+、实际集成/独立 GPU adapter 类型且非软件适配器、当前 RenderingDevice 等均满足才允许 native 模式。所有组与 F1 实际 adapter/renderer/分辨率/限帧设置相同，组内相机和普通姿态固定。
- native GPU 时间正值才纳入，少一帧即相应分位数标空并记录有效样本；默认零/缺失不能替作 GPU 成绩。GPU 时间只是当前 viewport，墙钟为相邻 frame_post_draw 时刻，不是系统总 GPU 时间；不用影片或 fixed-FPS 模式。
- `native_data_collected_visual_review_pending` 仅表示原始数据收集完成，不是视觉或性能达标。必须看实际 PNG、对照帧时间、确认外观质量和本机环境；真实游戏/正式角色未验证。
- `--smoke` 只做每组两档实际独立加载，不出截图或任何 native 性能数据。缺资产/hash 不符直接停止；用户可解包正确文件再重试。Native 设备不可用直接报未测，不收集伪数据。

## 云端真实验证

官方 4.7.2，43 个实际资产完整 hash（10 GLB + 33 shared files），8 个真实 headless 独立档运行、全部真实几何数命中、无引擎 ERROR/WARNING；F4 已有实际 47/47、F3 已有 58/58、F2 已有 149/149，**不重复把历史合同相加称作新增收益**。故意 headless 启动新 probe 的 native timing 实际返回退出码 3，GPU、墙钟、PNG 均为 null/无。另 12 项合成数据及ZIP成员 validator 测试是测试验证器，不是硬件测量。

本云端无 DISPLAY / /dev/dri，未实际测原生 Forward+ 截图、GPU 时间、显存、Windows 和正式游戏。下一步推荐有实际 GPU 可用时只运行这一个统一入口，不用逐件人工试测。

[证据](f5-evidence.json)
