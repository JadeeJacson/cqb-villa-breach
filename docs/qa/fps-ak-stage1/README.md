# 第一人称 AK × 红点：阶段一冻结门槛

本片仅制作独立可操作第一人称持枪/红点ADS/举放枪，先提交checkpoint，后评审连续画面；不改变别墅、旧第三人称样板或生产玩家/武器逻辑。分支 feat/fps-ak-reddot-stage1，stacked base PR #10 分支；仍依赖 #7。

## 约定与先行门槛

- 原 AK 和人物资源保持不变；第一人称手臂派生资源单列，保留来源/可重建脚本与指纹。若用Blender关键帧烘焙，必须说明是脚本设定关键姿势/烘焙，不伪称人工逐帧修饰。
- 初版单眼、无倍率红点；瞄具需真实镜体、镜片有效区与光轴，不用HUD常驻红点假冒。不声称真实光学仿真。
- 红点只在镜片有效孔径显示；遮挡在镜框和武器深度之后；视线偏离、正后/背向情况能测得消失。ADS稳定时红点/远处测试靶投影误差≤1px（1280×720），测试左右/上下眼位偏移、镜体旋转；默认FOV及宽高比变化应复测。
- 骨链不拉长、不改原rest，腕部接触≤2mm。关键帧与IK只有一个明确有序写入者；不得同时开旧武器视图和本样板。
- 举镜/放镜快速反复输入不跳变；到达所需pose、断点和末尾稳定可复测。连续帧检查，不能把截图当完整动作观感验收。
- 本片先不发射真实弹丸/不接弹药。镜头方向与红点光轴/测试靶对齐仅是视觉轴验收，不代表已解决膛线高差/归零/近墙弹道。
- 程序测试、实际Godot图形、软件渲染性能、Windows/目标硬件分开报告。出现视觉问题保留Draft，不降低门槛冒称通过。

## 后续阶段

关键帧战术换匣、空仓拉柄/上膛、后坐复位、武器权威和中断规则另设门槛再接正式玩家。阶段一GIF必须来自实际Godot连续渲染帧，标注隔离样板，不用插帧/摆拍替代运行证据。

## 初始状态

2026-10-15：门槛已冻结；代码、关键帧、美术和红点均未验收。


## Checkpoint 1 — 已保存实现，但未通过验收

独立第一人称手臂/袖子、Blender脚本烘焙fps_ads、AK红点镜附件、镜片shader、举放枪lab已实现。Blender安装包校验通过；不是人工精修动画。首轮Godot连续渲染240帧，但有19条不可达IK记录、红点未可靠显示、背景过曝和文字对比不足，**本checkpoint明确失败，不能用截图当作阶段一通过**。声音设备初始化也失败并回退Dummy，保留完整日志；后续图形验收应显式使用Dummy音频。未制作换弹/射击/生产玩家接入。

原始失败细节：checkpoint-first.json、render-first-failed.log。实际采集PNG留在工作区，修复后将归档可核验的最终帧/GIF。


## Checkpoint 2 — 独立阶段一检查通过，整体仍为Draft

- 完整说明：[FPS-AK-STAGE1](../../FPS-AK-STAGE1.md)。PR #11已保存门槛、首轮失败实现与修复版本，不合并main；别墅未修改。
- `cold-summary.json` / `cold-behavior.json`：官方Godot4.7.2，冷导入0error/0warning；**80977 assertions / 0 failed**。大多数计数为逐采样的骨位置/缩放检查，不是八万种独立功能，也不能替代生产回归。
- Blender往返关节最大误差 0.294724mm（在运行时IK修正之前检查），接触最大 0.217902mm，骨链漂移 0.000119mm；光轴投影在CPU测试的FOV/宽高比/眼位/旋转组合中≤1px。
- `render-delivery.log` / `capture.json`：实际Godot连续240帧/8秒，solver failures0；软件渲染不代表目标GPU帧率。
- `rendered-delivery.json`：全240帧检查尺寸/接触，另对143个明确对齐/明确超出孔径的帧检查**实际shader红色像素**与≤1px重心误差，0失败。边缘过渡不计光学像素通过；FOV/宽高比测试主要是CPU轴投影，不伪称全部组合都已实际渲染。
- `rendered-first-negative.json`：以真实首轮失败录屏作为回归反例，明确拒绝（298条问题），不是崩溃当成功负例。
- `visual-review.json`：逐张查看7个代表状态/恢复帧，其中4个原PNG以标准SVG无损嵌入归档；不是声称逐帧人工评审全部240帧。手指与安装架仍需精修，故保持Draft。
- GIF来自同一240帧，原生1280×720、20fps、160帧/8秒，不插帧。普通GIF调色板曾抹掉细红点；最终只从实际红点像素采样保留调色板颜色，没有画点或改源帧。`gif-encoding.json`记录SHA/时长/颜色核对，`make_fps_gif.py`可复现。GIF/MP4通过Notion进度页与会话附件交付，不伪称二进制已推入Git。

### 真实失败与修复（保留）

1. 首轮Blender按旧评估父骨设置世界矩阵，导出后骨位移错误，IK出现19条不可达；修为由目标父矩阵直接解局部matrix_basis，并在Blender中复核重建误差，不靠拉长骨链补救。首轮已在PR checkpoint1保留。
2. 构图把常态枪前移过量时，源IK左手5个姿态不可达；仅将常态枪退回合法范围，未改骨长/门槛。之后源求解0失败。
3. 默认30Hz导入造成关键帧往返最大约1.192mm，超过1mm检查；`bake-30fps-failed.*`保留，改60Hz导入后约0.295mm，未放宽标准。
4. 首轮红点世界向量shader未通过可见像素检查，改为可核验的瞄具局部平行光线/镜片求交，并保留失败shader诊断。红点有最小像素尺寸的可读性近似，不假称精确光学。
5. 冷导入复制自动提取PNG的.import导致缺失纹理错误；`cold-texture-first-failed.log`保留，改只复制glTF源导入配置、内嵌纹理模式3，重新全新目录冷导入0error/0warning。
6. 首轮音频设备初始化失败后回退；后续显式Dummy音频，VSync不支持warning保留；镜像工具包重建后补齐图形运行依赖。不当作声音/目标硬件验收。

### 复现图形证据

```sh
CQB_FPS_CAPTURE_DIR=/tmp/fps-frames godot --audio-driver Dummy --path . res://scenes/labs/fps_ak_reddot_lab.tscn
python tools/fps/audit_fps_recording.py /tmp/fps-frames /tmp/fps-pixel-report.json
python tools/fps/make_fps_gif.py /tmp/fps-frames /tmp/ak-stage1.gif
```

Linux无桌面时可用`xvfb-run -a`；需实际图形驱动，headless不代替图形验收。使用全新帧目录以免混入旧帧。

第一人称换弹/空仓机件、射击后坐/弹药权威、正式玩家/走跑蹲/侧倾/碰墙、真实弹道归零、Windows/目标GPU/全游戏回归尚未验收，下一checkpoint另立门槛。
