> 最新恢复/完整切片回归检查点：见 `../villa-runtime-current/README.md`。当前重新实跑 204/0、旧策略基线 188/0，新策略 Low 的服务翼 339/0、QA 起居翼 291/0，预览输入 14/0。以下保留此前阶段原文和失败记录；不得将此前“最新”段落当作本阶段状态。

# 上层壁灯：原生隔离诊断（待运行）

本阶段从 PR 6c4fb8a 恢复。新沙箱为空，先从已交付 ZIP 恢复 96 文件并逐一核对 SHA256，再通过 GitHub MCP 恢复必要原始源；不冒称完整仓库恢复。旧 204/188 项是上一阶段结果，不能算本阶段已通过。

先保存隔离诊断脚本，再运行。测试使用真实发布的 `shell.gltf` 内 UpperNorth 网格和原共享 plaster catalog 参数，不用新 BoxMesh 代理墙。两盏上层灯使用原 JSON 的位置、能量、范围、颜色、衰减；每盏从墙前/墙后各拍关灯、原无阴影、有阴影三态。只隔离直射光，未加载完整家具/人物/生产环境，不是整体预览验收。独立 project.godot 是诊断项目模板，不覆盖仓库根配置。

当前文件只表示可恢复的诊断实现，未宣称修复或数字通过；实测结果随后追加。原始值 UpperSconce 与 UpperGallery 均 shadow=false，需要实际渲染判别穿墙，不能只根据此字段就宣布找到全部原因。

## 原始诊断失败与本次代码检查点

首轮只拍墙背面：无阴影/有阴影/关灯背面完全相同，因为光与背面法线方向相反；测试未命中真正接收穿墙光的表面，不能宣布无漏光或修复。12 张首轮画面已逐张查看并保留。

改用墙后中性测光板（明确是诊断仪器，不冒充别墅模型），墙仍是发布 UpperNorth 原网格，包围盒严格核对。移走真实墙体而保持阴影开启应使测光板变亮，这是反向反例；灯光关闭应变暗。前侧原网格也保留修复后正向照明对照。

新增独立 `villa_light_policy.gd` 并在服务翼适配器/预览 F7/截图工具接入：仅为两盏已命名上层灯强制开启阴影；Low 不再取消已经必要的遮光，只关 SSAO/glow。全部原光源位置/范围/能量/可见性/原 base_shadow 记录保留。当前总 15 盏世界灯中 9 盏开启阴影，未开启 SDFGI/SSIL/SSR。其余原无阴影灯仍可能串光，不能将此局部修复扩大为全楼无漏光；Low 新预算没有硬件 FPS 认证。

本检查点的接入代码尚未完成完整运行预览/Player/Buddy回归；此次沙箱只恢复聚焦诊断所需原资产。独立实际策略单元与原生测光结果随后追加。不修改旧 Base 构建器或生产主入口，因此旧独立起居翼预览仍沿用原策略，不得声称也已修。

```bash
python tools/prepare_villa_light_isolation.py --output /outside/repo/light-isolation
godot --headless --editor --path /outside/repo/light-isolation --import
godot --headless --path /outside/repo/light-isolation --script res://tests/light_isolation/verify_policy.gd
# 有图形显示服务，不加 --headless：
godot --path /outside/repo/light-isolation -- --output-dir /outside/repo/light-captures
```


## 最新实测（不是上一轮 204/188 数字）

Godot 4.7.2.stable.official.ed1daf0bf，Forward+ / Vulkan / llvmpipe。实际运行策略 **245 checks / 0 failed / exit 0**；新建的独立恢复项目再次导入并跑相同策略测试通过。两轮渲染均 exit 0，无 ERROR/WARNING。初轮 12 张与改进后 12 张画面均逐张查看，SHA256/观察在 visual-review.json，原 PNG 在当前附件。没有用首轮墙背面假阴性冒充成功。

第二轮定量：图中央 60% 区域转线性光亮度。UpperSconce 墙后原无阴影为 0.10200，UpperGallery 为 0.06145；两者关灯基线约 0.000325。使用实际新策略后 Balanced/Low 均回到该基线。隐藏真实墙、保持阴影时分别恢复到 0.09998/0.06015；墙前仍有正常照明。这证明所测两盏灯在当前真实墙体上的穿墙直射已被局部策略阻止，不证明灯罩造型、其他空间、完整家具下所有阴影都正确。

测光判定器还注入“修复图替换为未修复亮图”“移墙对照替换成关灯暗图”两类反例，均拒绝。测试板本身只在诊断工程存在，绝不进入别墅场景。

服务翼预览现在只为 UpperSconce/UpperGallery 增加阴影，并在质量切换时保留原有必要阴影：配置阴影灯 Balanced 从 7→9、Low 从 1→9。**Low 不再代表旧的单世界光阴影预算**，硬件开销必须后续评估；6 盏原无阴影灯仍保留原值，其他位置漏光尚未逐处排除。

接入文件已做最小针对性改动，但因沙箱重建后并非完整仓库，**本轮没有重新运行服务翼整体 204 项或旧起居翼 188 项**；前者是旧代码检查点成绩，不能算当前接入回归。旧生产 Base/旧预览策略未改，主菜单、任务、人物、Windows/4060 未动或未验收。下一步恢复完整运行依赖后，先做新策略下的完整视口与 204/188 回归，再推进其他灯具/任务。

额外复现测光：

```bash
python tools/check_villa_light_captures.py --captures /outside/repo/light-captures --report /outside/repo/light-metrics.json
```

该检查只需 Pillow；亮度阈值是隔离诊断仪器阈值，不是别墅画质分数或物理能量准确度认证。
