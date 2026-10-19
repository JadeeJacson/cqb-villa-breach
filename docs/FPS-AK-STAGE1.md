# 第一人称 AK × 红点：阶段一 checkpoint（Draft）

## 分工与状态

制作人同意先做第一人称持枪/红点ADS，再做换弹等动作，并要求阶段性PR保存和实际运行GIF。

工作分支 `feat/fps-ak-reddot-stage1`，Draft [PR #11](https://github.com/JadeeJacson/cqb-villa-breach/pull/11)，stacked base 为 PR #10 的 `feat/character-v2-ak-action-integration`，仍间接依赖未合并的 #7。**未合并main，不改别墅或生产玩家/武器逻辑。**

阶段一已实现独立第一人称手臂/袖子、AK红点附件、举镜/放镜和镜片内红点。阶段二的第一人称战术/空仓换弹、开火后坐、生产弹药与玩家接入**未制作/未验收**。旧第三人称换匣样板不等于第一人称换匣完成。

## 动画与美术来源

- 沿用原 V2 袖子和手套，单独派生 FPS 网格（袖子只保留手臂权重区），保留164骨，原始资源不改。
- 官方Blender4.5.3 LTS（hash67807e1800cc）；镜像安装包SHA256已匹配发布清单：`975c58fcb244273838534bba771e64ad87739216b0f9b39a888531a49a72d845`。
- `fps_ads`为0.40秒、60Hz接触姿势烘焙，Blender内是可编辑的location/quaternion/scale关键帧；源骨姿态 → 正确父骨局部矩阵 → Blender glTF → Godot。**脚本设定/烘焙，不是人工逐帧精修、动捕或完整商业动画质量。**
- `arms_ads.gltf`是标准内嵌glTF；仓库保留可重建Blender脚本，原生blend在工作区留存，不用base64伪装成blend文件。
- AK沿用PR#7原资源。新增红点镜有实体开孔镜筒、侧安装支架、镜片和控制件；不是在旧机械瞄具上画HUD点。新增附件在adapter中后移0.12m以放置于机匣后方，原AK接口/原点/挂点未改变。此为自制通用外观，不声称真实品牌产品或制造精度。

## 红点与视图

- 独立视图模型层/透明SubViewport，世界相机不重复渲染武器；演示两台相机同为75° FOV。红点无倍率，不靠放大画面伪装光学瞄准。
- 由相机眼位与瞄具平行光轴求交，把点交给**实际镜片表面shader**；只在圆形有效孔径内显示，并受实体镜筒深度遮挡。视线离开孔径/眼在镜片前方时消失，不是常驻屏幕中心HUD点。
- 使用单眼平行光线近似，不是完整光学仿真。名义六MOA直径；小于像素时使用1.75像素半径的可读性下限，**不可声称此时严格符合真实MOA大小**。
- 关键帧先播放，旋转式两骨IK只作后置接触修正；不改原rest、骨长或用缩放拉手。
- 演示有明确的仅视图模型补光，用于隔离检查，不是已接入/验收的生产世界照明。

## 运行

```sh
godot --path . res://scenes/labs/fps_ak_reddot_lab.tscn
```

右键按住举镜/松开放镜；鼠标转动；Tab释放/捕获鼠标；F1偏移眼位检查孔径。该lab不提供换弹或开火；不启动旧生产视图模型。

Windows入口 `start-fps-ak-reddot-lab.bat`，`GODOT`为exe路径或`godot.exe`位于PATH。**Windows未实际验收**。

冷启动检查，输出需为源码之外的全新目录：

```sh
python tools/fps/accept_fps_ak.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 --project . --output /tmp/fps-ak-fresh
```

重建关键帧（先导入完整仓库资源）：

```sh
CQB_FPS_POSES=/tmp/fps-poses.json godot --headless --path . --script res://tools/fps/export_fps_poses.gd
blender -b --factory-startup --python tools/fps/build_fps_ak_stage1.py -- "$PWD" /tmp/fps-poses.json /tmp/fps-ak-stage1.blend
```

派生glTF的`.import`设置需保留60Hz和内嵌纹理模式；30Hz默认导入曾超过本片往返误差门槛，已保留失败并修复。此设置是源导入配置，不发布`.godot`缓存/自动提取PNG。

## 验收口径

详见 [QA README](qa/fps-ak-stage1/README.md)。数值检查包括原始烘焙关节往返（在IK修正前）、骨位移/缩放不拉伸、两手接触、连续举放/反向输入、眼位/FOV/宽高比/旋转光轴投影，以及渲染红点像素的单独检查。

帧与GIF来自实际Godot连续渲染，无插帧或绘制替代；眼位偏移是隔离诊断，不伪称已完成玩家侧倾。软件渲染+Dummy音频不代表目标硬件性能、声音、Windows或人工全程操作验收。

仍需精修手指/手腕与安装架外观；没有验收全表面接触、走跑蹲/侧倾叠加、碰墙、弹道归零/膛线高差、真实枪口受阻、换弹/射击、生产接入或全游戏回归。保留Draft，下一阶段制作第一人称换弹并接武器权威，不能只把画面demo当游戏逻辑。
