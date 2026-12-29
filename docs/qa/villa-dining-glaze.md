# 别墅餐桌：给六只原有餐盘一圈手绘感的青釉

原来的六只餐盘已有完整的盘沿和内壁，但共用没有贴图的米白陶瓷。站远看，浅色餐巾和盘面接近一整块白色。新做的瓷器保持素净：外缘用一宽一细两道灰青釉线，盘心留白，底色略暖。近看能看到细小的铁斑和釉线轻微的起伏。盘边比坯体略光滑，侧光时高光更集中；不是金属或发光材质。

![同一张餐桌、同一套餐具、相同机位和灯光；左旧右新。](villa-dining-glaze-preview.jpg)

- 六只盘子原本就合并在一个网格表面上。这次直接沿用现有的高度 UV：实测盘体从 0 到 26 mm，原 UV 仅用 0.974–1.000 的纵向范围。材质的缩放与偏移把这段映射到为过滤留有余量的图面。没有添加贴花、几何、透明层或每帧脚本。
- 只替换餐桌陈设中的餐盘表面；其他同名的陶瓷杯和花瓶不换材质。餐巾、玻璃、桌椅、装饰物及摆放均未修改。原始 `dining_props.gltf` 字节指纹仍为 `570a2ab11ef9ee94aef6f2e0c89f156cd65d790db2286c208b5c65f753ac6f19`。
- 两张 512×256 原创贴图（颜色、粗糙度），带 mipmap 和显存压缩；该环境中两张导入的 s3tc 资源共约 171 KiB，含 mip 级。这不是运行时帧率或各平台显存实测。
- 比较图由正式 Godot 4.7.2 实例化关卡中的同一张桌子、六把椅子和一套餐具，导出绑定后的真实材质与网格，再用相同灯光、镜头和种子做 Blender Cycles CPU 渲染。不是实时 Windows 截图。修复前专项 23 项中有 4 项失败，修复后 41/41 通过，包括六个实际盘身、其余陶瓷保持原样、导入贴图和四个方向上的颜色与粗糙度采样。

## 复验

```sh
python3 tools/art/build_dining_glaze.py
python3 tests/tools/test_dining_glaze_asset.py
python3 tests/run_regression.py --godot /path/to/godot --suites villa_dining_glaze villa_stone_finish villa_rug_finish
/path/to/godot --headless --path . res://tests/visuals/dining_review_export.tscn -- /tmp/dining.glb
blender -b -t 4 --python-exit-code 1 --python tools/art/render_dining_glaze.py -- /tmp/dining.glb /tmp/dining
```

参考：[Godot 官方 StandardMaterial3D：UV 缩放、偏移与粗糙度](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html#uv1-and-uv2)。釉纹由仓库脚本原创生成，无新增第三方资产。

阶段回归：官方 Godot 4.7.2 重新导入后，20 个相关套件共 804/804 项通过，所有进程退出码为 0，无引擎错误。编辑器忽略测试用嵌套工程和菜单空镜头备用路径各出现一条预期警告。另有 3 个离线测试确认可重复生成相同 PNG、原网格指纹和整圈釉线的连续性。
