# 最新：阶段34 / 长任务阶段4

源码 `f418df70e0ad41e586622dc255d75110f252a0bc`；见 PHASE-4.md 与 logs/stage34。真实引擎完整录制，保留所有旧媒体。PR29仍draft未合并，生产/角色资产/新移动动作不变。视觉定姿不是自然sleep，历史皮肤净距遗留和目标GPU未验边界不变。

---
# 最新：阶段33 / 长任务阶段3

源码 `f3ca2908907a90bf5c00a5addf852d951c013dfc`；见 PHASE-3.md 与 logs/stage33。真实引擎完整录制，保留所有旧媒体。PR29仍draft未合并，生产/角色资产/新移动动作不变。视觉定姿不是自然sleep，历史皮肤净距遗留和目标GPU未验边界不变。

---
# 最新：阶段32 / 长任务阶段2

源码 `daa76d2288ff124fb2ee574302f06240a8c91ebc`；见 PHASE-2.md 与 logs/stage32。真实引擎完整录制，保留所有旧媒体。PR29仍draft未合并，生产/角色资产/新移动动作不变。视觉定姿不是自然sleep，历史皮肤净距遗留和目标GPU未验边界不变。

---
# 最新：阶段31 / 长任务阶段1

源码 `630ea2620fef249251c68c6b0646934317a55c58`；见 PHASE-1.md 与 logs/stage31。真实引擎完整录制，保留所有旧媒体。PR29仍draft未合并，生产/角色资产/新移动动作不变。视觉定姿不是自然sleep，历史皮肤净距遗留和目标GPU未验边界不变。

---
# 最新：阶段30，枪击局部响应与爆炸整体×2

- `v2-grenade-range-stage30-DOUBLE.gif`：8秒同一爆心3距离，上一档爆炸冲量整体×2。
- `v2-last-bullet-stage30-DOUBLE.gif`：24秒，完整旧头/腿冲量向量（含头部侧向）整体×2；小腿等效10倍、头部8倍，保留x1基准及不增强的躯干/大腿。

源码b499a3c；19套5155项0失败，新增268项专项含精确分量翻倍断言。gain默认2，gun独立response_scale默认2，blastmultiplier默认2。无需重复手工把基础5/4再翻倍。参数/限幅/回退见OPTIMIZATION-30.md。41条索引保留原39，新增两条解码与SHA256核验；聊天768x512/96色，仓库608x404/28色，均10fps真实Godot物理帧。

保持独立实验场，PR29draft未合并，不改生产或新移动动作。视觉定姿不冒充自然sleep，历史皮肤净距失败不宣称清账。

---
## 阶段28–29及更早记录（历史保留）

# 最新：阶段28–29 手榴弹距离 / 最后一击部位响应

- `v2-grenade-range-stage28-WIP.gif`：同一爆心1.2/3/5.2m三人，完整8秒，按距离衰减并沿爆心向外。爆闪/烟雾为定位占位。
- `v2-last-bullet-stage29-WIP.gif`：24秒/三页，左右小腿x1/x5；头部x4三种子；躯干/大腿不增强与头部x1。九次精确部位真实世界枪线。

代码260f6c4；最终限定19套5073项0失败，非全仓全绿。新增opt-in上下文，不传death_effect原路径不变。倍率为测试档，Inspector和+/-可继续调。当前不接生产手榴弹伤害/新移动；武器沿用原掉落，不额外爆风加速。详见OPTIMIZATION-28-29.md与logs/stage28-29。

真实Godot每6物理步取帧，10fps。仓库608x404/28色，聊天768x512/96色，同一原帧时序。新增2条SHA256恢复核对通过；索引39条，原37条保持原样。PR29继续draft/不合并。

---
## 阶段27及更早记录（以下历史保留）

# 最新：阶段27 楼梯手臂 / 袖子包络 / 弹挂碰撞

- `v2-stair-arms-normal-stage27-WIP.gif`：真实普通渲染，面向及背向楼梯各7秒，完整倒地/掉枪/血泊。
- `v2-stair-arms-diagnostic-stage27-WIP.gif`：相同真实仿真，显式X-RAY标记左橙右青，供定位被遮挡的手臂；不是正式美术效果。

代码569bbe8，限定18套4887项0失败。新增胸前袋体复合胶囊、袖子/手套包络及肩袖端覆盖；没有增添刚体/改变80kg总质量，也没有关闭手臂/装备网格。仍允许轻微穿模和正常遮挡，历史动态净距失败未清账。稀疏142顶点抽样不等于全蒙皮零穿模证明。详见OPTIMIZATION-27.md及logs/stage27。

两条均140帧/14秒/10fps，真实Godot4.7.2每6步取帧。608x404/28色仓库，768x512/96色聊天版，同步帧序列；无生成或插帧。index现37条，原35条不改；新增两条已本地解码/SHA256核对。PR29保持draft，不接新移动动作，不改生产或根project.godot。

---
## 阶段26及更早媒体说明（历史保留）

# 最新：阶段24–26，长任务前三步完成

| 完整GIF | 内容 | 源码 |
|---|---|---|
| v2-staged-release-stage24-WIP.gif | 三轮seed100/101/102；左stage23，右加强水平偏向+分时膝/腰松弛 | 27676e0 |
| v2-environment-gallery-stage25-WIP.gif | 墙/家具/面向与背向楼梯；24秒 | 8adcddd |
| v2-motion-gallery-stage25-WIP.gif | 后退/左右横移中弹；18秒 | 8adcddd |
| v2-settle-lifecycle-stage26-WIP.gif | 同seed渐稳开关7秒 + 八人完整死亡/血泊/TTL整组清理13秒 | 33da076 |

均真实引擎固定60Hz，每6步取一帧，10fps完整序列。阶段24仓库640x426/32色，其余608x404/28色；聊天版768x512/96色，同步同帧数，无生成/插帧。`python restore.py`按index大小与SHA256恢复全部35条，旧31条不改。

阶段24限定14套4540项0失败；阶段25限定16套4780项0失败；最终阶段26限定17套4819项0失败。复杂环境接触保护减少而非清零瞬时穿模。视觉定姿不是自然睡眠；仍有timeout_forced。阶段26双人渐稳开关在本例同为2.783s结束，不宣称巨大终姿差异；多人峰值active8，6秒时尸体/枪/血泊各8，最终各0。演示TTL9s，正常Registry默认120s。历史动态蒙皮净距失败未清账，不是生产全仓全绿/目标GPU性能证明。

入口、回退和参数见OPTIMIZATION-24/25/26.md及TUNING-24-26.md。新移动动画依赖仍后排，不改生产Enemy/Buddy/Hitboxes、人物动作资产或根project.godot，PR29保持draft未合并。

---
## 阶段23及更早归档说明（历史保留）

# 最新：阶段22/23 完整原地死亡 A/B

- `v2-standing-release-amplified-stage22-WIP.gif`：左关节强度1.0，右1.4；同seed放大腿/腰松弛差异，未加方向线冲量。源码3eabd04，限定13套3324项0失败。
- `v2-standing-direction-bias-stage23-WIP.gif`：两侧关节强度均1.4，左无方向力，右有小幅水平胸部偏向。源码58f56f3，限定13套3539项0失败。只辅助低速失衡，不是大幅随机击退或四类终姿均匀出现的证明。

两条均真实Godot4.7.2完整180帧/18秒/10fps，三轮seed100/101/102，相同站姿/正面实际射线，匹配武器seed，保留掉枪与最终位置血泊。640x426/32色仓库归档、768x512/96色聊天版，时序完全一致；无生成动作/插帧。`python restore.py`仍按index核验大小和SHA256，索引31条保留全部历史。

入口和复录工具沿用阶段21。详见OPTIMIZATION-22.md、OPTIMIZATION-23.md、stage22-23-review.txt和logs/stage22、stage23。PR29仍draft，不动生产或新移动动作。视觉保持不等于物理自然睡眠，历史动态网格净距失败未清账。

---
## 阶段21及更早说明（历史保留）

# 最新：阶段21原地倒地变化完整A/B

`v2-standing-release-comparison-stage21-WIP.gif`：左旧路径，右低速松弛变化；三轮seed100/101/102，各6秒，从相同站姿正面实际射线到倒地、掉枪和血泊。两侧每轮武器seed匹配。不是随机前后倒动画，也不是彻底清零后仰/穿模的证明。

源码入口 `scenes/labs/character_death_release_showcase.tscn`，R换seed。脚本 `tools/qa/capture_death_release.py` 可重录。完整180帧/18秒，640x426/10fps/40色归档，聊天交付768x512/96色；运动与时序完全相同。恢复仍用 `python restore.py`，index.json核验大小与SHA256。

新代码093d65f，最终限定13套3124项0失败。继续保持PR29 draft，正式移动动作接线后排。详见OPTIMIZATION-21.md、stage21-review.txt和logs/stage21。

---
## 阶段20及更早媒体说明

# 最新完整演示：新角色死亡系统（阶段15–20）

入口 `scenes/labs/character_death_showcase.tscn`；按1环境/2多人/3状态回放/4局部受击，R重启，Space射击。

| 新GIF | 内容 |
|---|---|
| v2-death-system-environment-stage20-WIP.gif | 墙/家具边/楼梯三人完整死亡链 |
| v2-death-system-multi-stage20-WIP.gif | 八人突发，活动峰值8，落地后再收紧，不在半空截断前两人 |
| v2-death-system-replay-stage20-WIP.gif | 左视觉木偶、右真实物理，倒拖再播放；血泊按状态出现/消失 |
| v2-death-system-reaction-stage20-WIP.gif | 三次支持式非致命受击后致命倒地/掉枪/血泊 |

GIF位于同目录 `.gif.gz.b64`（gzip后base64），沿用restore.py恢复。`index.json`含完整SHA256、帧数、时长、代码基准与结果。新四条为真实引擎录制，不是概念动画；不是正式游戏实战已接入的证明。

活动预算为目标6/突发硬限12，非始终硬限6。阶段19测试中确实发现并修复了早期冻结直立尸体的问题。

---
## 以下为阶段14时的历史媒体说明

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
