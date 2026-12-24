# 程序化书本：封皮包住书，而不是盖住所有书页

道具工厂原先先建立一只完整的彩色盒子，再把更小的米白纸盒和自发光烫线盒放进去。用原生三角形发射射线，六种竖放、横放样品从书口和上下端接近时，首先交到的是封皮，不是纸页。横放原型的纸面还与封面共面。

![真实程序化精装书的书脊、纸口，以及四本叠放；Godot 实例导出后 CPU 渲染，并非游戏截图。](bound-book-pages-preview.jpg)

- 将封面和书脊合成真正闭合的 U 形硬壳（28 面），保留原六种配色、外框尺寸和放置用的半高数值。两片板实际厚度至多 2.4 毫米，书脊与两片板连为一体，翻页侧敞开；纸页在封皮上下端内收，在书口侧也留出 4 毫米板边。三处露出的纸切口保留已有纤维纸材质。
- 不在硬壳内部再画不可见、相接的纸盒侧面，只画三个可见切口（6 面）。改用 2 面反光烫线，位置在原外框内，非自发光。深色书壳与浅纸边的差别来自实际形体与材料，没有增加灯光。
- 同一个书本原型通过精确旋转得到竖放和横放姿态；不改各调用方位置、逻辑、碰撞或库存。每本仍为三个绘制部件、36 个三角面。四本叠书 144、茶几 396、书架 3,636、墙上搁板 232 个三角面，均与原构造器实际计数完全一致。这些数字不代表帧率提升。

## 核验

在官方 Godot 4.7.2 中，按 Git 对象指纹核对父版本依赖，用独立道具夹具复用真实工厂而不是代替模型。旧版 101 个适用专项检查中有 57 项失败（旧版缺少命名书壳、纸切口，不能进一步验证新壳的闭合边计数）。新版 **120/120**（含导出）。覆盖两种方向的三个实际尺寸，外框和半高、多个方向的最近三角面交点、封皮/纸面材质、闭合 U 形边和朝外的法线、三个切口、原封皮三角面预算、四本叠书和三种家具的真实工厂。四个相关原有专项 **218/218**（陶杯 42、粗糙度 23、图书馆牌面 33、上一阶段报刊架 120），均无引擎错误。

图为真实工厂产生的两本独立书和一摞四本书，以 Godot 导出全部 18 个部件至 GLB，再在固定工作室灯光下 CPU 渲染。未运行整栋别墅、实时 GPU 或 Windows 图形验收。此前别墅导入模型的专用中文图书图集并未修改，本阶段修的是道具工厂的程序化书本。

```sh
godot --headless --audio-driver Dummy --path . --script res://tests/props/test_bound_book_pages.gd -- /tmp/bound-books.glb
blender -b -noaudio --python-exit-code 1 --python tools/art/render_bound_books.py -- /tmp/bound-books.glb /tmp/bound-books.jpg
```

参考：[Godot Geometry2D 多边形三角化](https://docs.godotengine.org/en/stable/classes/class_geometry2d.html)、[SurfaceTool 正面绕序](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html)、[Geometry3D 三角面求交](https://docs.godotengine.org/en/stable/classes/class_geometry3d.html)。
