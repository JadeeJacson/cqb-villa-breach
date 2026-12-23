# 别墅画廊：潮碗

下层画廊的边柜不再与玄关、楼上边柜放同一只白盘。把原白盘口换为一件原创青釉陶器 **Tide Vessel（潮碗）**：微微起伏的厚口沿从暖白过渡到海青，釉色在碗腹变深，内部具有比外壁更平滑的反射。呼应画廊的自然主题和玄关的潮线版画。

![同一生产边柜的前后与局部对照](villa-tide-vessel-preview.jpg)

## 设计、规模与边界

- 仅替换 `gallery.console` 的 `sideboard__VL_Ceramic` 一块装饰网格和表面材质。玄关和楼上同款边柜依旧用原来的盘。家具摆放、原有 9 个绘制网格的数目、柜体/木材/石台面、书和花瓶都不变；共用场景装配，背景与实际布景使用同一绑定。没有改碰撞或其他游戏交互。
- 64 个周向采样，17 个从底心贯通至内底的截面；花口轮廓不以双面材质或透明边沿假装厚度。实际导出尺寸约 **31.05 × 9.59 × 27.89 cm**，底足吻合原石面。焊合接缝和中心后，每条边有且仅有两个相反的相邻面，所有法线朝向、UV、轴向和边界均通过原生 glTF 复查。
- 原创颜色和粗糙度分别采用两张 768 × 384 PNG，源文件总计 375,879 字节，确定性 Python 绘制脚本可重现；启用无损导入、两份 mip 链和线性各向异性过滤。原生 glTF 内嵌颜色和粗糙度同源图逐像素一致。没有金属或透明材质。
- 盘从 444 面变成 1,920 面，只此处增加 **1,476** 个三角面；网格仍为一个表面。无需逐帧执行、额外光源或新场景节点。未实测 GPU 帧率、显存或 Windows，不能把这些数字当作性能测量。

## 证据和复现

上图来自官方 Godot 4.7.2 对三个**实际可见的生产边柜**导出的网格、变换及 PBR 材质。采用同一套 Blender Cycles CPU 灯光、正交镜头、48 个采样做两组并列渲染，仅缩放和排版，背景为两个版本共用的摄影棚布置。不是 Windows 游戏截图，也未假设两引擎颜色流程完全相同。

- 上版实际运行并导出：19 项中 3 项失败，分别是画廊独有造型、合理的高度、两张釉色贴图。
- 新版：原生专项常规 **19/19**，含三份导出 **22/22**。独立程序解析前后六个 GLB，**48/48**，原盘之外 26 个可见部件的索引、属性、变换、材质及纹理保持完全相同。
- 8 套相关 Godot 回归 **466/466**、无引擎错误和警告。包含画廊挂画、书脊、陶瓷回转体 UV、叶片、石面、餐具釉色与编译。完成新纹理导入后的编辑器仅有已存在的嵌套项目提示。

```sh
python tools/art/build_villa_tide_vessel.py
# 先导入，再用上、下两版分别导出，目录需预先创建
godot --headless --editor --path . --import --quit
godot --headless --path . res://tests/visuals/test_villa_tide_vessel.tscn -- /absolute/after
python tools/art/check_villa_tide_vessel_export.py /absolute/before /absolute/after assets/environment/villa_tide_vessel
blender -b --python-exit-code 1 --python tools/art/render_villa_tide_vessel.py -- /absolute/before /absolute/before
blender -b --python-exit-code 1 --python tools/art/render_villa_tide_vessel.py -- /absolute/after /absolute/after
python tools/art/compose_villa_tide_vessel.py /absolute/before /absolute/after docs/qa/villa-tide-vessel-preview.jpg
python tests/run_regression.py --godot /path/to/godot --suites villa_tide_vessel villa_gallery villa_books villa_lathe_uv villa_leaf_finish villa_stone_finish villa_dining_glaze compile
```

参考：[Godot ArrayMesh 的前面绕序规则](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html)；[Godot StandardMaterial3D 的 PBR 属性](https://docs.godotengine.org/en/latest/tutorials/3d/standard_material_3d.html)。参见[别墅挂画](villa-gallery-editions.md)。
