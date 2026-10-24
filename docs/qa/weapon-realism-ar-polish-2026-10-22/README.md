# AR 长导轨外观候选：验收边界

## 范围

原创、无品牌的 AR 风格游戏美术候选。保留黑色伸缩枪托、长四面导轨护木、钢制弯弹匣和独立开放式反射瞄具。不复制品牌标识、刻字、专有贴图或第三方商业网格；这不构成专利、外观设计或商标法律清查结论。

本次只更新 AR 美术与生成器中的 AR 分支，不替换生产枪械，不改 AK 几何，不接入弹药/伤害逻辑。恢复后的工作环境未保留原始两张图片，因此本轮依据已记录的外形方向审查，不能声称完成了与原图逐项视觉比对。

## 模块与接口

- 使用现有 `build_realism.py` 的整枪 glTF 导出与 `package_modules.py` 拆包流程。core 保留全部语义层级；装饰模块只携带对应局部网格，不重复 WPN/ART 节点，也不二次施加弹匣坐标。
- 枪体持有接收机顶部导轨、护木四面导轨、前后机械瞄具；它们不在 optic 模块内。
- `WPN_Bolt`、`WPN_ChargeHandle`、`WPN_Selector` 分离为外观动画节点，不代表建造了完整可工作的内部机构。
- `WPN_OpticSocket` 可加载共享附件目录中的方窗变体，不复制共享瞄具网格到枪体；兼容项为 none / embedded / sq01_frameless / sq02_thinframe。`embedded` 是保留的独立外观兼容模块，尚非注册在共享目录中的生产瞄具；正式复用优先选共享变体。实际引擎切换仍需验证。
- `WPN_EjectionPort` 位于右侧可见窗口；局部 +X 为默认效果方向。
- 原有握持、支撑手、弹匣井/拆装、枪口、贴肩和机械瞄准线锚点保留。
- 机械瞄具为折叠式外观、当前部署姿态；尚无折叠动画。默认反射镜片为半透明美术材质，不是已验证的 ADS/视差 shader。

## 第一人称预览，不等于运行时 profile

|预览|相机位置（Blender 米制 XYZ）|目标|水平 FOV|近裁剪|
|---|---|---|---|---|
|腰射构图|-0.085, -0.30, 0.22|-0.04, 0.35, 0.13|78°|0.015m|
|反射镜中心线|0, -0.185, 0.151|0, 0.5, 0.151|70°|0.015m|

这些值仅属于离线检查，不写入生产 FPS，不照搬 AK 参数。ADS 预览眼睛距嵌入式镜片约 223mm；正式 ADS 必须从当前所选附件孔径读取光学中心并在项目视图中标定。

## 可复现生成

Blender 版本固定为 4.5.4 LTS；验证脚本依赖 Python + NumPy。CPU 渲染不依赖 EEVEE 的 EGL 上下文。

```bash
blender -b --factory-startup --python art_sources/weapons/realism_v1/tools/build_realism.py -- ar
python art_sources/weapons/realism_v1/tools/package_modules.py ar
python docs/qa/weapon-realism-ar-polish-2026-10-22/verify_ar.py
blender -b art_sources/weapons/realism_v1/source/ar.generated.blend --python docs/qa/weapon-realism-ar-polish-2026-10-22/render_ar.py
```

## 必须补齐的接入验收

- Godot 实际 glTF 导入和 `instantiate_checked` 装配。
- 共享瞄具两个变体的切换、卸下、缺插槽/未知 ID 反例。
- 正式基础/V4 视图中的双手接触、ADS 进出、近裁剪、宽高比与 FOV。
- 开火、换弹、空仓、取消/打断、切枪、冲刺和死亡复位。
- 枪机/拉机柄/选择杆的轴心、运动范围与单一写入者；当前仅分离节点，不能声明动画完成。
- 第三人称/世界掉落、目标平台性能与美术最终确认。

本候选只进入 Draft PR；以上未完成，不宣称第一人称生产可用，不自动合并 main。
