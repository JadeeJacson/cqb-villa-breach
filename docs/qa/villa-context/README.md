# 别墅门前街区与城市天际线 · 首版交付

## 已接入，不是仅实验室

正式路径：main → VillaMission → VillaExterior → VillaSiteContext → VillaStreetAndSkyline。主游戏选择别墅，出生门前向身后转身可见街道与城市；朝门走仍为原任务路线。门前街道为不可进入的环境，不扩任务区域、不加城市导航或 AI。

复用 procedural-city e0e5b588f82730b696636ecded61b9e8675bf446 的实际 ctx_tower/PrimSink 和 realistic palette；asset-library e61c82914f739c2e0833f6f9e248d89e26468c10 的防撞柱/花槽原 glTF 未改字节。详见 asset-provenance.json、导出 source 文件指纹。游戏无 Python 或另外两仓库运行时依赖。

10 栋低中层住宅、15 组远塔（61建筑分件），前街与侧街、人行道/标线、6灯杆、7防撞柱、3花槽；2盏8m范围无阴影街灯。25栋建筑基部加局部视觉地基，接原地形低谷，不铺穿地下室的大平板。新增6464三角形、27材质表面；连同原地形/21棵保留树合计13286三角形。这是几何/资源计数，不是 GPU draw-call 实测或 FPS。

## 必要接线和边界修复

- 原 Player far=90m，城市被裁掉；main 添加可选地图 configure_player 钩子，只有别墅设900m，near/FOV及其他地图默认不变。
- 新三面2.5m可透视护栏，3碰撞体；原门向路线开放。首版矮栏可翻越，后发现借旧栏仍能翻上；Player 只在碰到 blocks_mantle 标签物体时拒绝翻越，只有新护栏使用此属性。普通1.1m道具真实正对照仍可翻越，不改跳速/重力/普通翻越阈值。
- 灯光/天空/曝光/雾/存档/任务数据/门/原家具和 AI 规则不改。街区与边界在正式导航源外，565多边形仍只来自原别墅。

## 本轮实测（Godot 4.7.2）

| 套件 | 检查 / 失败 | 范围 |
|---|---:|---|
| 外景组件 | 103 / 0 | 数据拒绝、局部地基、真实网格/预算、碰撞、RNG、重建生命周期 |
| 原地形接入 | 97 / 0 | 原4050面地形分辨率、低谷/树木/地下室净空、计数 |
| 正式任务与 Player | 21 / 0 | 正式初始化、原锚点贴网、街道不入nav、相机、3方向×4运动、普通道具翻越正对照 |
| 离线生成与资产来源 | 141 / 0 | 实际源文件与 glTF 指纹、同种子逐字重建、不同种子改变形态 |

final/results.json 由 run_checks.py 严格核对唯一完成标记、最低检查数、零失败、零引擎错误；不能仅看进程退出0。本轮最终三个Godot套件均0 ERROR/0 SCRIPT ERROR/0 warning；原样失败日志另保留。原既有全游戏基线按制作人规则不整体复跑，不借用历史数字。

## 画面目检与限制

最终正式建筑/原灯光下960×540站立、左看、高处三图逐张观察：道路与天际线可见、稀疏亮窗形成远景，护栏较首轮收细、门口木石平台保留，所见视角没有建筑悬空接缝。截图来源/哈希见 final/captures.json，原图在本次会话交付。为固定诊断相机，不是活跃AI的第一人称任务录像；正式Player运动由上表另验。

当前住宅仍是低成本外景体块与程序窗面，绿地/楼体变化/天空衔接仍可继续美术精修，不能称最终写实美术。正式模式保留原黑天空，没有为截图整体提亮。默认组件预览的蓝色背景/昼夜切换是夹具环境，不能与正式截图混用。

Linux llvmpipe 软件渲染非常慢；此前1280×720正式捕获180秒超时只得两图，保留为未完成尝试。最终960×540三图捕获退出0，唯一图形warning为驱动不支持V-Sync切换。Windows RTX4060笔记本帧时间/显存、真实键鼠/耳机、完整任务清关与活跃AI通关未在本批验收；历史音频/布娃娃/旧综合测试风险未宣称关闭。

## 复现

- 重建：`python tools/villa_context/generate_context.py --city-repo /path/to/procedural-city --output data/levels/villa_city_context.json`
- 来源：`python tools/villa_context/verify_export.py --city-repo /path/to/procedural-city`
- 严格门禁：`python tools/villa_context/run_checks.py --godot /path/to/godot --output docs/qa/villa-context/latest`
- 正式建筑观察：环境变量 `VILLA_CONTEXT_FORMAL=1`，运行 `scenes/dev/villa_city_context_preview.tscn`。1–6固定机位，WASD/右键自由观察。不生AI、不跑任务。
- 仅地形观察 `VILLA_CONTEXT_SITE=1`；默认仅组件夹具，N切昼夜只对非正式模式有效。
- 固定截图：`VILLA_CONTEXT_CAPTURE=/output VILLA_CONTEXT_VIEWS=0,2,5 VILLA_CONTEXT_SETTLE=1`。

## 版本安全

分支源基线e482cf62；发布前主线5879a225的 main/player/villa_mission_builder/villa_exterior_builder/villa_site_context 五个原文件Git blob与本批修改前原件一致，未覆盖并行修改。FEATURE-MAP在共同祖先正文顶部新增本批条目（避免与并行R2/R3末尾追加冲突），已用三方合并验证两边内容都保留，REFACTOR仅追加。普通分支提交/普通PR合并，不推本地合成历史、不强推。

回退：撤销本批普通合并，或先还原 site_context/exterior 接入，再单独还原 main/mission 相机钩子与 Player 标签守闸；原任务数据、存档与其他地图不需迁移。

发布检查：GitHub Checks接口403不可读，commit status为0项pending，不称CI通过。并行#69于发布时进入main，仅改人物步态/另有文档追加；本批未覆盖。
