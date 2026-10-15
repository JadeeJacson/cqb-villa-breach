# 第一人称 AK：方窗红点直装与近眼 ADS — 阶段二

## 实现前冻结的范围与门槛

基线：素材 PR #12 / `617d0a7f10f92024348748e900a1cb624156fec9`，间接依赖 #11/#10/#7。新分支 `feat/fps-square-reflex-integration-20261015`。先完成原第一人称独立 lab 的新瞄具／直装／眼距与动画接入；不修改生产玩家、弹药、地图或原人物／AK资源，不合并 main。

- 默认 SQ02 细边框，支持 SQ01 无框；两者共用挂点／光轴，切换不改变持枪姿势。
- 原圆筒／侧轨夹具／增高立柱／悬臂不实例化；加载独立防尘盖顶轨，保持 AK 接口不变。
- 稳定 ADS 的眼位至实际镜片平面轴向距离：0.127m ±0.000001m；对照旧值0.254m。世界／武器相机保持75° FOV，不能靠缩放视野冒充眼距变化。
- 从已有第一人称164骨袖子／手套派生新资产，Godot生成新接触姿势，Blender4.5.3内烘焙0.4s/60Hz可编辑关键帧，再标准glTF回导；不能只让运行时IK硬拉旧clip。
- 在IK修正之前检查关节往返误差≤1mm；两手挂点误差≤2mm；骨链漂移≤0.1mm；每骨位置／缩放不拉伸，沿用阶段一门槛。不放宽门槛迁就失败。
- 正向／反向举放镜与中途反向输入检查；60Hz代表关节位置单步≤35mm，避免动画或IK翻肘跳变。
- 方窗内／边界外／圆角四角／镜片前眼位／旋转光轴与宽高比/FOV组合做CPU检查；实际镜片shader另外做两款连续图形检查，红点重心误差≤1px。边界过渡若单独不验收必须明确排除，不冒充全部边界组合已通过。
- 稳定ADS瞄具实体与镜片不得越过武器相机near plane；图形检查手／枪托／机械瞄具遮挡和接触观感。原枪托可作为视图模型延伸到相机后方，但不可伪称完整人体物理装配通过。
- 连续GIF/视频必须来自实际Godot渲染帧，不画点、不插帧；保留首轮真实失败和修复记录。软件渲染、补光、Dummy音频、非人工输入的确定性时序须明确。

## 不在本 checkpoint 完成范围

第一人称换弹、射击后坐、空仓机件、生产玩家／弹药／弹道归零、走跑蹲／侧倾／碰墙、Windows／目标GPU、全游戏回归。旧第三人称换匣不能算第一人称换弹。本轮完成后再单独冻结下一阶段武器状态权威与动作门槛。


## 本轮实现、实测与保存

两款方窗瞄具已接入**原第一人称独立实验室**：默认SQ02细边框，按1选SQ01无框、按2选SQ02；移除旧圆筒、侧轨夹具、立柱和悬臂的实例化，另加防尘盖顶轨与低夹座。原人物／AK网格、材质、挂点和单位不改。

实际镜片平面位于瞄具局部 `(0,0.028,-0.00856)`；瞄具/顶轨相对武器偏移分别 `(0,0.1066,-0.015)` / `(0,0.0991,-0.015)`。完整ADS由实际镜片中心反算武器变换，旧眼距254mm→新127mm；世界/武器相机均75°，不是缩FOV。镜片30×26mm，方窗带1.5mm圆角；依旧在真实镜片面显示动态红点，不是HUD点。

新派生手臂保存在 `assets/fps/ak/square_ads`，原FPS手臂未覆盖。Godot重新解出25个接触姿势，Blender4.5.3重烘焙0.4秒/60Hz的164骨可编辑关键帧；原生源另开验证164骨、3网格、25关键样本。不是仅平移枪再用旧clip硬拉，也不是人工精修动画。

### 本轮实际结果

- 官方Godot4.7.2全新隔离目录：冷导入0error/0warning；81127逐骨/接触采样断言与1915新方窗/距离/运动/近裁剪断言均0失败。大部分是每骨的位移/缩放采样，不是83042种功能。后补入口覆盖数下限固定到本次81127/1915，单列为门禁加固，不冒称实现前已有这些计数。
- IK修正前的Blender→Godot关节往返误差最大0.863873mm≤1mm；接触目标最大0.236230mm≤2mm；骨链漂移0.000149mm≤0.1mm。60Hz代表关节最大单步30.414mm≤35mm。正反向与中途反向输入检查已跑。
- 两款完整ADS眼距均127.000002mm；瞄具/顶轨最靠近相机的包围盒角深度55.440mm，武器相机near10mm。该项只覆盖瞄具/顶轨，不把可延伸到相机后的枪托、全部手臂皮肤或机件行程算作完整人体碰撞通过。
- 真实360帧/12秒的两款连续软件渲染，solver failures0；200个离方窗边界至少1mm的明确可见/应消失帧通过镜片内实际红点与≤1px重心检查，每款100帧。不含所有边界过渡的像素验收，也不是所有FOV/宽高比组合的图形验收。
- 首轮同一像素门槛有14帧失败，真实暴露glTF镜片UV纵向符号反了；只修shader符号，未放宽阈值/换审查区域。完整失败报告、遥测、原始shader指纹及失败/修复同帧归档。固定眼距故意改150mm的代码负例也正确exit1、两款各1失败。
- 素材接口回归37/0。录制各保留1条VSync能力warning；Linux llvmpipe Compatibility、受控VM补光、Dummy音频、确定性采样时序，不是实时性能、声音、人工键鼠手感或Windows4060通过。
- GIF为原始360帧按20fps抽取编码：240帧/12秒/1280×720；MP4为原30fps、360帧/12秒、无声音。无插帧/补画红点，GIF调色板仅保留实际采样颜色。抽看的11个原始代表帧、2个GIF解码帧、1个MP4解码帧与同视角前后图分别记录；不声称每帧均人工审过。

### 观察与重新执行

运行 `godot --path . res://scenes/labs/fps_ak_reddot_lab.tscn`；右键举放镜、鼠标看向、Tab光标、1/2换款、F1横移眼位。Windows批处理只是便利入口，本轮未在Windows执行。

```bash
# 官方Godot4.7.2；输出必须是工程外的新目录。
python tools/fps/accept_fps_ak.py --project . --godot /path/to/godot --output /absolute/new-cold-output
# 从原FPS几何重新生成25姿势，再Blender烘焙（会更新派生资源，勿覆盖手工修改）。
CQB_SQUARE_POSES=/absolute/square-poses.json godot --headless --audio-driver Dummy --path . --script res://tools/fps/export_square_ads_poses.gd
blender -b --factory-startup --python tools/fps/build_square_ads.py -- . /absolute/square-poses.json /absolute/square-ads.generated.blend
# 真实图形录制；Linux可在Xvfb DISPLAY下使用Compatibility/Mesa。
CQB_FPS_CAPTURE_DIR=/absolute/new-frames godot --audio-driver Dummy --rendering-method gl_compatibility --path . res://scenes/labs/fps_ak_reddot_lab.tscn
python tools/fps/audit_square_fps_recording.py /absolute/new-frames /absolute/rendered.json
python tools/fps/make_square_fps_gif.py /absolute/new-frames /absolute/preview.gif
ffmpeg -framerate 30 -i /absolute/new-frames/frame-%04d.png -c:v libx264 -crf 18 -pix_fmt yuv420p /absolute/preview.mp4
```

证据与失败分类见 [QA](qa/fps-square-reflex/README.md)。本轮不再重新发布全仓源码ZIP；代码/标准glTF/QA走独立分支，GIF/MP4/同视角对比/原生手臂源在Notion进度页交付，不冒称二进制LFS版本链已建立。

### 仍未完成／下一门槛

手套/袖口接缝、手指包握和手腕仍粗糙，不宣布最终美术或完整皮肤表面接触通过。第一人称换弹/射击后坐/空仓机件、生产玩家与弹药/弹道归零、走跑蹲/侧倾/碰墙、完整机件行程、Windows/目标GPU/主游戏回归未验收。先修手部视觉与第一人称换弹状态/事件权威，再独立做射击和生产适配门槛；不把旧第三人称换弹算作已经完成。继续保持stacked Draft，不合并main，不修改别墅并行分支。
