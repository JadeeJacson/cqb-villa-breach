# 别墅挂画：五个房间不再挂同一幅画

餐厅保留原作：陶土、深色浮雕和黄铜线条仍是立体几何。另四个位置现在各有一幅原创版画，而不再重复同一件浮雕。进别墅看玄关的潮线、下层画廊的蕨叶、楼上的雨夜和楼上画廊的拱形，就能分辨四个空间。

![五处实际挂画采用同一工作室机位对照，四幅新版画与餐厅保留的浮雕](villa-gallery-editions-preview.jpg)

| 原有摆放点 | 新版内容 |
| --- | --- |
| 玄关 `entry.wall_art` | **Tidal Lines**：潮水和沙洲，青绿等高线和珊瑚色落日。 |
| 下层画廊 `gallery.wall_art` | **Courtyard Fern**：三片舒展的蕨叶；每一片小叶独立绘制。 |
| 楼上 `upper.wall_art` | **After Rain**：雨后窗光、远近屋顶和水中短反光。 |
| 楼上画廊 `upper_gallery.wall_art` | **Warm Arc**：土红、浅赭、米色的层叠拱和竖向色块。 |
| 餐厅 `dining.wall_art` | 原木框、纸底和 3D 浮雕全部原样保留。 |

## 实际开销与范围

- 一张 1536 × 904 的共享图集，源文件 **282,580 字节**。图案、纸纹及排版均由仓库内可复现的绘制脚本生成；字体沿用工程已收录的 OFL Barlow Condensed 和 Noto Sans，无需联网下载素材。
- 延用原作的木框、纸板、厘米尺度和摆放：不添加几何，只在四个指定位置给已有纸面换材质，并隐藏不属于平面版画的三层浮雕。木框的材质、贴图、原始顶点、索引与 UV 都未改。四个纸面材质共用同一张有 mipmap 的不透明哑光贴图；斜视使用线性各向异性过滤，明确反转面向观众的横向 UV，标题没有镜像。
- 按实际可见表面计，原先五幅各 **5,492** 三角面。现在保留一幅 5,492，另四幅各 **376**，合计 **27,460 → 6,996**，少绘制 20,464 个三角面。源模型仍存在内存中，不能据此断言降低了内存或提高了多少 FPS。未改房间布局、碰撞、灯光和玩法。
- 图为 Godot 4.7.2 从实际别墅布景中依位置取出可见网格、实际材质和真实纹理后，用同一 Blender Cycles CPU 摄影机与灯光渲染的五幅作品。不是把贴图直接贴到二维样板，也不是 Windows 实机截图。独立解析原生 GLB：餐厅前后外观数据完全相同；四幅版画均保留原顶点和木材数据，实际采样区域、横向阅读顺序及线性 mip 过滤正确；嵌入图集相同，BC 压缩后与原图平均 RGB 差 3.53/255。

## 验收与复现

改动前用实际别墅做同一专项并导出，37 项中有 13 项失败（四处都没有新版画）。初次导入还发现 mipmap 未启用，正式版本已启用并用原生材料重新导出。专项 **48/48**，包含五次真实 GLB 导出时 **53/53**；另有 4 项独立离线测试验证生成结果、版面边距与区分度、场景引用以及导入设置。完整工程 **10 套相关回归 612/612**，无引擎错误。专项从主菜单和实际场景共用的 `VillaLivingBuilder` 布景装配入口读取五处材料，不用手写替身。

```sh
python tools/art/build_villa_gallery.py --output /tmp/editions.jpg
python -m unittest discover -s tests/tools -p 'test_villa_gallery_asset.py' -v
python tests/run_regression.py --godot /path/to/godot --suites \
  villa_gallery villa_books villa_leaf_finish villa_dining_glaze villa_stone_finish villa_lathe_uv villa_rug_finish curtain_breeze menu_background compile
# 先建立绝对输出目录。可把本专项复制到父版本运行，取五处原始材质快照用于对照。
godot --headless --path . res://tests/visuals/test_villa_gallery.tscn -- /absolute/after
python tools/art/check_villa_gallery_export.py /absolute/before /absolute/after assets/environment/villa_gallery/editions.jpg
blender -b --python tools/art/render_villa_gallery.py -- /absolute/after /absolute/review
```

参考：[Godot 图片导入：显存压缩与 mipmap](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html)、[BaseMaterial3D 的 UV 和纹理过滤](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html)。

画廊同一组家具的后续原创陶器：[潮碗前后对照](villa-tide-vessel.md)。
