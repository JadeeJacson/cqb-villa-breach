# 五种装饰盆栽：远处不再逐叶更新风摆

普通盆栽原本每帧遍历所有叶柄，即使观赏摄影机距植物很远。五种实际工厂合计 56 个叶柄转轴（龟背竹 7、虎尾兰 9、阔叶 13、吊盆 24、枯盆 3）；原版远处也计算三角函数并不断写各自的局部旋转。远景里这种几毫米的摆动不需要持续占用逐叶回调时间。

![Godot 原生阔叶盆栽三种距离状态，以及实际独立 CPU 回调的测量](plant-wind-distance-preview.jpg)

以相机到盆栽根节点的距离衰减可见摆幅：8 米以内原样，8～14 米平滑减弱，14 米以后恢复美术作者的初始叶姿。稳定在远处或冷启动就在远处时，跳过逐片叶柄的三角函数和旋转写入。风本身的相位与原有 0.32 秒缓起/缓停过程独立继续，镜头靠近时不重新开始阵风；无摄影机的独立美术查看器按原方式观察完整动画。

这里仅作用于装饰植物旋转，不改原先的叶片轮廓、材质、花盆、叶柄位置或其他游戏系统。远处仍渲染原植物，并非隐藏物体，不更改物理或关卡布局。

## 明确的实测

- 同一组原生专项含实际导出 55 项，旧版 **30 项失败**；新版 **55/55**，常规专项 **51/51**。全部五种植物初始远距保持叶姿、靠近原效果、中距一半、远距回归、持续无叶片更新，重新靠近保持原相位，花盆与转轴位置不变。
- 独立解析真实阔叶原生 GLB 及五种植物测量 **14/14**。新版近处保留完全相同的网格、纹理像素、材质、全部节点变换与二进制数据；缓存生成的图像名字元数据可以不同，并不宣称 GLB 文件字节完全相同。原版近、中、远同一姿势；新版 13 片实际阔叶仅变换原有叶面，近距最大可见顶点位移约 **5.374 mm**、中距 **2.686 mm**、远距 **0 mm**。
- 单独对五个真实控制器、56 片实际叶子，交替测七次近处与远处，每组调用 _process 2,500 次（每株 500 次；先完成一次距离恢复，计时不含纹理建造或绘制）。Linux Godot 4.7.2 headless 相同进程：近距 **31.225 ms**、远距 **3.020 ms** 中位数。远距回调在这组隔离测量约少 90% 时间；这不是旧版/新版整关 FPS、GPU、系统内存或 Windows 数据。仍有每株的轻量距离与风力时钟计算。
- 七套相关原生回归 **414/414**，零引擎错误和警告。包含原风力启停及不同帧时间、叶片轮廓、花盆、荷花器、道具材质和编译。统一回归表保留原样；新专项独立运行。没有新增纹理或下载外来素材。

上图为实际三个 Godot GLB 相同局部审阅镜头，Blender Cycles CPU 36 样本和同灯光；展示的是由实际距离控制器取样的三种叶姿，不是图中镜头的物理距离，也不是游戏实时截图。

```sh
godot --headless --path . res://tests/visuals/test_plant_wind_distance.tscn
godot --headless --path . res://tests/visuals/bench_plant_wind_distance.tscn > /tmp/bench.log
# 上下版本分别导出到预先创建的绝对目录。
godot --headless --path . res://tests/visuals/test_plant_wind_distance.tscn -- /absolute/after
python tools/art/check_plant_wind_distance_export.py /absolute/before /absolute/after
blender -b --python-exit-code 1 --python tools/art/render_plant_wind_distance.py -- /absolute/after /absolute/after
python tools/art/compose_plant_wind_distance.py /absolute/after /tmp/bench.log docs/qa/plant-wind-distance-preview.jpg
python tests/run_regression.py --godot /path/to/godot --suites plant_wind_settle leaf_silhouette planter_shell lotus_vessel prop_roughness prop_mipmaps compile
```

参考：[Godot 3D 性能优化、远处细节分级](https://docs.godotengine.org/en/latest/tutorials/performance/optimizing_3d_performance.html)。沿用[原有风停后的平滑恢复](plant-wind-settle.md)。
