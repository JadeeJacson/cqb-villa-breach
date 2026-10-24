# BR-01 黑色固定托步枪：原创游戏美术候选

## 来源与外观范围

参考用户提供的 `1000034732.jpg`、`1000034733.jpg` 的轮廓方向：固定三角开孔枪托、圆润带筋护木、连续顶轨、较长外露枪管、弯曲聚合物弹匣和小型开放瞄具。本次原创命名为 BR-01，不使用截图中的游戏枪名、品牌、刻字、UI、贴图或商业模型。

这不是对截图模型的提取或逐顶点复制，也不是商标/外观专利法律清查结论。整体比例为游戏美术解释，不提供真实制造或内部机构。

## 模块与复用

- 5 个标准自包含 glTF：core / foreend / furniture / magazine / optic；沿用仓库 `package_modules.py`。
- core 保存唯一的 WPN/ART 层级；装饰模块不重复语义节点。模拟装配检查整体尺寸，避免弹匣位移叠加。
- 导轨、短侧安装段和前后机械瞄具始终属于枪体。
- `WPN_OpticSocket` 可选择 none / embedded / sq01_frameless / sq02_thinframe；方窗变体从现有共享目录实例化，不复制到新枪。
- embedded 为独立外观兼容模块，尚非共享目录中的生产瞄具；没有用实体发光点冒充准星。正式光学 shader 需后续验证。
- 独立 `WPN_Bolt`、`WPN_ChargeHandle`、`WPN_Selector`、`WPN_DustCover` 已按外观参考设定局部节点，并将网格重定位到节点坐标；活动方向/范围仍需动画验收。
- 握持、支撑、枪托、机械瞄准线、枪口、抛壳及弹匣装卸锚点齐全。局部 +X 为抛壳默认效果方向。
- 新增 `weapon_art_primitives.py` 复用项目已有的确定性材质与几何工具，仅供 BR-01 调用；没有迁移或改写现有 AR/AK 生成器及其网格。
- 候选加载器仅增加 `br01` 到允许的枪型列表，不改弹药/伤害/正式 FPS 逻辑，不自动替换生产枪械。

## 可复现

依赖 Blender 4.5.4 LTS、Python + NumPy。

```bash
blender -b --factory-startup --python art_sources/weapons/realism_v1/tools/build_br01.py
python art_sources/weapons/realism_v1/tools/package_modules.py br01
python docs/qa/weapon-br01-2026-10-22/verify_br01.py
blender -b art_sources/weapons/realism_v1/source/br01.generated.blend --python docs/qa/weapon-br01-2026-10-22/render_br01.py
# Godot 项目完成资源导入后另行执行；本轮没有执行：
godot --headless --path . --script tests/verify_br01_candidate.gd
```

## 离线第一人称构图参数，不是生产 profile

|预览|Blender 相机 XYZ（米）|目标 XYZ|水平 FOV|近裁剪|
|---|---|---|---|---|
|右侧腰射|-0.08, -0.32, 0.22|-0.035, 0.38, 0.13|80°|0.015m|
|几何瞄准线|0, -0.23, 0.153|0, 0.5, 0.153|72°|0.015m|

不照搬 AK/AR 参数。瞄准预览距嵌入镜片约 276mm；正式 ADS 必须读取当前附件的孔径/光学中心，不能使用这张图代替标定。

## 尚未验收

当前环境没有 Godot 可执行程序，因此提供了真实可执行的导入/附件测试脚本，但不宣称它已运行或通过。尚需实际导入、共享瞄具切换及反例、基础/V4 双视图、手部接触、近裁剪、ADS 过渡、开火/换弹/空仓/冲刺/切枪/取消与死亡复位、第三人称和目标平台性能测试。

机械瞄具为部署外观，没有折叠动画；活动节点分离不等于动作完成。当前仅供美术候选评审。独立 Draft PR，不自动合并 main，也不合并先前 AR PR。
