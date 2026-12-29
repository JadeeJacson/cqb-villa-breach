# 五种盆栽：让陶瓷外壁正确受光

**修复前**：实际成品在相同的摄影棚照明下大面积发黑；龟背竹和阔叶盆的下半部还出现破碎反光。

![五种原花盆，外壁大部分呈黑色或片状高光](planter-shell-before.jpg)

**修复后**：保留五种盆的颜色、尺寸、盆口和土面贴图，釉面高光沿外壁连贯过渡。

![五种修复后的花盆，分别为陶土色、白色、深灰绿、米白、灰褐色](planter-shell-after.jpg)

从左到右：龟背竹、虎皮兰、阔叶盆栽、垂吊绿植、枯死盆栽。图像来自这五个真实 Godot 工厂的盆/土子树（去掉叶片，便于观察盆壁），相同种子、相同摄影机与灯光，使用 Blender 4.3.2 Cycles CPU 渲染 48 样本。不是关卡截图，也不是 Windows/目标显卡性能验收。

## 根因与修补

- 原花盆每个有 304 个三角形，其中 38 个为退化面，另外有 247–266 个与着色法线正面方向相反。末扇区还多绕一格。旧法线根据相邻点的距离加权，短盆唇的朝向被长内/外壁拉偏。
- 只在这五种花盆显式启用正确的顺时针正面、单圈封口，以及按相邻方向等权的角平分线法线。轴心底盖法线为垂直方向，圆周接缝保持连续；其他车削件不改变默认输出。
- 单独修正绕序后，龟背竹中段沿截面的两个正面相反，说明内壁实际穿出外壁（0.59 毫米的反向间距）。内底半径原来错误地取自盆口，改成按盆底半径收窄。三个高度截面上的最小实测壁厚为 9.13–10.45 毫米。
- 每个花盆现在有 **252 个有效三角形**，比旧版少 52（约 17%）。全部与每个顶点着色法线的方向一致，最小夹角点积 0.535；按几何位置焊合后的每条边恰有两个相邻面。土面网格、陶瓷底色贴图哈希及外部 AABB 在五种植物、两种种子的前后检查中保持不变。没有新增资源材质、灯光或物理形体，没有修改植株摆动。

## 验收和复现

在原版先执行同一几何检查：初版 80 项中 64 项失败，增加三高度的正反面截面检查后，原版最终为 66 项失败。仅纠正绕序和角平分线的中间版仍有龟背竹 2 项失败；纠正内底半径后专项 **80/80**，没有引擎错误。

回归在完整生产工程的官方 Godot 4.7.2 上执行，9 套相关测试共 **522/522**（含 153 个编译探针），引擎错误 0；首次导入仅有嵌套测试工程的已知提示：

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites \
  planter_shell plant_wind_settle mug_handle leaf_silhouette \
  prop_mipmaps prop_normals prop_cache prop_roughness compile
```

可选重新导出五个实际盆/土网格，以及生成统一摄影棚图像（先创建存放 GLB 的目录）：

```sh
godot --headless --path . -s tests/visuals/test_planter_shell.gd -- /absolute/path/planter-glbs
blender -b --python tools/art/render_planter_shell.py -- /absolute/path/planter-glbs /absolute/path/review.jpg
```

参考：[Godot 4.7 ArrayMesh 正面绕序](https://docs.godotengine.org/en/4.7/classes/class_arraymesh.html)、[Godot Geometry3D 射线三角形求交](https://docs.godotengine.org/en/4.7/classes/class_geometry3d.html#class-geometry3d-method-ray-intersects-triangle)。
