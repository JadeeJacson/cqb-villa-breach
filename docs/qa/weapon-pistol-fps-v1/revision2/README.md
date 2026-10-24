# Revision 2 — 手枪右下构图 / 虎口握持 / AK 前移

编辑/渲染/专项输入基线：527daa54b17ab7a248ccc6fb944b607207879720（已含main e482cf62a4b650019571d5e2a146c75b42ee831c）。提交前main前进至5879a2254fb636554dffa88e16bc756d2b7bec98，通过普通同步提交b1e928c6870dfe4354bbd8125e9d21b2070bca65接入，故本轮实际提交父为b1e928c。核对该main合并的129个变更文件，未涉及本轮FPS/手臂/枪械/测试依赖文件；角色运行预算改动未在隔离子集中补跑完整游戏。继续原Draft PR #58，不合并、不force-push。此轮按用户新增的三点反馈修改，包含授权的AK构图调整，不更换AK模型。

## 三项变化

1. **手枪腰射右下移**：内部hip位置由(0.10,-0.09,-0.34)m改为(0.15,-0.125,-0.37)m，即右移50mm、下移35mm、前移30mm。ADS仍用独立光心/机械线校准，不把腰射右下偏移带进ADS。1280×720、68°FOV下后照门数值投影约右移62.54px、下移49.27px；这是固定视图测试，不是所有动态镜头恒定像素偏移。
2. **手枪右虎口/拇指**：原手掌偏前，thumb沿AK机匣握法上翘。右掌目标相对WPN_Grip_R从(.012,0,0)m改为(.008,0,.040)m，使手掌绕到握把后背；专属旋转数据让拇指跨过握把后背、远端沿左侧朝前，而非向滑套上方竖起。左手也后移22mm配合包住主手，左拇指单独调整，不再直接沿旧弯曲姿态横穿。`assets/fps/pistol/grip_profile.json`保存参考时刻、目标、旋转四元数与掌部偏移，不改骨长/骨位置/缩放或共享AK握持数据。
3. **AK V4 前移60mm**：只修改V4内部展示姿态和对应肩部偏移。hip与ADS均前移，ADS瞄准射线保留；眼距由约127mm增至187mm，FOV仍75°。模型、手臂、相机均不缩放。固定机匣截面50mm的投影宽比约0.6737（不是整把枪缩小32.6%或资源单位改变）；近镜头机匣/导轨透视压迫明显减弱。未改AK几何、附件或弹道。

AK基类只增加`_presentation_pose()`虚拟钩子，默认逐项返回原Presentation.pose；V3/基础路径保留原构图，只有V4override前移。肩部偏移z从+.22m变成+.16m，使手和枪一起前移，未用拉长骨架来解决够不到。

## 实际验证

Godot4.7.2.stable.official.ed1daf0bf；MCP恢复的最小隔离工程，非完整checkout。与上一轮相同的官方引擎/软件渲染边界。

| 套件 | checks / failed |
| --- | --- |
| 姿态 | 62 / 0 |
| 导演 | 104 / 0 |
| 手枪FPS | 721 / 0 |
| 新构图/握持回归 | 878 / 0 |
| 基础手臂换弹 | 4172 / 0 |
| V4手臂换弹 | 4172 / 0 |

实际运行器汇总见summary.json，原始日志同目录；均退出0、无SCRIPT ERROR/ERROR。新878项大部分是两副164骨的position/scale不变断言，不是878个视觉场景。新测试覆盖1280×720 / 960×720 / 1920×1080，55/68/80°FOV手枪ADS插值、右thumb关节绕背、AK移量/光心/透视减小、双手可达和骨架不变。原手枪721项仍覆盖动作/中断/切枪死亡/投掷等；玩家、库存和弹道为替身。

新测试首轮3项光心断言失败：误用lens网格节点origin而非optical lens_center；按共享光学合同改用`optic.to_global(optic.lens_center)`后通过，没有扩大误差容限。

曾尝试headless蒙皮bake诊断，引擎报告无有效注册skeleton；图形重试所得坐标又未通过空间常识校验。**这些诊断被排除，未充当皮肤接触或无穿插证明**。此轮依赖实际同机位近景观察与骨架目标测试；没有新增虚假的自动蒙皮碰撞绿灯。

## 实际画面

- 已拍同一引擎/相机/FOV/灯光的父提交与候选对比：手枪hip/ADS、右侧/后侧/左侧握持、AK hip/ADS。
- 修复截图首帧GPU蒙皮尚未更新造成“只有枪没有手”的观察工具问题：静态拍摄等待3个完整渲染帧再保存；最终交付对比包含实际手套。旧首帧图不作最终对比。
- 新增`tests/capture_fps_framing.gd`可复拍当前候选7张图；父提交对比来自保存的父版源码，仅外部留存，不提交临时旧脚本。
- 重新生成16秒/240帧连续动作视频；真实V4/导演/FSM，库存/弹道替身，Linux llvmpipe软件渲染，无音频。抽查包含放套与切换，不宣称全部240帧人工验收或完整游戏验收。
- 对比图、PNG/视频单独交付，不入源码仓库。

```sh
python tools/run_pistol_fps_checks.py --godot /absolute/path/to/godot --output /outside/repo/revision2-checks
CQB_FPS_FRAMING_DIR=/outside/repo/framing godot --audio-driver Dummy --path "$PWD" --script res://tests/capture_fps_framing.gd
CQB_PISTOL_CAPTURE_DIR=/outside/repo/frames godot --audio-driver Dummy --path "$PWD" --script res://tests/capture_fps_pistol.gd
```

## 剩余门槛

已纠正本轮主要构图/右thumb朝向和掌部错位，但不是逐顶点无穿插或最终解剖握持验收。左手指尖、食指/护圈、近景手套厚度、拉套时前臂遮挡和动作过渡仍可精修。完整项目编译/真实库存弹道/抛壳物理/声音、Windows/目标GPU与性能仍未验收。保持Draft，等待用户对右下位置和AK前移幅度的视觉反馈。

此轮可单独普通revert以回到527daa5构图；若撤整个FPS阶段，仍需同时撤上一轮共享导演/pose/Weapon接线，不影响此前模型资源，无存档迁移。
