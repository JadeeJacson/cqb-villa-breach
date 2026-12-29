# F4 · 原创海鸥珐琅藏品与独立第一人称艺术呈现

原创非功能性装饰物件：青瓷色珐琅面、海鸥抽象象牙色嵌饰、波纹铜色饰条、边框与石纹底座。仅用于独立工作室展示与游戏美术资源预算，**不是武器、可操控角色部件或真实物品操作**。原正式游戏、地图、控制、物理均不改。

## 模型与表面

|实际导出档|三角形|GLB 字节|材质组|
|---|---:|---:|---:|
|高档|7,520|1,459,340|6|
|低档|1,160|980,096|6|

低档几何面数 -84.57%，文件大小 -32.84%。同一外部尺寸 162 × 196 × 95 mm（Godot X/Y/Z）、底面为 0。高档倒角有 4 段，低档 1 段；实际近景低档边缘更硬，保留高档。不能据面数/磁盘推断 GPU FPS。

最初纯色底座像白模，最终将用户此前已交付 E9 的 ambientCG CC0 Plaster001、Metal010、Fabric082A 源 WebP 经 SHA-256 复核后派生三组 512×512 的材质。其中原扫描亮度转为本样品石纹／铜色／灰褐织物色调，法线以确定方法重采样到 512；并非声称扫描的是新青铜或新石头。珐琅与象牙色浮雕刻意保留光滑原色。实际高低两 GLB 内六张派生 PNG 逐字节和制作的 PNG 匹配，实际 Godot 两档解码纹理数据与 PBR 属性一致（原纹理出处、颜色转换与哈希见证据）。原始纯色与最终有纹理的相同摄影棚产品渲染可对照。

真实重建高低模型两次，生成文件各自逐字节一致。原创造型/嵌纹独立制作；源纹理 CC0，沿用 E9 的来源许可，不引用其他受限作品。高低产品实际 Blender CPU 1000×1000、64 samples，正反机位；第一人称实际 CPU 960×540、48 samples 两时刻。最初悬空柱视觉问题已改成从地面起的独立展台、减弱过亮补光，非正式地图。

## 新艺术呈现轨迹

独立 `scenes/labs/enamel_collectible.tscn`：F1 高、F2 低、F3 产品/第一人称美术视角，F4 播放/暂停，F5 回到起点。沿用 F3 已选布质手部和 F2 统一衣袖色档。手部原始普通动画与第 F4 新增 4 秒展品旋转曲线在固定美术镜头内组合，手仅构图展示、**没有持握**。收藏物相对于展台完全固定底面高度，仅绕展示轴缓动，不改变武器、交互或角色控制。原始空手动画仍保留，不把这当新战斗动画。

通过真实 Blender 18 Hz 共 72 个保存的独立艺术姿态，检查实际蒙皮手部和衣袖与道具/支承台表面的 BVH 三角形重叠，已观测最大 0 对；道具底面与支撑高度最大误差 2.39×10⁻⁸ m，旋转中投影半宽 / 半深最大 92.39 / 78.54 mm，仍在台面 125 / 100 mm 内。这是实际艺术帧几何验证，不是游戏碰撞/运行时连续碰撞、不声称所有子帧均通过。

实际 Godot 4.7.2 47/47 独立合同：真实 7,520 / 1,160 三角形、6 组、3 组实际源衍生贴图、同边界及解码像素、F4 曲线的关键点、切换质量时保留相位、F3 普通姿态的正确相位、支撑高度、旧对象释放和无游戏碰撞节点。未验证原生 GPU/正式游戏/Windows。

## 使用与复现

只将 F4 增量包的 `artifacts/enamel_collectible_lab/` 解压到当前 PR #91 分支，与 F3 已收到的手部素材包一起使用；不覆盖当前 repo 源码。

```sh
python tools/character_visual_lab/prepare_collectible_materials.py --e9 <E9共享完整资产ZIP> --out <textures>
blender -b --python tools/character_visual_lab/build_enamel_collectible.py -- --out <assets> --textures <textures>
blender -b --python tools/character_visual_lab/render_enamel_collectible.py -- --assets <assets> --out <renders> --samples 64
godot --headless --path <isolated-project> --script tests/enamel_collectible_contract.gd
```

手部呈现入口 `render_collectible_presentation.py` 使用明确 SHA 参数、F3 真实选中 GLB；`--geometry-check` 对保存的抽样姿态直接重算。4 秒 18fps 的真实外观样片是展台支撑上的新旋转曲线及原普通手部动作，非真实互动或正式游戏原生渲染。

[真实证据](f4-evidence.json)
