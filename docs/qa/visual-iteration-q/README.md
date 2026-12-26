# 第二个24小时 · Q阶段：视觉统一、环境细节与渲染预算

时间窗口：2026-12-26 08:13:36 至 2026-12-27 08:13:36（UTC−6）。同一 [draft PR #91](https://github.com/JadeeJacson/cqb-villa-breach/pull/91)，基准 `11d6657b61d2328066fd0adf5fc25cf48e6b86b2`。不修改 main，不新开 PR，不合并。P11 的 17/17 隔离合同、12,806 断言是当前基线，不是 native FPS 数据。

## 优先级及交付目标
| 阶段 | 时间预算 | 具体工作与候选验收 |
| --- | --- | --- |
| Q1a：统一材质审计 | 0–4h | 审查五场景已接入的 PBR 材质入口、纹理线性均值、底材 tint/粗糙度、normal/ORM 使用和局部/世界投影。优先处理真实已证实的白模、色偏或重复采样；利用已有24张纹理，不全图统一配色。针对问题生成可重复的小型材质对照及属性/采样预算报告。 |
| Q1b：整体照明、反射审计 | 4–8h | 只审查现有纯环境美术和独立材质检视场；整理 tone mapping、环境反射与灯具视觉材质的统一规范。确认镜面/玻璃等特殊材质不被普通表面处理覆盖；光照控制或材质校准先在独立非战斗展场、保持原游戏可见性和参数不变。避免重复实时镜面、提升影灯/GI成本；无真实原生反馈则不改正式光照。 |
| Q3a：资产及共享资源预算 | 8–12h | 挑选一个可验证的普通装饰 mesh/material 重复、纹理生命周期、数组和批处理问题，保留源几何与其他功能。可用相同材质/数组共享与弱缓存；记录唯一资源、逻辑数组大小、CPU分组、重复装载/释放。 |
| Q3b：LOD/HLOD与画质配置 | 12–16h | 参考官方示例设计仅非战斗独立展示物的 LOD 对照、单独预算开关。只在有真实GPU与画面证据时才声称收益；不全局启用遮挡剔除，不改角色、任务、射击、AI、视线、碰撞、可通行性。现有画质档保持；只将新实验的成本与画质设置对应。 |
| Q2：环境动效试点 | 16–20h | 在独立美术展场试做一种低预算细节，例如已扎根装饰叶片的顶点形变或非战斗布料微动；固定根部、有限位移、无每物件逐帧脚本/物理。可选独立展场局部尘埃，静态 scene 不影响游戏能见度；无GPU/视觉证据时只保留隔离实验，不迁移到游戏。 |
| Q4：验收收尾 | 20–24h | 更新原一键视觉合同白名单，重新跑受影响合同、重点旧合同并记录实际版本与范围；生成新旧候选、素材来源、回退、成本/限制清单。若无独立可验证的有效问题，提前收尾而非凑阶段。 |

上面的时间是工作顺序和预算，不保证每项都需要改代码。先落地实际问题，原始资源/快照和历史 M/N/P 对照不覆盖；每个候选设显式回退开关，单一 PR 按验证通过的切片提交。不得改战斗、枪械、AI、导航、任务、伤害或物理交互判定。所有新增或调整仅限艺术、非战斗环境渲染和资源效率。不能取得 RTX 原生画面/性能时，清楚标注 headless 是结构与资源验证，离线预览不是游戏原生截图；不伪造 FPS、VRAM 或 draw calls。

## 开源实现的吸收清单（先参考，后验适配）
* [Godot official Graphics Settings](https://github.com/godotengine/godot-demo-projects/tree/master/3d/graphics_settings)，[源设置脚本](https://github.com/godotengine/godot-demo-projects/blob/master/3d/graphics_settings/settings.gd)：用其分离 renderer 能力与选项应用的做法，借鉴独立展场配置、画质成本记录，不覆盖游戏已有设置。
* [Godot Global Illumination](https://github.com/godotengine/godot-demo-projects/tree/master/3d/global_illumination)：借鉴固定场景 GI/ReflectionProbe/SSIL 比较，不盲目启用。 [Calinou/godot-reflection](https://github.com/Calinou/godot-reflection)：真实工业表面与 Forward+ 反射对照的研究方法。其地图 CC BY-SA 3.0 且其他资产另核，不复制地图素材。
* [Godot Occlusion Culling & Mesh LOD](https://github.com/godotengine/godot-demo-projects/tree/master/3d/occlusion_culling_mesh_lod) 与 [Visibility ranges](https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html)：借鉴可切换 A/B 与距离层级、透明过渡开销。仅独立纯视觉装饰对象对照，不能因游戏本身结构而默认剔除。
* [Material Maker](https://github.com/RodZill4/material-maker) (MIT 除另注明)：PBR 通道分离、参数化材质和烘焙思路，优先复用已有24张 CC0 素材，非运行时插件依赖。
* [Godot 3D Particles](https://github.com/godotengine/godot-demo-projects/tree/master/3d/particles) / [Volumetric Fog demo](https://github.com/godotengine/godot-demo-projects/tree/master/3d/volumetric_fog)：学习小规模局部效果、材质与粒子预算；仅独立展场，不给实际游戏区域增加阻挡能见度的雾尘。
* [Overgrown Subway](https://github.com/mikatomik/Godot-4-Overgrown-Subway-Demo)：学习统一场景色调、材质和贴花组织。其资产是混合许可，包括 CC BY-NC 的藤蔓等，[LICENSE](https://github.com/mikatomik/Godot-4-Overgrown-Subway-Demo/blob/master/LICENSE)，只参考设计，不导入资产。
* [V-Sekai planar reflection](https://github.com/V-Sekai/godot_planar_reflection)：原实验已有平面反射基础，仅审读展示场反射质量/成本；可选精确投影依赖引擎分支，不移植引擎补丁，不新增实时镜面于游戏。

官方 demo 项目 [MIT 许可](https://github.com/godotengine/godot-demo-projects/blob/master/LICENSE.md)；master 滚动，实际借用先选 Godot 4.7.2 兼容提交、锁定 SHA、核对每个资产条款并注明许可证/出处。以上是参考候选，不等于已接入。优先自行实现可验证的最小切片而不是整包引入；无明确许可不导入。
