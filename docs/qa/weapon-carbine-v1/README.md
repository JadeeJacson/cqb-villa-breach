# 卡宾 v1：独立枪械外观与动画接口验收

从最新远端 main `b4889297e2d3ecf9ac008feb6901c4999ddc9f1f` 起步；独立 feat/weapon-model-carbine-interface / PR #5。第一检查点 `b0c867e2693314c1bcbee1992b6fc7109977c388` 先保存枪体、独立弹匣和十个 Empty。最终精修运行时/制作工具在 `ca80847912081f2d53c80d605de697eb9f66b8be`。图片后续两次普通提交保存，未强推或推本地合成历史。PR #4 人物动画基础和并行 PR #3 地图不改。

## 已交付

只做一把 AR-pattern 无商标卡宾，选型服从已有 ar15/rifle 主武器方向。不使用外部商业模型/纹理，不提供真实内部机构或制造/装配参数。枪托、机匣、握把、护木、枪管、开放瞄具、独立弹匣和开放弹匣井，57 meshes / 13,598 triangles / 5 基础 PBR 材质。不是最终 AAA 纹理美术。

十个 WPN_ 锚点随 `.generated.blend` 保存、随标准 glTF 导出成可读取 Node3D；右手、左手护木、弹匣抓握、装入变换/拔出终点、枪口、托垫、瞄具前后线和井口。源 Z-up/+Y-forward，Godot Y-up/-Z-forward，米、握把原点、根 identity/scale1。接口和真实尺寸见 `docs/WEAPON-CARBINE-V1-INTERFACE.md` 与 runtime interface.json。第一检查点后这些锚点/原点/外形包络保持不变；美术修改不静默改人物接口。

旧人物高度/手腕/TrainingRifle 来自实际主动画与训练枪 glTF 的蒙皮解算，不靠截图。记录在 legacy-coordinate-measurements.json，measure_legacy.py 可重跑（Python3+NumPy）。旧训练枪仍是测试占位，没有被替换或改写。

## 实际执行的测试

| 入口/输入 | 当前交付 | 空源目录重建 | 范围 |
|---|---|---|---|
| Blender4.5.4 独立重开源 test_source | 343/0 | 343/0 | 单位、保存 Empty/parent、每网格闭合/正体积/无退化面、材质、缩放、23 次实际表面拔出采样 |
| Godot4.7.2 空缓存资产场景 | 286/0 | 286/0 | PackedScene/ArrayMesh、5 PBR、有限单位法线、实际 bounds、锚点 basis/位置、装入/拔出和四类负例 |
| Godot 实际键盘事件预览 | 25/0 | 25/0 | 1–6 视角、M 装拔、Space 实际 process 推进、R 完全回座；body 不移动、不建立骨架/碰撞规则 |
| Python 门禁自检 | 8/0 | 8/0 | 非零退出、引擎报错但 exit0、没收尾、覆盖不足、重复收尾等拒绝 |
| 结构审计 | 57 meshes / 13,598 triangles / 186 accessors / 1 embedded buffer / 10 anchors | 同口径通过 | 标准 glTF2.0、缓冲长度与 accessor bounds、索引、非退化三角形、有限法线和命名 |

当前交付和全新源构建不是同一份运行时缓存；两个输入各由 accept_carbine.py 创建全新临时项目导入。完整日志在 runs/delivered-* 和 runs/cold-*，报告在 reports/。另外真正 Xvfb/llvmpipe 图形环境驱动键盘预览也为25/0（runs/lab-test-01.log）。测试数字不是人物持枪、完整换弹、实机性能或全游戏回归成绩。

## 逐张目检

七张最终 Godot 图按 `visual-review.json` 顺序逐张打开、先记录具体观察再继续。正侧、俯视、握持区、空弹匣井、装入/拔出三四视角、瞄具后视线。仅局部特写有意裁掉焦点外枪口/弹匣底，整枪和整匣由全景另覆盖；没有 UI 遮盖模型。源 PNG 无损嵌入标准 SVG，记录 PNG/SVG SHA256，不是重新画的示意图，也不是运行时模型。

- [正侧](views/side-final.svg) · [俯视](views/top-final.svg)
- [握持特写](views/grip-final.svg) · [弹匣井](views/well-out-final.svg)
- [装入全景](views/hero-final.svg) · [拔出全景](views/hero-out-final.svg) · [瞄具](views/sight-final.svg)

图形是 Linux Mesa llvmpipe **软件渲染** / Compatibility / 1280×720 / Dummy 音频，所有图形日志保留 V-Sync 驱动警告。静态工作室灯不是生产视图模型灯光；没有修改游戏共享世界灯或加入生产常亮补光。

## 失败、警告和被纠正的判据

- 首次匿名 git clone 私库失败：使用已授权 GitHub MCP 读取必要文件和真实分支增量提交，非完整 clone；未推合成历史。首次 Blender 缺 libGL、官网下载403，随后官方镜像固定4.5.4 + 图形依赖恢复。
- 第一轮原生250/0，但负例夹具有 owner 警告；修夹具 owner，不删旧日志。此轮数字不能代替最终286/0。
- 第一幅图枪管/枪口分离、聚合物过亮，随后顶视裁切和 UI 遮盖；旧图观察保留 reports/early-visual-review.json 和图形日志，最终修复后七张重新逐张查看。
- Source 286/6 真实复现23拔出采样的前6个相交，具体 MagazineShell/Collar 与 GuardFront/Bottom 对在 reports/source-collision-failed.json；缩回护圈，锚点/尺寸包络不动，随后343/0。
- 严格导出审计发现两块2mm外观薄板用1mm倒角产生64个零面积三角形；倒角减为0.4mm，保留 structural-gate-fail-01.log，不放宽面积检查。
- 最初冷重建用了错误的「文件必须逐字节相同」「同一访问器编号应相同」和「原始索引编号必须相同」判据。实际 glTF 访问器分配顺序、未使用UV和等价重复顶点索引有差异；按网格语义及有向三角面位置/法线核对223个数组，几何/节点/接口一致，两份各自导入通过。**不承诺 glTF/.blend 逐字节复现**，原失败日志与最终差异表保留。compare_rebuild.py 保留方向，不能把翻面当重排。
- Checks API 本轮403（PAT权限），见 runs/github-checks.txt；平台 CI 未知，不称通过，也不绕过保护。

## 重建、测试与预览命令

固定 Blender4.5.4 LTS、Godot4.7.2。制作只需 Blender 内置 Python；运行不需 Blender。仓库根目录：

```bash
blender -b --python-exit-code 1 --python art_sources/weapons/carbine_v1/tools/build_carbine.py
blender -b --python-exit-code 1 --python art_sources/weapons/carbine_v1/tools/test_source.py -- /path/to/source-report.json
python art_sources/weapons/carbine_v1/tools/accept_carbine.py --godot /path/to/godot --evidence /path/to/qa
godot --path . res://scenes/labs/carbine_model_lab.tscn
```

Windows 辅助入口 start-carbine-model-lab.bat（本轮未实测）。1–6 视角，M 装拔，Space 直线往返演示，R 复位。手工建干净项目时只复制本片 assets/models/weapons/carbine_v1、scripts/weapons/labs、scenes/labs/carbine_model_lab.tscn 和 tests/verify_carbine_*，project.godot 配 gl_compatibility，然后 `godot --headless --path CLEAN --import` 再运行对应 test .tscn。自动入口已做同样操作，无游戏 autoload 依赖。

截图可用（图形显示环境/Xvfb）：

```bash
LIBGL_ALWAYS_SOFTWARE=1 godot --path CLEAN --rendering-method gl_compatibility --audio-driver Dummy res://scenes/labs/carbine_model_lab.tscn -- --view=hero --out --capture=/absolute/path/hero-out.png
```

view 为 side/top/grip/well/hero/sight，--out 是拆匣。必须看到 CARBINE_CAPTURE_DONE/status0 后逐张打开图；渲染成功不自动盖 visual pass。

## 尚未完成 / 不扩大验收

不改射击、弹药、伤害、背包、交互系统；不替换生产枪，不改人物骨架、Enemy/Buddy/Hitboxes、地图/任务和主入口/project.godot。主游戏 verify/ops/UI/Buddy 全量本轮未跑，不能沿用旧绿灯。

人物右/左手指、真实贴肩、眼睛—瞄具、持枪、完整换弹/抓取/reparent/事件时间轴和人物状态转换都需人物分支按同一接口联合验收。新弹匣并非旧训练枪逐字同形，不能推断旧动画兼容。

独立拉机柄/枪机、正式纹理和UV、LOD、枪械配件/检视、第一/第三人称生产整合未完成；本片没有假造枪机动作，也没有游戏装填事件。无 Windows/RTX4060/FPS、正式音频或完整发行构建成绩。

源只生成 source/carbine_v1.generated.blend，手工精修另存新名。原 art_sources/.gdignore 保留。二进制 .blend 完整 Git LFS 提交/拉取链 **未建立**；可重建脚本与标准自包含 UTF-8 glTF 入仓不是 .blend 已完整版本化。summary.json 的本地源大小/指纹只用于本轮溯源，不当二进制版本链。

回退：主游戏不引用本片，正常 revert PR 的 merge 提交可回退独立新增项和追加记录；禁止 force-push。

## 远端交付核对

在远端 3774ef4b 检查完整88路径：83项以完整新增patch或精确追加hunk核对，GitHub截断patch的模型与四图以完整远端blob逐字/实际Git blob SHA再次核对。无未解决项，三份旧文档只追加；不含人物、生产枪、地图/任务、主工程、art_sources/.gdignore或二进制源改动。审计文件下一次仅追加记录，资产与接口不再改，详见 remote-delivery-audit.json。
