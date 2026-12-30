# 室内绿植：叶柄不再接着一个平切面

把阔叶盆栽的原模型和真实贴图导出后，能看到两个问题：阔叶像被横切过的扇片，龟背竹两侧的缺口则排列成水平的梳齿。核对模型 UV 发现，实际 13 片阔叶都是 V=0 接叶柄，V=1 到叶尖，正好与原纹理生成器中的注释相反。在 128 像素纹理上，阔叶第一行竟有 113 像素通过材质的 alpha 裁切，龟背竹则有 117 像素，因此即使美术网格弯曲，接柄端看起来仍然是一大片平边。

![上排是引擎生成的两种叶片纹理；下排是同一盆工作模型的固定机位 CPU 渲染；左旧右新。](leaf-silhouette-preview.jpg)

- 新的阔叶从细柄起步，在中段展开，最后收尖。阔叶接柄处从 113 缩至 3 像素；叶尖从 23 缩至 3 像素。龟背竹接柄处从 117 缩至 3 像素；叶缘切口从主脉两旁向外斜弯并加宽，左右错开，保留两处闭合小孔和连续主脉。不用漂浮的装饰平面。
- 保留原颜色、双面材质、裁切阈值、贴图尺寸以及 mip。新轮廓只更新阔叶和龟背竹的颜色/法线缓存，不清空整份玩家缓存；剑叶和枯叶的输出 PNG 在同一输入下逐字节未变。没有改变风、位置、碰撞或地图。
- 上图直接取 Godot 4.7.2 生成的实际材质颜色和透明度像素，按叶片生长方向排版。下图分别从前后版本的游戏盆栽导出 glTF，在相同机位、光线、种子下用 Blender Cycles CPU 渲染；29 个网格、45 个节点及全部 66 份几何访问器一一相同。它不是 Windows，也不是实时 Godot 渲染截图；只据此判断叶片轮廓，不声称复现实时逆光或 GPU 帧时。

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites leaf_silhouette prop_cache prop_mipmaps prop_normals
```

专项直接采样游戏材质按照真实 alpha 阈值留下的像素，检查两端、主脉、不同截线的裂口位置、封闭孔洞数量、资源复用及原花盆的 UV 方向。参考 [Godot StandardMaterial3D 的透明裁切](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html#transparency) 和 [Khronos glTF 材质 alpha 覆盖约定](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#alpha-coverage)。叶型是项目原创的风格化图案，不是对某株植物的扫描。

相同的 23 项专项在旧材质中有 8 项失败，更新后 23/23；完整项目另验材质缓存、mip、法线、粗糙度、窗帘动画、编译与菜单背景，8 个套件合计 471/471，0 项引擎错误。
