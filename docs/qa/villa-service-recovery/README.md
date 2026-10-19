> 历史建模阶段记录：本页计数/未接入说明对应早期资产。最新岛台位置、Godot 接入与原生验收见 `../villa-service-runtime/README.md`；下文旧记录保留追溯，不代表最新未完成列表。

# 服务翼：可恢复建模检查点（不是游戏验收）

基准 main `e1126c5ed4a8e19700b791001054384ea48afa23`。本轮从空沙箱取回所需文本源，通过 Blender 4.5.4 LTS 重建已发布起居翼，再新增服务翼。**不是找回了上次未发布的服务翼原文件**。用户日志截图仅用于定位工作范围和最后问题，不沿用其中的通过数字。

## 当前交付范围

- 厨房：面板式柜体、分段石材台面、实际开放水槽空腔/龙头、灶台/烤箱/烟机、岛台、冰箱与小件。
- 设备间：热水器与可见安装支架、管线/阀、封闭设备柜、检修表箱；不冒充已实现断电/供水玩法。
- 车库：工作台、工具板/小件、置物架、空停车位标线、闭合卷帘门造型；没有拿方块假充汽车。
- 前/后/侧入口与服务廊道：明确开口/门框和简化实体规划；原玄关装饰门板需移除。正式动态门叶与任务图尚未接入。
- 新生成源使用 `SERVICE_WING_AUTHORING` 集合，保留可逐件编辑的物件；运行时导出按材质合批，不把源的每颗螺丝作为独立运行网格。

## 证据的边界

1. `static-envelope.json`：5 条二维胶囊包络规划路线连通；封 front/rear/side 后各自的入口路线被阻断；过窄门口反例拒绝。只覆盖一层静态平面，不是 Godot 导航、真实物理行走或 AI 行为测试。模型饰边/运行时门叶/动态移动仍需实际验证。
2. `gltf-validation.json`：当前 glTF buffer 长度、访问器范围、有限值、法线长度、UV/索引范围、三角形计数、源与输出指纹；破损 buffer/访问器反例拒绝。不是 Godot 导入或完整画面验收。
3. `native-source-reopen.json`：另一个 Blender 进程打开生成源，检查可编辑网格、已打包贴图、无外部链接、原阻挡墙和前门板移除。不是游戏运行结果。
4. `visual-review.json`：逐张查看源布局渲染，记录具体观察与文件 SHA-256；图为 Cycles CPU，不是游戏截图、FPS 测试或手感验收。原 PNG 在本轮附件备份中；不得将本文件的路径当作 PNG 已通过文本发布入 Git 的证据。

以实际存在的记录为准。未生成/未执行的记录不能因为这里列出了名称就算通过。

## 最终结构值

10 个模块，69 个导出网格，28,656 个三角形，1,290,347 字节 glTF。只统计新增服务翼，不把这个值当作整栋预算或硬件表现。原生源包含 232 个可编辑服务翼网格物件与 15 张已打包使用贴图；原生源与运行时合批是不同口径。

## 保留的失败/修整

- 初轮静态测试：侧入口与旧 StairEast 围护冲突，导致路线断开；移动侧入口至 z=-6，旧楼梯墙不动。
- 初轮 Blender 导出：`/data` 的符号链接与 resolved 根路径不一致，指纹 relative_to 失败；对 `__file__` resolve 后再生成。后续命令显式使用 `--python-exit-code 1`，不能把 Blender 默认退出 0 当作 Python 成功。
- 源审计：只删除 EntrySouth 不会移除旧 `entry.front_leaf` 装饰实例；静态规划未覆盖这块可见门板。中止重建，增加显式实例/子物件移除与独立重开断言，不把静态绿灯升级为源入口已通。
- 首轮设备间观察：热水器支撑关系不足、亮度过强；补墙板/支架并降低源区域照明、调整源检查视角。初图和原日志保留在附件备份。
- 首次导出为 226 个网格；后续按材质合批。最终值由最终清单统计，不复用初轮数字。

- 水槽近景暴露台面分段开缝与过大的柜门上缘间隙；调整分段端点和加前横撑，重建后重新逐张看完四机位，不交已知开缝的初图。

## 重建命令

运行于完整仓库根目录，Blender 4.5.4 LTS 与 Python/Pillow 可用。首次贴图缓存仍需网络；已有完整原始缓存可传 `--offline`。生成器只覆盖明确的 `.generated.blend`，手工改动另存。

```bash
python3 tools/art/prepare_villa_textures.py --cache /outside/repo/villa-textures
blender --background --python-exit-code 1 --python tools/art/build_villa_living.py -- \
  --project "$PWD" --textures /outside/repo/villa-textures/processed
blender --background --python-exit-code 1 --python tools/art/build_villa_service.py -- \
  --project "$PWD" --textures /outside/repo/villa-textures/processed
python3 tools/validate_villa_service.py --report docs/qa/villa-service-recovery/static-envelope.json
python3 tools/validate_villa_service_assets.py --report docs/qa/villa-service-recovery/gltf-validation.json
blender --background art_sources/villa_service.generated.blend --python-exit-code 1 \
  --python tools/art/check_villa_service_source.py -- docs/qa/villa-service-recovery/native-source-reopen.json
```

服务翼命令可加 `--skip-renders` 做纯源/几何重建。不带此项会重新生成四个源检查机位。源 Blender 文件贴图已打包，可直接打开；二进制当前以本轮附件留存，可重建文本源和 glTF 在 PR。**不是已配置 Git LFS，也不是手改源版本链完成**。

## 未完成 / 合并前门槛

- 当前没有新增服务翼游戏预览入口，旧主菜单/起居翼/人物 V2 与生产地图未改。
- glTF 的共享 PBR 名称需要正式 runtime adapter；`VS_Counter` 需映射现有 stone catalog。直接裸载占位绑定不能冒充最终 PBR。
- 在正式构建器中处理 `remove_base_geometry`/`remove_base_instances`、合并语义空间/导航、生产动态门、三入口选择、任务循环和 AI；不能把新 shell 简单叠到旧未挖门墙上。
- 真实 Player/Buddy 往返、门净空/门缝、原生导航/遮挡、Balanced/Low、前后灯开关、近墙手电、第一人称、菜单失败恢复与旧入口回归均待重新运行。
- 上次截图中的上层廊道壁灯漏光仍是待复现项。本轮 Blender 阴影图不能证明 Godot 漏光已修。
- 全栋其他空间、敌人布点、声音、目标设备性能、Windows/RTX4060 和发行包未验收。

所有阶段先存草稿 PR，不直推 main、不 force-push、不挪用人物 agent 的通过数字。本 PR 的结果是可恢复的建模阶段，不是正式游戏交付。

## 日志留存

大体积的 exporter/采样进度原始日志保存在本轮 QA 附件；PR 保留对应 SHA-256/长度与末段摘要，完整小型失败/重开日志直接入库。以 raw-log-index.json 区分原始日志与摘录，不把摘录当完整运行日志。
