# 室内盆栽：风停后叶片回到原姿态

之前植物风力一变成零，更新函数就直接返回，叶子会一直斜在停风那一帧；从静止起风时，也会一步跳到当前阵风的偏角。五种实际盆栽都有这个问题。在风力 0.05 弧度、相同相位、吹风 0.5 秒的复现里，旧版停风一秒后，每株最大剩余倾角仍有 1.23° 至 1.81°。

现在风力用 **0.32 秒**平滑过渡。连续改变风力时从正在使用的幅度继续；停风后归回叶柄的美术初始角度，并停止写旋转。还在吹风时的叶形、材质、各叶相位和花盆位置都没改。该修复作用于场景生成的植物，没有新增玩家设置。正常起风不再在第一帧跳到偏斜姿态。

## 复验

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites plant_wind_settle leaf_silhouette prop_mipmaps prop_normals prop_roughness prop_cache
```

- 新测试实例化实际的龟背竹、虎尾兰、阔叶、吊盆和枯盆：逐叶对比三个局部基轴和叶柄位置，覆盖无风出生、起风、停风、负风力、中途改风、再次起风和长帧。另对照 30 与 144 帧/秒时等长的启停过程。
- 同一组 72 项专项：旧版 20 项未通过，修复后 72/72。用官方 **Godot 4.7.2** 的 Linux headless 版本，在按 Git blob 哈希校验的植物、材质、几何生产源码子集上，六个相关套件共 **247/247**，零引擎错误、零警告。下载的引擎压缩包与上游 SHA-512 清单一致。
- 这是植物工厂的定向回归，不是完整游戏导入、整图游玩或 Windows GPU 画面/帧率验收。可在项目现有的道具实验场查看盆栽。

实现参考：[Godot 4.7 的 smoothstep 插值](https://docs.godotengine.org/en/4.7/classes/class_@globalscope.html#class-globalscope-method-smoothstep)及 [Node3D 的局部变换](https://docs.godotengine.org/en/stable/classes/class_node3d.html#class-node3d-property-transform)。

远距性能后续修订：[五种盆栽的距离渐隐与停止逐叶写入](plant-wind-distance.md)。
