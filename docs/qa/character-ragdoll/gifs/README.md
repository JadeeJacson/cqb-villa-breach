# 最新阶段07/08动图（WIP）

新增首次接触修复站立动图（逻辑aa21f6a）与有效靠墙动图（逻辑e610469）。两张均84帧/768×512/5.6秒，实际Godot4.7.2，60Hz每4步采样，15fps输出。均以timeout_forced结束，主套件最新389/9失败，不是完成验收。新靠墙场景初始无重叠、头部/躯干朝后方墙受冲击；与历史靠墙坐标/冲量不同。查看stage07-review.txt和stage08-wall-review.txt。python restore.py校验并恢复索引中的全部9张历史/新图。

---

# 最新阶段06动图（WIP）

新增站立阻尼ON/OFF、行走ON、楼梯ON四张实际动图，对应逻辑d0152a9。均84帧、768×512、5.6秒；D键切换A/B，0.5秒触发死亡。四张末尾均timeout_forced；主套件383/10失败。不能沿用下方历史阶段“行走natural”的结论。

python restore.py会恢复索引中的全部历史和本阶段动图并校验SHA256。新图没有伪造/插值动作；单独PNG的观察记录见stage06-review.txt。ON/OFF差异有限，不把屈曲限位修正的变化全部归因于阻尼。

---

# V2 布娃娃实际效果 GIF · WIP

对应物理逻辑检查点76dfa49，不改变生产代码或验收状态。运行python restore.py还原两张GIF并验证SHA256。每张768×512、84帧、约5.6秒、循环播放，15fps。

真实Godot4.7.2、60Hz物理、每4步采样一帧；前0.5秒保留原姿态，然后施加与原实验室相同冲击。不补帧、不生成动作、不拿首尾截图插值。录制使用Xvfb/Mesa Compatibility、Dummy音频，不是目标机性能录像。

站立最后timeout_forced（4.0167秒），行走natural（2.5833秒）。保留状态文字；仍有上一检查点已知碰撞穿入和静止失败，GIF仅为进度演示，不代表验收通过。

取样视觉检查见review.txt，未宣称逐帧物理质量验收。连续原始帧与完整录制日志在工作目录/data/cqb-qa/ragdoll/gif-frames；本目录GIF、校验信息与录制方法已持久化。

复录：python prepare_capture.py <独立验证项目根目录>，运行Godot场景res://scenes/labs/ragdoll_gif_capture.tscn，设RAGDOLL_CAPTURE_DIR绝对输出目录、RAGDOLL_GIF_SAMPLE=0或2，--resolution 960x640 --fixed-fps 60 --disable-render-loop。PNG序列按15fps缩放768宽，palettegen=max_colors=128，paletteuse=dither=bayer:bayer_scale=3，GIF loop=0。此脚本仅创建验证录制夹具，不改物理实现。


## 阶段09惯性矩阵（源码906db8b）
新增后退、左右横移、面向下楼背后中弹、背向下坡正面中弹五份真实动图。restore.py恢复后文件名带stage09，索引有SHA256。当前共14份。均84帧/768×512/约5.6秒，含0.5秒实际移动/姿态预演、死亡交接和明确timeout_forced结尾，无生成动作或补帧。个别楼梯抬腿/中段卡住仍为WIP，不能代表自然停稳或完整滚到底；观察见stage09-review.txt。

## 阶段11：手臂选择性碰撞与胸部包络
新增三份真实动图：修复前后裁剪对比、右移完整过程、背向楼梯完整过程。当前共17份；restore.py按索引恢复并校验SHA256。源码2a940f7；未通过项及观察见stage11-review.txt与../OPTIMIZATION-11.md，仍为隔离实验室WIP。

## 阶段12：完整死亡收尾观感版
新增右移、背向楼梯、面向楼梯三份完整8.6秒实机GIF，包含预演到血泊生长，当前共20份。源码7903780；restore.py按索引恢复并校验。观察与残余问题见stage12-review.txt，完整方案见../OPTIMIZATION-12.md。presentation_settled不是natural，未接正式游戏。

## 阶段13：左右腿互穿修复
新增右移、背向楼梯、面向楼梯三份完整8.6秒实际GIF，当前共23份。源码65f8894；restore.py恢复并校验。观察见stage13-review.txt、实现见../OPTIMIZATION-13.md。保留阶段12原录像便于比较，台阶抬腿/小幅穿入仍为WIP。

## 阶段14：统一死亡桥接
新增第三例修复后通过death_presenter完整运行的实机GIF，当前共24份。源码cb7a230；restore.py恢复并校验SHA256。见stage14-review.txt和../OPTIMIZATION-14.md；未替换正式人物或生产Effects。
