# 匕首 v1 验证记录

## 基线
- 分支 `feat/weapon-pistol-model-20261022`，Draft PR #58。
- 编辑/提交父基线 `d9eda99de49dd7f4cc0e9f9bb0771a6cafbb66ce`，是批准的 `deff984` 之后普通同步 main `cbc94084` 的结果。
- 提交前再查 main 仍为 `cbc94084f88716e9aa2484630441e8abf6f18012`；无 force-push、无合并其他功能分支、无自行合并 PR。
- Player 使用 main `cbc94084` 的生产文件，只增加持刀分流与死亡保护。不上传本地最小 `project.godot`、缺失依赖的替代物、缓存或旧 probe。
- 共享原文件 blob SHA 已核对远端：Director `789e89431275781cc25fb9f43052b07b24ff7371`；pose `9be02839b691781b48c01de139687bea4a95f01d`；FSM `03507de14921b2bbd1b304b69ee40d58c3dae1ed`。

## 实际结果（Godot 4.7.2）
| 专项 | checks | failed |
|---|---:|---:|
| 原姿态 | 62 | 0 |
| 原导演 | 104 | 0 |
| 原手枪 FPS | 721 | 0 |
| 原手枪/AK 构图 | 878 | 0 |
| 原基础换弹 | 4172 | 0 |
| 原 V4 换弹 | 4172 | 0 |
| 新匕首 FSM / 物理 / 手臂 | 60069 | 0 |
| 新匕首导演接线 | 21 | 0 |
| Python 生产源码契约（不是运行时） | 15 | 0 |

八个 Godot 进程全部退出 0，无 SCRIPT ERROR/ERROR；最终无资源泄漏告警。60069 主要是 183 个刀姿势中重复检查 164 根骨的 origin/scale，不是六万个独立场景。最大手腕目标误差约 0.00026 mm，不等于皮肤无穿插。

- 4/15/30/60/144/240 FPS 连击标记同为 tick 24 / 84 / 152。
- 按住不自动循环、过早点按不缓存、R 不换弹、右键不 ADS。
- 真实物理：可达目标、超距、墙体遮挡、重复接触去重、第三段可命中。
- 真实导演：三个阶段各一次出口调用，I 检视输入、右键不会误取消持刀检视，枪刀重入令牌不同、前摇中切换/死亡不产生幽灵命中、复活与旧枪 fallback。
- 生产源码契约：跳过零容量装匣循环、枪械专属更新/弹道/换弹保护、Player 不再即时双扣血、共享 Enemy/Hostage 分流、默认 4/I 输入与不可见槽保护、无枪口 FX、HUD 无空仓闪烁。

## 复现
在完整仓库，`GODOT` 指向 Godot 4.7.2：
```sh
$GODOT --headless --path . --script tests/verify_fps_knife.gd
$GODOT --headless --path . --script tests/verify_fps_knife_director.gd
python3 tests/verify_knife_wiring.py
python3 tools/weapons/build_dagger.py
```
原六组分别运行 `verify_fps_pose.tscn`、`verify_fps_director.tscn`，以及脚本 `verify_fps_pistol.gd`、`verify_fps_framing.gd`、`verify_fps_reload.gd`、`verify_fps_reload_v4.gd`。

图形环境下：
```sh
CQB_KNIFE_CAPTURE_DIR=/tmp/knife-frames $GODOT --path . --audio-driver Dummy --script tests/capture_fps_knife.gd
CQB_DAGGER_ASSET_IMAGE=/tmp/dagger.png $GODOT --path . --audio-driver Dummy --script tests/capture_dagger_asset.gd
ffmpeg -framerate 15 -i /tmp/knife-frames/frame-%04d.png -c:v libx264 -pix_fmt yuv420p /tmp/knife.mp4
```

## 媒体及失败边界
- 实际 165 帧、11 秒、1280×720、15 fps，无声软件渲染预览。真实 V4/模型/Director/FSM，替身玩家、库存、接触出口；状态与出口断言 `[1,2,3]`，切换 `[0,1]`。不是预制标题代替状态。
- Linux Xvfb + Mesa llvmpipe；逐关键帧抽查，不宣称全帧人工验收、完整游戏或目标 GPU 性能。
- 首轮编译暴露 Variant `end` 类型推断问题，已显式 Vector3；首轮前刺超出右臂可达范围，已收短轨迹，没有拉长/缩放骨骼。初版刀柄轴和手指排列不合，已按实际指节坐标改朝向并收拢拇指。
- 初版测试回调持有 FSM 产生引用环；最终改弱引用，泄漏告警消除。失败尝试未作为通过证据。
- 完整游戏 compile/verify/ops/UI/buddy、真实敌人与人质生命/任务失败反馈、完整音效、关卡内墙角手臂穿插、实体道具/第三人称/掉落、Windows/目标 GPU/性能、极端输入美术复核仍待；GitHub CI 不在本地通过的声明范围。
- 图片/视频独立交付，不入仓库。源码和媒体 SHA256 见 `manifest.json`。
