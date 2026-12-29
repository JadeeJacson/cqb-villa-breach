# 下一阶段 · 人物与第一人称视觉表现（规划）

本计划来自 2026-12-27 01:02（UTC−6）的用户补充。先完成当前 Q 阶段的环境美术收尾，再处理人物表现。沿用 [PR #91](https://github.com/JadeeJacson/cqb-villa-breach/pull/91) 的独立实验、固定对照、逐切片验收原则。**本文件仅规划，不代表已接入正式角色，不自动延长现有24小时任务。**

## 基础与优先级

| 阶段 | 具体工作 | 验收门槛 |
|---|---|---|
| C0 · 资产与动画基础 | 复用已锁定的独立实验，核对人形模型、骨架映射、动画资源、许可；建立一个不含玩法的独立人物陈列场 | 资源导入不报错，可切回原始静态姿势；不改游戏角色或控制逻辑 |
| C1 · 普通全身动作 | 先用 AnimationTree 的简单混合做站立、步行、转身等普通动作表现，再和动作匹配的独立样本比较，避免将新插件本身当质量提升 | 固定机位录像对照，检查脚滑、穿模、过渡突变和视觉动画开销 |
| C2 · 布娃娃展示 | 独立中性人形模型的自然失衡、倒下、静止/复位展示，与普通预录姿势比较；不与伤害、命中、角色控制或游戏碰撞关联 | 独立展示稳定可复位，检查明显穿模、抖动、资源释放；真实录像和实际帧时间另测 |
| C3 · 第一人称视觉 | 第一人称手臂外观及通用待机/普通移动动画，统一手臂模型、材质、骨架和动画资源；用固定相机的独立预览比较，避免改变实际操作、视角或控制规则 | 手臂/衣袖无异常拉伸、动作过渡自然、材质一致；不接入实际武器或操作 |
| C4 · 虚构道具外观 | 自制或明确许可的纯视觉 glTF 道具模型，独立展示不同造型、材质、局部几何质量、低面级别和通用陈列/切换外观动画；不复制真实枪械结构或实际使用动作 | 统一材质纹理与资源预算；只比较视觉模型，不含真实操作、机构、弹道、命中或其他武器功能 |
| C5 · 整体验收 | 各展示单独 A/B，记录真实资源、动画质量、生命周期及原生性能；合格的纯视觉资产另行评审后再决定是否接入 | 实际模型与动画录像、原生GPU开销与回退边界；不以 headless 结构验证替代视觉验收 |

## 开源来源：先吸收框架，再选合法资产

- [Godot 4.7 AnimationTree](https://docs.godotengine.org/en/4.7/tutorials/animation/animation_tree.html) / [骨架重定向](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/retargeting_3d_skeletons.html)：使用原生动画资源和骨架映射的思路；简单方案优先。
- [ItsAshn Motion Matching 固定提交](https://github.com/ItsAshn/godot-motion-matching/tree/4caa8cd5a7d3ebedc2605b92b284a16c519a4c7a)：原实验317帧/6段、MIT，参考普通动作匹配，不引入战斗或AI行为。现有演示是标准人形，尚非正式角色。
- [Active Ragdoll 固定提交](https://github.com/DanilKhmyrov/godot-active-ragdoll/tree/09c62fdcc74f4706cad5a7a2a6d66fec1e53e99e) 与 [Godot 官方布娃娃示例](https://store.godotengine.org/asset/godot-foundation/ragdoll-physics-demo/)：参考独立人形动画和物理布娃娃展示；原实验代码MIT、人形动画CC0。不得把纯演示的结果当正式人物录像。
- [GDQuest FPS Arms 固定提交](https://github.com/gdquest-demos/godot-4-FPS-arms/tree/c76bc362b488e71c375837226eebdb15f5e4e5b2) / [许可](https://github.com/gdquest-demos/godot-4-FPS-arms/blob/main/LICENSE)：软件MIT、美术CC BY-NC-SA 4.0，只参考普通手臂动画与模型外观；不把其美术资源打包发布、亦不移植武器或操作系统。
- 模型资源优先自制或 CC0/明确允许再分发的原创虚构道具；未完成逐文件许可审计之前不导入、不声称已获取资产。现有环境 CC0 PBR 可作为通用表面材质参考。

范围：纯视觉与独立非战斗演示，原游戏角色/武器流程、AI、伤害、物理交互、视线/控制和任务判定不修改。先做可验证的简单表现，避免在未看到原生画面前把动画框架或模型堆进正式游戏。现有第一人称/人物/布娃娃实验入口不删除。


## C0/C1 · 第一轮实现：真实骨架与动画过渡对照（2026-12-27）

用户已要求开始执行，制作周期缩短但验收质量不降低。先完成一个能真实运行、可重复获取资产的纯视觉切片，再推进其余人物表现。此轮采用原生 AnimationPlayer 自定义混合时长，而非先引入 AnimationTree/Motion Matching；因为当前只比较两种过渡方式，单一播放器足够，减少资源与图层干扰。不是生产角色控制器。

- **真实素材**：原实验已锁定的 Quaternius [CC0 mannequin](https://github.com/DanilKhmyrov/godot-active-ragdoll/blob/09c62fdcc74f4706cad5a7a2a6d66fec1e53e99e/demo/mannequin/mannequin.glb)，[模型许可](https://github.com/DanilKhmyrov/godot-active-ragdoll/blob/09c62fdcc74f4706cad5a7a2a6d66fec1e53e99e/demo/mannequin/LICENSE.txt) / [动画许可](https://github.com/DanilKhmyrov/godot-active-ragdoll/blob/09c62fdcc74f4706cad5a7a2a6d66fec1e53e99e/demo/mannequin/LICENSE-UAL2.txt) 均已核对 CC0 1.0。原始 53 骨关节、13,744 三角形、材质及 mesh 数据保持；并非最终写实人物美术资产。
- `tools/character_visual_lab/prepare.py` 只接受固定 Git blob SHA，优先读取既有 Open Effects 本地缓存，也可明确指定已下载文件。生成 4 个普通动作（idle、idle talking、walk、formal walk），重打包所需 accessor/bufferView，产物 6,671,104→1,279,976 B（−80.8%，是**资产文件长度**，不是运行时内存或帧率）。不覆盖已有产物，单独 `artifacts/character_visual_lab/`（原 gitignore），无自动联网、无本地用户配置更改。保留源许可归属。
- 独立场景 `scenes/labs/character_visual.tscn`，同一人形资源两份实例，左侧即时切换，右侧0.28s原生动画混合。F1 idle、F2 talking、F3 walk、F4 formal walk、F5 近/宽固定镜头。只展示原地循环，不声称为实际 locomotion、已解决脚滑或手部穿模。无角色控制、物理体或运行时玩法集成。资产缺失时显示准备指令，原游戏不动。
- Godot 4.7.2 ed1daf0bf 隔离资源导入完成，运行实际源资产合同 **79/79**（零ERROR/WARNING）。包含真实两具53骨、4个动作验证、共享 animation resource、53骨逐点有限值与切换后状态，0.15秒抽样最大骨姿态差 0.797250 rad，0.75秒后差 0.000691 rad。说明混合真实发生和收敛，**不是视觉舒适度或实际运动质量的评分**。独立 Python 审计 1,287 个保留 accessor payload 与元数据一致，源节点/材质/骨关节/动画通道及插值保持；同源生成字节一致、改坏源被拒绝。不加入原 22 项环境合同名单（本展场需单独准备资产）。
- Blender CPU 用同一裁剪 GLB 的真实骨架与 idle 关键帧完成 640×640 离线 48 sample 预览，已目视检查。这是素材与姿态的审查，不是 Godot 展场原生截图。全身可见，素材为风格化标准人形，不能当作写实正式人物。原生GPU、动画过渡视觉、正式角色适配仍未验证。

### 独立运行
```powershell
python tools/character_visual_lab/prepare.py
```
如果具备原 Open Effects runtime，会复用原文件；也可 `--source <path-to-pinned-mannequin.glb>`。已有本地输出不覆盖。打开 Godot 编辑器并运行 `scenes/labs/character_visual.tscn`（F6）。可选离线合同（准备资产后）：
```text
godot --headless --path . --script res://tests/character_visual_contract.gd
```
审计：`python tools/character_visual_lab/verify_asset.py --source <pinned-file>`。若使用 Windows 路径安装的 Godot，请以实际 console 可执行文件替代 godot。继续把布娃娃独立展示、第一人称手臂外观、虚构非功能道具美术与原生验收作为后续切片；不把前一轮上游演示或本次普通动作当完成。


## C3 · 手臂外观研究：仅本地学习，不推广

同步推进第一人称视觉的独立素材审查。确认 GDQuest 原始 `fps_arms.glb` 的固定 Git blob 07cd2d7315a758d00f679c027c9e9aaa63183165，以及[固定提交的许可](https://github.com/gdquest-demos/godot-4-FPS-arms/blob/c76bc362b488e71c375837226eebdb15f5e4e5b2/LICENSE)，美术 CC BY-NC-SA 4.0。只保留普通 Idle/Walk 动画和原一份手臂 mesh / 50骨，无额外道具或功能，0.24s动画混合。处理脚本独立、明确手动运行，支持复用原 Open Effects 本地缓存；输出在 gitignore 的 artifacts 内，不随PR分发任何该许可的模型。生成物附带归属、许可与修改说明。源834,996→435,296 bytes（−47.9%，不是GPU内存），Godot 4.7.2 实际隔离运行62/62断言，C1回归79/79；零引擎ERROR/WARNING。独立外观场 `scenes/labs/arms_visual.tscn`，F1 idle，F2 walk，F3固定近镜头/外部美术观察。

**美术结论：不建议将该模型直接作为正式写实手臂。** 用实际导出的两条动画资产进行 Blender CPU 固定近机位预览，发现原素材是白色无纹理手臂、外观明显简化，且手臂收束姿态缺乏真实衣袖/手套细节。该场仅用于评估渲染构图、骨架完整性和动画导入，未通过写实美术门槛；不把它作为游戏角色替换方案或已完成正式第一人称。未验证原生图像与性能。后续若选真实有服饰细节的独立合法资产再做质量对照。

```text
python tools/character_visual_lab/prepare_arms.py
godot --headless --path . --script res://tests/arms_visual_contract.gd
```
可用 `--source <原始固定GLB>`；没有资产则场景显示准备提示。非商业研究用途，勿随游戏发布。C2、C4及最终原生验收仍独立。


## C2 · 独立被动布娃娃展示

以 C1 已验证的中性标准人形为唯一可见模型，复用固定 MIT 开源 Active Ragdoll [两个原始构建文件](https://github.com/DanilKhmyrov/godot-active-ragdoll/tree/09c62fdcc74f4706cad5a7a2a6d66fec1e53e99e/addons/active_ragdoll)：`ragdoll_builder.gd`、`ragdoll_profile.gd` 和 LICENSE（原 Git blob 逐一核实，原样保留，模板放在独立工具目录）；参考原 BoneMap 导入配方调整路径，仅用于本展场。没有导入其他 active 行为脚本或角色控制代码。固定模型使用原生骨架重定向、15个实际 PhysicalBone3D；仅静态展场地面与被动重力，未加自碰撞或任何外界操作。独立项目生成于既有 gitignore 的 artifacts 中，C1裁剪资产 SHA256核验；不影响原游戏或原 Open Effects runtime。

- 一次准备：先运行 C1 的 `python tools/character_visual_lab/prepare.py`（已准备则保留），再 `python tools/character_visual_lab/prepare_ragdoll.py`。打开 `artifacts/character_ragdoll_visual_lab/project/project.godot` 这个独立项目，F5运行；F1复位至普通静止姿势，F2让展台上的中性模型被动重力模拟。
- 精确 Godot 4.7.2 ed1daf0bf、Jolt、全新生成独立项目导入和真实物理解算测试：**44/44**断言，通过3次释放/复位，零 ERROR/WARNING。初始普通 idle 姿势实际加载，15个物理骨全部有限、位置在展场测试范围。第一轮根部观察点高度1.0235→0.1407m，模拟后段60帧抽样最大骨体位移0.030584m；每次复位只保留一套15骨。是真实 headless 物理模拟，不是播放动画或GPU画面。
- 这些数值仅表明独立人形有重力响应、能逐渐静止及复位；未完成原生画面、表面穿模/自然感逐帧视觉验收、正式人物适配或真实性能验证。自碰撞未启用，保留该独立候选，不宣称完整写实角色物理。

可选合同：
```text
godot --headless --path artifacts/character_ragdoll_visual_lab/project --editor --import --quit
godot --headless --path artifacts/character_ragdoll_visual_lab/project --fixed-fps 60 --script res://contract.gd
```
测试读取实际重定向人形；首次发现导入器会去掉动画名 `_Loop` 后缀，按实际 `Idle` 修正并从新生成项目重新导入验证。原C1/C3依旧独立。


## C4 · 原创虚构装饰品素材、LOD 与陈列动画

本切片只建立独立纯美术管线：原创新式釉面装饰品（并非枪械、没有操作机构或功能），用 Blender 4.3.2 脚本生成可重建高/低两套 glTF，五种独立 PBR 材料、圆角体积、钛色饰面、暖金色镶边和海玻璃色装饰。无外部资产依赖、无真实操作动画、无游戏对象绑定。该示例用于检验可重复制作、优化、引入、材质和陈列，不声称完成用户游戏中的枪械造型或动作。

- `blender -b --python tools/character_visual_lab/build_cosmetic_prop.py` 生成两套本地 GLB、结构 manifest 和实际高模 Blender CPU 离线预览。输出原 gitignore 中、已有产物不覆盖；代码可独立重建。
- `scenes/labs/cosmetic_prop.tscn` 同一固定场景内 F1高、F2低、F3陈列转台开关，实际8秒循环动画。高3,900→低572三角形（−85.33%），两者五材质面、外边界尺寸一致，不同时显示两个网格，但资源都驻留。不是GPU显存/帧率减少。
- Godot 4.7.2 真实两套 GLB 加载13/13合同通过，包括模型数、唯一可见档、边界、材质、转台实际旋转、暂停和恢复细节，零ERROR/WARNING。离线预览实际高模700×480、Cycles CPU 32 samples，检查圆角和材质分层；并非 Godot 原生截图。
- 使用 `godot --headless --path . --script res://tests/cosmetic_prop_contract.gd` 可单独验证（需先生成本地资产）。

## C5 · 当前实验冻结与集中验收

这次短周期只提交四组独立视觉候选及其可重建资源。最终同一快照在一套隔离美术展场与一个独立 physics 子工程中重跑 Godot 4.7.2 官方版本 ed1daf0bf，合计 **4/4、198/198 断言**、零 ERROR/WARNING（不等于198个独立场景）。[结构化结果](c5-evidence.json)。

| 模块 | 合同数/断言 | 结论 |
|---|---:|---|
| C0/C1 人形及普通动作 | 1 / 79 | 原生动画过渡机制可运行；53骨及原资源稳定，写实角色美术未替换 |
| C2 被动布娃娃 | 1 / 44 | 15物理骨实际 headless 解算，3次释放/复位；原生自然感、视觉穿模待验 |
| C3 手臂 | 1 / 62 | 合法本地素材、两条普通动作可运行；白色无纹理源模型**美术门槛未通过**，不推广 |
| C4 雕塑道具 | 1 / 13 | 自建两级几何、材质与陈列旋转对照，通过结构验证；并非枪械模型或实际使用动作 |

完整项目原主线、原角色/控制、原有武器功能和地图保持不变；原有环境测试名单不加需要单独准备素材的展场。**原生 GPU 图像/实时时长/整游戏启动和人物实际整合尚无验证，不冒称最终达到写实效果**。下一步应先一次性看原生候选、选真正带服饰细节的合法资产，只有达标后再考虑纯视觉适配。无需现在逐项手工复测；上面的场景路径和准备指令均保留，用户方便时集中体验即可。本轮不新开PR、不合并main，也不因缺少原生GPU继续堆候选。


## D · 人物美术继续推进

2026-12-27 08:37 UTC−6 用户要求持续迭代并可自制 Blender 素材，不停在白模。本轮用真实着衣人形替代独立艺术候选的标准白模，[D阶段日志](dressed-character.md) 记录实际模型、质量差距及验证，不改正式人物。

## E 阶段验收与交接

[独立美术与资源候选阶段总结](E-SUMMARY.md) · [实际交付/复算证据](e11-evidence.json)。本阶段保留真实中性人偶视觉失败以及原生 GPU 未验收门槛，不改变正式地图或角色。原始素材、近观增量、环境共享包及可选纹理对象复用的使用路径见总结。

## F 阶段 · 统一独立美术与原生验收

[F阶段总结与一次性验收](F-SUMMARY.md) · [最终交付和范围审查](f6-evidence.json)。实际 F1–F5 源码及五份已交付 ZIP 的独立加载已经核实；原生 GPU、正式人物/地图整合及 E4 中性人偶视觉失败仍明确保留。
