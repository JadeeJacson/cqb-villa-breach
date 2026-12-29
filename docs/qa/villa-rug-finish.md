# 别墅客厅：给主地毯真正的织物边纹

原客厅地毯和窗帘、椅垫共用一张平铺亚麻材质：本体上没有完整的边纹，而且从目录材质继承的金属度系数是 1（虽然通道里主要是黑色）。这次不是换掉整个道具，而是为主地毯设计一套独立的织物表面。

![相同的原始家具、照相机和灯光；左旧右新](villa-rug-finish-preview.jpg)

- 3.65×3.90m 的原始毯面，按实际尺寸放置包边、浅色细带、低饱和橄榄色编织带及小型人字纹。一圈图案覆盖整块毯面、不会随底布重复；保留原场景家具与地毯色调。
- 重用仓库已有 [Poly Haven Rough Linen](https://polyhaven.com/a/rough_linen)（CC0）纤维图，按原本的 0.65m 平铺尺度采样，保留底布变化；新增原创边纹、极浅织物起伏与亚光粗糙度。羊毛设为非金属，AO=红、粗糙度=绿，不把两者混作颜色；法线贴图沿 OpenGL +Y 约定。
- 新贴图：2048² 颜色与法线、1024² ORM，显式开启 mipmap 和 VRAM 压缩。新增源资源约 1.31MiB；本机 s3tc 导入三图总计约 8.7MiB（含 mipmap）。不新增 MeshInstance 或几何面；仍沿用一个共享地毯材质，不复制给每个实例。并非游戏帧时测量。
- 改动限定在 `VL_Rug`：原来的网格、UV 数据、实体尺寸、位置、碰撞与窗帘/椅垫不变。材质变换把旧有的米制 UV 对应到一张完整的纹样地图。其他材质仍直接使用原目录。

## 可复现审查

```sh
python3 tools/art/build_villa_rug_finish.py
python3 tests/tools/test_villa_rug_asset.py
python3 tests/run_regression.py --godot /path/to/godot --suites villa_rug_finish menu_background
godot --headless --path . res://tests/visuals/rug_review_export.tscn -- /tmp/rug-review
blender -b -t 4 --python tools/art/render_villa_rug_review.py -- /tmp/rug-review.glb /tmp/rug-review.png
```

22 项专项直接使用库中正式场景资产和共享材质，修复前 11 项失败，修复后 22 项通过。覆盖真实顶面 UV、四边纹样、原尺寸、材质复用、正确通道、mip、粗糙度与布纹。离线烘焙工具记录已有源 glTF 及新图 SHA-256，每次输出可复查。

比较图由 Godot 4.7.2 直接实例化正式家具并导出材质和几何，然后用固定 Blender Cycles CPU 灯光、种子和机位渲染；不是实时游戏截图。Godot 导出 glTF 时只将 UV1 变换写到部分贴图槽，审查脚本将同一变换补到法线与 AO 槽以符合运行时真实材质。该脚本只影响离线审查。

参考：[Godot BaseMaterial3D](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html)、[Godot 导入图片](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html)、[Khronos glTF PBR](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#metallic-roughness-material)。
