# E3 · 独立普通动作连续画面与切换对照

D2b已有实际普通着衣人物的 Idle / Walk / Walk_Formal 动作；E3不重新制作或修改这些源动画，而用同一经验证的53骨、9网格、47,214三角形 conservative GLB，在固定独立展馆里自动播放6秒普通的待机→原地步行→待机。源资产 SHA256 cd43caec6c0d201631105e533b0972a1e3c8cd5338ffa8735d93fa76961918f0，不加入任何正式角色、物理体、控制、持物或实际行走位移。

## 真实原生动画数据，非原生画面

实际 Godot 4.7.2 在独立场景中以手动时钟采样源 AnimationPlayer，第一种方案立即切换，第二种方案使用0.35秒原生 blend。采样18次/秒、同一切换时点1.5s和4.5s；过渡后验证相位收敛，比较局部骨四元数单步最大角度。不是人类动作自然程度的客观评分，也不是碰撞/脚滑指标。

| 切换 | 立即切换当步最大角 | blend当步最大角 | 过渡窗口最大角（直接 / blend） |
|---|---:|---:|---:|
| Idle → Walk | 41.856° | 0.965° | 41.856° / 20.963° |
| Walk → Idle | 75.992° | 11.737° | 75.992° / 21.802° |

可见立即切换的一帧跳变被摊到较短过渡期，但并不等于完全解决脚滑。原生数据合同16/16，零Godot ERROR/WARNING；源模型同时只加载一份，固定展台原地展示并在6秒停住。F1立即切换重播/F2 blend重播/Space暂停恢复。

## 实际素材离线连续画面

Blender 4.3.2 Cycles CPU直接导入同一真实源 GLB，使用源 action 在18fps逐帧实际重放，局部四元数的0.35秒平滑插值是用于独立视频对照的 smoothstep，而非伪称Godot内部blend数学相同。两套实际同源模型的几何、材质、位移规则保持，别处相同相位；固定左右机位，6秒、108实际帧，不补帧，不添加音乐或音效。视频里的动作是原地步态展示，不是角色移动系统。

同一口径的CPU最大角：1.5s处41.856° / 0.967°，4.5s处75.992° / 11.738°。过渡期采样峰值直接对blend为41.856°/22.813°、75.992°/23.052°；两种渲染/数据证据分别记录，不将CPU影片称为Godot原生截图。

另外固定机位展示 D4 两条实际普通空手源动画。源 SHA256 307c7c4a00bf1f1efa1693e15d2ad5ee6fd0c678691459cf4a10be248bc4646e。OpenHandsIdle与OpenHandsLift各2秒，接续时53骨局部旋转角最大差0°；4秒、18fps逐帧真实重放72帧。没有持物、相机控制或实际操作。

两个CPU视频仅用于逐帧观看与艺术决策。当前云端无法原生渲染；OpenImageDenoise不可用，采用固定随机种子直接渲染并只添加文字标识，保留真实动作帧。后续原生GPU画质、实际脚滑、完整游戏运行与正式角色适配均待独立验收。

## 重建与运行

已准备D5资产包后，独立运行：
    godot --path . res://scenes/labs/ordinary_motion_compare.tscn
    godot --headless --path . --script res://tests/ordinary_motion_compare_contract.gd

离线视频复现（Blender 4.3.2、FFmpeg）：
    blender -b -t 8 --python tools/character_visual_lab/dressed/render_ordinary_motion_compare.py -- --asset artifacts/character_dressed_lab/human-motion-conservative.glb --out body-frames --samples 12
    blender -b -t 4 --python tools/character_visual_lab/dressed/render_open_hands_sequence.py -- --asset artifacts/character_dressed_lab/human-arms-motion.glb --out arms-frames --samples 12
    python tools/character_visual_lab/dressed/encode_motion_reviews.py --frames body-frames --kind body --out body.mp4
    python tools/character_visual_lab/dressed/encode_motion_reviews.py --frames arms-frames --kind arms --out arms.mp4

原正式角色及控制不动。视频和原帧哈希证据另存 Library；[E3结构化结果](e3-evidence.json)记录编码尺寸、帧数及质量边界。
