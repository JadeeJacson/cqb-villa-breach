# 人物 V2：最终源、干净项目与原生控制 QA

固定Blender4.5.4 LTS、Godot4.7.2、MPFB2.0.18。独立人物支线；不是生产角色/整图游戏验收。源指纹见source-fingerprints.json，运行时测试输入见runtime-delivery-files.json。

## 实际结果与原始证据

| 范围 | 结果 | 文件 |
| --- | --- | --- |
| 原基线复现 | 7样本/7失败，程序非零退出 | hold-baseline-recovered.json、.log |
| 最终真实几何 | 448整数/半帧样本/0失败，3个内外判定夹具 | hold-final.json、.log |
| 原生控制/恢复 | 33/0，4两骨链、8目标/pole，164变形rest不变 | authoring_rig_report.json、authoring-recovered.log |
| 另开Blender | 14/0，实际手套/鞋身蒙皮跟随 | authoring_roundtrip_report.json、roundtrip-recovered.log |
| Godot干净独立项目 | 59/0，正例probe错误0、警告0 | godot-result.json、godot-probe.log、godot-import.log |
| Godot负例 | 缺模块/缺ready动作/错误inverse bind，各自正确拒绝 | godot-*-probe.log、godot-result.json |
| 全新源目录重建 | 固定扩展→基础人体→角色→原生约束33/0→重开蒙皮14/0 | reproduction-*.log |

最大支撑手相对位移误差9.4164e-7m，旋转误差0°；最大左右前臂—掌夹角约58.02°/68.69°；枪托最近衣服表面约34.84mm。95°仅为防明显反折的研究门槛，不是医学/人体工学标准。几何测试分别做真实三角相交、临时封口诊断体积包含；不把开放袖口最近法线符号当内外判定，也不宣称全部人体网格之间均无碰撞。

另开进程的表面测试，左右手各1550个、左右足各360个>95%同肢体骨子树权重样本，最坏误差约0.0822mm，门槛3mm；确实读取evaluated skinned mesh，不是只验骨头head。

图形环境为Linux/Xvfb、Mesa llvmpipe OpenGL Compatibility。六个runtime日志各保留一次不能设置V-Sync的驱动警告；capture marker error=0。不要将headless正例的零警告移用于图形，更不能推断Windows/RTX4060帧率。逐图记录与图像指纹见visual-review.json；PNG不提交仓库。

## 失败与恢复纪律

- 原基线右掌方向约126°，并有枪托/衣服或装备穿插，增强门禁7/7失败；最终完整448/0。中间曾出现7/7与4/7失败、跪姿靴筒翻环，修形后重新验收，而不是只挑一个静帧。
- 早先重新打开夹具只按wrist>95%选点，手掌实际上分布在metacarpal/finger，出现零样本；修为完整同手骨子树，仍用>95%与3mm门槛。没有为变绿改蒙皮。
- 本轮制作工作区发生旧快照回退；较早候选完整原始文件未在该快照保留，不能宣称全部恢复。已从会话保存补丁恢复代码，原始foundation.blend/buddy_v2.blend不覆盖，重新生成上述基线/最终/原生/往返/Godot证据和全部视图。旧通过次数不作为恢复后成绩。
- 恢复脚本先遇到重复字符串定位与一条历史拒绝补丁的文本不匹配，均停止；排除拒绝补丁，并只修说明文本换行后再构建。本片不将这些恢复命令失败冒充模型通过。
- 真正空目录打包发现parts子目录没有创建（package-clean-missing-parts-failed.log）。补上mkdir(parents=True)，重新包装干净11模块，再导入/正例/三类负例通过。干净目录测试不是仅复用旧导入缓存。
- 初次GUI有首次启动面板挡图、在GUI上下文执行生成器也曾失败；不作为控制器证据。正式支持后台生成，正常GUI打开保存文件；本次正常控件图无面板遮挡，另开进程测试也独立通过。

## 复现与边界

完整命令、固定输入、八控件、Limb_IK与生成文件安全规则见[制作README](../../../art_sources/characters/v2/README.md)。发布目录只含manifest的11份标准glTF与文本脚本/证据；不含旧分片、PNG提取、.import、.godot、project.godot壳或.blend二进制。

本轮主游戏verify、ops、UI、Buddy全量回归**未运行**。Windows4060/朋友试玩包、精确贴肩/瞄具、跨clip过渡、脚滑、游戏事件/换弹/交互/布娃娃/LOD/命中区/夜视识别与生产接入未验收。原生目标只初始化ready首帧，其他动作先关IK/重对齐；简化服装/材质不是美术定版。二进制源Git LFS提交/拉取链仍未完成。

## 最终远端检查点补验

先提交独立分支并建立PR #1保存75个阶段文件，再补验与收口；源/运行时文件指纹保持不变。补验原始记录在`final-checkpoint/`，逐张观察与21份图像指纹在`visual-review.json`：14源视图、6实际Godot画面、1正常Blender原生控件视图。只接受独立工程支线的可观察状态，不把接缝/材质、实际贴肩/瞄具、跪姿接触或跨clip过渡写成最终美术通过。

- 当前交付输入：干净导入59/0、引擎错误0、警告0，三类故障反例均按预期非零拒绝。
- 全新源重建的运行时输入：另外的干净项目同样59/0、错误/警告0、三类反例正确拒绝；不叠加计数冒充118种不同断言。
- 当前原生编辑源另开Blender再次14/0，源SHA与已验收编辑源相同。
- 六组图形进程退出0、capture marker error=0、引擎错误0；每组仍有1条不支持V-Sync的驱动警告。使用显式Dummy音频，只验证图形，**没有音频验收**。首次缺Xvfb/图形库，以及随后默认ALSA找不到声卡的原始失败日志保存在`final-checkpoint/environment-failures/`，不删除报错来伪装零错误。
- 全新源重建的14份资产文件中8份逐字一致、6份不一致（manifest及5份模块），完整差异名单保留；本轮只证明功能重建/导入通过，**不宣称全部逐字节可复现**。
- 较早把增量壳连同生成的.blend直接交给Godot，因缺少原main已有的`art_sources/.gdignore`而触发Blender路径错误；失败日志保留。真实仓库该文件不改。本次重建验收采用只含交付运行时的干净项目，未把制作二进制交给引擎导入。
- 补充完整性脚本曾错误地在旧制作目录寻找create_foundation.py而停止；改按实际完整重建目录比对九份脚本，最终一致。此为辅助路径校验失败，不是模型/动作通过结果，未改资产使其变绿。

主游戏verify/ops/UI/Buddy全量、Windows4060及Git LFS二进制版本链仍未验收；不因本次补验改变这些边界。

## 发布保护

以已发布起居翼d1e2eace67a639204bde7daa827c11200ea244e3为真实基准。两份计划/重构账及第三方声明逐字保留旧前缀后追加；其余生产代码/地图/项目配置不改。先远端PR检查点，再保留分支提交历史普通merge到main；不force-push、不推本地合成历史。发布前从真实Git树和文件blob预计算完整新树，按固定commit读取远端根目录blob/tree SHA并重算root tree核对整棵树；合并后再核对main精确commit和root tree。不仅检查标题或文件数。
