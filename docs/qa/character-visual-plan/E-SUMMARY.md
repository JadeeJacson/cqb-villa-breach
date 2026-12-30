# E 阶段 · 独立美术与资源候选验收

2026-12-27，PR #91。承接 [D 阶段](D-SUMMARY.md) 的普通着衣人物、空手、原地动作美术和先前的环境视觉计划。冻结的最后实际运行源码为 `88ad0cc1877fee6117175b47ef1bff8ed73400c8`。本阶段为独立摄影棚/艺术样品，不是正式地图、角色、物理或玩法改造；main 基线 `511bd999a1a84fbc5c525b3df7ee6454e9eed60b` 未动。既有 P/Q 阶段环境候选另见其对应验收记录；不把 E 阶段独立候选说成全地图换装。

## 1. 结果与采用判断

| 切片 | 真实结果 | 当前判断 |
|---|---|---|
| [E1 皮肤微表面](e1-skin-surface.md) / [E2 眼部](e2-facial-material.md) | 原皮肤照片/几何不改；筛选细微法线和粗糙度、眼 roughness .24。原头发透明边缘保留。 | 微小艺术差异，拒绝明显斑块或断发候选，不称显著写实。 |
| [E3 普通动作](e3-ordinary-motion.md) | 0.35 秒原地普通 Idle↔Walk 衔接，实际 Godot 单步局部骨角跳变 41.86°→0.97°、75.99°→11.74°；原始动作/空手视频 108/72 帧。 | 独立动画候选；不证明正式移动、所有姿态或原生帧率。 |
| [E4 中性人偶](e4-neutral-contact-review.md) | 实际 241 tick 记录，81 帧蒙皮重放；最深 -11.12 cm，静止 -7.20 cm（相对原地面）。 | **视觉门槛失败**，保留原始结果和证据，不接入正式角色。 |
| [E5 近观组合](e5-unified-art-profiles.md) | 近观人物 12,946,836 B / 47,214 三角形，较原动作档文件小 39.03%；远观 12,233,520 B / 38,315；原动作和骨架保留。 | 近观、远观、原始档均保留，独立手臂细皮肤可选。 |
| [E6 陈列柜](e6-retail-counter-art.md) / [E7 柱面与吊顶](e7-architectural-finishes.md) / [E8 软装](e8-upholstered-bench-art.md) | 四件原创装饰美术，实际源纹理与高低几何档；台面、柱、齐平吊顶、软包表面均真实渲染审查。 | 高档近观，省面档远观对照；正式场景未替换。 |
| [E9 共享外部资源](e9-finish-collection.md) | 十个原 GLB 未压缩 11,880,660 B → 2,551,546 B 外部 glTF 文件集（−78.52%）；96 图像出现次数→15 个不同源图，原高档与共享高档固定 CPU 图 1,440,000 个 RGB 像素完全相同。 | 原 GLB 与共享包一起交付；共享包节省磁盘，不等于运行时复用。 |
| [E10 真实对象生命周期](e10-delivery-lifecycle.md) | 独立展示 52 纹理槽、39→15 个实际纹理对象身份；复用候选相同实际网格/材质/纹理槽内容。两种顺序的独立展台同步切换中位时长均更慢。 | F4 可选、默认关闭；逻辑解码字节和真实对象身份不是 RAM/VRAM/FPS。 |

### 四件独立环境美术预算

| 资产 | 高档三角形 | 低档三角形 |
|---|---:|---:|
| 木饰面/瓷砖台面陈列柜 | 5,264 | 1,232 |
| 陶瓷/灰泥/木/钢缝柱面 | 4,700 | 1,100 |
| 六块齐平吊顶饰面 | 2,820 | 660 |
| 三软包布艺长凳 | 6,368 | 1,304 |
| **同一摄影棚四件** | **19,152** | **4,296** |

总三角面 −77.57%，但低档近观的圆角和软包曲线更硬；不据此推断实际 GPU、帧时间、画面可见性或全游戏结果。长凳 neutral / sage 仅一项布料颜色因子不同，BIN/原纹理不变。源 ambientCG 的五套 CC0 材质（Wood062、Metal010、Tiles078、Plaster001、Fabric082A）保留原 WebP 校验；人物来源 MPFB 官方 CC0 资产和 Quaternius CC0 普通动作；中性人偶原 CC0 来源及独立 MIT 构建器，许可证与证据随原包保存。

## 2. 交付与使用（不重复下载）

完整本地包的 SHA-256、大小、证据 Git blob 见 [E11 交付验收记录](e11-evidence.json)。已交付的 D5 及 E9 包仍可用；E5 和 E10 是增量而非替代所有旧文件。

| 文件 | 内容与用途 |
|---|---|
| `CQB-D-stage-verified-art-assets.zip` (104,824,773 B) | 八个原人物/普通动作/空手及资源档 GLB、许可证与真实源证据。 |
| `CQB-E5-unified-near-art-add-on.zip` (16,102,237 B) | 两个选定新增 GLB：近观全身、细皮肤空手；需同时使用 D5。 |
| `CQB-E9-complete-finish-collection.zip` (19,514,924 B) | E6–E8 十个原 GLB、E9 十个共享 glTF/资源库、三原图、原始证据；不需要再分别取 E6/E7/E8 单包。 |
| `CQB-E10-finish-gallery-addon.zip` (20,870 B) | E10 可选 F4、实际测试与证据的小型源码覆盖；已有最新 PR 源码则无需覆盖。 |
| `CQB-E4-neutral-replay-evidence.zip` (17,238,582 B) | 原真实模拟捕获、81 帧重放、失败证据，仅供审查复算；不是合格角色或玩法资产。 |

在 **PR #91 的分支源码** 中，仅将 D5、E5、E9 的 `artifacts/` 路径解包到仓库根目录，保留各子目录/文件；不要用旧 E9 包中的同名脚本覆盖 E10 更新。E10 小增量包供独立 E9 展示用户叠加。保留 `.gdignore`，不要重新编译时把原/共享两个版本同时作为正式资源。不要覆盖不同 SHA 的本地文件。

- `scenes/labs/dressed_character.tscn`：F6–F8 原地普通动作，F10 资源档。原始档、conservative、near_art、conservative_far 等保留。
- `scenes/labs/dressed_arms_visual.tscn`：原有 F1/F2 普通空手动作，F3 原始/细皮肤。
- `scenes/labs/ordinary_motion_compare.tscn`：F1 直切、F2 独立平滑衔接；非正式角色控制。
- `scenes/labs/finish_collection.tscn`：F1 高、F2 低、F3 长凳配色、F4 可选纹理复用（默认关）；各原独立展示仍可打开。E4 录制/重放不推荐接入。

## 3. 真实验收与失败证据

- E9 独立原/共享文件实际 Godot 1,278/1,278 对照，包含实际表面数组及解码纹理像素；摄影棚 41/41。E10 从交付 ZIP 的新项目复验同一两项，不把重复回归加成收益。
- E10 运行时生命周期两种顺序各 1,098/1,098：12 次切换/模式，实际旧对象释放、纹理身份复用、相同内容指纹、失败回滚及 17 个候选对象弱引用释放。头部切换中位时长 baseline/reuse 512.9/857.5 ms、反序 467.1/1,145.4 ms。候选默认关闭。逻辑解码字节 62,521,344→24,772,608，非实际显存。
- E11 从完整 D5＋E5 包新鲜解包，精确核对十 GLB、五 ZIP、三 MP4 实际编码流、六证据 Git blob；新隔离 Godot 4.7.2 项目四独立合同：全身 179/179、空手 76/76、近观 23/23、普通动作衔接 16/16，零 ERROR/WARNING。十个当前源 Git blob 严格核验；这是当前代码下交付复验，不新宣称功能收益。
- E11 直接从原 E4 已保存 NPZ 的 81 帧/8,546 条顶点记录复算原地面相交，最坏 tick30 低于地面 1 cm 共 5,715 条、静止 tick240 1,240 条，与真实旧证据完全吻合（数值容差 1e-6 m）。未重跑或改动原模拟；不把稳定性测试当视觉合格。

[读取原始数据、日志与复算入口 → E11 evidence](e11-evidence.json)。E11 的只读验证脚本在 `tools/character_visual_lab/verify_art_delivery_closeout.py`，中性重放使用保存的原始姿态证据，无须接触正式游戏。

复验时从 D5、E5 解出独立资产，并从冻结源码拷贝 E11 evidence 的十个列名文件到新 Godot 最小项目（`project.godot` 只需要 config_version=5 和独立名称/兼容渲染器）。分别运行下列命令并保存同名日志；FFprobe 与 NumPy 用于证据复算：

```sh
godot --headless --path <isolated> --script tests/dressed_character_contract.gd > dressed_character_contract.log
godot --headless --path <isolated> --script tests/dressed_arms_visual_contract.gd > dressed_arms_visual_contract.log
godot --headless --path <isolated> --script tests/unified_art_profiles_contract.gd > unified_art_profiles_contract.log
godot --headless --path <isolated> --script tests/ordinary_motion_compare_contract.gd > ordinary_motion_compare_contract.log
python tools/character_visual_lab/verify_art_delivery_closeout.py --root <five-zips-three-mp4s-folder> --e3-file docs/qa/character-visual-plan/e3-evidence.json --code-root <isolated> --logs <logs-folder> --out verified-closeout.json
```

E9/E10 环境包验收见 [E10 的独立复现入口](e10-delivery-lifecycle.md)。

## 4. 剩余门槛与停止条件

优先做一次合并的**独立原生 Godot Forward+ 视觉验收**，而非继续堆选项或频繁让用户人工测：近/远全身与空手边缘、软包/木材/石纹/金属材料、固定摄影棚高低档真实原生画面、p95/p99 frame time、实际显存与纹理切换开销。现有云端只取得 Blender Cycles CPU 实际导出模型画面与 Godot headless 的真实资源/姿态/合同，云端无原生独显验证；全游戏启动、正式角色与实际场景集成皆未验证。独立中性人偶失败保留为不能推广的负面证据。E 阶段不因缺少原生 GPU 或失败不合格而继续叠加未经实测的正式改动。
