# Villa Breach · A–D 复测与 Windows 内部试玩版

2026-12-29，工作分支 `work/cqb-four-stages`。接手点 66e0924e，打包点 c888003a，之后仅调整测试和文档。Godot 4.7.2.stable.official.ed1daf0bf，Linux x86-64，无窗口，独立测试档，CQB_TELEMETRY=0。所有数量均为各自测试内的断言，多个套件存在重叠。未作发布或合并决定。

## A　商场

- 原连续行走测试 117 通过、1 失败。弹药框的父控件自带 18 像素偏移，原右边界 1288。局部 X 调为 984 后右边界 1262，保留 18 像素余量。
- 连续行走支持 `--book-first` 和 `--buddy`。两种顺序各跑过单人和双人组合，每次 122 项。最终复测双人 3F 优先 190.40 m，单人 B1 优先 190.22 m。玩家按路径连续移动，通过第一人称射线交互取证并回南门。这个场景会开门和移除敌人，AI 全程跟队距离没有作为通过条件。
- 正式阵容流程单独验证了空手、投降未铐、两种取证顺序、结算、每日和普通记录独立、门牌与门楣的接触，以及从 9 个指定眼位到标牌中心的碰撞射线。每次 63 项。该夹具直接设置角色位置和状态。不能由此判断标牌实际可读性。玩家及搭档上下楼各 12 项，菜单 19 项，交战 16 项。
- 结算新增 `last_surrender_s`，只累计最后一名目标处于投降状态的未暂停时段。先加测试时 62 通过、1 失败，接上计时后通过。总时间扣掉这一段仍可能包含寻找、移动或交战，不能直接推断堵路。

## B　动作和 AI

阶段测试 18 组 112288 项，覆盖 AK、AR、M870、状态机、姿态、手部、射击、换弹、动作时钟和搭档。交战额外验证命中、受压、投降、上铐后的动作所有权。实测导航路径上用受控阻塞输入触发一次让路，下一帧不会重启。测试还检查了真实开门后的动作、探头、倒地音频事件，未按画面证据调整动作曲线。最后一轮独立回归选跑 16 组 84841 项，含编译、菜单、基础、开局、跨图画质和武器，9 条警告，0 引擎错误。没有跑全部玩法长局。

## C　性能

比较 6f2033e0 与 776b507f。标准单人、种子 90123、固定 60 Hz，每阶段 90 帧，每版 3 个新进程，报各统计量的三次中位数。计时以毫秒计。主视口 GPU 无有效样本。表内最大帧间隔是各轮最大值的中位数，单独计时的同步调用不在帧窗口内。

| 状态 | P50 前 → 后 | P95 前 → 后 | 最大帧间隔前 → 后 |
| --- | ---: | ---: | ---: |
| 空场 | 0.244 → 0.253 | 0.376 → 0.332 | 3.779 → 3.482 |
| 12 人入场 | 5.553 → 5.097 | 9.533 → 8.148 | 44.335 → 46.833 |
| 警戒 | 8.051 → 8.007 | 13.032 → 12.409 | 18.818 → 14.644 |
| 8 人倒地后 | 8.384 → 8.143 | 13.858 → 13.677 | 18.287 → 19.486 |

| 同步调用 | 前 | 后 |
| --- | ---: | ---: |
| 首批生成 | 1564.636 | 884.507 |
| 其中玩家装配 | 842.818 | 503.468 |
| 其中敌人装配 | 701.229 | 363.568 |
| 建图与生成两段之和 | 4243.944 | 3339.209 |
| 8 人同帧交接 | 31.727 | 33.985 |
| 其中物理初始化 | 12.466 | 15.174 |
| 其中武器落地 | 13.746 | 12.765 |

首批生成三次为 1564.636、1532.563、1663.944 → 982.865、863.209、884.507。8 人交接三次为 31.091、32.410、31.727 → 45.766、30.241、33.985。样本很少且受调度影响，不能宣称交接尖峰或实际 FPS 改善。建图与生成之和按每轮相加后取中位数，不含引擎启动及基准空场窗口。

- 先试过同步解码，单次阻塞达到 544 ms，已放弃。首次工作线程实现使用了当前引擎不存在的检查函数，编译失败并超时，修正后完成三轮。现在线程仅解码图像，主线程发布纹理。烘焙期间每帧最多预载一个模型或片段，烘焙完成后立即停止预载，生成后释放临时引用。每轮预载 24 项，单项峰值 17–32 ms。游戏参数 `--mall-cold` 关闭商场预载，材质共享实验开关仍独立。
- 仅在逐顶点检查确认全表面由同一骨骼以权重 1 驱动时使用批量坐标变换，其余使用原混合路径。武器顶点与法线 55 项，最大误差均为 0。945 帧逐骨对照 84 项，位置与角度最大误差均为 0，同帧命中框通过。材质共享开、关均跑过 G4/G5。死亡矩阵 48 组 624 项。8、16、24 人压力测试 63 项，物理交接批次为 29.78、74.57、110.89 ms，清理后残留引用均为 0。保留当帧死亡和命中判定。
- 后续优先分析物理初始化并在目标机复测。回退性能改动可单独撤回 776b507f，保留 6f2033e0 的计时。

## D　打包与遗留风险

- 从干净检出导入，首次字体缓存尚未建立，出现 10 条字体和主题错误。缓存生成后第二次及更新代码后的导入均为 0 错误。Windows 预设导出 x64 单文件。EXE SHA-256 为 `a2d102898a5af88db7e0dce242421930a7d57b27f9d67aa26b40989fc0b97aa1`。
- 提取 EXE 内嵌 PCK，8246 个条目均通过目录校验。测试、工具、文档和美术源目录均为 0 条目。保留实验室入口，含 scripts/lab 下 57 个和 scenes/dev 下 45 个条目。三款字体导入记录均在。检查商场 99 条、别墅 11 条复用来源清单，指纹匹配。试玩包附引擎、字体和第三方说明。155 条语音的清单提供了台词和音色信息，未找到完整公开再分发授权记录。历史素材也需逐项确认。
- Linux 发布模板加载同一 PCK，正常计时分别启动菜单、别墅、北仓、双环旅馆和商场，退出码均为 0，0 引擎错误。商场额外重跑也通过。菜单和主线以进程及日志为证，商场确认 12 人、北仓确认种子。Linux 发布模板不支持 --main-pack，改为同名旁置 PCK。早期基线包在固定帧率模式用较低 --quit-after 强制收尾，商场出现异常退出，未锁定根因。自动化应等构建完成。Windows 仍需测加载中退出。Wine 在初始化阶段失败，当前无显示和实际 GPU，未验证 Windows EXE 的原生运行。
- 北仓 47 项，从单人返回主菜单，双人再次部署，再通过暂停菜单重开，核对种子、同伴和暂停状态。两份旧格式测试存档分别验证旧 ar15 和 ar_longrail、旧难度和地图编号、战绩与配件，保存后重读各 14 项。没有接触真实玩家档。
- 商场旧测试仍等待废弃的独立菜单，分别超时和错误读取 build_finished。改查共享主菜单，首次复测误用 CanvasLayer 的可见性接口，修正后 F9 返回 5 项、命令行出击返回 11 项均通过。

## 复测入口

使用 Godot 4.7.2，独立用户目录，先设 CQB_TELEMETRY=0。自动化日志放到工程外。无窗口命令不替代 Windows Forward+ 实玩。

```powershell
godot --headless --editor --path . --import --quit
python tests/run_regression.py --no-import --output ../regress-ad --suites compile ui foundation mission_launch classroom_smoke tv_station_smoke launch_state program_guide graphics_settings graphics_maps fps_ak fps_ar fps_pose fps_director fps_hand_action m870_fps_arms
godot --headless --fixed-fps 60 --path . res://tests/mall_reset/walkthrough.tscn -- --buddy
godot --headless --fixed-fps 60 --path . res://tests/mall_reset/walkthrough.tscn -- --book-first
godot --headless --fixed-fps 60 --path . res://tests/mall_reset/release_flow.tscn -- --book-first --daily
godot --headless --fixed-fps 60 --path . res://tests/mall_reset/production_entry.tscn -- --mall
godot --headless --fixed-fps 60 --path . res://tests/mall_reset/scene_transition.tscn
godot --headless --fixed-fps 60 --path . res://tests/depot_reset/slot_redirect.tscn
godot --headless --fixed-fps 60 --path . res://tests/character_runtime_perf/motion_equivalence.tscn
godot --headless --fixed-fps 60 --path . res://tests/character_gameplay/production_prop_bake.tscn
godot --headless --fixed-fps 60 --path . res://tests/character_gameplay/production_death_matrix.tscn
godot --headless --fixed-fps 60 --path . res://tests/character_gameplay/production_death_stress.tscn
godot --fixed-fps 60 --path . res://tests/bench/mall_phases.tscn
godot --headless --path . --export-release Windows ../VillaBreach.exe
```

Windows 上按[交接计划](cqb-next-handoff-20261229.md)做两条路线的真实盲走和战斗、动作录屏、音频、目标显卡复测、存档回读。另测加载中退出，确认素材授权后再定公开范围。未合并 main。
