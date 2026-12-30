# 博物馆双耳陶瓶：从封口黑壳到可以俯看的彩陶

旧瓶从正面看几乎全黑，从上方看更像实心盖板。问题不在灯光：原瓶身 340 个三角面里，306 个非零面全部朝反方向，另有 34 个面积为零；焊合相同位置后有 37 条边的面数不为 2。把材质改成双面只能掩盖方向错误，变不出瓶口。

![同样灯光下，原版和新版双耳陶瓶的正面、俯看瓶口及展柜尺寸](museum-amphora-preview.jpg)

上排为原版，下排为新版；中列从高处靠近瓶口。左侧用道具目录 58 厘米款，右侧用展柜调用的 40 厘米高、0.8 倍径向尺寸，不是摆放位置截图。三组都是从 Godot 真正创建的道具导出，再由 Blender Cycles CPU 在同机位、同灯光下渲染，不是 Windows/GPU 游戏画面。

> 本页对照的是彩陶瓶身提交 `a7a9b95` 及其父提交，包括下方逐字节核验的旧侧耳。后续改进了侧耳本身，见[弧形陶耳与接合检查](museum-amphora-ears.md)。

## 造型与彩陶

- 保留瓶腹最大半径、原瓶高度、原侧耳及其安装位置。在原外轮廓内增加内壁、内底和有厚度的口沿，真正从口沿向下望进瓶内。全部可见网格从 5 个变为 3 个，整瓶三角面从 1,016 变为 968；这里不据此推断帧率。
- 原创八组芦叶纹环绕瓶腹，肩部和唇部使用窄纹带。纹样、地色和陶泥的粗糙度随材质取样，不靠几何圆环或画上去的高光。外表和素色内壁分开排 UV，两种大小都保持纹样的相对高度。
- 两张原图合计约 163 KiB，运行时采用含 mipmap 的压缩纹理。实际导出对比：两只旧侧耳的所有顶点属性、索引、节点变换、材质参数及其引用的图像逐字节相同。旧耳较为棱角化，本次不把它说成已重做。
- 通用旋转体函数新参数可选；其他道具仍以真实高度作为原来的 V 坐标。没有改展柜交互、碰撞或地图规则。

## 实测与复现

- Godot 4.7.2 原生专项 **29/29**，连同两份 GLB 的实际导出 **31/31**。两种规格的瓶身均为 896 面，面积为零、绕序/光照法线不符、异常边、UV 塌缩及跨缝错误均为 0。
- 11 套相关工程回归 **550/550**、无引擎错误，含旧花盆、荷花缸、杯把、粗糙度与法线通道、mipmap、缓存及工程编译。另有 5 项独立图像与生成器测试、24 项跨版本 GLB 对比检查。导出图像相对源图的平均绝对偏差：RGB 3.35/255、粗糙度 G 通道 3.06/255。
- 原版在增加内外 UV 分区检查前已执行：含导出共 22 项，12 项失败。基准和正式结果均取自真实的道具实例，而不是自造测试网格。

```sh
python tools/art/build_museum_amphora.py --output /tmp/amphora-maps
python -m unittest discover -s tests/tools -p 'test_museum_amphora_asset.py' -v
python tests/run_regression.py --godot /path/to/godot --suites museum_amphora lotus_vessel lotus_jar planter_shell mug_handle prop_roughness prop_normals prop_mipmaps prop_cache villa_gallery compile
# 预先创建导出目录；在原版使用同一专项场景另存两份基准 GLB。
godot --headless --path . res://tests/visuals/test_museum_amphora.tscn -- /absolute/current
python tools/art/check_museum_amphora_export.py /absolute/parent /absolute/current assets/environment/museum_amphora
blender -b --python-exit-code 1 --python tools/art/render_museum_amphora.py -- /absolute/current /absolute/pictures
```

参考：[Godot SurfaceTool 的正面绕序](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html)、[Godot StandardMaterial3D 的粗糙度与纹理](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)。
