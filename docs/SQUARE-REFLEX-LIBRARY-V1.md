# 方形开放式红点素材库 V1

## 入库内容与范围

制作人接受裸露方形镜片与细边框两种方案，本次同时提供：

- **SQ01 Frameless**：裸露方窗，仅底部固定，无上沿／两侧金属框。
- **SQ02 ThinFrame**：相同镜片、低矮夹座和接口，增加细边保护框；没有圆筒或长遮光罩。
- **AK DustCover TopRail**：历史独立配合资产，供旧实验场景/对照使用；当前精修 AK 已自带贴合机匣的导轨，运行时不可再叠加第二条。

这是原创脚本建模的游戏附件素材，不是从其他游戏提取的资产，也不是品牌复刻。没有外部贴图依赖或第三方商标；材质使用可编辑 PBR 参数。未新增未知第三方素材许可。参考的开放式反射瞄具结构不等于可制造图纸或真实光学／抗冲击认证。

本分支从 PR #11 的 `b4f7020e0afa8b20b10e1fa5faa45646ef8fab89` 建立。**只新增素材、接口和独立预览／测试，原 AK、人物、第一人称动画、生产玩家、弹药、地图与默认启动场景均不修改。** 不合并 main 或其他人的制作分支。

## 文件位置

- 运行时：`assets/models/optics/square_reflex_v1/`；三件标准内嵌 buffer 的文本 glTF，无运行时下载。
- 两款 Godot 包装场景：`sq01_frameless.tscn`、`sq02_thinframe.tscn`。实例化包装场景才有动态红点；直接导入裸 glTF／GLB 只有实体、玻璃和透明 reticle surface，**不会把静态红点烙在模型上**。
- 光学脚本／shader：`scripts/optics/square_reflex_optic.gd`、`square_reflex.gdshader`。
- 预览入口：`scenes/labs/square_reflex_library_lab.tscn`，按 1／2 换款，F1 偏移眼位；不是射击或玩家移动场景。
- 可重建源码：`tools/art/build_square_reflex_library.py`、`finalize_square_reflex_library.py`；结构审计 `validate_square_reflex.py`。
- 可编辑真实 `.blend`、三件标准 `.glb`、独立小工程、预览和 QA 随完整 ZIP 在 Notion 素材库交付。**二进制没有通过文本 MCP 伪装提交，不能称 Git LFS／二进制版本管理已经完成。**

## 单位与接口

| 项目 | 值 |
| --- | --- |
| Godot 轴 | +X 右、+Y 上、-Z 前 |
| 单位／根缩放 | 米／1 |
| 镜片可见宽高 | 30 × 26 mm；圆角 1.5 mm |
| 玻璃厚度 | 0.8 mm |
| 瞄具原点 | 低夹座对应导轨顶面基准；根变换 identity |
| 镜片／光轴中心（瞄具局部） | `(0, 0.028, -0.00856)` m，取 reticle surface 平面 |
| 挂点 | `OPTIC_Mount`、`OPTIC_Aperture`；实际表面 `LensReticleSurface` |
| 低夹座 | 匹配本库 21.2 mm 轮廓顶导轨；带真实槽位对应的止退键 |
| 顶导轨 | 长 126 mm，12 齿，包含底部接触垫，`RAIL_ClampDatum=(0,0.0075,0)` |

Blender 原始轴是 +Z 上、+Y 前，由标准 glTF 导出器转换。原生 `.blend` 的三个 Collection 已标记为 Asset，带自定义预览和标签；展示使用分开的 Collection Instance，不改变源资产的 identity 根节点。将文件所在目录加入 Blender Asset Libraries，或从 `.blend` Append 对应 Collection；手改请另存为独立文件，不覆盖 generated 版本。

## 当前共享安装规则

当前运行时不再由 AK 适配器写两组专用偏移。武器在导轨顶面提供 `WPN_OpticSocket`，共享附件根以 identity 安装到该节点：

```gdscript
var socket := weapon.find_child("WPN_OpticSocket", true, false)
socket.add_child(optic)
optic.transform = Transform3D.IDENTITY
```

`ak_dustcover_toprail.gltf` 保留给旧预览和历史对照；精修 AK 的导轨已属于枪身，不能与它叠加。其他枪可以复用 SQ01/SQ02，但必须先按自身几何放置并验收同名插槽；共享不代表无条件兼容所有枪族。通用规则见 `WEAPON-ASSET-CONTRACT-V1.md`。

## 红点实现与眼距

- 镜片表面上的平行局部光轴求交近似；眼在前方或交点超出带圆角方窗时不显示。实体边框保留正常深度遮挡，不是屏幕 HUD 常驻点。
- 名义六 MOA 直径；采用 1.75px 半径的可读性下限，所以在小尺寸画面不是严格物理 MOA 大小。不是完整反射光学、视差或弹道归零仿真。
- 有两台相机的 FPS 项目必须显式把该实例的 `camera` 指向正确的武器视图相机；不可依赖自动取得的世界相机。
- 本库独立对照在相同 75° FOV 下测试 **254mm → 127mm**，验证素材在两个距离的显示。**没有将原 FPS 玩家／手臂动画改为新眼距**；后续仍要统一举镜目标、重烘焙动画、接触 IK 和近裁剪／枪托检查。

## 重建与验证

工具：官方 Blender 4.5.3 LTS (`67807e1800cc`)；Godot `4.7.2.stable.official.ed1daf0bf`。Blender 安装包 SHA256：`975c58fcb244273838534bba771e64ad87739216b0f9b39a888531a49a72d845`。

```sh
# DELIVERY is outside the repository; third argument is optional.
blender -b --factory-startup --python tools/art/build_square_reflex_library.py -- \
  "$PWD" /tmp/square-reflex-delivery "$PWD/assets/models/weapons/realism_v1/ak/core.gltf"
blender -b --factory-startup --python tools/art/finalize_square_reflex_library.py -- \
  /tmp/square-reflex-delivery /tmp/square-reflex-qa
python tools/art/validate_square_reflex.py "$PWD" /tmp/optic-structure.json
# Use a clean isolated project for scoped cold validation; do not claim full-game results.
godot --headless --audio-driver Dummy --path /path/to/isolated/project --editor --import --quit
godot --headless --audio-driver Dummy --path /path/to/isolated/project --script res://tests/verify_square_reflex.gd
# Actual graphics, not --headless (a valid display/software GL is required).
OPTIC_CAPTURE_DIR=/tmp/optic-frames godot --audio-driver Dummy --path /path/to/isolated/project \
  res://scenes/labs/square_reflex_library_lab.tscn
```

首次导入曾暴露第二款 Blender 重名后缀导致挂点找不到，已统一导出节点名；首次预览过曝已调整灯光。全画面红像素审计把甲板上的实体红色发射器滤片误当瞄准点，已改为完整投影镜片区域的审计，保留原失败。结构审计发现按钮标记与电池盖极小倒角产生退化三角形，已限制倒角相对零件厚度，重新导出并验证。失败资料单独保留，不当作通过证据。

通过项以 `docs/qa/square-reflex-v1/` 最终报告为准。这里只验收独立模型、接口、代表光学状态和代表图形；未验收动画接入、全视角透明排序、所有 GPU／Windows、最终 LOD／draw-call 优化、完整机件行程、所有人物姿势或全游戏回归。
