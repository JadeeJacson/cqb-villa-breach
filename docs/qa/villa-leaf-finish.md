# 别墅正式植物：补上真实的纵向叶脉和叶面质感

![原别墅盆栽、局部枝叶与餐桌枝叶的同机位实材质前后对照](villa-leaf-finish-preview.jpg)

这次处理的是别墅原生导入植物，不是上一轮程序化 Props 植物。原叶片只有几何、法线和纯色：没有可用的纹理坐标，近看像浅绿色纸片；每片尖端还有四个重复点形成的零面积三角面。采用实际植物常见的主脉和向叶尖方向分支的侧脉构成原创细节图，沿每片真实叶片从叶根到叶尖贴合。

第一次实材质渲染仅能看到很弱的叶脉，故调整了色彩乘图的明暗与暖色脉纹反差，再以完全相同的灯光、相机和种子重渲染。右图可见更浓郁的叶色、枝脉和柔和的不均匀反光。原来的两种基础绿色色调保存在材质 `albedo_color` 中，仍保持深浅变化；叶形、枝干、盆与土、摆放均不变。本图使用实际 Godot 导入、实际生产材质、Blender Cycles CPU 64 样本摄影棚对照；不是 Windows 实机、高帧率或新地图布局验收。

## 资产与材质

| 原生资产 | 叶片数 | 仅移除的零面积三角面 |
| --- | ---: | ---: |
| 大型盆栽 | 196 | 784 |
| 庭园树 | 196 | 784 |
| 庭院绿植 | 70 | 280 |
| 餐桌枝叶 | 12 | 48 |
| 原型合计 | **474** | **1896** |

每片叶由原 32 个三角面变为 28 个有效三角面。当前正式布局有四盆大型盆栽、两株庭园树、一份餐桌枝叶，另有庭院组；按此摆放展开，可少提交 5032 个零面积三角面。新贴图会增加材质采样，不能凭此推断实际帧率收益。

- 在原生 glTF 的 27 顶点/9 层独立叶片上恢复从叶根到叶尖的 0–1 UV，按每层中脉及两侧确定横向 U；只移除原本重合的尖端三角面。四个源资产全部有效索引角的 POSITION/NORMAL 字节指纹前后一致，非叶片 UV、所有节点、材料原始槽及变换也完全一致。资产清单记录了原资产及修补后 SHA256；修复工具针对这次核验的原型幂等，对意外结构明确拒绝；未来从已修正的作者脚本重新导出时不需要再运行历史迁移。
- 共享三张原创 **256×512** 叶色、红通道粗糙度和切线空间法线 PNG，合计约 200 KiB。官方 Godot Linux 环境带 mipmap 的 s3tc 导入资源合计约 342 KiB。运行时台面枝干仍用纯色原材质，只给七个指定叶面网格使用两种原色调的共享贴图，不增逐实例资源。仍是两面渲染、不透明、非金属叶片；法线强度 .45，叶面纹理不循环。没有改动其他材质的透明度、灯光、形体或物理规则。
- Blender 作者脚本的 `leaf()` 现在在尖端直接建立一个顶点，并生成 23 个有效顶点的 28 面叶片和连续 UV；三个实际方向/长度小样在 Blender 中检查通过。未重新生成整栋早期 Blender 4.5.4 资产库，原作者清单保留历史指纹，此次是独立叶片后处理。

## 复验

原专项 46 项检查有 25 项失败；完成 UV、去除零面积尖端和材质接入后 46/46。增加共享纹理、切线、mip、色调和采样方式检查后，最终 **74/74**。在完整工程官方 Godot 4.7.2 上 11 套相关回归共 **631/631**（含 153 编译探针），0 引擎错误；导入仅提示跳过嵌套测试工程。石材专项的非石材断言继续核对所有材质，只显式承认这七个叶面使用各自的新共享材质。四项独立叶片资产测试通过，同时重跑三项上一阶段 UV 保形测试，以及三个 Blender 作者函数小样检查。

```sh
python3 tools/art/build_villa_leaf_finish.py
python3 tools/art/repair_villa_leaf_uv.py
python3 tests/tools/test_villa_leaf_finish_asset.py
blender -b --python tools/art/check_villa_leaf_authoring.py
python3 tests/run_regression.py --godot /path/to/godot --suites \
  villa_leaf_finish villa_lathe_uv villa_stone_finish villa_dining_glaze villa_rug_finish \
  curtain_breeze prop_normals prop_mipmaps prop_roughness leaf_silhouette compile
# 先创建输出目录，使用现有运行时实际材料
godot --headless --path . res://tests/visuals/test_villa_leaf_finish.tscn -- /absolute/path/glbs
blender -b --python tools/art/render_villa_leaf_finish.py -- /absolute/path/glbs /absolute/path/jpgs
```

依据：[OpenStax Biology 2e：叶片主脉及分支脉络](https://openstax.org/books/biology-2e/pages/30-4-leaves)、[Godot StandardMaterial3D 贴图、粗糙度与法线](https://docs.godotengine.org/en/4.7/tutorials/3d/standard_material_3d.html)。这是项目原创的通用叶面艺术参考，不宣称特定植物品种的科学复刻。

后续：[别墅庭园的叶尖弯曲与风位对照](garden-canopy-breeze.md)。只有正式庭园两棵树在近处使用形态；室内盆栽与餐桌枝叶继续保持原状。
