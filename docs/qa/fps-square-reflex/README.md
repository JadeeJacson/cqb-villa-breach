# 方窗红点近眼ADS：本轮证据（独立Lab / Draft）

实现前门槛是 `gates.json` 与阶段文档的首节，已先提交c5705c3。基线PR#12 /617d0a7；不合并main，不触碰别墅、生产玩家、弹药或原人物/AK资产。

## 读取顺序

1. `cold-final-summary.json`、`behavior-final.json`、`square-final.json`及对应log：81127/0、1915/0，0解析/资源错误，冷导入0warning。输入逐文件SHA256在summary；入口脚本会检测退出码、marker、覆盖数和引擎错误。
2. `rendered-final.json`：360张真实PNG逐帧指纹；每帧接触、FOV/尺寸检查，稳定ADS的200个明确光学帧有镜片ROI、实际红点像素/重心记录。边界±1mm过渡明确不计入像素通过，CPU边界/圆角/FOV/旋转测试另列。
3. `first-failed-rendered.json`、`first-failed-capture.json`：首轮14个真实失败，不是预先虚构反例。`first-failed-shader.gdshader.txt`的SHA与当时冷启动输入记录一致；导入UV的V轴与原shader Y号反了。修复 `(1-2V)`→`(2V-1)`，相同审查器/阈值/ROI重录；没有裁掉出错区域。
4. `negative-distance.log`：独立副本把代码目标127mm改150mm，冻结距离断言正确拒绝，exit1、2失败；正向源码恢复并核对SHA。
5. `native-source.json`、`blender-bake.log`：重开原生关键帧源与烘焙；Blender内重建关节误差与Godot回导误差是不同测量，不可混用。
6. `thinframe-ads.svg`、`frameless-ads.svg`、`first-failed-vertical-0142.svg`、`fixed-vertical-0142.svg`：SVG只是无损包裹真实PNG、适配文本GitHub传输；图像像素未修改。`before-after-same-fov.svg`是两张原尺寸实际帧加文字标题，旧图来自#11的frame0050，世界视角/FOV相同，不是新模型纯建模渲染。
7. `visual-review.json`明确实际逐张抽看范围；手套袖口/手指仍粗糙，不通过最终人物美术。连续运动数值/截图不能代替人工全片动作和手感审阅。

GIF/MP4来源同一360张PNG：1280×720/12秒，GIF20fps共240帧，MP4原30fps共360帧、无音频。`gif-encode.json`含palette采样/抽查；没有插帧或在图像上补画准星。成品文件SHA在`delivery-sha256.json`，成品在Notion进度页交付，原始PNG电脑保留、可按阶段文档重录。

## 范围和警告

Godot4.7.2.stable.official.ed1daf0bf / Blender4.5.3 LTS / Linux Mesa llvmpipe Compatibility / Xvfb / Dummy音频 /受控VM补光。两轮录制各1条VSync能力warning，完整log保留。不是实时30/60fps、Windows/4060、音频、人工输入试玩、全游戏或平台CI验收。near-plane只查瞄具/顶轨；完整人体、枪托延伸和机件行程不以此宣告通过。大多断言是逐骨位移/缩放采样，不是数万种功能。

门禁入口的覆盖下限在本轮实际计数之后加固为81127/1915，避免未来跳过套件后仅凭exit0变绿；不冒称这两个计数在实现前已经冻结。未放宽1mm往返/2mm接触/35mm单步/1px红点等原门槛。

主游戏verify/ops/UI/Buddy全量、第一人称换弹/射击/生产接入、最终手套/袖口接缝和手指贴合、所有边界图形组合仍未验收，保持Draft。
