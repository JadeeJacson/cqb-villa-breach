# M870 × PR58 手臂：第二轮完善 / Draft PR80

最新状态以本文件为准；父目录为第一轮历史。远端前序检查点 `d318523f5836ca38929bb97917b5e8712f18e32a`，最终增量 SHA 见 PR80。仍 stacked on PR76，不合并 main / PR58 / PR76。

## 本轮实现

- **袖子保体积**：只为 M870 派生网格使用 GPU 双四元数蒙皮，保留 PR58 原顶点、拓扑、UV、骨架和绑定；不改骨骼位置、缩放、骨长或共享 V4 材质。法线/切线旋转与原贴图保留，16 bind 紧凑映射。已实际 Godot Compatibility 渲染；不是只靠 CPU 数学测试判美术通过。
- **捏弹与握持**：旋转 CCD 缓存装填专用拇指/食指形状，使用末节外推 pad 而非骨头头部。pad 间距约 65.43→18.27mm，弹壳插槽跟随真实 pad 中点；检视保留副手握护木。此数值不证明皮肤无穿插。
- **过渡连续性**：保留扭转前 IK seed 和连续角度展开；M870 独立 80ms 轴向 roll 响应，不改腕部目标。近战动作 0.64s，hit marker 0.30s，扩展出拳/回收曲线而非削弱动作幅度或放宽45°门槛。所有取消/再入及新近战样本后的最大前臂单步 **43.1087°/60Hz**；最大目标接触误差 **0.2185mm**。这些是程序目标，不是皮肤表面距离或观感等级。
- **近战真实时序**：M870 在 hit marker 调用原 Player 真实射线伤害/破门；按键时不提前伤害。被拒绝、切枪、死亡不会产生隐藏命中；非 M870 保留旧行为。真实 Enemy 碰撞夹具验证一次且仅一次提交。
- **投掷真实接线**：手持闪光/破片复用实际投掷物轮廓，掌面朝向和持物位置调整；在0.30s实际释放点隐藏手持道具，扣真实库存一次。拒绝投掷不改 pending 类型；准备/释放/完成/拒绝/取消反馈走既有 HUD signal，但不启动 WeaponManager 第二动作钟。事件日志限制512条。
- **附件/画面比例**：真实 Player/overlay 数值检查 DOT/SCOPE × 1024×768、1280×720、1920×1080，光学中心误差<0.5px、枪口对齐<1mm、IK可达。已逐张审阅10张最终红点动作图及1张4:3 scope ADS，不等于已逐帧审阅所有组合。

## 实际验证

`logs/final-checks/summary.json`：M870 **1732/0**；compile **85/0**；director104/0；基础/V4换弹各4172/0；refiner30/0；pose62/0；render_layers11/0。无引擎错误；director有1条故意装配失败 warning，导入有1条嵌套工程 warning。检查数主要包含逐帧骨骼不变约束，不是1732种独立动作。

`logs/full/summary.json`：verify **804/5仍失败**；ops230/0、UI24/0、buddy72/0、fps_state218/0。五条失败与第一轮标签相同：旧窄FOV、后处理/VM/HUD层、ADS HUD点、旧步枪枪口0.460m、旧换弹枪口0px。不开 M870 开关的路径；本轮没有修复它们，不能称全回归绿。该长回归在最后 HUD signals-only 修复前运行；最终相关套件在该修复后重跑。第一轮旧模型262/0及退出泄漏属于历史，不冒充本轮重测。

### 红→绿历史（不删除失败）

初始red1398/4；dq1逻辑1398/0但4引擎错误(CUSTOM数组类型)，判失败；dq2改正确浮点数组1398/0；pinch1 1405/0；melee-red1538/4复现按键提前伤害；melee-green1538/0只是当时窄覆盖。related/continuity-probe新增全样本连续性后1624/1，最大60.118°；stable-frame实验1624/3（54.116°/58.768°）已撤销；melee-curve1638/1（46.840°）不验收。twist-response1638/0但1条6实例ObjectDB泄漏warning；matrix清理夹具后1662/0、0测试warning。throw-feedback-red补充HUD反例3失败，修复后throw-feedback-green1732/0。最后 final-checks1732/0、85编译探针，所有新增反例后仍保留45°门槛。

## 实机证据与复现

[evidence.html](evidence.html) 是自包含真实引擎截图/22秒静音视频证据，下载文件在浏览器打开即可（GitHub通常显示HTML源码）；不是手绘/合成游戏画面。视频330帧/15fps离线推进，使用真实 Player/Weapon/overlay，但 lab 的动作请求与弹药预设是确定性夹具，不是人工真实键鼠录制。HUD signals-only 修复不改变这些姿态画面。`capture-manifest.json` 保留原PNG、帧序列及MP4摘要；网页预览使用压缩WebP，视频原字节嵌入。`source-manifest.json` 保存运行源文件blob/SHA256。

运行官方 Godot 4.7.2；`start-m870-fps-arms-lab.bat`，或普通游戏设置 `CQB_M870_FPS=1`。默认入口/装备/存档不变；关闭环境开关回退旧显示。LMB开火/RMB瞄准/R逐发装填/J检视/Shift冲刺/F交互/V近战/G闪光/B破片/1、2、3切换；I夜视保留。总装载上限6发，不是6+1膛室仿真。

```bash
python tests/run_regression.py --godot /path/to/godot --suites m870_fps_arms compile fps_director fps_reload fps_reload_v4 fps_refiner fps_pose render_layers --output /outside/qa
# actual software rendered lab; add --m870-scope for scope and --m870-sequence for330 frames
DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 res://scenes/labs/m870_fps_arms_lab.tscn -- --m870-capture=/outside/stills
```

Godot `4.7.2.stable.official.ed1daf0bf`，Linux llvmpipe/Dummy，非 Windows/RTX4060/实时性能验收。首次缺libXcursor渲染失败日志保留；恢复依赖后最终录图/序列0引擎错误，VSync warning保留。

## 未验收 / 保持 Draft

肘部暗褶与部分检视指尖仍粗糙；持雷材质在近距离灯光下偏白、细节不足，握持并非最终精修；精确皮肤接触/穿插未自动证明。F仍是通用推手，未分别完成门、上铐、救援动作。没有新增Blender烘焙clip库。音效/真实键鼠手感、Windows硬件/导出包、第三人称/AI/掉落枪未验收。不把数字通过或离线录图称为全部动作最终美术完成。

最终代码/测试/日志提交：`22fa7d6e5ca89a671edce2497804ef3f203f808d`。关键18个shotgun文件与Player/UID远端blob已逐字节摘要对照；媒体另一个正常增量提交，见PR head。
