# F 阶段 · 独立第一人称美术与统一验收

2026-12-28，承接 [E 阶段](E-SUMMARY.md)。本轮仍在原 draft PR #91；E 阶段基线 `7d983dd77a3e44d741f372f3f2d963e94324f4dd`，F1–F5 实际验收源码 `448badbc8a7be3627d0655418525da91aa51a7ba`，主分支 `511bd999a1a84fbc5c525b3df7ee6454e9eed60b` 未改。F 阶段仅独立美术场景/工具/文档，不是正式关卡或角色系统替换；更早的地图候选见其原报告。

## 成果与采用判断

| 切片 | 实际结果 | 当前判断 |
|---|---|---|
| [F1 饰面原生验收](f1-native-finish-acceptance.md) | 从33个共享文件真实隔离加载高、低档 19,152 / 4,296 三角形；无硬件拒绝输入 | 可重现入口，GPU未测 |
| [F2 服装连续性](f2-costume-colorway.md) | 全身和第一人称衣袖原贴图、骨架、动作保留，2个可选配色；实际149/149 | 一份局部材质覆盖，不重复加载颜色GLB；默认原色 |
| [F3 布质手部外观](f3-cloth-hand-art.md) | 实际 7 组×2机位，538/538 装饰缝线投影；选中较低对比布面增加320,556 B，原几何不动；实际58/58 | 可选布面样品，非真实缝制手套；暂停状态恢复缺陷已修复；原E5皮肤默认 |
| [F4 原创藏品及呈现](f4-enamel-collectible-art.md) | 同一高低几何 7,520→1,160 三角形（−84.57%）；实际复用 E9 CC0 源表面派生贴图；真实47/47、72个抽样帧未检测到手部/支撑台/藏品的表面重叠 | 支撑台上原创非功能性藏品；新独立艺术旋转轨迹；原普通手姿，非持握或武器动作 |
| [F5 一键原生验收](f5-consolidated-native-acceptance.md) | 五ZIP直接读取43个目标文件、8个真实独立档加载，零引擎 ERROR/WARNING；12项合成校验测试 | 用户已有文件不必再解包。Native GPU 未测且拒绝假数据 |

F3/F4 的最终两个 MP4 均为实际模型 CPU 渲染的 4 秒、18 fps / 72 帧（输出768×484含标题），不是原生 Godot 视频。F3仅外观新样本；F4新增装饰物的展示运动，没有持握、攻击或角色控制动作。E4 中性布娃娃的实际蒙皮穿过地面的失败（最深 11.12 cm、静止 7.20 cm）仍保留，不接入正式角色。不使用美术外观、独立头部时延或通过的结构断言代替正式场景验收。

## 一次运行全部重点候选

在当前 PR 分支根目录，将用户已经收到的五个 ZIP 保留原名放在同一文件夹，**无需解压**：

- `CQB-D-stage-verified-art-assets.zip`
- `CQB-E5-unified-near-art-add-on.zip`
- `CQB-E9-complete-finish-collection.zip`
- `CQB-F3-cloth-hand-art.zip`
- `CQB-F4-enamel-collectible-art.zip`

F2 `CQB-F2-colorway-evidence.zip` 为独立图/证据，可直接查阅，验收不需要它。源 ZIP 不写入 Git；无需重复下载。

Windows PowerShell 使用示例（替换实际安装与下载文件夹路径）：

```powershell
python tools/art_acceptance_suite/run.py --godot "F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe" --packs-dir "C:\Users\你的用户名\Downloads" --out artifacts/art-acceptance-native --power-note "记录插电/电源模式及驱动限帧"
```

四个独立组，截图和计时分开，各组固定相机/光照/分辨率/姿态。F1 饰面 ABBA；其他默认 A/B，可以用 `--repeat` 加反序 B/A；`--smoke` 仅加载核验，不生成 GPU 数据。原生需实际 Forward+ 硬件、有效 viewport 时间；无硬件停止，不把 0 或 headless FPS 当实际测量。输出 PNG、原始 JSON、CSV、精确源 SHA。原生画面、Windows、本机 GPU/驱动显存及正式游戏性能仍未验收。

## 最终证据

[F6 终验](f6-evidence.json)：从 E 阶段 baseline 到 F5 仅 5 个提交、36 个新增文件（独立美术场景、工具、测试和文档），36个本地源与远端 Git blob 完全相同。对六份已有 ZIP 实际逐条 CRC 检查及 SHA-256、两份 MP4 的实际视频流复核，结果均符合。F5 已直接从五份交付 ZIP 实际隔离运行，不再重复重跑历史测试。本轮没有 GPU 硬件，正式场景和人物整合未开始。

后续应以同一个原生入口集中看实际渲染和性能；通过门槛再做正式场景的纯视觉适配，而非继续积累未经原生验收的独立候选。
