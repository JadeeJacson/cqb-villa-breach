# CS-01 固定托紧凑冲锋枪 · 原创美术候选

## 交付状态

- **可导入的独立美术资产，不是正式可装备武器。** 不覆盖现有 `smg`、AK、AR、手枪，不修改 `Weapon`、弹药结算、状态机或角色骨骼。
- 起点：2026-10-22 中断会话中的 CS01 建模脚本；本轮恢复并完成构建、导出、Godot 冷导入、结构测试和离线引擎画面检查。
- 独立分支从 `main@e482cf62a4b650019571d5e2a146c75b42ee831c` 创建；候选加载器参考 `main@d881f8b` 的模块装配器，保持隔离，不修改原装配器的枪族白名单。
- 原始参考附件本轮无法重新打开；使用已恢复脚本保存的固定实心枪托、短护木、环形准星、窄弯弹匣方向制作原创候选，不宣称精确复刻参考图。

## 内容

|内容|路径 / 用途|
|---|---|
|模块|`assets/models/weapons/realism_v1/cs01/{core,foreend,furniture,magazine,optic}.gltf`；标准自包含 glTF，纹理和缓冲内嵌|
|单文件|交付 ZIP 内的 `CS01-no-optic.glb`；可直接拖入 Godot，无内嵌瞄具|
|契约|同目录 `interface.json`；米制，运行时 +X 右、+Y 上、-Z 前；根与 WPN_Body identity|
|源文件|交付 ZIP 内 `art_sources/weapons/realism_v1/source/cs01.generated.blend`，Blender 4.5.4|
|重建|`build_cs01.py`、`cs01_authoring_primitives.py`、`package_cs01_modules.py`；均为本候选专用路径|
|加载器|`scripts/weapons/labs/cs01_candidate_asset.gd`；仅接受 `cs01`，不截获旧 `smg`|
|验证|`tests/audit_cs01.py`、`tests/test_cs01_asset.gd`、`tests/render_cs01_asset.gd`|

二进制 Blender / GLB 和八张 PNG 随聊天 ZIP 提供；Git 分支保存自包含文本模块、源码、测试和报告，不能把文本编码伪装成 Blender 源文件。

## 实际完成的验证

结果以旁边 `static-audit.json` 和 `godot-checks.json` 为准。结构检查逐一读取所有模块的真实二进制 accessor，不仅检查文件名。

- 五模块合计 103 网格、27,122 三角面，18 个不重复 `WPN_*` 语义节点。包含可选的旧式预览瞄具；默认关闭，GLB 不包含它。
- 检查索引、缓冲边界、有限坐标、UV、法线和零面积面；所有导出三角面的面积均大于检查阈值。
- Godot **4.7.2** 清空导入缓存后重新导入，**68 项专项检查 / 0 失败**；验证锚点父级/变换、模块装配与弹匣/可见活动件的独立变换与复位。
- 实例化现有共享 `sq01_frameless` 场景，检查 identity 插槽、真实镜片与 `OPTIC_Aperture`；支持无瞄具；未知附件和缺插槽反例失败，非法选择不会先销毁旧附件。
- 原始 glTF 必须拥有契约锚点，不在加载时静默补造。
- 八个画面来自 **Godot 实际导入的模块**，不是 Blender 冒充引擎截图：右、左、斜后、顶、第一人称、机械瞄准、共享瞄具、弹匣分离。
- 渲染环境为远程 Linux / Xvfb / Compatibility / Mesa 软件渲染。不是用户 GPU 实测；不能据此声明性能、完整游戏运行或持枪动画通过。

## 默认附件与活动件

- 默认 `none`。正式瞄具复用项目 `weapon_attachment_catalog.gd`，不复制共享瞄具几何到枪体。
- `embedded` 只是可显式选择的旧式外观预览模块；没有真实光学行为，不列为正式瞄具验收。
- `sq01_frameless` 本轮实际测试。`sq02_thinframe` 沿用目录可选项但未在本轮恢复资产或实测。
- `WPN_Magazine` 与 `WPN_Body` 同级；`WPN_MagazineGrip` 跟随弹匣。枪口和抛壳锚点不跟随弹匣。
- `WPN_Bolt`、`WPN_ChargeHandle`、`WPN_Selector` 提供独立可见节点；测试中的位移是视觉分离检查，不是机械模拟或正式动作时间轴。
- 环形前准星和照门均有真正沿枪轴开口；调整瞄准高度以避开顶部导轨。

## 运行 / 复现

在仓库根目录；将 `blender` 和 `godot` 替换为对应版本实际路径：

```sh
blender -b -t 8 --factory-startup --python art_sources/weapons/realism_v1/tools/build_cs01.py
python art_sources/weapons/realism_v1/tools/package_cs01_modules.py cs01
python tests/audit_cs01.py
godot --headless --editor --import
godot --headless --script tests/test_cs01_asset.gd
# 在有显示服务的环境；Linux 无屏环境可用 Xvfb
godot --audio-driver Dummy --rendering-method gl_compatibility --script tests/render_cs01_asset.gd
```

`audit_cs01.py` 需要 NumPy。完整 ZIP 自带最小 `project.godot` 和精确恢复的共享附件依赖，可独立验证；**不要将该最小 project.godot 覆盖到完整游戏仓库**。美术源目录在独立包中以 `.gdignore` 隔离，避免冷导入要求配置 Blender 路径。

仓库文本分支不包含便利 GLB 二进制；运行重建命令或从交付 ZIP 取回，再运行包含 GLB 的测试。GLB 检查不会被缺文件时跳过。

加载示例：

```gdscript
const CS01 = preload("res://scripts/weapons/labs/cs01_candidate_asset.gd")
var result := CS01.instantiate_checked("cs01")
if result.failures.is_empty():
    add_child(result.root)
# 切换共享附件：CS01.set_optic(result.root, "sq01_frameless")
```

## 第一人称接入前仍须完成

|项目|当前状态 / 接入要求|
|---|---|
|腰射构图|已做 75° 独立相机预览；未用生产相机或 V4 双手验收|
|机械/光学 ADS|独立相机可见；光学预览使用实际附件孔径 + 250mm 后向观察点，不是生产眼距定标|
|开火|独立枪口/抛壳/可见枪机节点就绪；未接真实 `Weapon` 开火事件和效果|
|换弹 / 空仓差异|弹匣可分离；未做 V4 手部轨迹、提交点、空仓装填、取消和中断状态机|
|切枪 / 冲刺|尚无专用 profile 与动作时间轴，不宣称已通过|
|手部适配|锚点为接触参考；不能直接当已求解的手掌旋转，更不能拉伸骨长迁就模型|
|第三人称 / 掉落|单文件可导入不等于 AI 持枪、掉落碰撞或第三人称动作已验收|
|材质 / 性能|原生平铺纹理与投影 UV；无专属非重叠烘焙 UV、LOD、目标 GPU 预算与长局测试|

保持 Draft，先审查外观，再单独接入 CS01 武器 profile、双手、动作与真实事件；不直接合并或覆盖 main。
