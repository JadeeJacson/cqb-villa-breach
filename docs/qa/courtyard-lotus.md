# 庭院荷花缸：从通用尖叶到荷叶与莲蓬

在道具研究场 `res://scenes/prop_lab.tscn` 的中式庭院道具中查看荷花缸（`lotus_jar`）。原来的三片叶与十片粉色花瓣都复用普通阔叶的弯曲方片和透明剪影；固定视角的旧图还显示一片花瓣穿出缸的侧壁。现在荷叶展开为略带褶皱、中心下凹的盾形，叶脉从中心向外辐射；花瓣分成错开的两轮，围住带种子凹点的金黄色莲蓬。没有为此在正式地图中新增摆放。

![同一原生荷花缸的整体和俯视细节对比，上下两行均为左旧右新](courtyard-lotus-preview.jpg)

两列分别由完整工程的同一 `Props.make("lotus_jar")` 入口生成，经 Godot 导出 GLB，再以相同 Blender Cycles CPU 56 样本、机位、光照及种子渲染；不是 Windows 游戏截图。该阶段只处理植物，陶缸本身的暗色外观在两列保留。后续可单独检查缸体正反面。

## 轮廓、材质和复用

- 三个不同朝向、大小的荷叶实例复用一张真实的 24 扇区索引网格。放射叶脉、蜡绿色调、叶缘和杯形截面来自原创数学图案与形状，并非用面片贴通用透明剪影。
- 十片花瓣复用一张带收尖、横向卷曲的网格，上下两轮使用不同张角与高宽比例。两轮实际花瓣低于缸沿的顶点均不穿过内口。莲蓬使用暗金/绿色的渐变颈部与带凹点的顶面，底端接到花瓣根部；去除旧的自发光小柱。此美术为小型游戏道具，不宣称对真实物种的精确复刻。
- 三类植物网格与一份不透明、双面、非金属材质在不同花缸间复用；没有添加逐帧脚本或物理体。仍是 16 个网格节点，整件道具由 864 变为 **974 个三角形**，低于原目录上限 1,000。512×256 原创颜色图和 256×128 单通道粗糙度图均含 mipmaps。实际纹理会产生采样与显存成本，未测目标硬件帧率。
- 对新旧两份引擎导出逐项读回，陶缸与水面的索引、顶点、法线、UV 等数组合并 SHA-256 完全一致（`d56edd9559e7a704854d86e98cc3e7e472e7ef599b13976ec4c91675082a5b51`）；原有碰撞盒尺寸和位置不变。只改变目录里的植物外观。

## 验证

旧版专项的四项先决检查中两项失败。初版通过几何检查，但对照图显示叶脉过淡、莲蓬下有空隙；随后加宽叶脉、收紧花瓣根部并把莲蓬颈部延至花根，重新导出并核对两种视角。最终 Godot 专项 **30/30**，实际导出时 **31/31**；独立贴图复现和三个图集区域、通道检查 **4/4**。 完整工程十套相关回归 **554/554**，无引擎错误。

```sh
python tools/art/build_courtyard_lotus.py
python tests/tools/test_courtyard_lotus_asset.py -v
python tests/run_regression.py --godot /path/to/godot --suites \
  lotus_jar leaf_silhouette villa_leaf_finish planter_shell mug_handle \
  prop_roughness prop_normals prop_mipmaps prop_cache compile
# 先建结果目录；固定评审脚本读取命名为 lotus.glb 的原生导出。
godot --headless --path . res://tests/visuals/test_lotus_jar.tscn -- /absolute/path/glbs/lotus.glb
blender -b --python tools/art/render_courtyard_lotus.py -- /absolute/path/glbs /absolute/path/images
```

视觉形态参考：[North Carolina State Extension：Nelumbo nucifera](https://plants.ces.ncsu.edu/plants/nelumbo-nucifera/)、[Missouri Botanical Garden：Lotus](https://www.missouribotanicalgarden.org/gardens-gardening/our-garden/notable-plant-collections/lotus)；索引网格和正面绕序依据 [Godot：ArrayMesh](https://docs.godotengine.org/en/stable/tutorials/3d/procedural_geometry/arraymesh.html)。未使用外部照片或植物模型。
