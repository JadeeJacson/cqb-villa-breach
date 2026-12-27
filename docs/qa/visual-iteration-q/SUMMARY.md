# Q 阶段集中验收与交接

第二轮已冻结开发候选。此页作为 [PR #91](https://github.com/JadeeJacson/cqb-villa-breach/pull/91) 的集中入口，不要求逐轮测试；详细选型、源码与实验依据见 [Q 日志](README.md)。

## 1. 最终交付分类

| 状态 | 交付 | 证据及决策 |
|---|---|---|
| 已接入原美术适配 | 旅舍花槽等价资源共享（Q3a） | 唯一槽身网格 4→1；该切片逻辑数组 10,368→2,592 B，减少 7,776 B（75%）；原 8 份不同叶片及原形状保持，释放后无新裁剪网格存活。保留回退。 |
| 审计完成，尚未改色 | Q1a 扫描纹理颜色锚点风险 | 24 张真实 CC0 图；木纹直接乘 tint 输入线性平均亮度约保留 9.6–10.1%，织物约 47.5%。不是显示亮度。 |
| 独立实验，不推广 | Q1a2 原色校准 | 同一固定条件下，木纹 9.88–10.12%→41.39–41.55%→99.91%；织物 47.51%→65.88%→100%。来源像素计算，不是灯光实拍。 |
| 独立实验，不推广 | Q1b 反射与色调映射 | 固定影棚三档，分离反射与映射影响；实际 GPU 验收未完成。 |
| 独立实验，不推广 | Q3b 叶片几何简化 | 单株源三角形 540→180（−66.67%），顶点 450→180；抽样弦偏差最大 23.29 mm。两档网格都驻留，不是显存降低。 |
| 独立实验，不推广 | Q2 植被微动 | 450 顶点、16 相位 CPU 参考；根固定，最大水平位移约 25 mm。GPU 着色器与视觉表现未验证。 |
| 仅后续规划 | [人物视觉 C 阶段](../character-visual-plan/README.md) | 普通人物表现、独立人形展示、第一人称手臂外观及虚构装饰道具；没有实现或测试正式人物系统。 |

对比第一轮冻结提交 `11d6657b`，本轮原地图美术源码只改 `scripts/motel_ring/art_finish.gd` 与 `scripts/motel_ring/planter_visual.gd`；其他运行时新增内容均为四个独立展场，其余为相应纯视觉合同、工具与文档。最后运行时代码快照 `9fe5ca27916250976b25372bd230e13d08ea1ec0`，之后的 Q4a/Q4b/C 及本页仅文档/证据变化。[源码差异](https://github.com/JadeeJacson/cqb-villa-breach/compare/11d6657b61d2328066fd0adf5fc25cf48e6b86b2...9e074b448600e210657ba124ea9cbf3694e32bbc)。

## 2. 证据矩阵

Godot 4.7.2 ed1daf0bf，两套独立隔离项目，每套一次资源导入，分进程执行原合同：[Q4a 四展场与别墅](q4a-gallery-villa-contracts.json)、[Q4b 旅舍](q4b-motel-contracts.json)。以下从两份原 JSON 的 case 行重算：

| 合同 | 断言数 | 失败 |
|---|---:|---:|
| `p4-villa-rosette` | 54 | 0 |
| `p5-villa-indices` | 1,981 | 0 |
| `q2-foliage-motion` | 16,052 | 0 |
| `q3-foliage-lod` | 1,646 | 0 |
| `q1-reflection` | 57 | 0 |
| `q1-calibration` | 185 | 0 |
| `p6-motel-planters` | 81 | 0 |
| `q3-planter-mesh` | 23 | 0 |
| `p8-motel-furniture` | 1,906 | 0 |
| **合计（9 项）** | **21,985** | **0** |

- 9/9 合同通过，导入与每项均无 ERROR/WARNING；runner 单测每套 14/14。16,052 是逐点参考断言，不是独立任务数。
- 两份记录源提交只相差 Q4a 文档；截至 `9e074b4`，相对 Q2 仅四份文档/证据发生变化。现 runner 白名单 22 项，其中本轮重点验证 9 项（5 新、4 旧）。第一轮 [P9–P11 17/17、12,806 断言](../visual-iteration-24h/README.md) 是历史冻结快照，不与本轮重复相加。
- 原生 Forward+、完整游戏启动、实时 GPU shader/图像、全图 FPS/VRAM 尚未验证。唯一早期原生帧时间证据是用户的商城 M3 RTX4060 Laptop 历史结果，不外推到 Q 或其他地图。

## 3. 一次性可选验收

不用现在逐个试测。完整 checkout 有正确 Godot 4.7.2 与项目资源时，如需独立复核，原 runner 已支持以下一个命令（与上面九项一致，默认隔离用户目录，生成日志和 summary.json；完整 checkout 导入仍需实际验证）：

```text
python tools/run_visual_contracts.py --case p4-villa-rosette --case p5-villa-indices --case q2-foliage-motion --case q3-foliage-lod --case q1-reflection --case q1-calibration --case p6-motel-planters --case q3-planter-mesh --case p8-motel-furniture
```

若未找到 Godot，附加 `--godot` 指向本机 console 可执行文件。输出目录命令运行时打印，`--out` 可指定新目录。此命令只检验资源/结构/CPU 参考，不替代下面的视觉验收。 `--suite day` 仍是历史 P 系列 7 项，`--suite all` 是 22 项名单。

原生图像对照可集中打开以下独立美术场景（无需正式游戏），编辑器运行当前场景即可；相同屏幕尺寸/渲染设置记录结果。

| 独立场景 | 对照 | 观察点 |
|---|---|---|
| `scenes/labs/material_calibration.tscn` | 同时显示四列 | 明暗是否合理、木纹/织物细节是否自然 |
| `scenes/labs/reflection_calibration.tscn` | F1 Linear 无 probe、F2 Linear 有 probe、F3 AGX 有 probe | 粗糙材质球反射、映射对亮部的影响；F2/F3 需非 headless Forward+ |
| `scenes/labs/foliage_lod.tscn` | F1 全量、F2 简化、F3 自动实验档 | 同一叶片轮廓与近看误差；方向键观察距离变化 |
| `scenes/labs/foliage_motion.tscn` | F1 静态、F2/F3 固定相位、F4 周期 | 根部稳定、叶片连续性、材质明暗是否自然 |

**推广门槛**：先有真实画面，再决定是否采用相应实验档；没有渲染画面及计时，不把任何实验参数作为正式地图默认值。若独立验证失败，保持原美术。Q3a 可将 `CQB_MOTEL_SHARED_PLANTER_MESH=0` 回到 P6 独立槽网格；旧外观可用 `CQB_MOTEL_ROOTED_PLANTERS=0`。第一轮其他回退见原日志。

## 4. 交接

保留同一草稿 PR，不合并 main。环境视觉候选及现有证据已整理完毕；不继续叠加未经原生验证的候选。C 阶段为单独的后续视觉计划，不计入 Q 已交付，也不延长本轮任务时间。
