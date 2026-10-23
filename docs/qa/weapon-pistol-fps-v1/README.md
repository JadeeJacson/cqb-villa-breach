# Pistol FPS V1 — 专项 QA / 非完整游戏验收

## 当前修订

三项用户视觉反馈后的最新结果见 `revision2/README.md`（手枪右下、虎口/拇指、AK V4前移；新增构图878/0）。以下保留首版接线历史，首版manifest仅对应当轮源码，不代表后续源码哈希。

## 来源与实际环境

- 源码通过 GitHub MCP 恢复的子集，不是完整克隆；本地最小 project.godot 仅隔离运行，未提交/替换仓库正式工程。
- 测试父分支 9fad43db6effea6ffdd8fbd44487ac4bb88e3985；已同步 main e482cf62a4b650019571d5e2a146c75b42ee831c。
- 官方 Godot 4.7.2 stable Linux x86_64，实际版本 4.7.2.stable.official.ed1daf0bf。
- 官方 ZIP SHA256 cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4，已对照并验证。
- 图形 Xvfb + Mesa llvmpipe 24.2.6 / LLVM 15 软件渲染；VSync unsupported 警告保留。不是 Windows/4060/实时性能验收。
- 未重新运行 Blender；现有枪械/手臂 glTF 原样复用，未把导入缓存、解出的纹理、截图、参考图、工具或凭据提交。

## 实际结果

| 套件 | checks / failed | 说明 |
| --- | --- | --- |
| verify_fps_pose | 62 / 0 | 现有纯姿态套件 |
| verify_fps_director | 104 / 0 | 既有导演替身测试；只补 authored_port 的 Node3D 显式类型以通过实际引擎解析 |
| verify_fps_pistol | 721 / 0 | 新真实手枪/V4/导演/FSM，库存弹道替身；实际 AK V4 与手枪切换路径也运行 |
| verify_fps_reload | 4172 / 0 | 既有基础手臂换弹专项 |
| verify_fps_reload_v4 | 4172 / 0 | 既有 V4 手臂换弹专项 |

以上本地套件退出码 0，无 SCRIPT ERROR/ERROR；不是 GitHub CI 状态。运行器遇到引擎错误、缺结果标记、非零退出或超时都失败，不因打印 0 failed 就忽略错误。聚合结果与原始日志在本目录，检查总数不等同独立场景数。

新手枪 164 骨的 pose position/scale 在动作测试结束时保持参考值；腕部目标采样最大误差 0.00000023350766m、IK failures=[]。只证明旋转解算可达，不证明皮肤接触/指尖无穿插。新组件 30/60/120/240Hz 终态测试不等于这些帧率下完整游戏通过。

## 复现

在有正式项目资源的 checkout 中先导入，再只跑受影响套件；Godot 可执行文件与输出路径按本机替换。不要提交 .godot、生成帧或最小隔离工程。

```sh
godot --headless --audio-driver Dummy --path "$PWD" --editor --import --quit
python tools/run_pistol_fps_checks.py --godot /absolute/path/to/godot --output /outside/repo/pistol-fps-checks
# 需图形环境；240帧/16秒，采样60Hz、每4tick一帧，15fps预览，无音频。
CQB_PISTOL_CAPTURE_DIR=/outside/repo/pistol-fps-frames godot --audio-driver Dummy --path "$PWD" --script res://tests/capture_fps_pistol.gd
ffmpeg -framerate 15 -i /outside/repo/pistol-fps-frames/frame-%04d.png -c:v libx264 -crf 19 -pix_fmt yuv420p preview.mp4
```

`capture_fps_pistol.gd` 使用真实 production Director、V4/手枪/AK 视图和 FSM，但玩家、库存、弹道仍为 verify_fps_director 的替身。投掷只作动作预览，不产生真实游戏手雷；release-only manager 路由另由单元替身验证。不要把视频标签中的“real V4 + Director”解读成完整游戏运行。

## 连续图形观察与失败记录

已生成 16 秒连续动作：拔枪、腰射、ADS/开火/末发、空仓换弹/放套、战术换弹、检视、副手投掷、互动、近战、步枪/手枪切换、死亡/重入。选择关键帧实际查看，未逐一人工审阅全部 240 帧，也未作完整连续播放验收。视频另行交付，不把 PNG/MP4 入源码仓库。

实际发现并修复：
- 初始 AK 手臂 z 偏移导致手枪目标超出臂展（约0.61m对0.53m）；手枪单独重设偏移，未拉长骨架。
- 首轮腕部方向/手指方向不合适，改由实际骨架手掌轴推导目标基；精细指尖贴合仍 WIP。
- 视图灯只有 light_cull_mask 导致软件画面过暗；设置真实灯层后重拍。
- 当前 main 的既有导演测试 authored_port 类型推断解析失败；仅补显式 Node3D 声明。
- 已提交中断恢复在清锁后不再推进时钟，修复后可结束恢复；拒绝释放不能误清 needs_release。
- 早期换弹/投掷下压使主要动作出画；换弹提升构图、手枪投掷改用数据化较小下压，切回步枪恢复原值。
- 取消弹匣瞬间归位，增加0.12秒归位；仍非完整逆向收匣动作。
- 关闭手感层时扳机不响应，改为独立确认射击计时驱动。

仍可见：拇指/指尖突出和握把间隙，越顶拉套前臂遮挡较大、细节动作尚机械。图形结果是候选预览，**没有标记最终美术通过**。

## 未覆盖

完整项目编译/verify/ops/UI/buddy、真实库存/弹道/抛壳物理/手雷实体/世界互动/声音、Windows与目标GPU/性能、所有宽高比和近裁剪、全动作高速中断组合。未重跑未改动的模型静态/realistic_weapons/square_reflex完整套件，不复用旧轮次绿灯冒称此轮全部通过。生产接线说明与回退见 `../../WEAPON-PISTOL-FPS-V1.md`。
