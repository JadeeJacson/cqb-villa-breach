# 人物 V2：全身动画制作基础（2026-10-15）

本片接在 `e1126c5ed4a8e19700b791001054384ea48afa23` 的稳定样板上，按制作人最新优先级停止细抠贴肩/瞄具。PR #2 已关闭、分支/失败证据保留且未合并，不把旧候选带入本片。PR #4 分批保存源码、运行时与证据，不触碰并行服务翼 PR #3。

## 实现与入口

- 原 164 个变形骨及 rest/inverse-bind 合同不变。新增 164 个原生 FK 控件、30 个手指偏置机制、逐手 5 组 Curl/Splay、2 个踝部机制；保留四条两骨 IK 和 8 个 target/pole。控件用真实约束/驱动，不依赖 Python 帧回调。
- 手/脚子树跟随实际解算后的腕/踝，避免只移动手掌而手指留在原地。躯干、上/前臂、腕、手指、腿、足趾可编辑；测试实际衣服、裤腿、手套和鞋身蒙皮。
- 补鞋前掌渐变权重：foot 与 toe3-1 共用一个连贯前掌，不做五根可见脚趾独立拱鞋。原靴筒维持 shin/foot 混合。
- 新入口 `start-character-v2-authoring-lab.bat`，或 `godot --path . res://scenes/labs/character_v2_authoring_lab.tscn`。1 手腕/手指，2 左手伸取，3 躯干/腕踝/前掌；B 骨架、空格暂停、拖动旋转。
- 三段各 2 秒动作由原生编辑控件烘焙，独立 9 份标准自包含 glTF，运行时一个 Skeleton3D；不含训练枪/手铐。不是完整换弹动作，也没有弹药、弹匣绑定或游戏事件。
- 原入口的 11 模块/9 段交付资产逐远端 blob 指纹恢复并**保持不修改**。新鞋权重和练习在 `v2_authoring_probes`。制作源生成器的新鞋权重不代表旧 `v2` 资产被自动替换。

## 本轮实际执行，不借用旧绿灯

| 输入/测试 | 本轮结果 | 证据 |
|---|---|---|
| 新鞋权重的源，原生 4 链构建 | 33/0 | reports/authoring_rig_report.json |
| 另开 Blender 原生手套/鞋面跟随 | 14/0 | reports/authoring_roundtrip_report.json |
| 另开全身编辑源 FK/十指/衣鞋测试 | 211/0 | reports/animation_authoring_test.json |
| 三段控件烘焙，49帧/段 | 147 个姿态采样；最大矩阵误差 1.73e-6，最大末端接缝 3.11mm | reports/authoring_bake_report.json |
| 新练习干净 Godot 交付 | 33/0，9 模块 SHA256 核验；缺模块/缺动作/错 inverse-bind 全被拒绝 | runs/authoring-clean/ |
| 默认入口，远端原资产 + 新参数化加载器 | 59/0；上述三类反例全被拒绝 | runs/default-delivered-godot/ |
| 当前新鞋源，原有持枪几何回归 | 448 个整数/半帧样本，0 失败 | reports/weapon-hold-current.json |
| 本轮图形 | 七张实际 Godot 图，逐张查看；每次均有 V-Sync 驱动警告 | views/、visual-review.json、runs/*-graphic.log |

这不是主游戏 verify/ops/UI/Buddy 全量回归；本轮未跑这些入口，不沿用旧计数。

## 失败与警告保留

`runs/` 不只保留绿灯：含恢复环境依赖、早期生成/坐标问题、第一次原鞋无前掌权重的两项失败、烘焙骨盆局部坐标导致的 32mm 接缝失败（改世界向下位移后为 3.11mm）、第一版导出 1 帧时间偏移导致三项时长失败（改为 0..48 帧后通过）、制作源缺 `.gdignore` 的本地导入失败和缺导入模块失败。远端 `art_sources/.gdignore` 仍是原 main 空文件（blob e69de29...），没有删除或重写。

glTF 导出有“unsupported constraints”烘焙提示：控制本来只在 Blender 使用，变形骨的烘焙误差以及实际 Godot 动作另测，不把提示抹掉。GitHub Checks 读取本轮仍返回 403（PAT 权限），不能称平台 CI 通过；只使用正常 merge，不绕过保护。

## 逐图结论与边界

七图是无损 PNG 嵌入标准 SVG，方便文本提交；不是重新画的示意图。见 `visual-review.json` 的原 PNG/包装 SVG 指纹和逐张观察。

本片只通过**动画制作基础**：控件可编辑、真实蒙皮能动、可烘焙并在 Godot 独立加载。袖口/肩领/裤脚粗糙仍可见，非最终美术。脚踝练习明确可见鞋底穿地，因此脚接触/锁脚/脚滑、脚底滚动和转换动画均未通过。手指开合是相对 ready 的练习，不保证任意枪型/弹匣抓握。

真实贴肩及眼睛—瞄具、ready↔aim、站↔蹲、举手↔跪下、跨 clip 混合、游戏事件/换弹/交互、命中区、布娃娃、LOD、生产整合、完整面部 Rig、自动 FK/IK 匹配都不在本片成绩内。Limb_IK 仍初始化到 ready 帧 1；播放旧 clip 要同时关闭 Limb_IK 和 Body_FK，其他编辑姿态要重新对齐。

环境是 Blender4.5.4 LTS / Godot4.7.2 / MPFB2.0.18，Linux llvmpipe Compatibility，显式 Dummy 音频。未测 Windows/RTX4060 FPS、真实音频。使用已有固定上游恢复缓存，本轮没有重新宣称空目录端到端重建或全部逐字可复现。`.blend` 只写 `.generated.blend`，没有纳入完整二进制 LFS 链，手工源必须另存文件名。人体基础来自 MPFB 的 CC0 数据，插件 GPL 与数据许可继续分开，非完全原创人体。

## 下一小片（不能本片顺带冒充完成）

保持整栋别墅、入口和任务行为优先级；人物支线先做一段有明确手部道具约束的拆/装弹匣动作与事件时间轴，再做脚接触与状态转换。不要为了测试骨架重新做地图/枪械/规则，更不要直接替换生产 Enemy/Buddy/Hitboxes。所有已有计划与起居/服务翼账继续保留。
