# 档案室挂钟：从两根固定方条，到能读数的表盘

别墅 B1 档案室原来有一只十二边形钟：两根方条固定在钟面上，既没有数字也不会走。现在保留原位置、外径、厚度和房间材质，换成有 60 个分钟刻度、12 个数字、三根独立指针的钟。时针较宽较短，分针细长，红色秒针带配重，三根针与黄铜中心销互不穿插。它是房间布景，不是任务计时器。

![木圈挂钟与别墅 B1 档案室挂钟，原版和改后。同一机位、实际运行时导出，非游戏截图。](archive-clock-preview.jpg)

同一张原创纸面也装进了道具库的木圈挂钟。原方形纸面的四角比圆壳伸出 **12.60 毫米**；新纸面是一张圆形网格，正面才绘制，木纹贴图原样保留。初次 CPU 比图发现部分细刻度被木圈压住，调整以后分钟外轨与木圈内缘的投影至少有 **6.88 毫米** 间隔，面盘仍收在壳内。两种尺寸中，指针、中心销实际可见层之间最小净距分别为 **0.855 毫米、0.999 毫米**。没有靠透明贴片或关闭背面剔除消除穿插。

| 实际物件 | 改动前 | 改动后 |
|---|---:|---:|
| 道具库木圈挂钟 | 22 个可见网格、836 个三角面 | 7 个、792 个（原预算 970 个三角面） |
| B1 原位置挂钟 | 4 个可见网格、312 个三角面 | 7 个、504 个 |
| B1 钟壳和面板 | 圆周 12 段，共 288 个三角面 | 圆周 36 段，仍为 288 个三角面 |

表盘使用仓库已有的 OFL 字体，印刷纹理、轨道和小标记由脚本原创，512 × 512 无损 PNG 共 192,579 字节。两种钟在实际运行中共用同一圆盘网格和哑光纸面材质，使用带 mipmap 的各向异性滤波，不为 60 格刻度逐一建立节点。保留原秒针的逐格进位与短暂回弹，时基仍从 10:09 开始。没有新增灯、碰撞、音效或互动，也不据此宣称提高了帧率。

## 复查与边界

- Godot 4.7.2 真实道具工厂与真实 B1 布景双重检查：含导出的专项 **40/40**。原独立走时测试也执行了整步、回弹、跨分及长时间取样；九套相关回归 **418/418**，无引擎错误。编辑器沿用一条跳过已有嵌套测试工程的导入警告。
- 独立解析改前改后的四个 GLB：**33/33**。检查嵌入表盘像素与源 PNG 完全一致、UV 阅读方向、手针层间净距、原木纹、B1 原边界与原材质，以及上述实际几何开销。四项离线测试检查逐像素重建、60 个刻度与间隙交替、12 个数字及低 mip 可读性。
- 对照图是 Godot 运行中从道具库和真实 B1 布景取出可见网格，然后用固定 Blender Cycles CPU 摄影机、工作室灯光及素色背景渲染。背景不代表整间档案室，未采集 Windows 实机截图或帧率。

```sh
python tools/art/build_archive_dial.py /tmp/dial.png
python -m unittest discover -s tests/tools -p test_archive_dial_asset.py -v
python tests/run_regression.py --godot /path/to/godot --suites \
  archive_clock clock_motion prop_cache prop_mipmaps prop_roughness prop_normals museum_amphora portrait_exhibit compile
# 先建好输出目录；旧快照脚本配父版本运行，新快照在当前工程运行
godot --headless --path /absolute/parent-revision --script /absolute/current/tests/visuals/archive_clock_baseline.gd -- /absolute/before
godot --headless --path . res://tests/visuals/test_archive_clock.tscn -- /absolute/after
python tools/art/check_archive_clock_export.py /absolute/before /absolute/after assets/environment/archive_clock/dial.png
blender -b --python-exit-code 1 --python tools/art/render_archive_clock.py -- /absolute/after /absolute/after-render
```

参考：[Godot SurfaceTool：创建带法线的面与顶点属性](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html)、[Godot StandardMaterial3D：标准三维材质](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)。
