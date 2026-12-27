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
