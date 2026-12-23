# 客厅与玄关：把地砖和整板石材分开

![相同家具、灯光和机位；左为原版，右为整板](villa-honed-stone-preview.jpg)

茶几、边几和边柜原先借用地砖的颜色、砖缝法线和粗糙度。铺在地面上合适，到了一个圆形或圆角台面上，两条直角拼缝会把整块家具切成几张砖。三款正式道具在客厅、餐厅、玄关、画廊和楼上实际共有 **6 处摆放**；这次只区分它们的石材表面。木柜、杯子、书、地面、台阶和庭院石材没有跟着换。

新表面是本项目原创的暖灰色哑光石灰岩：随石材走向生成的柔和矿物纹、分岔细纹和颗粒，用低对比的粗糙度变化表现磨光后的细微差异。颜色 1024²，粗糙度 512²，均启用 mipmap 和显存压缩。沿用现有米制 UV，不增加材质槽、几何或碰撞。六处实例使用一个共享的非金属材质；不沿用缝隙 AO 或法线贴图，不需要新着色器。两张源图合计约 234 KiB；本机 Godot s3tc 导入约 0.84 MiB（含 mipmap），不是每帧耗时或整关显存测量。保存的比较图不作为游戏贴图。

## 复验

```sh
python3 tools/art/build_villa_stone_finish.py
python3 tests/tools/test_villa_stone_asset.py
python3 tests/run_regression.py --godot /path/to/godot --suites villa_stone_finish villa_rug_finish
godot --headless --path . res://tests/visuals/stone_review_export.tscn -- /tmp/stone-review.glb
blender -b -t 4 --python tools/art/render_villa_stone_review.py -- /tmp/stone-review.glb /tmp/stone-review.png
```

- 同一 Godot 专项夹具在更改前 28 项中有 4 项失败（没有独立资源，三件家具都取地砖）；装入新材质后额外检查贴图等 8 项，36/36 通过。读取的是真实导入的网格、应用后的材质对象、原始几何统计和关卡配置。
- 离线检查烘焙重现、纹理首尾连续、颜色/粗糙度范围和长直边界。按每一整行或整列的平均颜色梯度比较，旧地砖两个方向的最强直线分别为中位数的 18.56 倍和 5.69 倍，新台面是 1.80 倍和 1.75 倍；不会把石头里正常的自然色差误当作接缝。
- 比较图由 Godot 4.7.2 导出三个正式道具、实例材质和几何，再由固定摄影位置、灯光、随机种子的 Blender Cycles CPU 离线渲染。不是 Windows 或游戏实时截图。未改默认相机、渲染预设或玩法。
- 依据：[Godot StandardMaterial3D（粗糙度与非金属材质）](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)、[纹理导入与 mipmap](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html)。纹理无需下载第三方素材。

地面自身的后续修订：[七块真实地板的连续铺装与平面法线](villa-floor-charts.md)。仍不影响这里的独立石台面材质。
