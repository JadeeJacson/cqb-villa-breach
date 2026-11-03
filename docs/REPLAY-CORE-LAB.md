# 回放核心与可操作实验室（H5 / P06–P07）

状态：独立模块与实验室功能完成；不默认录制、不改变原游戏入口/存档。（2026-11-03 对齐：生产整局回放已由 P29 战术复盘接管——默认 tactical 代、整局后台写盘与自由视角均已落地，见 TACTICAL-REPLAY.md；本文只管核心层与实验室本身，早年「生产整合未完成」的表述不再成立。）

## 观察入口

Windows完整仓库里设置`GODOT_EXE`为官方Godot4.7.2路径，运行`start-replay-core-lab.bat`；或者直接运行：

```bash
/path/to/godot4.7.2 --path /path/to/cqb-villa-breach res://scenes/labs/replay_core_lab.tscn
```

这不是Windows导出的exe；.bat仅静态审阅，Windows上尚未运行。场景可由下面runner复制到无游戏依赖的最小工程实测。

## 可以操作什么

六个视觉胶囊木偶在无碰撞/AI/导航的合成场景移动，红色地面marker展示持久状态。数据按30Hz录制12秒，只显示最后8秒，隐藏前置关键帧仍用于恢复：

- PLAY/PAUSE：顺播，结束再按PLAY从可见起点开始。
- RESTART：暂停并回可见起点；速度选择保持。
- - FRAME / + FRAME：跳到真实记录的前/后采样，不靠累加33333微秒近似；不能进入隐藏关键帧时间。
- 时间轴拖动：暂停、seek并重建持久marker，不重放瞬态事件。
- 0.25x、0.5x、1x、2x、4x：真实播放器速度。
- SAVE / LOAD：显式保存/读取`user://replays/lab.vbreplay`；加载成功重置速度1x/暂停；损坏/异种地图adapter文件拒绝并保留当前播放。此实验室只接受`map=replay-lab`的演示数据；marker解码仅固定12字节三float，拒绝非有限值，不把opaque payload执行为对象或脚本。

支持的最小窗口960×640已用真实原生GUI布局验过，文本/按钮无溢出/重叠。胶囊不是生产角色模型，红点不是正式血迹；这个入口是开发实验室，不是用假战斗替代真实教程或任务。

## 重建与实测

```bash
# 原生导入、完整核心、实际实验室场景（headless）
python tests/replay/run_isolated.py --godot /path/to/godot4.7.2 --output /outside/source/fresh
# 加真实X11/软件GL截图，需要系统xvfb-run、libXcursor和Mesa
python tests/replay/run_isolated.py --godot /path/to/godot4.7.2 --output /outside/source/fresh-visual --render
python -m unittest discover -s tests/tools -v
```

本轮官方4.7.2实测：核心10153/0、原生实验室39/0、实际图形41/0、全部工具门禁58单测通过。GUI测试前两次播放/暂停走真实Viewport鼠标事件分发，其余操作走实际按钮/滑块/选择控件信号；不是手动Windows试玩。图形为Xvfb + llvmpipe + Compatibility + Dummy音频，保留1个V-Sync warning、0引擎错误。不能证明4060 FPS/真实听感/玩家手感。

QA与全部失败尝试：`docs/qa/replay-core/README.md`。本片将原生截图以明确命名的base64文本存储并附SHA256，避免通过文本提交接口冒充二进制图片；README提供还原命令。没有提交缓存、存档、生成的回放、引擎或认证信息。

## 下一生产门槛

真实Player/Enemy/Buddy/门/骨架采样适配、关键事件订阅、死亡冻结/回放入口、正式模型动画与声画隔离，必须在完整工程补接并实际测；core的opaque payload不会自动完成这些。30对象合成采样均值约0.26ms但峰值约1.85ms，尚未达每帧0.3ms目标；没有15分钟整局文件/后台写盘验收。现有A–G发布红项不因实验室变绿销账。

（2026-11-03 对齐：本节是实验室当年的生产门槛清单，其中「生产对象接入 / 整局文件 / 后台写盘」已由 P29 战术复盘在主干结清，采样路线也换成 tactical 代的 20Hz 语义快照；本节保留作历史边界，不再是待办。）


## P08 时间精度修复（后续打磨）

播放器按百万分之一倍率的定点余数累积时间，避免逐帧round导致慢速播放随帧划分漂移；pause保留余数，seek/load清余数，变速不回算已累积时间，set_speed精度显式1ppm。文件schema仍V1且未改采样率/量化容差。

`bounds()`现返回64位int字段Dictionary：`{"start_us": ..., "end_us": ...}`，调用方请用这两个命名键，不再读`.x/.y`。原Vector2i分量是32位，会在约35.8分钟的运行时间后溢出；1小时偏移专项已覆盖。项目内三处lab调用已一并更新。未接生产模块，未悄悄保留错误的旧返回类型。

专项39检查从17失败到0，核心10153/0、场景39/0、实际图形41/0（1个V-Sync warning）关联回归通过。真实生产接入和目标性能原有边界不变；详见`docs/qa/replay-polish/README.md`。


## P09–P10 最新打磨与操作

- 采样清理按下一个真实关键帧到期调度，身份校验使用缓存native正则；仍保留原始数据与校验。配对基准及全部36000个样本见replay-polish QA；峰值仍超过0.3ms，不签目标机性能通过。
- Space播放/暂停，Left/Right逐采样，Home回可见起点；Ctrl/Meta+S保存、Ctrl/Meta+O读取。不重复处理按键echo，不修改全局键位；Save按钮聚焦时Space也只切换播放。
- RECOVER INTERRUPTED SAVE是显式诊断恢复入口：先完整验证同路径.tmp，目标缺失可提升；目标损坏先保留为.corrupt；有效目标、已有备份、非法临时文件或目录目标一律拒绝覆盖并保留现场。不自动恢复、不代替备份。适用受信任单进程目录；无并发锁或掉电fsync保证。
- 最新同源码回归：核心10153、契约289、精度39、恢复17、快捷10、实际场景46、原生图形48项，均0失败/0引擎错误；工具59通过。图形保留1个V-Sync warning。P06–P08上文数字是各历史阶段，不是当前累计数。
- 原生截图与红绿失败证据见`docs/qa/replay-polish/README.md`。生产接入与Windows实机边界不变。
