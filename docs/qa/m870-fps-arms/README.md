# M870 × PR58 改进手臂：第一轮历史（WIP）

> **最新第二轮实现、1732项检查与真实演示见 [round2/README.md](round2/README.md)。下文保留第一轮时点，不作为当前近战/道具行为说明。**

## 范围与依赖

- Draft PR80：`feat/m870-fps-arms-pr58`，stacked base 为 PR76 的 `feat/m870-user-model-20261023`（`f524ab6460e46d793e7b2bde91712d561c08a494`）。没有合并 main、PR58 或 PR76。
- 用户明确指定 PR58 的改进手臂。四个共享文件从 `3ae5b70bf36725a65f37f12f62a2d03e551f457e` 选择性移植：V4 构图/低肘、袖子体积、扭转分支与基础换弹视图扩展点。未引入其手枪、匕首、第四槽或 CS01 功能。
- 原始 M870 GLB / Blender 文件不改；枪体完整尺寸与枪托保留，不通过骨骼平移/缩放/改骨长凑接触。动作是 **GDScript 时间轴 + 旋转 IK**，不是新 Blender 烘焙 clip / 人工精修动作库。
- 这是第一版可试用接线，**不是所有动作的最终美术验收，也不是生产发行完成**。

## 如何观察与回退

用官方 Godot **4.7.2**，运行 `start-m870-fps-arms-lab.bat`（可用 `GODOT_EXE` 指定编辑器），或打开 `scenes/labs/m870_fps_arms_lab.tscn`。

普通游戏也可在启动前设 `CQB_M870_FPS=1`，M870 槽使用相同真实 Player → WeaponManager → Weapon 管线。未设开关仍保留原模型路径；默认入口、默认装备与存档格式不变。回退即不设该开关，或关闭本 PR；PR76 模型接入不受影响。

- 左键开火；右键瞄准；R 逐发装填；J 检视；Shift 冲刺；1/2/3 切换。
- F 交互使用原 Player 规则，叠加一次通用推手；V 近战使用原 Player 命中规则；原投掷键仍使用 WeaponManager 的真实投掷物与库存。
- 交互不是针对每扇门、上铐、救援、物证分别制作的 IK；近战命中没有被本 PR 迁移到动画 hit marker。不得把通用表现称为这几种交互的完整同步制作。

## 动作与职责

| 已接线的第一版 | 当前实现 |
|---|---|
| 待机、走动/站蹲、冲刺、ADS、拔收枪 | 既有运动/相机 + M870 专用姿态目标、真实光学中心；72° VM FOV，枪托保留 |
| 开火、扳机、后坐、泵动与抛壳 | Weapon 真实弹道/扣弹；可见后坐；主手扣指，副手随真实护木/套环移动 55mm；泵动仍可保持 ADS |
| 战术逐发装填 | 取弹 → 送至装填口 → shell_insert 单发提交 → 循环 → 回握；不借用 AK 换匣/源文件 cap_off 动作 |
| 打空装填与恢复 | 空仓装填结束后可见泵动；未完成泵动锁定射击，切枪/死亡不能暗中完成上膛 |
| 检视、近战、通用交互、投掷 | 状态与原游戏入口接线，M870 的近战/投掷构图独立缩放；手雷道具仍是粗略几何占位 |
| 切枪、死亡、装填打断 | 已提交弹保留、未提交弹不转移；手部/道具取消与再入；枪身转枪与回握同时平滑复位 |

只有状态机持有动作时间（120Hz）；Weapon 保持弹药/弹道、逐发去重 token、待泵动/待抛壳权威；视图只采样动作钟并写手与活动件。枪整体最终姿态由专用 view 写入。共享姿态管线不改，M870 子类在残差连续性处理前缩放动作目标。

**弹药口径**：总装载上限仍为 6 发，不是独立的 6+1 膛室仿真。复用既有 `mags` 容器存储备弹数量，不新增存档 schema。每次 shell_insert 从真实备弹减一、装载加一，重复 token 拒绝。旧 start_reload 委托到新状态机；旧整匣 `_finish_reload` 在接管期间不能结算。

**时序**：load_begin 0.36s；每发 0.62s，提交 0.48s；load_end 0.36s；泵动 0.70s（后止点/抛壳 0.34s，前向锁定 0.70s）；射击动作至少保持原 68rpm 的间隔。开火打断装填会完成当前单发、收手，再次按火才能射击，不会瞬移手中弹。切枪/死亡立即取消，仅保留已提交弹。

## 手臂适配与实际修正

- 使用 PR58 同一 V4 蒙皮/材质/袖子细化、低肘 poles（L -0.65/-0.85/-0.20，R 0.45/-0.85/-0.05），不改骨骼 origins/scales/rest。
- 握持/镜头/肩部/取弹配置集中在 `assets/fps/m870/grip_profile.json`。完整长枪不能照搬 AK 的眼距与肩位；肩部根的整体位置单独标定，避免把源袖子封口放进画面。
- 源弹壳四件组合，持弹点来自当前拇指/食指末节，而不是腕部/掌骨平均点。副手取弹点留在肩前，避免穿过肘部 pole 平面。
- 从 PR58 主值扭转分支初始化，随后围绕上一帧连续展开；解析 IK 用上一帧 **扭转分配前** 的旋转作初值，避免把已分配 roll 反复累加。隐藏后重入重新建立低准备分支，装填取消同时平滑枪身滚转和回握。
- 这不证明蒙皮/手指完全无穿插；袖口/肘部褶皱和握持细节仍粗糙，保留 WIP。

## 复现命令

```bash
python tests/run_regression.py --godot /path/to/Godot_v4.7.2-stable_linux.x86_64 \
  --suites m870_fps_arms compile fps_director fps_reload fps_reload_v4 fps_refiner fps_pose render_layers \
  --output /outside/repo/qa

# actual room / Player / Weapon / overlay; llvmpipe on Linux
DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 godot --path . \
  --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 \
  res://scenes/labs/m870_fps_arms_lab.tscn -- --m870-capture=/outside/stills

# 330 frames / 15fps; each frame advances four production 60Hz steps
# tactical/empty ammo presets are setup fixtures, not a second firing/ammo implementation.
DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 godot --path . \
  --rendering-method gl_compatibility --audio-driver Dummy --resolution 960x540 \
  res://scenes/labs/m870_fps_arms_lab.tscn -- --m870-capture=/outside/sequence --m870-sequence
```

录图等待 3 个渲染帧；画面来自实际 Godot，不是手绘/合成演示。连续视频是离线确定性推进、无真实音频；不是实时 15/60FPS 性能数据。最终10张关键帧已逐张审阅并记录在 `visual-review.md`；330帧生成完成，离线视频22秒。没有宣称实时完整播放、真机性能或交互体验验收，不用 headless 数字替代画面检查。

## 测试、失败与限制

固定官方 `4.7.2.stable.official.ed1daf0bf`；官方归档 SHA256 `cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4` 与发布 digest 相同。

- 最终热键修正后专用测试 **1394/0**、compile **82/0**（`logs/hotkey-checks/summary.json`）；此前完整相关套件为 `logs/delivery-checks/summary.json`。大部分检查是连续逐帧骨骼位置/缩放不变，不是 1394 种动作。包含所有取消样本的最终断言，不只测前一段或最后一帧。
- 最后一次专用采样腕目标误差约 0.227mm，动作内 60Hz 前臂最大单步约 37.42°（门槛45°未放宽）；枪体最近深度约 67.54mm，超过 10mm near + 50mm 后坐余量。未将隐藏后重入的世界坐标重设计入“连续可见腕速度合格”；全局腕步长统计也包含这些重设，不能冒称所有过渡均精修。
- 相关已实测：基础/V4 换弹各4172/0、refiner30/0、pose62/0、render_layers11/0；导演104/0（一个故意装配失败的 warning）。初次导演测试因旧 authored_port 类型推断 Parse Error 超时，已用明确 Node3D 类型解除，失败日志保留。
- 全游戏本轮：verify804/5 失败；ops230/0，UI24/0，buddy72/0，fps_state218/0。5 项是旧窄FOV、后处理/VM/HUD层、ADS HUD点、旧步枪枪口0.460m、旧换弹驱动0px；不开 M870 试用开关的路径。不能说全回归绿，也不能把不同覆盖/时序计数差异宣称是本 PR 修复旧问题。
- 原模型入口本轮262/0，退出有9个 ObjectDB 实例泄漏 warning。各次专用测试退出 warning 数有0/1的差异，导入有1个嵌套 tests/light_isolation 工程 warning；原始记录保留，不隐藏。

失败演进完整保留：首轮1000/3（可达/接触/固定tick采样）；肩位/朝向/近战修正后1000/0仅代表当时窄覆盖；扩展光轴测试1314/1来自冻结测试相机未同步，修正夹具后通过；新增前臂连续性门槛后发现约179°跳变，单改角分支/单改初值均不足。中途 twist-fix5 的早期绿色没有覆盖后续取消样本，**不作为最终连续性验收**；最终断言移到所有取消样本之后，fix6 仍1393/1，继续修正重新拔枪、取弹路径、回握与转枪共同复位，fix7/8 才1393/0。没有删反例、放宽45°或隐去失败。

**未完成**：精确手指/蒙皮表面穿插检查与最终美术；针对门/上铐/救援分别制作动作；真实音频/键鼠手感；Windows RTX4060 与导出包；第三人称/AI/掉落枪；最终附件组合/分辨率矩阵。当前数值与程序动作只是候选，不是 AAA/生产可用认证。


## 本轮交付证据

最终按键：J 检视，保留 I 夜视；G 闪光弹、B 破片弹。最后一次录图后仅修改检视按键及相关测试/文档，不改变姿态。`capture-manifest.json` 记录10张最终PNG、330帧序列及22秒静音MP4的 SHA256；原始截图/视频作为会话附件交付，不把二进制伪装为文本推送。`source-manifest.json` 记录本次提交运行源文件的 Git blob SHA 与 SHA256。

最终仍有可见袖子扭折、手指松散/接触与投掷道具占位，保持 Draft，不自动合并。
