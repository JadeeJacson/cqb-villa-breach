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
