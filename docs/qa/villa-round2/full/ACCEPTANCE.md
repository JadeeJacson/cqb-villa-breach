# 第二轮交付：整栋正式任务与行为整合

## 当前结论

**第二轮工程接入与自动化验收完成；提交在 PR25 分支，未合并依赖链。** 入口为正式 `scenes/main.tscn`：地图选择“别墅”后使用原37房间/30门的整栋精装环境，不再只是B1独立样板。其余三张既有地图仍走原构建器。旧几何测试可显式 `--legacy-villa`，不会用旧图数字冒充新图验收。

本结论不包含后续M7的Windows RTX4060实机帧率、人工听感/手感或打包发布。不把Linux离线固定步长等同实时性能，不把自动操作等同人工试玩。

第一轮按制作人决定已收口。到达厅取景、原420图精查不再是待办；历史记录未伪改通过。已接受的阴影/灯光/曝光配置保持原样，已回归的音频退出问题不重列待修。没有新枪械、新地图、额外装修或人物V3/武器实验支线合并。

## 实现

- 正式全栋adapter：同一份LevelDefinition提供出生/楼层/门/敌人/人质/物证/撤离锚点；验证真实Player胶囊、导航归属、5cm水平误差与原max_climb垂直契约。没有缩胶囊、改地板或放宽原bake门槛，构建失败不静默回退旧图。
- 四种既有玩法复用原GameManager/ObjectiveDirector：清剿为全部嫌犯+三份物证+前院同层撤离；人质位于二层浴室和地下档案室；客厅守点、二层装置与外围增援锚点也改用当前整栋数据。81项契约覆盖四种模式的正式构建、对象、锚点、开始/暂停/清理。**三次完整实战循环是清剿，不宣称四种模式均已人工通关。**
- 原Enemy/Buddy机制保留，新增scene-owned动态门退让。实际门扇反向堵路时用正常关门/后退/重规划处理；动门的真实下一帧盒体与角色相交时等待，空间清开后继续，不能推挤角色穿墙。转向在完全关门前锁定，不再因相反侧重复推门瞬间翻边。
- 新别墅Enemy采用生产Buddy既有的0.2m路径点和Recast高度偏移，避免旧0.7m提前跳点切过B1扶手/门角；1.2m目标到达策略不变。
- F真实遮挡：前景嫌犯和实墙挡住背景门，背景门不能抢走上铐。HUD初始致盲值明确为0，修复首次正式画面假过曝；没有重调灯光或阴影。纯视觉枪模弹簧步长上限1/30s，避免编译/软件渲染长帧导致几何发散；不改枪械数据、弹道、射速、物理或模型比例。
- 实际重试与菜单换场景时清理Effects场景引用，避免第二次构建访问已释放世界。

## 最终硬门槛

官方Godot `4.7.2.stable.official.ed1daf0bf`。`accepted/summary.json`是最终完整一轮结果；11套件 **626检查/0失败，全部退出0，0引擎错误、0警告**。

| 套件 | 检查 | 内容/边界 |
| --- | ---: | --- |
| verify_full_mission | 81 | 四种玩法正式构建/锚点/对象/开始/暂停/清理 |
| verify_full_routes | 462 | 46路线×双向，92个真实Player输入+92个Buddy原生运动样本；不是自主战术认证 |
| verify_dynamic_doors | 6 | 保留反向门扇盲走失败反例；同处Buddy实际恢复通过 |
| verify_interaction_occlusion | 7 | F遮挡、真实上铐计数、实墙、正常门交互 |
| verify_door_side_lock | 6 | 两侧全开重复推/长按不能瞬间换边，关后另一侧能开 |
| verify_door_sweep | 4 | 实际旋转盒体不穿Player，清开后继续关闭 |
| verify_initial_flash | 4 | 初值0、实际PostFX参数、真实闪光仍生效、清除恢复 |
| verify_viewmodel_stall | 4 | 长帧弹簧有界、相机同步、不移动Player |
| verify_autonomous_ai | 13 | 原生Buddy FOLLOW与Enemy跨层共6组，严格单步≤0.18m；Enemy显式每480帧提供持续ALERT目标意图，不冒充听觉/视觉认证 |
| verify_formal_flow | 12 | 生产致死damage→实际失败结算→重试→暂停→菜单→重进→释放；不是额外实战胜局 |
| play_full_mission | 27 | 三次真实清剿闭环，含两次真实Results重试 |

### 最新三局实际任务

自动操作只输入移动/瞄准/射击/F/V；敌人与搭档保持活跃。没有写入HP、弹药、敌人状态、处理计数、遍历中的角色位置，也没有合成胜利事件。机位/出生位置只在场景正常初始化时由生产代码设置。物证射线和真实F交互逐个验证，三层均实际步行到达，最后回前院同层撤离圈。

| 局 | 击毙 | 逮捕 | 物证 | 射击数 | 剩余HP | 最大水平单步(m) | 结果 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 1 | 6 | 3 | 3 | 27 | 100.00 | 0.06000 | 胜利 |
| 2 | 7 | 2 | 3 | 23 | 100.00 | 0.04405 | 胜利 |
| 3 | 6 | 3 | 3 | 21 | 72.65 | 0.04478 | 胜利 |

严格0.18m单步门槛未放宽；离线fixed-fps60不是实时FPS。采样初始摆放不计为遍历瞬移。门口需要正常后退/侧步的情况由真实输入完成，不隐藏门/楼梯，不改碰撞。

### 导入、编译与既有兼容

- `release-legacy-final/import.log`：编辑器导入退出0，0错误/警告。
- `release-legacy-final/compile.log`：原61个脚本编译通过，0错误/警告。此前本地恢复缺三个原文件导致58/61；现从固定远端29df17ee恢复并核对原Git blob，不改仓库原文件；失败日志保留在`compile-missing-local-dependencies/`。
- 显式旧图：verify802/0（`serial-legacy-verify/`），ops230/0、UI21/0、Buddy72/0（`release-legacy-final/`）；均无引擎错误。verify与Buddy各有一次4个ObjectDB实例的旧夹具退出警告，照实保留，不能写成整个工程零警告，亦无证据说这是原音频修复回归。
- 同时跑软件渲染/多个引擎进程时，旧verify的商场异步烘焙固定等待产生17项不可达失败。该原始运行在`release-legacy-final/verify.log`中保留；无渲染争用串行复测802/0，未改断言/阈值或修改商场。此旧夹具时序敏感性是已知测试限制，不把失败日志删掉，也不将旧图检查包装成新别墅检查。

## 实际画面

`visual-release/`保存三张1280×720原始Forward+ PNG的无损ZIP/base64分片、SHA256索引和还原器；逐张查看正式菜单、运行和暂停。实际Linux/Xvfb/Vulkan llvmpipe，显式Dummy音频，离线fixed-fps60/force_draw，仅作画面检查，不作性能/听感认证。已修复初始假致盲和长帧枪模发散；已认可的环境阴影保留。

```bash
python3 docs/qa/villa-round2/full/visual-release/restore.py --output /tmp/villa-render
```

## 红绿与失败记录

- `interaction-red.log`：7/5→`interaction-green.log`7/0，实际背景门抢F。
- `door-side-red.log`：6/4→`door-side-green.log`6/0，实际门扇瞬间换边。
- `initial-flash-red.log`：4/2→`initial-flash-green.log`4/0，实际PostFX初值。
- `viewmodel-stall-red.log`：4/2→`viewmodel-stall-green.log`4/0，长帧弹簧。
- 初版路线462/40、旧姿态/退让失败、Effects失效引用、操作器长按真实时钟/错误目标/墙后门选择与铰链侧绕行等历史尝试均保留。`acceptance-attempt01/`、`release-acceptance-attempt/`不应当作最终通过；最终结果只读`accepted/`。操作器先前的失败不通过写敌人状态或胜利事件绕过，而以实际可见F射线、正常长按/后退/侧步完成。
- 首次Forward+采集的ALSA设备错误和超时是本机采集配置失败；后续显式Dummy驱动三图保存0、退出0、无错误警告。不声称完成真实听感测试。

## 复现

```bash
G=/path/to/Godot_v4.7.2-stable_linux.x86_64
# 正常游戏入口，不带任何测试开关
"$G" --path .
# 第二轮全部硬门槛；存档和日志必须放工程外
python3 tests/run_villa_round2.py --godot "$G" --output /tmp/villa-round2
# 原几何兼容套件请串行、无重渲染争用运行
python3 tests/run_regression.py --godot "$G" --suites compile verify ops ui buddy --legacy-villa --output /tmp/villa-legacy
# 原始正式画面（需要显示环境；固定步长明确不是性能测试）
ROUND2_CAPTURE_DIR=/tmp/villa-render "$G" --audio-driver Dummy --fixed-fps 60 --path . --resolution 1280x720 tests/villa_round2/capture_formal.tscn
```

第二轮不自动合并Draft上游依赖，不发布未测Windows二进制。后续工作进入原总计划的后续阶段，不将第一轮已接受项目重新翻回待修。
