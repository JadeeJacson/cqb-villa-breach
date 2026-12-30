# 别墅窗帘：远处恢复原网格，近处保留原摆动

原设计四片真实窗帘的形变是共享资源，近处的摆动效果已经成立。但是从主菜单一开始就选择静止背景、或摄影机远离所有窗帘时，它们依然会立即创建形变资源，仍用无原生 LOD 和专用投影网格的形变版本绘制。距离远近其实不需要一直付出相同的形变开销。

现在冷启动的静止菜单和已有摄影机、全远距的场景先保留原导入布面；附近展示轻风时才创建一次共享形变网格（没有摄影机的离线美术查看器仍保留完整形变）。以观赏摄影机到布面包围盒中心的距离采样：10 米以内原效果，10～16 米连续柔和地减小摆幅，16 米以后回到完全未形变的原导入资源。重新走近会沿已有相位继续使用同一个缓存，不重新制作网格。菜单中途切换静止仍保留当时的实际褶皱，不把正在动的布瞬间拉回原位；该选择不关闭普通布景的装饰动画。

![实际布面远近三种状态固定局部机位复查，以及实际下沿顶点曲线](curtain-distance-preview.jpg)

## 测量与边界

- 原导入布面具有 **1,425 个顶点、4 个导入 LOD 级和真实专用 shadow mesh**。旧版四个远处窗帘始终使用两个形变目标的网格；新版远处四个布面全回到原导入 mesh、LOD 与投影资源，远处不写形变权重。近处仍只用原来的一个共享网格、每片两个权重，不新增网格、贴图、光源或玩法。
- 冷启动从未靠近时不构建这份缓存；形变网格第一次生成后仍可共用，**没有**声称返回远处就释放已有共享缓存。用实际构造函数单独计时，预热一次后测七次，Linux Godot 4.7.2 headless 中位数 **4.002 ms**（3.782～4.261 ms），两个目标的顶点位置、法线、切线逻辑数组共 **114,000 字节**。这是这段 CPU 资源生成及逻辑元素大小，不等于关卡加载时间、GPU 显存或 FPS；没有 Windows 实测。
- 在同一个真实布景、同一相位分别采样 3、13、16.001 米：原版三份导出完全一致；新版近距 GLB 和原版逐字节一致，中距真实最大位移 **13.2889 mm**，约为近距 **26.5777 mm**的一半（独立测得插值误差约 0.000016 mm），远距恢复原坐标。顶部顶点不移动，材质、UV、索引、支架及吊环均不改变。没有修改关卡布局、物理和其他场景对象。
- 上图是实际 Godot GLB 布面在 Blender Cycles CPU 48 样本下使用同一近距离审阅镜头和灯光的三种状态，取样距离由 Godot 控制器处理，不是图中摄影机离帘子的距离。曲线来自实际原生布面下沿深度位移，不是虚构的模拟线；无实际 GPU 帧时宣称。

## 验收

实际独立专项含三份导出 **24 项**，旧版 9 项失败，修复后 **24/24**；常规直接运行 **21/21**。独立 GLB 校验 **17/17**。此前菜单静止测试无条件读取两个 shape index，静止启动或远距恢复原网格时不存在这两个索引，导致引擎报错；修正测试采样为原网格的实际逻辑零形变，原有 18 项断言不变。相关八套原有 Godot 回归 **570/570**，无引擎错误；仅保留一条菜单夹具故意使用空场景触发的既有机位提示。新专项独立执行，不更改既有统一回归表。

```sh
# 专项与 CPU 构造函数计时均为独立的无界面布料美术检查。
godot --headless --path . res://tests/visuals/test_curtain_distance.tscn
godot --headless --path . res://tests/visuals/bench_curtain_bank.tscn
# 上下版本各用同一专项导出到预先创建的绝对路径，再比较。
godot --headless --path . res://tests/visuals/test_curtain_distance.tscn -- /absolute/after
python tools/art/check_curtain_distance_export.py /absolute/before /absolute/after
blender -b --python-exit-code 1 --python tools/art/render_curtain_distance.py -- /absolute/after /absolute/after
python tools/art/compose_curtain_distance.py /absolute/after docs/qa/curtain-distance-preview.jpg
python tests/run_regression.py --godot /path/to/godot --suites curtain_breeze garden_canopy backdrop_rest interface_motion menu_background villa_gallery villa_leaf_finish compile
```

参考：[Godot ArrayMesh 原生 shadow_mesh 及 LOD](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html)，[原有帘子形变研究](curtain-breeze-20261223.md)和[庭园叶片距离策略](garden-canopy-breeze.md)。所有原材质和原创形变仍沿用，不下载外部素材。
